#if INGREDIA_GLASSES_INTERNAL
import SwiftData
import Testing
@testable import Ingredia

@MainActor
struct GlassesProductStorageTests {
    @Test func newLookupUpdatesHistoryWithoutDuplicateOrBarcodeNormalization() throws {
        let container = try ModelContainer(for: ScannedProduct.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let original = ScannedProduct(barcode: "0012345678905", name: "Old", ingredientsText: "Milk", allergens: ["en:milk"])
        try GlassesProductStorage.store(original, in: context)
        let refreshed = ScannedProduct(barcode: "0012345678905", name: "Updated", ingredientsText: "Oats", allergens: ["en:gluten"])
        try GlassesProductStorage.store(refreshed, in: context)
        let history = try context.fetch(FetchDescriptor<ScannedProduct>())
        #expect(history.count == 1)
        #expect(history.first?.barcode == "0012345678905")
        #expect(history.first?.name == "Updated")
        #expect(history.first?.allergens == ["en:gluten"])
    }

    @Test func assessmentUsesSelectedActiveProfileRatherThanFixtureProfile() {
        let product = ScannedProduct(barcode: "123", name: "Test", ingredientsText: "Milk", allergens: ["en:milk"])
        let milk = UserProfile(allergenIDs: ["milk"], rejectMayContain: true)
        let nuts = UserProfile(allergenIDs: ["nuts"], rejectMayContain: true)
        let milkResult = AlternativeRankingService.assessment(for: product, profile: milk, language: .english)
        let nutsResult = AlternativeRankingService.assessment(for: product, profile: nuts, language: .english)
        #expect(milkResult.result.level == .avoid)
        #expect(nutsResult.result.level == .compatible)
        #expect(AlternativeRankingService.assessment(for: product, profile: nil).result.level == .unknown)
    }
}
#endif
