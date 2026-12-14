import Foundation

/// Identity for comparison only. The original payload remains the provider/cache key.
nonisolated struct BarcodeReading: Equatable, Sendable {
    enum Symbology: Sendable {
        case ean13, ean8, upce
    }

    let payload: String
    let symbology: Symbology
    let canonicalGTIN: String

    init(payload: String, symbology: Symbology) throws {
        let expanded: String?
        switch symbology {
        case .ean13: expanded = payload.count == 13 ? payload : nil
        case .ean8: expanded = payload.count == 8 ? payload : nil
        case .upce: expanded = BarcodeImageDecoder.expandedUPCE(payload)
        }
        guard let expanded, BarcodeImageDecoder.hasValidCheckDigit(expanded) else {
            throw BarcodeImageError.invalidBarcode
        }
        self.payload = payload
        self.symbology = symbology
        canonicalGTIN = String(repeating: "0", count: 14 - expanded.count) + expanded
    }

    /// UPC-A is represented by Vision as EAN-13 with a leading zero.
    static func canonicalUPCA(_ payload: String) -> String? {
        guard payload.count == 12, BarcodeImageDecoder.hasValidCheckDigit(payload) else { return nil }
        return "00" + payload
    }
}
