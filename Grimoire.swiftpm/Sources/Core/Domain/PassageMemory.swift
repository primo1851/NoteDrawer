import Foundation

/// Where a writer left each notebook: page, page-space center, zoom and rotation (GRI-601).
struct StoredPassage: Codable, Equatable {
    var pageID: UUID
    var x: Double
    var y: Double
    var scale: Double
    var angle: Double
    var updated: Date

    var isValid: Bool {
        [x, y, scale, angle].allSatisfy(\.isFinite) && scale >= 0.02 && scale <= 64 && abs(angle) <= 4 * Double.pi
    }
}

/// Stores one passage per notebook, keyed by stable notebook ID, in a compact JSON blob.
///
/// Malformed or out-of-range entries are dropped when read, so a damaged store
/// only loses those entries and the notebook opens fitted instead.
enum PassageMemory {
    static let limit = 200

    static func decode(_ data: Data) -> [UUID: StoredPassage] {
        guard !data.isEmpty,
              let raw = try? JSONDecoder().decode([String: StoredPassage].self, from: data) else { return [:] }
        var result: [UUID: StoredPassage] = [:]
        for (key, passage) in raw {
            if let id = UUID(uuidString: key), passage.isValid { result[id] = passage }
        }
        return result
    }

    static func encode(_ passages: [UUID: StoredPassage]) -> Data {
        let raw = Dictionary(keepingFirst: passages.map { ($0.key.uuidString, $0.value) })
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return (try? encoder.encode(raw)) ?? Data()
    }

    /// Records or clears a notebook's passage, keeping the most recently updated `limit` notebooks.
    static func remember(_ passage: StoredPassage?, for notebook: UUID,
                         in passages: [UUID: StoredPassage]) -> [UUID: StoredPassage] {
        var next = passages
        if let passage, passage.isValid { next[notebook] = passage } else { next[notebook] = nil }
        if next.count > limit {
            let keep = next.sorted { $0.value.updated > $1.value.updated }.prefix(limit)
            next = Dictionary(keepingFirst: keep.map { ($0.key, $0.value) })
        }
        return next
    }

    /// The passage to restore when `notebook` opens on `currentPage`, if its page still exists.
    static func passage(for notebook: UUID, currentPage: UUID, pages: [UUID],
                        in passages: [UUID: StoredPassage]) -> StoredPassage? {
        guard let passage = passages[notebook], passage.pageID == currentPage,
              pages.contains(passage.pageID) else { return nil }
        return passage
    }
}

/// Writing zoom uses normalized page coordinates, independent of the ordinary canvas transform.
struct WritingPlace: Codable, Equatable {
    struct Key: Codable, Equatable {
        let page: PageAddress
        let book: UUID?
    }

    let key: Key
    let window: WritingViewport
    static let limit = 128

    private var valid: Bool {
        (0...1).contains(window.x) && (0...1).contains(window.y) && (1.5...5).contains(window.zoom)
    }

    private static func entries(_ data: Data) -> [Self] {
        guard !data.isEmpty, let entries = try? JSONDecoder().decode([Self].self, from: data) else { return [] }
        return entries.filter { $0.valid }
    }

    static func restore(_ key: Key, from data: Data) -> WritingViewport? {
        entries(data).first { $0.key == key }?.window
    }

    func saving(to data: Data) -> Data {
        guard valid else { return data }
        var entries = Self.entries(data)
        if entries.first == self { return data }
        entries.removeAll { $0.key == key }
        entries.insert(self, at: 0)
        return (try? JSONEncoder().encode(Array(entries.prefix(Self.limit)))) ?? data
    }
}
