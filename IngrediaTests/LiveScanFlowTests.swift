#if INGREDIA_GLASSES_INTERNAL
import Foundation
import Testing
@testable import Ingredia

@MainActor
struct LiveScanFlowTests {
    @Test
    func actualFramesReachProductOnlyAfterTwoMatches() async throws {
        let provider = ScanFlowProvider()
        let session = GlassesTestSession(lookup: ScanProductLookup(
            aggregator: ProductLookupAggregator(providers: [provider])
        ))
        let scanID = try #require(await session.startLive())
        let now = ContinuousClock.now
        let data = try SyntheticBarcodeFixture.ean13Image()
        let first = try #require(session.receiveLiveFrame(data, scanID: scanID, at: now))
        #expect(session.receiveLiveFrame(data, scanID: scanID, at: now) == nil)
        await first.value
        #expect(provider.calls.isEmpty)
        #expect(session.product == nil)
        let second = try #require(session.receiveLiveFrame(data, scanID: scanID, at: now.advanced(by: .milliseconds(201))))
        await second.value
        #expect(provider.calls == ["4006381333931"])
        #expect(session.product?.barcode == "4006381333931")
        #expect(session.receiveLiveFrame(data, scanID: scanID) == nil)
    }

    @Test
    func multipleCodesNeverReachLookupAndBreakConfirmation() async throws {
        let provider = ScanFlowProvider()
        let session = GlassesTestSession(lookup: ScanProductLookup(
            aggregator: ProductLookupAggregator(providers: [provider])
        ))
        let scanID = try #require(await session.startLive())
        let now = ContinuousClock.now
        let data = try SyntheticBarcodeFixture.ean13Image()
        await session.receiveLiveFrame(data, scanID: scanID, at: now)?.value
        try await session.receiveLiveFrame(
            SyntheticBarcodeFixture.twoCodesImage(), scanID: scanID, at: now.advanced(by: .milliseconds(201))
        )?.value
        #expect(session.status == .multipleCodes)
        #expect(provider.calls.isEmpty)
        await session.receiveLiveFrame(data, scanID: scanID, at: now.advanced(by: .milliseconds(402)))?.value
        #expect(provider.calls.isEmpty)
        await session.receiveLiveFrame(data, scanID: scanID, at: now.advanced(by: .milliseconds(603)))?.value
        #expect(provider.calls.count == 1)
    }

    @Test
    func stoppingPendingFrameCannotPublishProduct() async throws {
        let session = GlassesTestSession()
        let scanID = try #require(await session.startLive())
        let task = try #require(session.receiveLiveFrame(SyntheticBarcodeFixture.ean13Image(), scanID: scanID))
        session.stop()
        await task.value
        #expect(session.product == nil)
        #expect(session.status == .stopped)
    }

    @Test
    func callbacksFromPreviousSourceAreRejectedAfterRestart() async throws {
        let session = GlassesTestSession()
        let oldID = try #require(await session.startLive())
        let currentID = try #require(await session.startLive())
        let data = try SyntheticBarcodeFixture.ean13Image()
        #expect(session.receiveLiveFrame(data, scanID: oldID) == nil)
        let task = try #require(session.receiveLiveFrame(data, scanID: currentID))
        await task.value
        #expect(session.product == nil)
        session.stop()
    }

    @Test(arguments: [ProductLookupError.offline, .productNotFound, .invalidBarcode, .timedOut, .badResponse])
    func distinguishesLookupErrors(_ error: ProductLookupError) async {
        let provider = ScanFlowProvider(error: error)
        let session = GlassesTestSession(lookup: ScanProductLookup(
            aggregator: ProductLookupAggregator(providers: [provider])
        ))
        await session.scanBarcode("4006381333931").value
        #expect(session.product == nil)
        switch error {
        case .offline: #expect(session.status == .offline)
        case .productNotFound: #expect(session.status == .notFound)
        case .invalidBarcode: #expect(session.status == .invalidCode)
        case .timedOut: #expect(session.status == .timeout)
        default: #expect(session.status == .lookupFailed)
        }
    }

    @Test
    func incompleteProductRemainsUnknown() async throws {
        let provider = ScanFlowProvider(missingData: true)
        let session = GlassesTestSession(lookup: ScanProductLookup(
            aggregator: ProductLookupAggregator(providers: [provider])
        ))
        await session.scanBarcode("4006381333931").value
        let product = try #require(session.product)
        let profile = UserProfile(allergenIDs: ["milk"], rejectMayContain: true)
        #expect(SafetyAnalyzer.analyze(product: product, profile: profile).level == .unknown)
    }

    @Test
    func upcaAndLeadingZeroAliasReturnSameSyntheticProductWithoutRewritingRequests() async throws {
        let provider = ScanFlowProvider()
        let lookup = ScanProductLookup(aggregator: ProductLookupAggregator(providers: [provider]))
        let imageCode = try await BarcodeImageDecoder().decode(
            SyntheticBarcodeFixture.image(code: "012345678905", format: .upca)
        )
        let phone = try await lookup.product(for: "012345678905")
        let image = try await lookup.product(for: imageCode)
        #expect(provider.calls == ["012345678905", "0012345678905"])
        #expect(phone.barcode == image.barcode)
        let profile = UserProfile(allergenIDs: ["milk"], rejectMayContain: true)
        #expect(SafetyAnalyzer.analyze(product: phone, profile: profile).level ==
                SafetyAnalyzer.analyze(product: image, profile: profile).level)
    }
}

@MainActor
private final class ScanFlowProvider: ProductDataProvider {
    let providerID = "scan_flow_fixture"
    let displayName = "Scan flow fixture"
    let isEnabled = true
    let supportsAlternativeSearch = false
    let sourceTrustLevel = ProductSourceTrustLevel.limited
    private let error: ProductLookupError?
    private let missingData: Bool
    private(set) var calls: [String] = []

    init(error: ProductLookupError? = nil, missingData: Bool = false) {
        self.error = error
        self.missingData = missingData
    }

    func fetchProductRecord(barcode: String) async throws -> ProviderProductRecord? {
        calls.append(barcode)
        if let error { throw error }
        // This fixture emulates a source that accepts both UPC-A/EAN-13 aliases.
        let resultCode = barcode == "012345678905" ? "0012345678905" : barcode
        return ProviderProductRecord(
            providerID: providerID, barcode: resultCode, name: "Test product",
            brands: "TEST", ingredientsText: missingData ? "" : "Milk",
            allergens: missingData ? [] : ["en:milk"], traces: [],
            categoryLabels: [], imageURLString: nil, lastModifiedAt: nil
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
