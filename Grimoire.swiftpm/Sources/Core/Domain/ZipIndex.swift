import Foundation

struct ZipError: LocalizedError { var errorDescription: String? { "Unsupported or damaged ZIP archive." } }

/// The entries of a ZIP archive (EPUB books, Procreate and Krita brush sets), read without
/// trusting any number in the file. Decompression is passed in, so the domain harness can test
/// and fuzz the parsing on Linux (KAN-78).
struct ZipIndex {
    struct Entry: Equatable { let method: Int; let packed: Int; let size: Int; let offset: Int }
    static let maxEntrySize = 64 * 1024 * 1024
    let data: Data
    let entries: [String: Entry]
    /// True when the central directory was missing or damaged and the entries were found by
    /// scanning the local headers instead, as crengine and Readest do.
    let recovered: Bool

    init(_ input: Data) throws {
        let d = input.startIndex == 0 ? input : Data(input)
        data = d
        if let central = Self.centralDirectory(d) {
            entries = central; recovered = false
        } else {
            let scanned = Self.localHeaders(d)
            guard !scanned.isEmpty else { throw ZipError() }
            entries = scanned; recovered = true
        }
    }

    private static func u(_ d: Data, _ p: Int, _ n: Int) -> Int? {
        guard p >= 0, n > 0, p <= d.count - n else { return nil }
        return (0..<n).reduce(0) { $0 | (Int(d[p + $1]) << (8 * $1)) }
    }

    private static func centralDirectory(_ d: Data) -> [String: Entry]? {
        guard d.count >= 22 else { return nil }
        var end = d.count - 22
        // The end record sits in the last 64 KiB (its comment is at most 65,535 bytes).
        while end >= max(0, d.count - 65_557) && u(d, end, 4) != 0x06054b50 { end -= 1 }
        guard end >= 0, u(d, end, 4) == 0x06054b50, var p = u(d, end + 16, 4), let count = u(d, end + 10, 2) else { return nil }
        var map: [String: Entry] = [:]
        for _ in 0..<count {
            guard u(d, p, 4) == 0x02014b50, let n = u(d, p + 28, 2), let x = u(d, p + 30, 2), let c = u(d, p + 32, 2),
                  let method = u(d, p + 10, 2), let packed = u(d, p + 20, 4), let size = u(d, p + 24, 4),
                  let offset = u(d, p + 42, 4), p + 46 + n + x + c <= d.count else { return nil }
            if let name = String(data: d.subdata(in: p + 46 ..< p + 46 + n), encoding: .utf8) {
                map[name] = Entry(method: method, packed: packed, size: size, offset: offset)
            }
            p += 46 + n + x + c
        }
        return map.isEmpty && count > 0 ? nil : map
    }

    /// Entries found by walking the local file headers from the start of the file.
    private static func localHeaders(_ d: Data) -> [String: Entry] {
        var map: [String: Entry] = [:]
        var p = 0
        while let signature = u(d, p, 4), signature == 0x04034b50 {
            guard let flags = u(d, p + 6, 2), let method = u(d, p + 8, 2), var packed = u(d, p + 18, 4),
                  var size = u(d, p + 22, 4), let n = u(d, p + 26, 2), let x = u(d, p + 28, 2) else { break }
            let start = p + 30 + n + x
            guard start <= d.count else { break }
            if flags & 0x8 != 0 && packed == 0 {
                // Sizes follow the data: the data runs to the next header, less a descriptor.
                var q = start
                while q <= d.count - 4, ![0x04034b50, 0x02014b50, 0x08074b50].contains(u(d, q, 4) ?? 0) { q += 1 }
                if q > d.count - 4 { q = d.count }
                packed = q - start
                if let s = u(d, q, 4), s == 0x08074b50 { size = u(d, q + 12, 4) ?? 0; q += 16 }
                else if method == 0 { size = packed }
            }
            guard start + packed <= d.count else { break }
            if let name = String(data: d.subdata(in: p + 30 ..< p + 30 + n), encoding: .utf8), !name.isEmpty {
                map[name] = Entry(method: method, packed: packed, size: size, offset: p)
            }
            p = start + packed
            if flags & 0x8 != 0, u(d, p, 4) == 0x08074b50 { p += 16 }
        }
        return map
    }

    /// The entry's bytes, or nil when the archive has no such entry. `inflate` turns deflated
    /// bytes into the given number of bytes, or returns nil.
    func read(_ name: String, inflate: (Data, Int) -> Data?) throws -> Data? {
        guard let e = entries[name] else { return nil }
        let p = e.offset
        guard Self.u(data, p, 4) == 0x04034b50, let n = Self.u(data, p + 26, 2), let x = Self.u(data, p + 28, 2),
              e.size <= Self.maxEntrySize, e.packed >= 0 else { throw ZipError() }
        let start = p + 30 + n + x
        guard start <= data.count - e.packed else { throw ZipError() }
        let input = data.subdata(in: start ..< start + e.packed)
        switch e.method {
        case 0: return input
        case 8:
            if e.size == 0 { return Data() }
            guard let output = inflate(input, e.size), output.count == e.size else { throw ZipError() }
            return output
        default: throw ZipError()
        }
    }

    /// Names in the archive, without macOS resource-fork copies.
    var names: [String] { entries.keys.filter { !$0.hasPrefix("__MACOSX/") }.sorted() }
}
