#if INGREDIA_GLASSES_INTERNAL
import Foundation
import Observation
import ImageIO

#if !INGREDIA_GLASSES_PILOT
@MainActor
final class GlassesFixtureProvider: ProductDataProvider {
    let providerID = "ingredia_synthetic"
    let displayName = "Ingredia test"
    let isEnabled = true
    let supportsAlternativeSearch = false
    let sourceTrustLevel = ProductSourceTrustLevel.limited

    func fetchProductRecord(barcode: String) async throws -> ProviderProductRecord? {
        guard barcode == "4006381333931" else { return nil }
        return ProviderProductRecord(
            providerID: providerID, barcode: barcode, name: "Ingredia TEST",
            brands: "TEST", ingredientsText: "Milk", allergens: ["en:milk"],
            traces: [], categoryLabels: [], imageURLString: nil, lastModifiedAt: nil
        )
    }

    func fetchAlternativeCandidateRecords(
        categoryNames: [String], excludingBarcode barcode: String,
        limitPerCategory: Int, maxResults: Int
    ) async throws -> [ProviderProductRecord] {
        []
    }
}
#endif

/// Owns one explicit scan. Synthetic providers never touch production services or caches.
@MainActor
@Observable
final class GlassesTestSession {
    var product: ScannedProduct?
    private(set) var status = GlassesTestTextKey.ready
    private(set) var isScanning = false

    @ObservationIgnored private var scanID: UUID?
    @ObservationIgnored private var operation: Task<Void, Never>?
    @ObservationIgnored private var deadline: Task<Void, Never>?
    @ObservationIgnored private let decoder = BarcodeImageDecoder()
    @ObservationIgnored private let liveScanner = LiveBarcodeScanner()
    @ObservationIgnored private var liveID: UUID?
    @ObservationIgnored private let lookup: ScanProductLookup

    init(lookup: ScanProductLookup? = nil) {
        #if INGREDIA_GLASSES_PILOT
        self.lookup = lookup ?? ScanProductLookup()
        #else
        self.lookup = lookup ?? ScanProductLookup(
            aggregator: ProductLookupAggregator(providers: [GlassesFixtureProvider()])
        )
        #endif
    }

    #if !INGREDIA_GLASSES_PILOT
    @discardableResult
    func scanImage() -> Task<Void, Never> {
        launch { [decoder, lookup] in
            let data = try SyntheticBarcodeFixture.ean13Image()
            let code = try await decoder.decode(data)
            try Task.checkCancellation()
            return try await lookup.product(for: code)
        }
    }
    #endif

    @discardableResult
    func scanBarcode(_ code: String) -> Task<Void, Never> {
        launch { [lookup] in
            try await lookup.product(for: code)
        }
    }

    /// Adapter hooks for a future foreground camera stream; never starts automatically.
    func startLive() async -> UUID? {
        let id = begin()
        liveID = id
        await liveScanner.start(id: id)
        guard scanID == id else {
            await liveScanner.stop(id: id)
            return nil
        }
        return id
    }

    /// Returns nil immediately while busy, so the adapter must drop that frame.
    @discardableResult
    func receiveLiveFrame(
        _ data: Data,
        scanID id: UUID,
        orientation: CGImagePropertyOrientation = .up,
        at now: ContinuousClock.Instant = .now
    ) -> Task<Void, Never>? {
        guard liveID == id, scanID == id, operation == nil else { return nil }
        let task = Task { [weak self, liveScanner, lookup] in
            let event = await liveScanner.process(data, orientation: orientation, id: id, at: now)
            guard let self, self.scanID == id, !Task.isCancelled else { return }
            switch event {
            case .confirmed(let reading):
                do {
                    let result = try await lookup.product(for: reading.payload)
                    guard self.scanID == id, !Task.isCancelled else { return }
                    self.complete(id: id)
                    self.product = result
                    self.status = .ready
                } catch {
                    guard self.scanID == id, !Task.isCancelled else { return }
                    self.complete(id: id)
                    self.status = self.status(for: error)
                }
            case .timedOut:
                self.stop()
                self.status = .timeout
            case .multipleBarcodes: self.status = .multipleCodes
            case .invalidBarcode: self.status = .invalidCode
            case .analysisFailed: self.status = .failed
            case .noBarcode, .waiting: self.status = .scanning
            case .ignored: break
            }
            if self.scanID == id { self.operation = nil }
        }
        operation = task
        return task
    }

    func stop() {
        if let liveID {
            Task { [liveScanner] in await liveScanner.stop(id: liveID) }
        }
        liveID = nil
        scanID = nil
        operation?.cancel()
        deadline?.cancel()
        operation = nil
        deadline = nil
        product = nil
        isScanning = false
        status = .stopped
    }

    private func begin() -> UUID {
        stop()
        let id = UUID()
        scanID = id
        status = .scanning
        isScanning = true
        deadline = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(10))
                guard let self, self.scanID == id else { return }
                self.stop()
                self.status = .timeout
            } catch {}
        }
        return id
    }

    private func launch(_ work: @escaping @MainActor () async throws -> ScannedProduct) -> Task<Void, Never> {
        let id = begin()
        let task = Task { [weak self] in
            do {
                let result = try await work()
                guard let self, self.scanID == id, !Task.isCancelled else { return }
                self.complete(id: id)
                self.product = result
                self.status = .ready
            } catch {
                guard let self, self.scanID == id, !Task.isCancelled else { return }
                self.complete(id: id)
                self.status = self.status(for: error)
            }
        }
        operation = task
        return task
    }

    private func status(for error: Error) -> GlassesTestTextKey {
        switch error {
        case BarcodeImageError.noBarcode: return .noBarcode
        case BarcodeImageError.multipleBarcodes: return .multipleCodes
        case BarcodeImageError.invalidBarcode, ProductLookupError.invalidBarcode: return .invalidCode
        case ProductLookupError.productNotFound: return .notFound
        case ProductLookupError.offline: return .offline
        case ProductLookupError.timedOut: return .timeout
        case is ProductLookupError: return .lookupFailed
        default: return .failed
        }
    }

    private func complete(id: UUID) {
        guard scanID == id else { return }
        scanID = nil
        liveID = nil
        deadline?.cancel()
        deadline = nil
        operation = nil
        isScanning = false
    }
}
#endif
