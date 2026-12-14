import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import Ingredia

@MainActor
private final class SyntheticScanProvider: ProductDataProvider {
    let providerID = "synthetic_scan"
    let displayName = "Synthetic scan fixture"
    let isEnabled = true
    let supportsAlternativeSearch = false
    let sourceTrustLevel = ProductSourceTrustLevel.limited
    private(set) var receivedCodes: [String] = []

    func fetchProductRecord(barcode: String) async throws -> ProviderProductRecord? {
        receivedCodes.append(barcode)
        return ProviderProductRecord(
            providerID: providerID, barcode: barcode, name: "Synthetic milk product",
            brands: "Fixture", ingredientsText: "Milk", allergens: ["en:milk"],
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

struct BarcodeImageTests {
    @Test
    func visionRejectsBadCheckDigitImage() async throws {
        do {
            _ = try await BarcodeImageDecoder().decode(
                SyntheticBarcodeFixture.image(code: "4006381333932", format: .ean13)
            )
            Issue.record("A bad check digit must not become a product code")
        } catch {
            #expect((error as? BarcodeImageError) == .noBarcode ||
                    (error as? BarcodeImageError) == .invalidBarcode)
        }
    }

    @Test
    func visionReadsEAN8() async throws {
        let reading = try await BarcodeImageDecoder().detect(
            SyntheticBarcodeFixture.image(code: "96385074", format: .ean8)
        )
        #expect(reading.payload == "96385074")
        #expect(reading.symbology == .ean8)
    }

    @Test
    func visionReadsUPCAAsEAN13WithoutLosingIdentity() async throws {
        let decoder = BarcodeImageDecoder()
        let upca = try await decoder.detect(SyntheticBarcodeFixture.image(code: "012345678905", format: .upca))
        let ean = try await decoder.detect(SyntheticBarcodeFixture.image(code: "0012345678905", format: .ean13))
        #expect(upca.payload == "0012345678905")
        #expect(upca.symbology == .ean13)
        #expect(upca.canonicalGTIN == ean.canonicalGTIN)
        #expect(upca.canonicalGTIN == BarcodeReading.canonicalUPCA("012345678905"))
    }

    @Test
    func visionReadsUPCEWithItsSymbology() async throws {
        let reading = try await BarcodeImageDecoder().detect(
            SyntheticBarcodeFixture.image(code: "04252614", format: .upce)
        )
        #expect(reading.payload == "04252614")
        #expect(reading.symbology == .upce)
        #expect(reading.canonicalGTIN == BarcodeReading.canonicalUPCA("042100005264"))
    }

    @Test
    func visionRejectsTwoDifferentCodes() async throws {
        await #expect(throws: BarcodeImageError.multipleBarcodes) {
            try await BarcodeImageDecoder().detect(SyntheticBarcodeFixture.twoCodesImage())
        }
    }

    @Test
    func equalDigitsWithDifferentSymbologiesAreAmbiguous() async throws {
        let ean = try BarcodeReading(payload: "00000116", symbology: .ean8)
        let upce = try BarcodeReading(payload: "00000116", symbology: .upce)
        #expect(ean.canonicalGTIN != upce.canonicalGTIN)
        await #expect(throws: BarcodeImageError.multipleBarcodes) {
            try await BarcodeImageDecoder().detect(SyntheticBarcodeFixture.samePayloadDifferentFormatsImage())
        }
    }

    @Test
    func visionReadsDimSyntheticImage() async throws {
        let code = try await BarcodeImageDecoder().decode(
            SyntheticBarcodeFixture.image(code: "4006381333931", format: .ean13, dimmed: true)
        )
        #expect(code == "4006381333931")
    }

    @Test
    func visionRejectsObscuredImage() async throws {
        await #expect(throws: BarcodeImageError.noBarcode) {
            try await BarcodeImageDecoder().decode(
                SyntheticBarcodeFixture.image(code: "4006381333931", format: .ean13, obscured: true)
            )
        }
    }

    @Test
    func eightDigitsUseSymbologyForIdentity() throws {
        // This UPC-E payload has a valid expanded check digit, but is not a valid EAN-8.
        #expect(throws: BarcodeImageError.invalidBarcode) {
            try BarcodeReading(payload: "04252614", symbology: .ean8)
        }
        let upce = try BarcodeReading(payload: "04252614", symbology: .upce)
        #expect(upce.canonicalGTIN == "00042100005264")
    }

    @Test(arguments: ["4006381333931", "012345678905", "96385074"])
    func acceptsKnownCheckDigits(_ code: String) {
        #expect(BarcodeImageDecoder.hasValidCheckDigit(code))
    }

    @Test(arguments: ["4006381333932", "012345678906", "96385075", "", "abcdefgh", "１２３４５６７８"])
    func rejectsInvalidCodes(_ code: String) {
        #expect(!BarcodeImageDecoder.hasValidCheckDigit(code))
    }

    @Test
    func expandsUPCEUsingItsSymbology() {
        #expect(BarcodeImageDecoder.expandedUPCE("04252614") == "042100005264")
        #expect(BarcodeImageDecoder.hasValidCheckDigit("042100005264"))
        #expect(BarcodeImageDecoder.expandedUPCE("24252614") == nil)
    }

    @Test(arguments: [CGImagePropertyOrientation.up, .right, .down, .left])
    func visionReadsSyntheticEAN13(_ orientation: CGImagePropertyOrientation) async throws {
        let data = try SyntheticBarcodeFixture.ean13Image()
        let code = try await BarcodeImageDecoder().decode(data, orientation: orientation)
        #expect(code == "4006381333931")
    }

    @Test
    func visionRejectsBlankImage() async throws {
        let data = try SyntheticBarcodeFixture.png(bits: String(repeating: "0", count: 120))
        await #expect(throws: BarcodeImageError.noBarcode) {
            try await BarcodeImageDecoder().decode(data)
        }
    }

    @Test
    @MainActor
    func imageAndPhoneUseSameLookupAndAssessment() async throws {
        let provider = SyntheticScanProvider()
        let aggregator = ProductLookupAggregator(providers: [provider])
        let lookup = ScanProductLookup(aggregator: aggregator)
        let imageCode = try await BarcodeImageDecoder().decode(SyntheticBarcodeFixture.ean13Image())
        let phone = try await lookup.product(for: "4006381333931")
        let image = try await lookup.product(for: imageCode)
        let profile = UserProfile(allergenIDs: ["milk"], rejectMayContain: true)
        let phoneResult = SafetyAnalyzer.analyze(product: phone, profile: profile, language: .norwegian)
        let imageResult = SafetyAnalyzer.analyze(product: image, profile: profile, language: .norwegian)
        #expect(phone.barcode == image.barcode)
        #expect(phoneResult.level == .avoid)
        #expect(phoneResult.level == imageResult.level)
        #expect(phoneResult.findings.map(\.reason) == imageResult.findings.map(\.reason))
        #expect(provider.receivedCodes == ["4006381333931", "4006381333931"])
    }

    @Test
    @MainActor
    func lookupPreservesLeadingZeroes() async throws {
        let provider = SyntheticScanProvider()
        let lookup = ScanProductLookup(aggregator: ProductLookupAggregator(providers: [provider]))
        _ = try await lookup.product(for: "012345678905")
        #expect(provider.receivedCodes == ["012345678905"])
    }

}
