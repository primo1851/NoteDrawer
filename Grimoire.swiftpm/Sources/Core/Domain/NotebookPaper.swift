import Foundation

/// Custom paper: a scanned or photographed sheet used as the background of every page in a
/// notebook (E2). Pages share one image in memory, and the package stores it once, by content.
enum NotebookPaper {
    static let maxBytes = 12_000_000

    /// A file name derived from the image's bytes, so the same paper is written once however
    /// many pages use it. `variant` separates the rare images whose fingerprints collide.
    static func assetName(_ data: Data, variant: Int = 0) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        data.withUnsafeBytes { bytes in
            for byte in bytes { hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        }
        let hex = String(hash, radix: 16)
        let padded = String(repeating: "0", count: max(0, 16 - hex.count)) + hex
        return variant == 0 ? "\(padded)-\(data.count)" : "\(padded)-\(data.count)-\(variant)"
    }

    /// The size of the image behind a name, which `assetName` puts second. Tells whether a paper is
    /// there without reading it.
    static func byteCount(ofAsset name: String) -> Int? {
        let parts = name.split(separator: "-")
        return parts.count > 1 ? Int(parts[1]) : nil
    }

    /// Names this package writes: hex, digits and hyphens only, so a stored name can never
    /// reach outside the paper folder.
    static func validName(_ name: String) -> Bool {
        !name.isEmpty && name.count <= 64 && name.allSatisfy { $0.isHexDigit || $0 == "-" }
    }
}

extension DomainDocument {
    /// The paper image every page shares, or nil when pages differ or have none.
    var notebookPaper: Data? {
        guard let first = pages.first?.paperBackground else { return nil }
        return pages.dropFirst().allSatisfy { $0.paperBackground == first } ? first : nil
    }
    /// How many pages have a paper image of their own.
    var pagesWithPaper: Int { pages.reduce(0) { $0 + ($1.paperBackground == nil ? 0 : 1) } }
}
