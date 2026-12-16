import Foundation

/// The pages and links shown in the graph view, around one page or for the whole library.
struct GraphNeighborhood: Equatable {
    struct Node: Equatable, Identifiable {
        var address: PageAddress
        var title: String
        var notebook: String
        var tags: [String]
        /// Steps from the centre page; -1 for pages outside the neighbourhood (library view).
        var depth: Int
        var degree: Int
        /// Set for a tag hub, which stands for every shown page carrying the tag; nil for a page.
        var tag: String? = nil
        var id: String { tag.map { "tag:" + $0 } ?? address.id }
        var isTag: Bool { tag != nil }
    }
    struct Edge: Hashable { var a: Int; var b: Int }

    var nodes: [Node] = []
    var edges: [Edge] = []
    /// Connected pages left out to keep the graph readable.
    var hidden = 0

    /// The address tag hubs carry; never a real page.
    static let tagAddress = PageAddress(notebookID: UUID(uuid: (0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0)),
                                        pageID: UUID(uuid: (0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0)))

    /// Adds a hub for each tag that at least `minimum` of the shown pages share, linked to those
    /// pages, so pages about the same thing gather even without links. Tags match ignoring case
    /// and accents; the most shared come first, up to `limit`.
    func addingTags(minimum: Int = 2, limit: Int = 24) -> GraphNeighborhood {
        var groups: [String: (name: String, pages: [Int])] = [:]
        for (index, node) in nodes.enumerated() where !node.isTag {
            var seen = Set<String>()
            for tag in node.tags {
                let key = tag.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
                guard !key.isEmpty, seen.insert(key).inserted else { continue }
                groups[key, default: (tag, [])].pages.append(index)
            }
        }
        let shared = groups.values.filter { $0.pages.count >= max(2, minimum) }
            .sorted { $0.pages.count != $1.pages.count ? $0.pages.count > $1.pages.count : $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            .prefix(max(0, limit))
        var result = self
        var added = Set(edges)
        for group in shared {
            let hub = result.nodes.count
            result.nodes.append(Node(address: Self.tagAddress, title: "#" + group.name, notebook: "", tags: [group.name],
                                     depth: -1, degree: group.pages.count, tag: group.name))
            for page in group.pages { added.insert(Edge(a: page, b: hub)) }
        }
        result.edges = added.sorted { $0.a != $1.a ? $0.a < $1.a : $0.b < $1.b }
        return result
    }

    /// depth nil shows every page that has a link, plus the centre page.
    static func around(_ center: PageAddress, in graph: KnowledgeGraph, depth: Int?, limit: Int = 80) -> GraphNeighborhood {
        var pages: [PageAddress: KnowledgePage] = [:]
        for page in graph.pages where pages[page.address] == nil { pages[page.address] = page }
        // Undirected adjacency between pages that exist; links to missing pages are ignored.
        var adjacent: [PageAddress: Set<PageAddress>] = [:]
        for page in graph.pages {
            for target in page.connections where target != page.address && pages[target] != nil {
                adjacent[page.address, default: []].insert(target)
                adjacent[target, default: []].insert(page.address)
            }
        }
        var distance: [PageAddress: Int] = [:]
        if pages[center] != nil {
            distance[center] = 0
            var frontier = [center]
            var step = 0
            while !frontier.isEmpty, depth.map({ step < $0 }) ?? true {
                step += 1
                var next: [PageAddress] = []
                for address in frontier {
                    for neighbor in adjacent[address, default: []] where distance[neighbor] == nil {
                        distance[neighbor] = step; next.append(neighbor)
                    }
                }
                frontier = next
            }
        }
        var chosen = Array(distance.keys)
        if depth == nil {
            chosen += adjacent.keys.filter { distance[$0] == nil }
        }
        func rank(_ address: PageAddress) -> (Int, Int, String) {
            (distance[address] ?? Int.max, -(adjacent[address]?.count ?? 0), pages[address].map { $0.notebook + "\u{1}" + $0.title } ?? "")
        }
        chosen.sort { lhs, rhs in
            let l = rank(lhs), r = rank(rhs)
            if l.0 != r.0 { return l.0 < r.0 }
            if l.1 != r.1 { return l.1 < r.1 }
            if l.2 != r.2 { return l.2 < r.2 }
            return lhs.id < rhs.id
        }
        let kept = Array(chosen.prefix(max(1, limit)))
        var result = GraphNeighborhood()
        result.hidden = chosen.count - kept.count
        var index: [PageAddress: Int] = [:]
        for address in kept {
            guard let page = pages[address] else { continue }
            index[address] = result.nodes.count
            result.nodes.append(Node(address: address, title: page.title, notebook: page.notebook, tags: page.tags,
                                     depth: distance[address] ?? -1, degree: adjacent[address]?.count ?? 0))
        }
        var edges = Set<Edge>()
        for (address, a) in index {
            for neighbor in adjacent[address, default: []] {
                guard let b = index[neighbor], a < b else { continue }
                edges.insert(Edge(a: a, b: b))
            }
        }
        result.edges = edges.sorted { $0.a != $1.a ? $0.a < $1.a : $0.b < $1.b }
        return result
    }
}

/// A small deterministic force-directed layout (Fruchterman–Reingold). Linked pages pull
/// together, all pages push apart, and the first node can be pinned at the centre.
/// Positions fall within -1...1 on both axes.
enum ForceLayout {
    struct Point: Equatable { var x: Double; var y: Double }

    static func positions(count: Int, edges: [GraphNeighborhood.Edge], pinFirst: Bool = true, iterations: Int = 220) -> [Point] {
        guard count > 0 else { return [] }
        if count == 1 { return [Point(x: 0, y: 0)] }
        // Start on a golden-angle spiral so the result never depends on randomness.
        var points = (0..<count).map { index -> Point in
            let radius = 0.15 + 0.85 * sqrt(Double(index) / Double(count))
            let angle = Double(index) * 2.399963229728653
            return Point(x: radius * cos(angle), y: radius * sin(angle))
        }
        if pinFirst { points[0] = Point(x: 0, y: 0) }
        let k = sqrt(4.0 / Double(count)) * 0.9
        var temperature = 0.2
        let cooling = temperature / Double(max(1, iterations))
        for _ in 0..<max(0, iterations) {
            var moves = [Point](repeating: Point(x: 0, y: 0), count: count)
            for i in 0..<count {
                for j in (i + 1)..<count {
                    var dx = points[i].x - points[j].x, dy = points[i].y - points[j].y
                    var length = sqrt(dx * dx + dy * dy)
                    if length < 1e-6 { dx = 0.01 * Double(i - j); dy = 0.01; length = sqrt(dx * dx + dy * dy) }
                    let force = k * k / length
                    let fx = dx / length * force, fy = dy / length * force
                    moves[i].x += fx; moves[i].y += fy; moves[j].x -= fx; moves[j].y -= fy
                }
            }
            for edge in edges where edge.a < count && edge.b < count && edge.a != edge.b {
                let dx = points[edge.a].x - points[edge.b].x, dy = points[edge.a].y - points[edge.b].y
                let length = max(1e-6, sqrt(dx * dx + dy * dy))
                let force = length * length / k
                let fx = dx / length * force, fy = dy / length * force
                moves[edge.a].x -= fx; moves[edge.a].y -= fy; moves[edge.b].x += fx; moves[edge.b].y += fy
            }
            for i in 0..<count {
                if pinFirst && i == 0 { continue }
                // A gentle pull to the middle keeps unlinked pages from drifting away.
                moves[i].x -= points[i].x * k * 0.6; moves[i].y -= points[i].y * k * 0.6
                let length = sqrt(moves[i].x * moves[i].x + moves[i].y * moves[i].y)
                guard length > 1e-9 else { continue }
                let step = min(length, temperature)
                points[i].x += moves[i].x / length * step
                points[i].y += moves[i].y / length * step
            }
            temperature = max(0.002, temperature - cooling)
        }
        // Fit into -1...1 while keeping the aspect ratio and the pinned centre.
        let extent = points.reduce(1e-6) { max($0, abs($1.x), abs($1.y)) }
        if pinFirst {
            return points.map { Point(x: $0.x / extent, y: $0.y / extent) }
        }
        let minX = points.map(\.x).min() ?? 0, maxX = points.map(\.x).max() ?? 0
        let minY = points.map(\.y).min() ?? 0, maxY = points.map(\.y).max() ?? 0
        let scale = max(1e-6, max(maxX - minX, maxY - minY) / 2)
        let midX = (minX + maxX) / 2, midY = (minY + maxY) / 2
        return points.map { Point(x: ($0.x - midX) / scale, y: ($0.y - midY) / scale) }
    }
}
