#if INGREDIA_GLASSES_INTERNAL
import Testing
@testable import Ingredia

@MainActor
struct GlassesTestSessionTests {
    @Test
    func testImageUsesExistingAssessmentWithoutPersistence() async {
        let session = GlassesTestSession()
        await session.scanImage().value
        #expect(session.product?.barcode == "4006381333931")
        let profile = UserProfile(allergenIDs: ["milk"], rejectMayContain: true)
        if let product = session.product {
            #expect(SafetyAnalyzer.analyze(product: product, profile: profile).level == .avoid)
        } else {
            Issue.record("Expected synthetic product")
        }
        #expect(!session.isScanning)
    }

    @Test
    func newFailureClearsPreviousProduct() async {
        let session = GlassesTestSession()
        await session.scanBarcode("4006381333931").value
        #expect(session.product != nil)
        await session.scanBarcode("0000000000000").value
        #expect(session.product == nil)
        #expect(session.status == .notFound)
    }

    @Test
    func stopDiscardsDelayedResponse() async {
        let provider = DelayedScanProvider()
        let session = GlassesTestSession(
            lookup: ScanProductLookup(aggregator: ProductLookupAggregator(providers: [provider]))
        )
        var events = provider.started.makeAsyncIterator()
        let task = session.scanBarcode("4006381333931")
        _ = await events.next()
        session.stop()
        provider.finish()
        await task.value
        #expect(session.product == nil)
        #expect(session.status == .stopped)
        #expect(!session.isScanning)
    }

    @Test
    func olderScanCannotReplaceNewResult() async {
        let provider = DelayedScanProvider()
        let session = GlassesTestSession(
            lookup: ScanProductLookup(aggregator: ProductLookupAggregator(providers: [provider]))
        )
        var events = provider.started.makeAsyncIterator()
        let oldTask = session.scanBarcode("old")
        _ = await events.next()
        let newTask = session.scanBarcode("new")
        _ = await events.next()
        provider.finish()
        await oldTask.value
        await newTask.value
        #expect(session.product?.barcode == "new")
    }
}

@MainActor
private final class DelayedScanProvider: ProductDataProvider {
    let providerID = "delayed_fixture"
    let displayName = "Delayed fixture"
    let isEnabled = true
    let supportsAlternativeSearch = false
    let sourceTrustLevel = ProductSourceTrustLevel.limited
    let started: AsyncStream<String>
    private let events: AsyncStream<String>.Continuation
    private var pending: [(String, CheckedContinuation<ProviderProductRecord?, Never>)] = []

    init() {
        let stream = AsyncStream<String>.makeStream()
        started = stream.stream
        events = stream.continuation
    }

    func fetchProductRecord(barcode: String) async throws -> ProviderProductRecord? {
        await withCheckedContinuation { continuation in
            pending.append((barcode, continuation))
            events.yield(barcode)
        }
    }

    func finish() {
        let requests = pending
        pending = []
        for (code, continuation) in requests {
            continuation.resume(returning: ProviderProductRecord(
                providerID: providerID, barcode: code, name: "Fixture", brands: "Test",
                ingredientsText: "Milk", allergens: ["en:milk"], traces: [],
                categoryLabels: [], imageURLString: nil, lastModifiedAt: nil
            ))
        }
    }

    func fetchAlternativeCandidateRecords(
        categoryNames: [String], excludingBarcode barcode: String,
        limitPerCategory: Int, maxResults: Int
    ) async throws -> [ProviderProductRecord] {
        []
    }
}
#endif
