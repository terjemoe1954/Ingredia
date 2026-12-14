#if DEBUG || INGREDIA_GLASSES_INTERNAL
import CoreGraphics
import Foundation
import ImageIO

nonisolated enum SyntheticBarcodeFixture {
    enum Format {
        case ean13, ean8, upca, upce
    }

    enum FixtureError: Error {
        case creationFailed
    }

    private static let left = [
        "0001101", "0011001", "0010011", "0111101", "0100011",
        "0110001", "0101111", "0111011", "0110111", "0001011"
    ]
    private static let even = [
        "0100111", "0110011", "0011011", "0100001", "0011101",
        "0111001", "0000101", "0010001", "0001001", "0010111"
    ]
    private static let eanParity = [
        "LLLLLL", "LLGLGG", "LLGGLG", "LLGGGL", "LGLLGG",
        "LGGLLG", "LGGGLL", "LGLGLG", "LGLGGL", "LGGLGL"
    ]

    private static func require<T>(_ value: T?) throws -> T {
        guard let value else { throw FixtureError.creationFailed }
        return value
    }

    static func ean13Image() throws -> Data {
        try image(code: "4006381333931", format: .ean13)
    }

    /// Own raster fixtures; deliberately allow bad checksums to test rejection.
    static func image(
        code: String, format: Format, dimmed: Bool = false, obscured: Bool = false
    ) throws -> Data {
        try render(rows: [bits(code: code, format: format)], dimmed: dimmed, obscured: obscured)
    }

    static func twoCodesImage() throws -> Data {
        try render(rows: [
            bits(code: "4006381333931", format: .ean13),
            bits(code: "96385074", format: .ean8)
        ])
    }

    static func samePayloadDifferentFormatsImage() throws -> Data {
        try render(rows: [
            bits(code: "00000116", format: .ean8),
            bits(code: "00000116", format: .upce)
        ])
    }

    static func png(bits: String) throws -> Data {
        try render(rows: [bits])
    }

    private static func bits(code: String, format: Format) throws -> String {
        guard code.utf8.allSatisfy({ (48...57).contains($0) }) else {
            throw FixtureError.creationFailed
        }
        let digits = code.utf8.map { Int($0 - 48) }
        let quiet = String(repeating: "0", count: 14)
        let right = left.map { String($0.map { $0 == "0" ? Character("1") : Character("0") }) }
        var body = "101"
        switch format {
        case .ean13, .upca:
            let full = format == .upca ? [0] + digits : digits
            guard full.count == 13 else { throw FixtureError.creationFailed }
            let parity = Array(eanParity[full[0]])
            for index in 1...6 {
                body += parity[index - 1] == "L" ? left[full[index]] : even[full[index]]
            }
            body += "01010"
            for index in 7...12 { body += right[full[index]] }
            body += "101"
        case .ean8:
            guard digits.count == 8 else { throw FixtureError.creationFailed }
            for digit in digits.prefix(4) { body += left[digit] }
            body += "01010"
            for digit in digits.suffix(4) { body += right[digit] }
            body += "101"
        case .upce:
            guard digits.count == 8, digits[0] <= 1 else { throw FixtureError.creationFailed }
            // Standard number-system/check-digit parity, also verified against ZXing UPCEReader.
            let masks = [0x38, 0x34, 0x32, 0x31, 0x2C, 0x26, 0x23, 0x2A, 0x29, 0x25]
            let mask = digits[0] == 0 ? masks[digits[7]] : masks[digits[7]] ^ 0x3F
            for index in 1...6 {
                body += mask & (1 << (6 - index)) == 0 ? left[digits[index]] : even[digits[index]]
            }
            body += "010101"
        }
        return quiet + body + quiet
    }

    private static func render(rows: [String], dimmed: Bool = false, obscured: Bool = false) throws -> Data {
        let scale = 4
        let width = (rows.map(\.count).max() ?? 120) * scale
        let height = rows.count * 280
        let context = try require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        let background: CGFloat = dimmed ? 0.18 : 1
        context.setFillColor(gray: background, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(gray: dimmed ? 0.02 : 0, alpha: 1)
        for (row, bits) in rows.enumerated() {
            for (index, bit) in bits.enumerated() where bit == "1" {
                context.fill(CGRect(x: index * scale, y: row * 280 + 40, width: scale, height: 200))
            }
        }
        if obscured {
            context.setFillColor(gray: background, alpha: 1)
            context.fill(CGRect(x: width / 4, y: 0, width: width / 2, height: height))
        }
        let image = try require(context.makeImage())
        let data = NSMutableData()
        let destination = try require(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw FixtureError.creationFailed }
        return data as Data
    }
}
#endif
