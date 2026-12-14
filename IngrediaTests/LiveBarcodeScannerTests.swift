#if INGREDIA_GLASSES_INTERNAL
import Foundation
import Testing
@testable import Ingredia

struct LiveBarcodeScannerTests {
    private func reading(_ alternate: Bool = false) throws -> BarcodeReading {
        try BarcodeReading(payload: alternate ? "96385074" : "4006381333931",
                           symbology: alternate ? .ean8 : .ean13)
    }

    @Test
    func actualVisionFramesNeedTwoMatchesThenStop() async throws {
        let scanner = LiveBarcodeScanner()
        let id = UUID()
        let now = ContinuousClock.now
        await scanner.start(id: id, at: now)
        let data = try SyntheticBarcodeFixture.ean13Image()
        #expect(await scanner.process(data, id: id, at: now) == .waiting)
        #expect(await scanner.process(data, id: id, at: now.advanced(by: .milliseconds(201))) == .confirmed(try reading()))
        #expect(await scanner.process(data, id: id, at: now.advanced(by: .milliseconds(402))) == .ignored)
    }

    @Test
    func capsAnalysisAtFivePerSecond() async throws {
        let value = try reading()
        let scanner = LiveBarcodeScanner(decode: { _, _ in value })
        let id = UUID()
        let now = ContinuousClock.now
        await scanner.start(id: id, at: now)
        #expect(await scanner.process(Data(), id: id, at: now) == .waiting)
        #expect(await scanner.process(Data(), id: id, at: now.advanced(by: .milliseconds(199))) == .ignored)
        #expect(await scanner.process(Data(), id: id, at: now.advanced(by: .milliseconds(200))) == .confirmed(value))
    }

    @Test
    func differentCodeRestartsConfirmation() async throws {
        let first = try reading()
        let second = try reading(true)
        let scanner = LiveBarcodeScanner(decode: { data, _ in data.first == 0 ? first : second })
        let id = UUID()
        let now = ContinuousClock.now
        await scanner.start(id: id, at: now)
        #expect(await scanner.process(Data([0]), id: id, at: now) == .waiting)
        #expect(await scanner.process(Data([1]), id: id, at: now.advanced(by: .milliseconds(201))) == .waiting)
        #expect(await scanner.process(Data([1]), id: id, at: now.advanced(by: .milliseconds(402))) == .confirmed(second))
    }

    @Test(arguments: [BarcodeImageError.noBarcode, .multipleBarcodes, .invalidBarcode])
    func unreadableFrameBreaksConsecutiveMatches(_ error: BarcodeImageError) async throws {
        let value = try reading()
        let scanner = LiveBarcodeScanner(decode: { data, _ in
            if data.first == 1 { throw error }
            return value
        })
        let id = UUID()
        let now = ContinuousClock.now
        await scanner.start(id: id, at: now)
        _ = await scanner.process(Data([0]), id: id, at: now)
        let event = await scanner.process(Data([1]), id: id, at: now.advanced(by: .milliseconds(201)))
        #expect(event != .waiting)
        #expect(await scanner.process(Data([0]), id: id, at: now.advanced(by: .milliseconds(402))) == .waiting)
        #expect(await scanner.process(Data([0]), id: id, at: now.advanced(by: .milliseconds(603))) == .confirmed(value))
    }

    @Test
    func busyFramesAreDroppedEvenAcrossRestart() async throws {
        let value = try reading()
        let gate = FrameDecodeGate(reading: value)
        let scanner = LiveBarcodeScanner(decode: { _, _ in await gate.decode() })
        var events = gate.started.makeAsyncIterator()
        let oldID = UUID()
        let now = ContinuousClock.now
        await scanner.start(id: oldID, at: now)
        let old = Task { await scanner.process(Data(), id: oldID, at: now) }
        _ = await events.next()
        let newID = UUID()
        await scanner.start(id: newID, at: now.advanced(by: .milliseconds(201)))
        #expect(await scanner.process(Data(), id: newID, at: now.advanced(by: .milliseconds(402))) == .ignored)
        await gate.finish()
        #expect(await old.value == .ignored)
        #expect(await scanner.process(Data(), id: newID, at: now.advanced(by: .milliseconds(603))) == .waiting)
    }

    @Test
    func stopsAndRejectsStaleStartAndFrames() async throws {
        let value = try reading()
        let scanner = LiveBarcodeScanner(decode: { _, _ in value })
        let old = UUID()
        let current = UUID()
        let now = ContinuousClock.now
        await scanner.start(id: current, at: now)
        await scanner.start(id: old, at: now.advanced(by: .seconds(-1)))
        #expect(await scanner.process(Data(), id: old) == .ignored)
        #expect(await scanner.process(Data(), id: current, at: now) == .waiting)
        await scanner.stop(id: current)
        #expect(await scanner.process(Data(), id: current, at: now.advanced(by: .seconds(1))) == .ignored)
    }

    @Test
    func deadlineAppliesBeforeAndAfterAnalysis() async throws {
        let value = try reading()
        let scanner = LiveBarcodeScanner(decode: { _, _ in value })
        let id = UUID()
        let past = ContinuousClock.now.advanced(by: .seconds(-20))
        await scanner.start(id: id, at: past)
        // Captured in the past, but processing finishes after the deadline.
        #expect(await scanner.process(Data(), id: id, at: past) == .timedOut)
        let nextID = UUID()
        await scanner.start(id: nextID, timeout: .zero)
        #expect(await scanner.process(Data(), id: nextID) == .timedOut)
    }
}

private actor FrameDecodeGate {
    let started: AsyncStream<Void>
    private let events: AsyncStream<Void>.Continuation
    private let reading: BarcodeReading
    private var continuation: CheckedContinuation<BarcodeReading, Never>?
    private var released = false

    init(reading: BarcodeReading) {
        self.reading = reading
        let stream = AsyncStream<Void>.makeStream()
        started = stream.stream
        events = stream.continuation
    }

    func decode() async -> BarcodeReading {
        if released { return reading }
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            events.yield(())
        }
    }

    func finish() {
        released = true
        continuation?.resume(returning: reading)
        continuation = nil
    }
}
#endif
