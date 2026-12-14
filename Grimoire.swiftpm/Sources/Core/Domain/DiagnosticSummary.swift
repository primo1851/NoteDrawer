import Foundation

/// Plain-text facts for a bug report (GRI-1202). Built on the device and copied only when the
/// writer asks; nothing is sent anywhere. Holds no notebook titles or content.
struct DiagnosticSummary: Equatable {
    var version: String
    var build: String
    var system: String
    var device: String
    var notebooks: Int
    var recentlyDeleted: Int
    var libraryBytes: Int64

    var text: String {
        """
        Grimoire \(version) (\(build))
        \(system) · \(device)
        Notebooks: \(notebooks) · Recently Deleted: \(recentlyDeleted)
        Library on this iPad: \(Self.size(libraryBytes))
        """
    }

    /// Decimal units, as the Files app shows them.
    static func size(_ bytes: Int64) -> String {
        let value = Double(max(0, bytes))
        if value < 1_000 { return "\(Int(value)) bytes" }
        for (limit, unit) in [(1e6, "KB"), (1e9, "MB"), (1e12, "GB")] where value < limit {
            return String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value / (limit / 1_000)) + " " + unit
        }
        return String(format: "%.1f TB", locale: Locale(identifier: "en_US_POSIX"), value / 1e12)
    }

    /// Total size of regular files under `root`, without following symbolic links.
    static func bytes(under root: URL) -> Int64 {
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey]
        guard let items = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in items {
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
            total += Int64(values.fileSize ?? 0)
        }
        return total
    }
}
