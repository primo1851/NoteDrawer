import Foundation

/// One template as a file to give to someone or take to another iPad (KAN-163): plain JSON,
/// `{"grimoireTemplate": 1, "template": …}`. A file is checked whole before it reaches the library.
enum TemplateFile {
    static let version = 1
    static let suffix = ".template.json"

    enum Failure: LocalizedError, Equatable {
        case notTemplate, newer, tooLarge, invalid
        var errorDescription: String? {
            switch self {
            case .notTemplate: return "This file isn't a Grimoire template."
            case .newer: return "This template was made with a newer version of Grimoire. Update the app to import it."
            case .tooLarge: return "This template is larger than 40 MB."
            case .invalid: return "This template file is damaged and can't be imported."
            }
        }
    }

    private struct File: Codable {
        var grimoireTemplate: Int
        var template: PageTemplate
    }
    private struct Marker: Decodable { var grimoireTemplate: Int }

    static func encode(_ template: PageTemplate) throws -> Data {
        try JSONEncoder().encode(File(grimoireTemplate: version, template: template))
    }

    /// Whether the file says it is a template, without reading the template itself.
    static func isTemplate(_ data: Data) -> Bool { marker(data) != nil }

    private static func marker(_ data: Data) -> Int? {
        // Most JSON files here are whole notebooks: look for the word before parsing one.
        guard data.range(of: Data("\"grimoireTemplate\"".utf8)) != nil else { return nil }
        return (try? JSONDecoder().decode(Marker.self, from: data))?.grimoireTemplate
    }

    /// The template in a file. Choice fields let go of a correspondence table this iPad doesn't have.
    static func decode(_ data: Data, tables: [CorrespondenceTable]) throws -> PageTemplate {
        guard data.count <= PageTemplate.maxBytes else { throw Failure.tooLarge }
        guard let found = marker(data) else { throw Failure.notTemplate }
        guard found <= version else { throw Failure.newer }
        guard let read = (try? JSONDecoder().decode(File.self, from: data))?.template, read.valid else { throw Failure.invalid }
        var types = read.fieldTypes ?? [:]
        for (name, type) in types {
            if let table = type.table, !tables.contains(where: { $0.id == table }) { types[name]?.table = nil }
        }
        // Made again from its page, so it carries only what a template may carry.
        let template = PageTemplate(id: read.id, name: read.name, collection: read.collection, from: read.page,
                                    created: read.created, fieldTypes: types)
        var trial = DomainDocument()
        trial.pages = [template.page]
        trial.selectedPageID = nil
        guard template.valid, (try? trial.validate()) != nil else { throw Failure.invalid }
        return template
    }

    static func fileName(for template: PageTemplate) -> String {
        String(template.name.map { "/:".contains($0) ? "-" : $0 }) + suffix
    }

    /// What to do when the template is already in the library.
    enum Conflict { case replace, keepBoth }

    /// The template to save. Replacing keeps its identity, so pages made from it can be updated.
    static func adding(_ template: PageTemplate, to existing: [PageTemplate], conflict: Conflict) -> PageTemplate {
        guard conflict == .keepBoth, existing.contains(where: { $0.id == template.id }) else { return template }
        var copy = template
        copy.id = UUID()
        let mark = " (imported)"
        copy.name = String(template.name.prefix(PageTemplate.maxName - mark.count)) + mark
        return copy
    }
}

/// Turning pages of a PDF into templates: how many fit, and what they are called.
enum TemplateImport {
    static let maxPages = 100

    /// How many more templates one import may add.
    static func room(existing: Int) -> Int { max(0, min(maxPages, TemplateLibrary.maxCount - existing)) }

    /// "Planner – page 3". A long name is shortened before the page number.
    static func title(_ name: String, page: Int) -> String {
        let suffix = " – page \(page)"
        return String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(PageTemplate.maxName - suffix.count)) + suffix
    }

    /// A typed collection as a template can carry it, or nil when nothing was typed.
    static func collection(_ typed: String) -> String? {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines).prefix(PageTemplate.maxCollection)
        return name.isEmpty ? nil : String(name)
    }
}
