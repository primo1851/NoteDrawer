import Foundation

/// What an index page lists: pages of this notebook chosen by template and properties.
struct PageIndexQuery: Codable, Equatable {
    struct Condition: Codable, Equatable, Identifiable {
        /// `inTable` holds a correspondence table's ID as its value (E11).
        enum Match: String, Codable, CaseIterable { case equals, contains, present, inTable }
        var id = UUID()
        var key: String
        var match: Match
        var value: String = ""
    }
    static let maxConditions = 10
    static let maxColumns = 8
    var title: String
    var templateID: UUID? = nil
    var conditions: [Condition] = []
    var columns: [String] = []
    /// nil keeps notebook order.
    var sortBy: String? = nil
    var descending = false
    var groupBy: String? = nil

    var valid: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty && title.count <= 120
            && conditions.count <= Self.maxConditions && columns.count <= Self.maxColumns
            && conditions.allSatisfy { TemplatePlaceholders.validName($0.key) && $0.value.count <= PageProperties.maxValueLength }
            && columns.allSatisfy(Self.validColumn)
            && (sortBy.map(TemplatePlaceholders.validName) ?? true) && (groupBy.map(TemplatePlaceholders.validName) ?? true)
    }
}

extension PageIndexQuery {
    /// A property name, or "Field › Column" for a column of the correspondence entry a field names.
    static func validColumn(_ name: String) -> Bool {
        if TemplatePlaceholders.validName(name) { return true }
        let parts = name.components(separatedBy: " › ")
        return parts.count == 2 && parts.allSatisfy(TemplatePlaceholders.validName)
    }

    static func tableColumn(_ field: String, _ column: String) -> String { field + " › " + column }
}

struct PageIndexRow: Equatable {
    var pageID: UUID
    var name: String
    var values: [String]
    var group: String?
}

enum PageIndex {
    static let maxRows = 500

    static func value(_ key: String, in page: DomainPage) -> String? {
        page.properties?.first { $0.key.caseInsensitiveCompare(key) == .orderedSame }?.value
    }

    /// A column's value: a property, or a column of the correspondence entry a field names (E11).
    static func column(_ key: String, in page: DomainPage) -> String {
        if case .some(let found) = Correspondences.lookup(key, in: page) { return found ?? "" }
        return value(key, in: page) ?? ""
    }

    static func matches(_ page: DomainPage, _ query: PageIndexQuery) -> Bool {
        if let template = query.templateID, page.templateID != template { return false }
        for condition in query.conditions {
            let found = value(condition.key, in: page)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let wanted = condition.value.trimmingCharacters(in: .whitespacesAndNewlines)
            switch condition.match {
            case .present: if found?.isEmpty != false { return false }
            case .equals: if found?.caseInsensitiveCompare(wanted) != .orderedSame { return false }
            case .contains: if !wanted.isEmpty && found?.range(of: wanted, options: [.caseInsensitive, .diacriticInsensitive]) == nil { return false }
            case .inTable:
                guard let table = UUID(uuidString: wanted), Correspondences.names(condition.key, in: page, table: table) else { return false }
            }
        }
        return query.templateID != nil || !query.conditions.isEmpty
    }

    /// The pages an index lists, in notebook order or sorted, never the index page itself.
    static func rows(_ document: DomainDocument, _ query: PageIndexQuery, excluding: UUID? = nil) -> [PageIndexRow] {
        var rows = document.pages.filter { $0.id != excluding && $0.indexQuery == nil && matches($0, query) }.map { page in
            PageIndexRow(pageID: page.id, name: page.name, values: query.columns.map { column($0, in: page) },
                         group: query.groupBy.map { value($0, in: page) ?? "" })
        }
        if let key = query.sortBy {
            let pageValues = Dictionary(uniqueKeysWithValues: document.pages.map { ($0.id, value(key, in: $0) ?? "") })
            func compare(_ a: PageIndexRow, _ b: PageIndexRow) -> Bool {
                let x = pageValues[a.pageID] ?? "", y = pageValues[b.pageID] ?? ""
                if x.isEmpty != y.isEmpty { return !x.isEmpty }
                let order = x.compare(y, options: [.caseInsensitive, .numeric])
                return query.descending ? order == .orderedDescending : order == .orderedAscending
            }
            // Stable: ties keep notebook order.
            rows = rows.enumerated().sorted { a, b in
                compare(a.element, b.element) || (!compare(b.element, a.element) && a.offset < b.offset)
            }.map(\.element)
        }
        if query.groupBy != nil {
            var order: [String] = []
            for row in rows where !order.contains(row.group ?? "") { order.append(row.group ?? "") }
            rows = order.flatMap { group in rows.filter { ($0.group ?? "") == group } }
        }
        return rows
    }

    /// Property names used by the pages a query could list, most common first, for its columns.
    static func suggestedKeys(_ document: DomainDocument, templateID: UUID?) -> [String] {
        var counts: [String: Int] = [:]
        var first: [String: Int] = [:]
        for page in document.pages where templateID == nil || page.templateID == templateID {
            for key in (page.properties ?? [:]).keys.sorted() {
                counts[key, default: 0] += 1
                if first[key] == nil { first[key] = first.count }
            }
        }
        return counts.keys.sorted { (counts[$0]!, -(first[$0] ?? 0)) > (counts[$1]!, -(first[$1] ?? 0)) }
    }

    /// The index written out for the page, in the text box markup: a heading, then one line per page.
    static func text(_ query: PageIndexQuery, rows: [PageIndexRow]) -> String {
        var lines = ["# " + query.title]
        var summary = ["\(rows.count) page\(rows.count == 1 ? "" : "s")"]
        for c in query.conditions {
            switch c.match {
            case .present: summary.append("with \(c.key)")
            case .equals: summary.append("\(c.key) is \(c.value)")
            case .contains: summary.append("\(c.key) contains \(c.value)")
            case .inTable:
                let table = Correspondences.current.first { $0.id.uuidString == c.value }?.name ?? "a table"
                summary.append("\(c.key) is in \(table)")
            }
        }
        lines.append("*" + summary.joined(separator: " · ") + "*")
        if rows.isEmpty { lines.append(""); lines.append("No pages match yet.") }
        var group: String?? = .none
        for row in rows.prefix(maxRows) {
            if let key = query.groupBy, group != .some(row.group) {
                group = .some(row.group)
                lines.append("")
                lines.append("### " + ((row.group ?? "").isEmpty ? "No \(key)" : row.group!))
            } else if query.groupBy == nil && lines.count == 2 {
                lines.append("")
            }
            let details = row.values.map { $0.replacingOccurrences(of: "\n", with: " ") }.filter { !$0.isEmpty }
            lines.append("- **\(row.name.replacingOccurrences(of: "*", with: ""))**" + (details.isEmpty ? "" : " — " + details.joined(separator: " · ")))
        }
        if rows.count > maxRows { lines.append("…and \(rows.count - maxRows) more") }
        return lines.joined(separator: "\n")
    }

    /// The index page with its generated text box brought up to date; other layers stay.
    static func refreshed(_ page: DomainPage, in document: DomainDocument) -> DomainPage {
        guard let query = page.indexQuery else { return page }
        let body = Data(text(query, rows: rows(document, query, excluding: page.id)).utf8)
        var next = page
        if let i = next.layers.firstIndex(where: { $0.indexText == true }) {
            if next.layers[i].payload != body { next.layers[i].payload = body }
        } else {
            var layer = DomainLayer(name: "Index", kind: .text, payload: body)
            var box = TextBoxStyle.standard(on: page)
            box.size = 15
            box.face = .serif
            layer.textBox = box
            layer.indexText = true
            next.layers.insert(layer, at: 0)
        }
        if next.name != query.title { next.name = String(query.title.prefix(120)) }
        return next
    }

    /// A new index page with room to write beside the list.
    static func page(_ query: PageIndexQuery, in document: DomainDocument, paper: String? = "Blank") -> DomainPage {
        var page = DomainPage()
        page.name = String(query.title.prefix(120))
        page.paperStyle = paper
        page.layers = [.vectorInk()]
        page.indexQuery = query
        return refreshed(page, in: document)
    }
}
