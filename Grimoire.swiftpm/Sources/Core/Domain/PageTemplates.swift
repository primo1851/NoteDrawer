import Foundation

// Page templates (E5). A template is a saved page that is inserted one page at a time. Text in
// it may hold placeholders such as {{date}} or {{Book}}: built-in ones are filled in on insert,
// any other name is a field the person fills in, stored on the new page as a property.

/// Values a page carries for its fields, such as Book or Intent. Searchable, and carried to
/// the next page made from a template with the same fields.
enum PageProperties {
    static let maxCount = 50
    static let maxKeyLength = 40
    static let maxValueLength = 2000
    static func valid(_ properties: [String: String]?) -> Bool {
        guard let properties else { return true }
        return properties.count <= maxCount && properties.allSatisfy { key, value in
            TemplatePlaceholders.validName(key) && value.count <= maxValueLength
        }
    }
}

enum MoonPhase {
    static let names = ["New moon", "Waxing crescent", "First quarter", "Waxing gibbous",
                        "Full moon", "Waning gibbous", "Last quarter", "Waning crescent"]
    static let synodicDays = 29.530588853
    /// A new moon on 6 January 2000 at 18:14 UTC.
    static let reference = Date(timeIntervalSince1970: 947_182_440)

    /// How far through the lunar cycle a moment is, 0 at new moon and 0.5 at full moon.
    /// A mean cycle, so it can be off by up to about a day; fine for a journal heading.
    static func fraction(at date: Date) -> Double {
        let days = date.timeIntervalSince(reference) / 86_400
        let cycles = days / synodicDays
        let f = cycles - floor(cycles)
        return f.isFinite ? f : 0
    }
    static func name(at date: Date) -> String { names[Int((fraction(at: date) * 8).rounded()) % 8] }
    static func illumination(at date: Date) -> Double { (1 - cos(2 * Double.pi * fraction(at: date))) / 2 }
}

struct TemplateContext {
    var date: Date
    /// Text already formatted for the person's locale.
    var dateText: String
    var timeText: String
    var weekdayText: String
    var pageNumber: Int
    var notebook: String

    func value(forBuiltIn key: String) -> String? {
        switch key.lowercased() {
        case "date": return dateText
        case "time": return timeText
        case "weekday": return weekdayText
        case "moon": return MoonPhase.name(at: date)
        case "page": return String(pageNumber)
        case "notebook": return notebook
        default: return nil
        }
    }
}

enum TemplatePlaceholders {
    static let builtIns = ["date", "time", "weekday", "moon", "page", "notebook"]
    static func isBuiltIn(_ name: String) -> Bool { builtIns.contains(name.lowercased()) }

    /// Field names: letters, digits, spaces, hyphens and apostrophes, 1 to 40 characters.
    static func validName(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && trimmed == name && name.count <= PageProperties.maxKeyLength
            && name.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) || " -'’".unicodeScalars.contains($0) }
    }

    /// Placeholder names in order of first appearance, without repeats.
    static func names(in text: String) -> [String] {
        var found: [String] = []
        var rest = text[...]
        while let open = rest.range(of: "{{") {
            guard let close = rest[open.upperBound...].range(of: "}}") else { break }
            let name = rest[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespaces)
            if validName(name), !found.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) { found.append(name) }
            rest = rest[close.upperBound...]
        }
        return found
    }

    /// Replaces every placeholder that has a value; unknown ones stay as typed.
    static func fill(_ text: String, _ value: (String) -> String?) -> String {
        var out = ""
        var rest = text[...]
        while let open = rest.range(of: "{{") {
            guard let close = rest[open.upperBound...].range(of: "}}") else { break }
            out += rest[..<open.lowerBound]
            let name = rest[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespaces)
            if validName(name), let filled = value(name) { out += filled } else { out += rest[open.lowerBound..<close.upperBound] }
            rest = rest[close.upperBound...]
        }
        return out + rest
    }
}

struct PageTemplate: Codable, Equatable, Identifiable {
    static let maxBytes = 40_000_000
    var version = 1
    var id = UUID()
    var name: String
    /// Work, Books, Grimoire or any name the person gives.
    var collection: String
    var page: DomainPage
    var created: Date? = nil

    /// A template from a page: links, bookmarks, its section, PDF and reference image are left
    /// behind; fields keep their placeholders.
    init(id: UUID = UUID(), name: String, collection: String, from source: DomainPage, created: Date? = nil) {
        self.id = id
        self.name = name
        self.collection = collection
        self.created = created
        var page = source
        page.sectionID = nil
        page.bookmarked = nil
        page.links = nil
        page.objectLinks = nil
        page.pdfBackground = nil
        page.pdfAssetID = nil
        page.paperAsset = nil
        page.referenceImage = nil
        page.referenceOpacity = nil
        page.properties = nil
        page.templateID = nil
        self.page = page
    }

    var valid: Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return version == 1 && !trimmed.isEmpty && name.count <= 80 && !collection.trimmingCharacters(in: .whitespaces).isEmpty
            && collection.count <= 40 && page.pdfBackground == nil && page.paperAsset == nil
            && page.width.isFinite && page.height.isFinite && page.width > 0 && page.height > 0
    }

    /// Every text the template fills in: page name, text layers and sticky notes.
    private var texts: [String] {
        var all = [page.name]
        func visit(_ layers: [DomainLayer]) {
            for l in layers {
                if l.kind == .text, let text = l.payload.flatMap({ String(data: $0, encoding: .utf8) }) { all.append(text) }
                visit(l.children)
            }
        }
        visit(page.layers)
        all += (page.attachments ?? []).compactMap(\.text)
        return all
    }

    /// The fields the person fills in, in the order they first appear.
    var fields: [String] {
        var out: [String] = []
        for name in texts.flatMap(TemplatePlaceholders.names(in:)) where !TemplatePlaceholders.isBuiltIn(name) {
            if !out.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) { out.append(name) }
        }
        return out
    }

    /// Field values to offer, taken from the page before when it has the same fields.
    func prefill(from previous: DomainPage?) -> [String: String] {
        var out: [String: String] = [:]
        for field in fields {
            if let match = previous?.properties?.first(where: { $0.key.caseInsensitiveCompare(field) == .orderedSame }) {
                out[field] = match.value
            }
        }
        return out
    }

    /// A page made from a template, with its text boxes' fields put back, ready to save as a
    /// template again. Text typed into a box with fields is replaced by the box's fields.
    static func restoringFields(in page: DomainPage, from original: PageTemplate?) -> DomainPage {
        var copy = page
        func restore(_ layers: [DomainLayer]) -> [DomainLayer] {
            layers.map { layer in
                var l = layer
                if let text = l.templateText { l.payload = Data(text.utf8); l.templateText = nil }
                l.children = restore(l.children)
                return l
            }
        }
        copy.layers = restore(page.layers)
        if let original, original.id == page.templateID { copy.name = original.page.name }
        return copy
    }

    /// A new page with fresh identities. Linked components stay linked to their asset.
    func instantiate(context: TemplateContext, values: [String: String]) -> DomainPage {
        func value(_ name: String) -> String? {
            if let builtIn = context.value(forBuiltIn: name) { return builtIn }
            return values.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
        }
        func fill(_ text: String) -> String { TemplatePlaceholders.fill(text, value) }
        func copy(_ layer: DomainLayer) -> DomainLayer {
            var l = layer
            l.id = UUID()
            l.children = l.children.map(copy)
            if l.assetID == nil { l.renewVectorIDs() }
            if l.kind == .text, let text = l.payload.flatMap({ String(data: $0, encoding: .utf8) }) {
                l.payload = Data(fill(text).utf8)
                l.templateText = text.contains("{{") ? text : nil
            }
            return l
        }
        var next = page
        next.id = UUID()
        next.name = String(fill(page.name).prefix(120))
        next.layers = page.layers.map(copy)
        next.attachments = page.attachments?.map { attachment in
            var a = attachment
            a.id = UUID()
            a.text = a.text.map(fill)
            return a
        }
        var properties: [String: String] = [:]
        for field in fields {
            let text = String((value(field) ?? "").prefix(PageProperties.maxValueLength))
            if !text.isEmpty { properties[field] = text }
        }
        next.properties = properties.isEmpty ? nil : properties
        next.templateID = id
        return next
    }
}

/// Templates are stored app-wide, one file each, so a large background does not slow the rest.
struct TemplateLibrary {
    static let maxCount = 200
    let folder: URL
    init(folder: URL) { self.folder = folder }
    init(notebooks: URL) { self.init(folder: notebooks.appendingPathComponent("templates", isDirectory: true)) }

    private func file(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString).appendingPathExtension("json") }

    func load() -> [PageTemplate] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { url in
            guard let data = try? Data(contentsOf: url), data.count <= PageTemplate.maxBytes,
                  let template = try? JSONDecoder().decode(PageTemplate.self, from: data), template.valid,
                  url.deletingPathExtension().lastPathComponent == template.id.uuidString else { return nil }
            return template
        }.sorted { a, b in
            a.collection != b.collection ? a.collection.localizedStandardCompare(b.collection) == .orderedAscending
                : a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }

    func save(_ template: PageTemplate) throws {
        guard template.valid else { throw DomainError.invalid }
        let existing = load()
        guard existing.contains(where: { $0.id == template.id }) || existing.count < Self.maxCount else { throw DomainError.invalid }
        let data = try JSONEncoder().encode(template)
        guard data.count <= PageTemplate.maxBytes else { throw DomainError.invalid }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try data.write(to: file(template.id), options: .atomic)
    }

    func delete(_ id: UUID) throws {
        let url = file(id)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}

/// Starting points for work, reading and a book of shadows. They are ordinary templates made of
/// text boxes, ruled or dotted paper and placeholders, meant to be restyled and saved again.
enum StarterTemplates {
    static let collections = ["Work", "Books", "Grimoire"]

    private static func page(_ name: String, paper: String, _ boxes: [(String, Double, Double)]) -> DomainPage {
        var p = DomainPage()
        p.name = name
        p.paperStyle = paper
        p.paperSpacing = 28
        let margin = 56.0
        // Only text: the writing layer for the pen in use is added when the page is inserted.
        var layers: [DomainLayer] = []
        for (index, box) in boxes.enumerated() {
            var layer = DomainLayer(name: index == 0 ? "Heading" : "Text \(index)", kind: .text, payload: Data(box.0.utf8))
            layer.textBox = TextBoxStyle(x: margin, y: box.1, width: p.width - margin * 2, size: box.2, face: .serif)
            layers.append(layer)
        }
        p.layers = layers
        return p
    }

    private static func make(_ name: String, _ collection: String, _ page: DomainPage, _ seed: Int) -> PageTemplate {
        // Stable identities, so adding the starters twice replaces them instead of doubling up.
        let digits = String(seed)
        let id = UUID(uuidString: "5EED0000-0000-4000-8000-" + String(repeating: "0", count: max(0, 12 - digits.count)) + digits) ?? UUID()
        return PageTemplate(id: id, name: name, collection: collection, from: page)
    }

    static var all: [PageTemplate] {
        [
            make("Meeting", "Work", page("{{Meeting}} · {{date}}", paper: "Ruled", [
                ("# {{Meeting}}\n{{date}} · {{time}}", 48, 18),
                ("**People:** {{People}}", 120, 14),
                ("## Notes", 160, 16),
                ("## Actions\n- [ ] ", 640, 16),
            ]), 1),
            make("Daily log", "Work", page("{{weekday}} {{date}}", paper: "Dotted", [
                ("# {{weekday}}, {{date}}", 48, 20),
                ("## Today\n- ", 110, 16),
                ("## Notes", 420, 16),
            ]), 2),
            make("Book card", "Books", page("{{Book}}", paper: "Blank", [
                ("# {{Book}}\n*{{Author}}*", 48, 22),
                ("**Started:** {{date}}\n**Finished:** \n**Rating:** ", 140, 14),
                ("## Why I'm reading it", 240, 16),
                ("## What stayed with me", 480, 16),
            ]), 3),
            make("Chapter notes", "Books", page("{{Book}} · {{Chapter}}", paper: "Ruled", [
                ("## {{Chapter}}\n*{{Book}}*", 48, 18),
                ("## Notes", 120, 16),
                ("## Questions", 620, 16),
            ]), 4),
            make("Quote", "Books", page("{{Book}} · p. {{Page in book}}", paper: "Blank", [
                ("*{{Book}}*, page {{Page in book}}", 48, 14),
                ("## Quote", 100, 16),
                ("## My thoughts", 420, 16),
            ]), 5),
            make("Spell or ritual", "Grimoire", page("{{Working}}", paper: "Blank", [
                ("# {{Working}}\n{{date}} · {{weekday}} · {{moon}}", 48, 22),
                ("**Intent:** {{Intent}}", 130, 14),
                ("## Correspondences\n- ", 170, 16),
                ("## Materials\n- ", 300, 16),
                ("## Steps\n1. ", 430, 16),
                ("## How it went", 690, 16),
            ]), 6),
            make("Correspondence", "Grimoire", page("{{Name}}", paper: "Blank", [
                ("# {{Name}}\n*{{Kind}}*", 48, 22),
                ("**Element:** \n**Planet:** \n**Uses:** ", 130, 14),
                ("## Notes", 260, 16),
                ("## Used in", 620, 16),
            ]), 7),
            make("Divination", "Grimoire", page("{{Question}} · {{date}}", paper: "Dotted", [
                ("# {{Question}}\n{{date}} · {{moon}} · {{Method}}", 48, 20),
                ("## Spread", 130, 16),
                ("## Reading", 470, 16),
                ("## What happened", 700, 16),
            ]), 8),
            make("Moon journal", "Grimoire", page("{{moon}} · {{date}}", paper: "Dotted", [
                ("# {{moon}}\n{{weekday}}, {{date}}", 48, 22),
                ("## Intentions", 130, 16),
                ("## Dreams and signs", 400, 16),
                ("## Gratitude", 650, 16),
            ]), 9),
        ]
    }
}
