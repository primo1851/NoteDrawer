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

/// How a template asks for a field (E8): a line of text, a longer text, or one of a few choices.
struct TemplateField: Codable, Equatable {
    enum Kind: String, Codable, CaseIterable { case text, longText, choice }
    static let maxChoices = 30
    static let maxChoiceLength = 80
    var kind: Kind = .text
    var choices: [String]? = nil
    /// A correspondence table whose entries are the choices too (E11).
    var table: UUID? = nil

    var valid: Bool {
        let list = choices ?? []
        return list.count <= Self.maxChoices && (kind != .choice || !list.isEmpty || table != nil)
            && list.allSatisfy { !$0.isEmpty && $0.count <= Self.maxChoiceLength && $0 == $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    /// The choices to offer: those typed, then the entries of its table, without repeats.
    func offered(tables: [CorrespondenceTable]) -> [String] {
        var out = choices ?? []
        if let table, let found = tables.first(where: { $0.id == table }) {
            for name in found.choices where !out.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) { out.append(name) }
        }
        return out
    }

    /// Choices typed one per line or separated by commas, trimmed, without repeats.
    static func choices(from text: String) -> [String] {
        var out: [String] = []
        for part in text.split(whereSeparator: { $0 == "\n" || $0 == "," }) {
            let choice = String(part.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxChoiceLength))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !choice.isEmpty, !out.contains(where: { $0.caseInsensitiveCompare(choice) == .orderedSame }) { out.append(choice) }
            if out.count == maxChoices { break }
        }
        return out
    }
}

struct PageTemplate: Codable, Equatable, Identifiable {
    static let maxBytes = 40_000_000
    static let maxName = 80
    static let maxCollection = 40
    var version = 1
    var id = UUID()
    var name: String
    /// Work, Books, Grimoire or any name the person gives.
    var collection: String
    var page: DomainPage
    var created: Date? = nil
    /// How fields are asked for, by field name; a field not listed is a line of text.
    var fieldTypes: [String: TemplateField]? = nil

    /// A template from a page: links, bookmarks, its section and reference image are left behind;
    /// fields keep their placeholders. A PDF stays as the template's paper (KAN-163).
    init(id: UUID = UUID(), name: String, collection: String, from source: DomainPage, created: Date? = nil,
         fieldTypes: [String: TemplateField]? = nil) {
        self.id = id
        self.name = name
        self.collection = collection
        self.created = created
        var page = source
        page.sectionID = nil
        page.bookmarked = nil
        page.links = nil
        page.objectLinks = nil
        page.pdfAssetID = nil
        page.tapAreas = Self.reusableAreas(source.tapAreas)
        page.paperAsset = nil
        page.referenceImage = nil
        page.referenceOpacity = nil
        page.properties = nil
        page.templateID = nil
        page.templateParts = nil
        self.page = page
        self.fieldTypes = keptFieldTypes(fieldTypes)
    }

    /// A template from one page of a PDF: the page is its paper, with an empty layer to write on.
    static func fromPDFPage(name: String, collection: String, pdfPage: Data, width: Double, height: Double,
                            printDPI: Int?, tapAreas: [PageTapArea]) -> PageTemplate {
        var page = DomainPage()
        page.name = name
        page.width = width
        page.height = height
        page.printDPI = printDPI
        page.pdfBackground = pdfPage
        page.tapAreas = tapAreas
        page.layers = [DomainLayer(name: "Writing", kind: .raster)]
        return PageTemplate(name: name, collection: collection, from: page)
    }

    /// The tap areas a template keeps: its websites and boxes, the boxes not ticked. Links to a
    /// page would point into the notebook it came from.
    private static func reusableAreas(_ areas: [PageTapArea]?) -> [PageTapArea]? {
        let kept = (areas ?? []).compactMap { area -> PageTapArea? in
            var a = area
            switch area.action {
            case .page: return nil
            case .web: break
            case .checkbox: a.action = .checkbox(done: false)
            }
            return a
        }
        return kept.isEmpty ? nil : kept
    }

    /// The field types that still belong to a field of the template, plain text ones dropped.
    func keptFieldTypes(_ types: [String: TemplateField]?) -> [String: TemplateField]? {
        guard let types else { return nil }
        var out: [String: TemplateField] = [:]
        for name in fields {
            guard let type = types.first(where: { $0.key.caseInsensitiveCompare(name) == .orderedSame })?.value,
                  type.kind != .text, type.valid else { continue }
            out[name] = type.kind == .choice ? type : TemplateField(kind: type.kind)
        }
        return out.isEmpty ? nil : out
    }

    /// The template's own page to edit in a notebook (E8): placeholders as typed, and its layers'
    /// identities kept so pages already made from it still match their parts.
    func editingPage() -> DomainPage {
        var copy = page
        copy.id = UUID()
        copy.templateID = nil
        copy.templateParts = nil
        copy.properties = nil
        return copy
    }

    /// The template with its page replaced by an edited one. Layers added only so the page could
    /// be written on are left out while they are still exactly as they were added.
    func edited(from source: DomainPage, dropping scaffolding: [DomainLayer] = []) -> PageTemplate {
        var trimmed = source
        trimmed.layers.removeAll { layer in scaffolding.contains(layer) }
        var next = PageTemplate(id: id, name: name, collection: collection, from: trimmed, created: created, fieldTypes: fieldTypes)
        next.page.id = page.id
        return next
    }

    /// The template's page as a thumbnail shows it (E8): built-in placeholders filled in, each
    /// field showing its own name. Identities are kept, so an unchanged template reuses its image.
    func preview(context: TemplateContext) -> DomainPage {
        let value: (String) -> String? = { name in context.value(forBuiltIn: name) ?? name }
        func fill(_ layers: [DomainLayer]) -> [DomainLayer] {
            layers.map { layer in
                var l = layer
                if l.kind == .text, let text = l.payload.flatMap({ String(data: $0, encoding: .utf8) }), text.contains("{{") {
                    l.payload = Data(TemplatePlaceholders.fill(text, value).utf8)
                }
                l.children = fill(l.children)
                return l
            }
        }
        var copy = page
        copy.name = TemplatePlaceholders.fill(page.name, value)
        copy.layers = fill(page.layers)
        copy.attachments = page.attachments?.map { attachment in
            var a = attachment
            a.text = a.text.map { TemplatePlaceholders.fill($0, value) }
            return a
        }
        return copy
    }

    /// How a field is asked for.
    func field(_ name: String) -> TemplateField {
        fieldTypes?.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value ?? TemplateField()
    }

    var valid: Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return version == 1 && !trimmed.isEmpty && name.count <= Self.maxName && !collection.trimmingCharacters(in: .whitespaces).isEmpty
            && collection.count <= Self.maxCollection && page.paperAsset == nil
            && page.width.isFinite && page.height.isFinite && page.width > 0 && page.height > 0
            && TapAreas.valid(page.tapAreas, pageWidth: page.width, pageHeight: page.height)
            && (fieldTypes ?? [:]).count <= PageProperties.maxCount
            && (fieldTypes ?? [:]).allSatisfy { TemplatePlaceholders.validName($0.key) && $0.value.valid }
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
        // Layers keep the identity they had in the template, so pages made from it still match.
        var used = Set<UUID>()
        func restore(_ layers: [DomainLayer]) -> [DomainLayer] {
            layers.map { layer in
                var l = layer
                if let text = l.templateText { l.payload = Data(text.utf8); l.templateText = nil }
                if let origin = l.templateLayerID, !used.contains(origin) { l.id = origin }
                l.templateLayerID = nil
                used.insert(l.id)
                l.children = restore(l.children)
                return l
            }
        }
        copy.layers = restore(page.layers)
        if let original, original.id == page.templateID { copy.name = original.page.name }
        return copy
    }

    private static func filler(context: TemplateContext, values: [String: String]) -> (String) -> String? {
        return { name in
            if let builtIn = context.value(forBuiltIn: name) { return builtIn }
            return values.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
        }
    }

    /// A fresh copy of a template layer for a page, its fields filled in.
    private static func layerCopy(_ layer: DomainLayer, fill: (String) -> String) -> DomainLayer {
        var l = layer
        l.templateLayerID = layer.id
        l.id = UUID()
        var children: [DomainLayer] = []
        for child in layer.children { children.append(layerCopy(child, fill: fill)) }
        l.children = children
        if l.assetID == nil { l.renewVectorIDs() }
        if l.kind == .text, let text = l.payload.flatMap({ String(data: $0, encoding: .utf8) }) {
            l.payload = Data(fill(text).utf8)
            l.templateText = text.contains("{{") ? text : nil
        }
        return l
    }

    /// A new page with fresh identities. Linked components stay linked to their asset.
    func instantiate(context: TemplateContext, values: [String: String]) -> DomainPage {
        let value = Self.filler(context: context, values: values)
        func fill(_ text: String) -> String { TemplatePlaceholders.fill(text, value) }
        var next = page
        next.id = UUID()
        next.name = String(fill(page.name).prefix(120))
        next.layers = page.layers.map { Self.layerCopy($0, fill: fill) }
        next.attachments = page.attachments?.map { attachment in
            var a = attachment
            a.id = UUID()
            a.text = a.text.map(fill)
            return a
        }
        next.tapAreas = page.tapAreas?.map { $0.copied() }
        var properties: [String: String] = [:]
        for field in fields {
            let text = String((value(field) ?? "").prefix(PageProperties.maxValueLength))
            if !text.isEmpty { properties[field] = text }
        }
        // The date, weekday and moon a page was made under are kept too, for index pages.
        let used = Set(texts.flatMap(TemplatePlaceholders.names(in:)).map { $0.lowercased() })
        for (key, name) in [("date", "Date"), ("weekday", "Weekday"), ("moon", "Moon")] where used.contains(key) {
            if let text = context.value(forBuiltIn: key), !text.isEmpty { properties[name] = text }
        }
        next.properties = properties.isEmpty ? nil : properties
        next.templateID = id
        next.templateParts = partIDs
        return next
    }

    /// Every layer of the template, nested ones included.
    var layerIDs: [UUID] {
        func ids(_ layers: [DomainLayer]) -> [UUID] { layers.flatMap { [$0.id] + ids($0.children) } }
        return ids(page.layers)
    }

    /// What a page made from the template receives: its layers and its tap areas.
    private var partIDs: [UUID] { layerIDs + (page.tapAreas ?? []).map(\.id) }

    /// A page made from this template, brought up to date with it: paper, where text boxes sit
    /// and how they look, parts added to the template, and linked components it no longer has.
    /// What the person wrote, drew and filled in stays as it is.
    func updating(_ source: DomainPage, context: TemplateContext) -> DomainPage {
        guard source.templateID == id else { return source }
        var next = source
        next.paperStyle = page.paperStyle
        next.ruling = page.ruling
        next.paperSpacing = page.paperSpacing
        next.paperFinish = page.paperFinish
        next.grainPercent = page.grainPercent
        if let background = page.paperBackground { next.paperBackground = background }
        if let pdf = page.pdfBackground { next.pdfBackground = pdf }

        var templateLayers: [UUID: DomainLayer] = [:]
        func index(_ layers: [DomainLayer]) { for l in layers { templateLayers[l.id] = l; index(l.children) } }
        index(page.layers)
        func pageLayers(_ layers: [DomainLayer]) -> [DomainLayer] { layers.flatMap { [$0] + pageLayers($0.children) } }
        // Pages made before layers remembered their origin match by kind and name.
        let legacy = !pageLayers(source.layers).contains { $0.templateLayerID != nil }
        var claimed = Set<UUID>()
        func origin(of layer: DomainLayer) -> DomainLayer? {
            if let t = layer.templateLayerID { return templateLayers[t] }
            // The page the template was saved from shares its layers' identities.
            if let same = templateLayers[layer.id] { return same }
            guard legacy else { return nil }
            let candidates = templateLayers.values.filter { $0.kind == layer.kind && $0.name == layer.name && !claimed.contains($0.id) }
            return candidates.count == 1 ? candidates[0] : nil
        }
        func update(_ layers: [DomainLayer]) -> [DomainLayer] {
            layers.compactMap { layer in
                var l = layer
                guard let match = origin(of: layer) else {
                    // A linked component the template dropped holds nothing of the person's.
                    if layer.templateLayerID != nil, layer.assetID != nil { return nil }
                    l.children = update(layer.children)
                    return l
                }
                claimed.insert(match.id)
                l.templateLayerID = match.id
                if layer.kind == .text {
                    l.textBox = match.textBox
                    l.transform = match.transform
                    l.opacity = match.opacity
                    l.blendMode = match.blendMode
                } else if layer.assetID != nil {
                    l.assetID = match.assetID
                    l.transform = match.transform
                    l.opacity = match.opacity
                }
                l.children = update(layer.children)
                return l
            }
        }
        next.layers = update(source.layers)

        // Parts added to the template since, filled from the page's own values.
        let value = Self.filler(context: context, values: source.properties ?? [:])
        func fill(_ text: String) -> String { TemplatePlaceholders.fill(text, value) }
        // Only parts new to the template: one the person removed from the page stays removed.
        // Pages made before parts were recorded receive nothing new.
        if let known = source.templateParts {
            for (position, layer) in page.layers.enumerated() where !claimed.contains(layer.id) && !known.contains(layer.id) {
                next.layers.insert(Self.layerCopy(layer, fill: fill), at: min(position, next.layers.count))
            }
            // A template saved again from one of its pages has new ids for the same areas.
            var areas = source.tapAreas ?? []
            for area in page.tapAreas ?? [] where !known.contains(area.id) && !areas.contains(where: { $0.covers(area) }) {
                let copy = area.copied()
                if TapAreas.valid(areas + [copy], pageWidth: next.width, pageHeight: next.height) { areas.append(copy) }
            }
            next.tapAreas = areas.isEmpty ? nil : areas
        }
        next.templateParts = partIDs
        return next
    }
}

/// Bringing pages made from a template up to date, in one notebook or in all of them (E8).
enum TemplateUpdate {
    /// The pages of a notebook made from the template that change when brought up to date.
    /// `context` gives the built-in values for a page from its number (from 1).
    static func changedPages(_ template: PageTemplate, in document: DomainDocument,
                             context: (Int) -> TemplateContext) -> [DomainPage] {
        var changed: [DomainPage] = []
        for (index, page) in document.pages.enumerated() where page.templateID == template.id {
            let updated = template.updating(page, context: context(index + 1))
            if updated != page { changed.append(updated) }
        }
        return changed
    }

    /// The notebook with those pages replaced, ready to save.
    static func updated(_ document: DomainDocument, with pages: [DomainPage]) -> DomainDocument {
        var next = document
        for page in pages { if let i = next.pages.firstIndex(where: { $0.id == page.id }) { next.pages[i] = page } }
        // A changed notebook is a new revision, so its package takes the save.
        if next != document { next.revision = document.revision + 1 }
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

    func save(_ template: PageTemplate) throws { try save([template]) }

    /// Saves them all, or none when one cannot be saved or there is no room for all of them.
    func save(_ templates: [PageTemplate]) throws {
        guard templates.allSatisfy(\.valid) else { throw DomainError.invalid }
        let existing = Set(load().map(\.id)), added = Set(templates.map(\.id)).subtracting(existing)
        guard added.isEmpty || existing.count + added.count <= Self.maxCount else { throw DomainError.invalid }
        // Checked one at a time before anything is written, without holding every page's data at once.
        for template in templates {
            guard try JSONEncoder().encode(template).count <= PageTemplate.maxBytes else { throw DomainError.invalid }
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            for template in templates { try JSONEncoder().encode(template).write(to: file(template.id), options: .atomic) }
        } catch {
            for id in added { try? delete(id) }
            throw error
        }
    }

    func delete(_ id: UUID) throws {
        let url = file(id)
        if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
    }
}

/// Starting points for work, planning, reading and a book of shadows. They are ordinary templates made of
/// text boxes, ruled or dotted paper and placeholders, meant to be restyled and saved again.
enum StarterTemplates {
    static let collections = ["Work", "Planning", "Books", "Grimoire"]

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

    private static func make(_ name: String, _ collection: String, _ page: DomainPage, _ seed: Int,
                             fields: [String: TemplateField]? = nil) -> PageTemplate {
        // Stable identities, so adding the starters twice replaces them instead of doubling up.
        let digits = String(seed)
        let id = UUID(uuidString: "5EED0000-0000-4000-8000-" + String(repeating: "0", count: max(0, 12 - digits.count)) + digits) ?? UUID()
        return PageTemplate(id: id, name: name, collection: collection, from: page, fieldTypes: fields)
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
            ]), 7, fields: ["Kind": TemplateField(kind: .choice, choices: ["Herb", "Crystal", "Oil", "Incense", "Colour", "Deity", "Planet", "Element"])]),
            make("Divination", "Grimoire", page("{{Question}} · {{date}}", paper: "Dotted", [
                ("# {{Question}}\n{{date}} · {{moon}} · {{Method}}", 48, 20),
                ("## Spread", 130, 16),
                ("## Reading", 470, 16),
                ("## What happened", 700, 16),
            ]), 8, fields: ["Method": TemplateField(kind: .choice, choices: ["Tarot", "Oracle cards", "Runes", "Pendulum", "Scrying", "Tea leaves"])]),
            make("Moon journal", "Grimoire", page("{{moon}} · {{date}}", paper: "Dotted", [
                ("# {{moon}}\n{{weekday}}, {{date}}", 48, 22),
                ("## Intentions", 130, 16),
                ("## Dreams and signs", 400, 16),
                ("## Gratitude", 650, 16),
            ]), 9),
            // What to say at the stand-up. The project key is carried to the next stand-up page.
            make("Stand-up", "Work", page("Stand-up · {{date}}", paper: "Ruled", [
                ("# Stand-up\n{{weekday}}, {{date}}", 48, 20),
                ("## Done since last time\n- {{Project key}}-", 120, 16),
                ("## Today\n- [ ] {{Project key}}-", 270, 16),
                ("## Blockers and small details\n- ", 420, 16),
                ("## To look into\n- [ ] ", 570, 16),
            ]), 10),
            make("Weekly plan", "Planning", page("Week of {{date}}", paper: "Dotted", [
                ("# Week of {{date}}", 48, 22),
                ("## The three that matter\n1. \n2. \n3. ", 110, 16),
                ("## Fixed times\n- ", 260, 16),
                ("## Small tasks\n- [ ] ", 400, 16),
                ("## Carry to next week", 640, 16),
            ]), 11),
            make("Brain dump", "Planning", page("Brain dump · {{date}}", paper: "Blank", [
                ("# Brain dump\n{{weekday}}, {{date}} · {{time}}", 48, 20),
                ("## Everything on my mind", 120, 16),
                ("## Sort later\n- [ ] ", 560, 16),
            ]), 12),
            make("One thing today", "Planning", page("{{One thing}} · {{date}}", paper: "Dotted", [
                ("# Today: {{One thing}}\n{{weekday}}, {{date}}", 48, 22),
                ("**Why it matters:** ", 120, 14),
                ("## First small step\n- [ ] ", 170, 16),
                ("## Then\n- [ ] \n- [ ] ", 290, 16),
                ("## If I get stuck", 450, 16),
                ("## How it went", 620, 16),
            ]), 13),
            make("Habit tracker", "Planning", page("Habits · {{Month}}", paper: "Grid", [
                ("# {{Month}}\n*One square a day for each habit*", 48, 22),
                ("## Habits\n1. \n2. \n3. \n4. \n5. ", 130, 16),
                ("## Days", 330, 16),
                ("## How the month went", 660, 16),
            ]), 14, fields: ["Month": TemplateField(kind: .choice, choices: ["January", "February", "March", "April", "May", "June",
                                                                              "July", "August", "September", "October", "November", "December"])]),
        ]
    }
}

/// A template being edited in place, kept so the edit survives the app quitting or a
/// switch to another notebook (E10). The scaffold is the writing layers added only so the
/// page could be written on; they are left out of the template while still untouched.
struct TemplateEditRecord: Codable, Equatable {
    var templateID: UUID
    var notebookID: UUID
    var pageID: UUID
    var scaffold: [DomainLayer] = []

    var encoded: String {
        guard let data = try? JSONEncoder().encode(self) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func decode(_ stored: String) -> TemplateEditRecord? {
        guard !stored.isEmpty else { return nil }
        return try? JSONDecoder().decode(TemplateEditRecord.self, from: Data(stored.utf8))
    }

    /// What to do with a stored edit once a notebook is open.
    enum Resume: Equatable { case resume, elsewhere, abandon }

    static func resume(_ record: TemplateEditRecord, openNotebook: UUID, notebooks: [UUID],
                       pages: [UUID], templateExists: Bool) -> Resume {
        if record.notebookID != openNotebook { return notebooks.contains(record.notebookID) ? .elsewhere : .abandon }
        return pages.contains(record.pageID) && templateExists ? .resume : .abandon
    }
}
