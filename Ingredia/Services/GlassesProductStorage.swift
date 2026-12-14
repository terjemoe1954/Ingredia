#if INGREDIA_GLASSES_PILOT || INGREDIA_GLASSES_INTERNAL
import SwiftData
import Foundation

@MainActor
enum GlassesProductStorage {
    /// Matches the existing phone lookup's history behavior without a cache fallback.
    static func store(_ product: ScannedProduct, in context: ModelContext) throws {
        let barcode = product.barcode
        let descriptor = FetchDescriptor<ScannedProduct>(predicate: #Predicate { $0.barcode == barcode })
        if let existing = try context.fetch(descriptor).first {
            existing.updateProductData(from: product)
        } else {
            context.insert(product)
        }
        try context.save()
    }
}
#endif
