#if INGREDIA_GLASSES_INTERNAL
import Foundation
import ImageIO

nonisolated enum LiveBarcodeEvent: Equatable, Sendable {
    case ignored
    case waiting
    case noBarcode
    case multipleBarcodes
    case invalidBarcode
    case analysisFailed
    case timedOut
    case confirmed(BarcodeReading)
}

/// Drops frames while busy or inside the 200 ms interval. No application frame queue.
actor LiveBarcodeScanner {
    typealias Decode = @Sendable (Data, CGImagePropertyOrientation) async throws -> BarcodeReading

    private let decode: Decode
    private var activeID: UUID?
    private var lastStart: ContinuousClock.Instant?
    private var expiry: ContinuousClock.Instant?
    private var lastAnalysis: ContinuousClock.Instant?
    private var inFlight: UUID?
    private var candidate: BarcodeReading?

    init(decode: Decode? = nil) {
        let decoder = BarcodeImageDecoder()
        self.decode = decode ?? { data, orientation in
            try await decoder.detect(data, orientation: orientation)
        }
    }

    func start(id: UUID, at now: ContinuousClock.Instant = .now, timeout: Duration = .seconds(10)) {
        if let lastStart, now < lastStart { return }
        lastStart = now
        activeID = id
        expiry = now.advanced(by: timeout)
        lastAnalysis = nil
        candidate = nil
        // Keep inFlight until the previous analysis returns, even across restarts.
    }

    func stop(id: UUID) {
        guard activeID == id else { return }
        activeID = nil
        candidate = nil
        lastAnalysis = nil
        expiry = nil
    }

    func process(
        _ data: Data,
        orientation: CGImagePropertyOrientation = .up,
        id: UUID,
        at now: ContinuousClock.Instant = .now
    ) async -> LiveBarcodeEvent {
        guard activeID == id, let expiry else { return .ignored }
        guard now < expiry else {
            stop(id: id)
            return .timedOut
        }
        guard inFlight == nil else { return .ignored }
        if let lastAnalysis, now < lastAnalysis.advanced(by: .milliseconds(200)) { return .ignored }

        let analysisID = UUID()
        inFlight = analysisID
        lastAnalysis = now
        defer {
            if inFlight == analysisID { inFlight = nil }
        }
        let reading: BarcodeReading
        do {
            reading = try await decode(data, orientation)
        } catch {
            guard activeID == id else { return .ignored }
            guard ContinuousClock.now < expiry else {
                stop(id: id)
                return .timedOut
            }
            candidate = nil
            switch error {
            case BarcodeImageError.noBarcode: return .noBarcode
            case BarcodeImageError.multipleBarcodes: return .multipleBarcodes
            case BarcodeImageError.invalidBarcode: return .invalidBarcode
            default: return .analysisFailed
            }
        }
        guard activeID == id else { return .ignored }
        guard ContinuousClock.now < expiry else {
            stop(id: id)
            return .timedOut
        }
        guard !Task.isCancelled else {
            candidate = nil
            return .ignored
        }
        if candidate?.canonicalGTIN == reading.canonicalGTIN {
            stop(id: id)
            return .confirmed(reading)
        }
        candidate = reading
        return .waiting
    }
}
#endif
