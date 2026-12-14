import Foundation

/// All scan sources preserve the provider's barcode contract, including leading zeroes.
/// Persistence belongs to the caller so image tests can use an isolated store.
@MainActor
struct ScanProductLookup {
    let aggregator: ProductLookupAggregator

    init(aggregator: ProductLookupAggregator = .shared) {
        self.aggregator = aggregator
    }

    func product(for barcode: String) async throws -> ScannedProduct {
        try await aggregator.fetchProduct(barcode: barcode)
    }
}
