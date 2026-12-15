import Foundation

// Correspondence tables (E11): herbs, crystals, planets, colours or one's own, as linked data
// with columns. Entries link to pages, index pages can draw columns from them, and a template's
// choice field can take its choices from a table.

struct CorrespondenceEntry: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    /// Column name to value.
    var values: [String: String] = [:]
    /// Pages about this entry, in any notebook.
    var pages: [PageAddress] = []

    func value(_ column: String) -> String? {
        values.first { $0.key.caseInsensitiveCompare(column) == .orderedSame }?.value
    }
}

struct CorrespondenceTable: Codable, Equatable, Identifiable {
    static let maxEntries = 2000
    static let maxColumns = 12
    static let maxValueLength = 400
    var id = UUID()
    var name: String
    var columns: [String]
    var entries: [CorrespondenceEntry] = []

    var valid: Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && name.count <= 60 && columns.count <= Self.maxColumns
            && columns.allSatisfy { !$0.trimmingCharacters(in: .whitespaces).isEmpty && $0.count <= 40 }
            && Set(columns.map { $0.lowercased() }).count == columns.count
            && entries.count <= Self.maxEntries
            && entries.allSatisfy { entry in
                !entry.name.trimmingCharacters(in: .whitespaces).isEmpty && entry.name.count <= 80
                    && entry.values.count <= Self.maxColumns && entry.values.values.allSatisfy { $0.count <= Self.maxValueLength }
                    && entry.pages.count <= 200
            }
    }

    /// The entry with this name, ignoring case and accents.
    func entry(named name: String) -> CorrespondenceEntry? {
        let wanted = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !wanted.isEmpty else { return nil }
        return entries.first { $0.name.compare(wanted, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
    }

    /// Entry names in table order, for a choice field.
    var choices: [String] { entries.map(\.name).filter { !$0.isEmpty } }

    /// Entries whose name or any value holds the text, for searching a table.
    func search(_ text: String) -> [CorrespondenceEntry] {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return entries }
        func has(_ s: String) -> Bool { s.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        return entries.filter { has($0.name) || $0.values.values.contains(where: has) }
    }

    /// The table as comma-separated text, for sharing or a spreadsheet.
    var csv: String {
        func cell(_ s: String) -> String {
            s.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) ? "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : s
        }
        var lines = [(["Name"] + columns).map(cell).joined(separator: ",")]
        for entry in entries { lines.append(([entry.name] + columns.map { entry.value($0) ?? "" }).map(cell).joined(separator: ",")) }
        return lines.joined(separator: "\n")
    }
}

/// Tables are kept app-wide in one file beside the notebooks, so every notebook can use them.
struct CorrespondenceLibrary {
    static let maxTables = 100
    let file: URL
    init(notebooks: URL) { file = notebooks.appendingPathComponent("correspondences.json") }

    /// The tables, or the starter set the first time.
    func load() -> [CorrespondenceTable] {
        guard let data = try? Data(contentsOf: file) else { return CorrespondenceStarter.tables }
        guard data.count < 20_000_000, let tables = try? JSONDecoder().decode([CorrespondenceTable].self, from: data) else { return [] }
        return tables.filter(\.valid)
    }

    func save(_ tables: [CorrespondenceTable]) throws {
        guard tables.count <= Self.maxTables, tables.allSatisfy(\.valid) else { throw DomainError.invalid }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(tables).write(to: file, options: .atomic)
    }
}

enum Correspondences {
    /// What index pages and choice fields read; the app sets it when tables load or change.
    static var current: [CorrespondenceTable] = []

    /// A column of the entry a page names (E11). `key` is "Field › Column": the page's Field value
    /// names an entry, and its Column is shown. Nil for any other key, or when nothing matches.
    static func lookup(_ key: String, in page: DomainPage, tables: [CorrespondenceTable] = current) -> String?? {
        let parts = key.components(separatedBy: "›").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else { return .none }
        guard let named = PageIndex.value(parts[0], in: page) else { return .some(nil) }
        for table in tables {
            if let entry = table.entry(named: named), let value = entry.value(parts[1]) { return .some(value) }
        }
        return .some(nil)
    }

    /// Whether a page's field names an entry of the table.
    static func names(_ field: String, in page: DomainPage, table id: UUID, tables: [CorrespondenceTable] = current) -> Bool {
        guard let table = tables.first(where: { $0.id == id }), let named = PageIndex.value(field, in: page) else { return false }
        return table.entry(named: named) != nil
    }
}

/// The tables a new library starts with: traditional correspondences, to edit or delete.
enum CorrespondenceStarter {
    private static func table(_ name: String, _ seed: Int, _ columns: [String], _ rows: [[String]]) -> CorrespondenceTable {
        // Fixed identities, so templates and index pages made from the starters keep working.
        func id(_ n: Int) -> UUID {
            let digits = String(n)
            return UUID(uuidString: "C0BB0000-0000-4000-8000-" + String(repeating: "0", count: max(0, 12 - digits.count)) + digits) ?? UUID()
        }
        var t = CorrespondenceTable(id: id(seed * 1000), name: name, columns: columns)
        for (i, row) in rows.enumerated() {
            var values: [String: String] = [:]
            for (c, column) in columns.enumerated() where c + 1 < row.count && !row[c + 1].isEmpty { values[column] = row[c + 1] }
            t.entries.append(CorrespondenceEntry(id: id(seed * 1000 + i + 1), name: row[0], values: values))
        }
        return t
    }

    static let tables: [CorrespondenceTable] = [
        table("Herbs", 1, ["Planet", "Element", "Uses"], [
            ["Basil", "Mars", "Fire", "Prosperity, protection, love"],
            ["Bay laurel", "Sun", "Fire", "Wishes, success, clarity"],
            ["Chamomile", "Sun", "Water", "Calm, sleep, luck"],
            ["Lavender", "Mercury", "Air", "Peace, sleep, purification"],
            ["Mint", "Mercury", "Air", "Money, healing, travel"],
            ["Mugwort", "Moon", "Earth", "Dreams, divination, protection"],
            ["Rose", "Venus", "Water", "Love, beauty, healing"],
            ["Rosemary", "Sun", "Fire", "Protection, memory, cleansing"],
            ["Sage", "Jupiter", "Air", "Cleansing, wisdom, long life"],
            ["Thyme", "Venus", "Water", "Courage, sleep, health"],
            ["Yarrow", "Venus", "Water", "Courage, love, divination"],
        ]),
        table("Crystals", 2, ["Planet", "Element", "Colour", "Uses"], [
            ["Amethyst", "Jupiter", "Water", "Purple", "Intuition, calm, sobriety"],
            ["Black tourmaline", "Saturn", "Earth", "Black", "Protection, grounding"],
            ["Carnelian", "Sun", "Fire", "Orange", "Courage, creativity, vitality"],
            ["Citrine", "Sun", "Fire", "Yellow", "Abundance, confidence"],
            ["Clear quartz", "Sun", "All", "Clear", "Amplifying, clarity"],
            ["Labradorite", "Moon", "Water", "Grey", "Magic, transformation"],
            ["Moonstone", "Moon", "Water", "White", "Intuition, cycles, new beginnings"],
            ["Obsidian", "Saturn", "Earth", "Black", "Shadow work, protection"],
            ["Rose quartz", "Venus", "Water", "Pink", "Love, compassion"],
            ["Tiger's eye", "Sun", "Fire", "Gold", "Courage, focus, luck"],
        ]),
        table("Planets", 3, ["Day", "Metal", "Colour", "Number", "Uses"], [
            ["Sun", "Sunday", "Gold", "Gold, yellow", "6", "Success, health, vitality"],
            ["Moon", "Monday", "Silver", "Silver, white", "9", "Dreams, intuition, home"],
            ["Mars", "Tuesday", "Iron", "Red", "5", "Courage, strength, conflict"],
            ["Mercury", "Wednesday", "Quicksilver", "Orange", "8", "Communication, study, travel"],
            ["Jupiter", "Thursday", "Tin", "Blue, purple", "4", "Wealth, growth, justice"],
            ["Venus", "Friday", "Copper", "Green", "7", "Love, beauty, friendship"],
            ["Saturn", "Saturday", "Lead", "Black", "3", "Banishing, boundaries, time"],
        ]),
        table("Colours", 4, ["Planet", "Uses"], [
            ["Black", "Saturn", "Banishing, protection, absorbing"],
            ["Blue", "Jupiter", "Healing, peace, truth"],
            ["Gold", "Sun", "Success, wealth, the god"],
            ["Green", "Venus", "Growth, money, fertility"],
            ["Orange", "Mercury", "Creativity, encouragement"],
            ["Pink", "Venus", "Affection, friendship, self-love"],
            ["Purple", "Jupiter", "Power, spirituality, wisdom"],
            ["Red", "Mars", "Passion, courage, energy"],
            ["Silver", "Moon", "Intuition, dreams, the goddess"],
            ["White", "Moon", "Purity, all purposes"],
            ["Yellow", "Sun", "Intellect, joy, communication"],
        ]),
    ]
}
