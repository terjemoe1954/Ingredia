import Foundation
import ImageIO
import Vision
import CoreML

enum BarcodeImageError: Error, Equatable {
    case noBarcode
    case multipleBarcodes
    case invalidBarcode
}

/// Stateless image analysis. The caller supplies EXIF orientation and owns scan lifetime.
/// This runs on a worker actor, never on the UI actor.
actor BarcodeImageDecoder {
    func decode(_ data: Data, orientation: CGImagePropertyOrientation = .up) throws -> String {
        try detect(data, orientation: orientation).payload
    }

    func detect(_ data: Data, orientation: CGImagePropertyOrientation = .up) throws -> BarcodeReading {
        let request = VNDetectBarcodesRequest()
        // Pin the retail-barcode algorithm so image tests and devices use the same revision.
        // Newer revisions fail inference or return no detections in the current simulator.
        request.revision = VNDetectBarcodesRequestRevision1
        #if targetEnvironment(simulator)
        // Simulator GPU inference may be unavailable; select a supported CPU device.
        for (stage, devices) in try request.supportedComputeStageDevices {
            if let cpu = devices.first(where: {
                if case .cpu = $0 { return true }
                return false
            }) {
                request.setComputeDevice(cpu, for: stage)
            }
        }
        #endif
        let supported = try request.supportedSymbologies()
        request.symbologies = [.ean13, .ean8, .upce].filter { supported.contains($0) }
        try VNImageRequestHandler(data: data, orientation: orientation).perform([request])

        let observations = request.results ?? []
        // Equal digit strings in EAN-8 and UPC-E can identify different products.
        let signatures = Set(observations.compactMap { observation -> String? in
            guard let payload = observation.payloadStringValue else { return nil }
            return observation.symbology.rawValue + ":" + payload
        })
        guard !signatures.isEmpty else { throw BarcodeImageError.noBarcode }
        guard signatures.count == 1 else { throw BarcodeImageError.multipleBarcodes }
        guard let observation = observations.first(where: { $0.payloadStringValue != nil }),
              let code = observation.payloadStringValue else {
            throw BarcodeImageError.noBarcode
        }
        let symbology: BarcodeReading.Symbology
        switch observation.symbology {
        case .ean13: symbology = .ean13
        case .ean8: symbology = .ean8
        case .upce: symbology = .upce
        default: throw BarcodeImageError.invalidBarcode
        }
        return try BarcodeReading(payload: code, symbology: symbology)
    }

    nonisolated static func hasValidCheckDigit(_ code: String) -> Bool {
        let bytes = Array(code.utf8)
        guard [8, 12, 13].contains(bytes.count),
              bytes.allSatisfy({ (48...57).contains($0) }),
              let last = bytes.last else { return false }
        let sum = bytes.dropLast().reversed().enumerated().reduce(0) {
            $0 + Int($1.element - 48) * ($1.offset.isMultiple(of: 2) ? 3 : 1)
        }
        return (sum + Int(last - 48)).isMultiple(of: 10)
    }

    /// UPC-E's number system and compression digit determine its UPC-A expansion.
    nonisolated static func expandedUPCE(_ code: String) -> String? {
        let digits = Array(code)
        guard digits.count == 8, digits.allSatisfy({ $0.isASCII && $0.isNumber }),
              digits[0] == "0" || digits[0] == "1" else { return nil }
        let body = Array(digits[1...6])
        let middle: String
        switch body[5] {
        case "0", "1", "2":
            middle = String(body[0...1]) + String(body[5]) + "0000" + String(body[2...4])
        case "3":
            middle = String(body[0...2]) + "00000" + String(body[3...4])
        case "4":
            middle = String(body[0...3]) + "00000" + String(body[4])
        default:
            middle = String(body[0...4]) + "0000" + String(body[5])
        }
        return String(digits[0]) + middle + String(digits[7])
    }
}
