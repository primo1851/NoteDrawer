import Foundation

/// One hop from the current page or one of its layers. The map and accessible list
/// share an order. No artwork from other pages needs to be opened or decoded.
struct LocalConnections {
    enum Target: Equatable {
        case page(PageAddress)
        case object(NotebookObjectLink)
        case source(BookLink)
        case missing(PageAddress)
    }

    struct Row: Identifiable, Equatable {
        let id: String
        let title: String
        let detail: String
        let target: Target
    }

    struct Material: Identifiable {
        let id: UUID
        let title: String
        let source: BookLink?
    }

    let materials: [Material]
    let center: Row
    let rows: [Row]
    var preview: ArraySlice<Row> { rows.prefix(4) }

    init(graph: KnowledgeGraph, address: PageAddress, page: DomainPage, focus: UUID? = nil) {
        let nodes = Dictionary(graph.pages.map { ($0.address, $0) }, uniquingKeysWith: { first, _ in first })
        let local = LayerTree.rows(page.layers).compactMap { row -> Material? in
            let layer = row.layer
            if let source = layer.bookLink {
                let text = layer.payload.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                let excerpt = text.prefix(96).split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
                return Material(id: layer.id, title: excerpt.isEmpty ? layer.name : excerpt, source: source)
            }
            guard layer.kind != .group, layer.kind != .text, layer.payload != nil else { return nil }
            return Material(id: layer.id, title: layer.name, source: nil)
        }
        materials = local
        let selected = local.first { $0.id == focus }
        let host = Row(id: address.id, title: page.name, detail: nodes[address]?.notebook ?? "This page",
                       target: .page(address))
        var result: [Row] = []
        var seen: Set<String> = []
        func add(_ row: Row) {
            if seen.insert(row.id).inserted { result.append(row) }
        }
        func object(_ link: NotebookObjectLink, detail: String) -> Row {
            Row(id: link.id, title: link.title, detail: detail, target: .object(link))
        }
        func layerRow(_ item: Material) -> Row {
            let link = NotebookObjectLink(page: address, objectID: item.id, title: item.title)
            return object(link, detail: item.source == nil ? "Drawing" : "Quote")
        }
        func sourceRow(_ item: Material, _ source: BookLink) -> Row {
            Row(id: "source/\(item.id)", title: item.title, detail: "Open original passage", target: .source(source))
        }
        func pageRow(_ target: PageAddress, _ relation: String) -> Row {
            guard let node = nodes[target] else {
                return Row(id: target.id, title: "Unavailable page", detail: relation, target: .missing(target))
            }
            return Row(id: target.id, title: node.title, detail: relation + " · " + node.notebook, target: .page(target))
        }

        if let selected {
            center = layerRow(selected)
            if let source = selected.source { add(sourceRow(selected, source)) }
            add(Row(id: host.id, title: host.title, detail: "On this page", target: host.target))
        } else {
            center = host
            for target in page.links ?? [] where target != address { add(pageRow(target, "Linked page")) }
            for link in page.objectLinks ?? [] {
                add(object(link, detail: nodes[link.page].map { "Linked object · " + $0.title } ?? "Unavailable page"))
            }
        }

        // A backlink to a specific layer should lead to the referring page.
        let incoming = graph.pages.filter { node in
            guard node.address != address else { return false }
            if selected == nil && node.links.contains(address) { return true }
            return node.objectLinks.contains { $0.page == address && (selected == nil || $0.objectID == selected?.id) }
        }.sorted { ($0.notebook, $0.title, $0.id) < ($1.notebook, $1.title, $1.id) }
        for node in incoming { add(pageRow(node.address, "Links here")) }

        if selected == nil {
            for item in local {
                if let source = item.source { add(sourceRow(item, source)) }
                else { add(layerRow(item)) }
            }
            let tags = Set((page.tags ?? []).map(ThemeName.key)).subtracting([""])
            if !tags.isEmpty {
                for node in graph.pages where node.address != address && !seen.contains(node.id) {
                    if let tag = node.tags.first(where: { tags.contains(ThemeName.key($0)) }) {
                        add(pageRow(node.address, "#" + (ThemeName.clean(tag) ?? tag)))
                    }
                }
            }
        }
        rows = result
    }
}
