import SwiftUI

/// The theme graph on the home page (KAN-115): the themes you come back to and how they connect.
/// The last graph and its layout are read from the cache at once; a fresh one is built in the
/// background and replaces it only when something changed.
@MainActor struct ThemeGraphCard: View {
    @ObservedObject var model: WorkspaceModel
    /// Opens a theme's page, or the themes list for nil.
    let onTheme: (String?) -> Void
    @AppStorage("grimoire.shell.space") private var spaceName = ""
    @AppStorage("grimoire.gallery.spaces") private var spaceData = "{}"
    @AppStorage(SpaceList.storageKey) private var spaceListData = ""

    var body: some View {
        let scope = LibraryScope(spaceName: spaceName, spaceData: spaceData, list: SpaceList(stored: spaceListData))
        ScopedThemeGraph(model: model, onTheme: onTheme, scope: scope).id(scope)
    }
}

@MainActor private struct ScopedThemeGraph: View {
    @ObservedObject var model: WorkspaceModel
    let onTheme: (String?) -> Void
    let scope: LibraryScope
    @AppStorage("grimoire.themeGraph.period") private var periodRaw = ThemeGraph.Period.all.rawValue
    @AppStorage("grimoire.themeGraph.suggested") private var showSuggested = true
    @AppStorage("grimoire.themeGraph.list") private var asList = false
    @AppStorage("grimoire.themeGraph.collapsed") private var collapsed = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var snapshot: ThemeGraphSnapshot? = nil
    @State private var building = false
    @State private var highlighted: Int? = nil
    @State private var zoom: CGFloat = 1
    @State private var baseZoom: CGFloat = 1

    private var period: ThemeGraph.Period { ThemeGraph.Period(rawValue: periodRaw) ?? .all }
    private var showsList: Bool { asList || voiceOver }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if !collapsed {
                if let snapshot, !snapshot.graph.nodes.isEmpty {
                    if showsList { list(snapshot.graph) } else { graph(snapshot) }
                    if snapshot.graph.hidden > 0 {
                        Text("\(snapshot.graph.hidden) more themes are left out. Open Themes to see them all.")
                            .manuscriptNote(.caption)
                    }
                } else if snapshot != nil || !building {
                    emptyState
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                }
            }
        }
        .padding(ReleaseAppearance.Spacing.inset)
        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card, style: .continuous).strokeBorder(ReleaseAppearance.border))
        .task(id: "\(periodRaw)|\(showSuggested)|\(model.books.count)") { await reload() }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Button { collapsed.toggle() } label: {
                Label("Themes", systemImage: collapsed ? "chevron.right" : "chevron.down").manuscriptText(.headline)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(collapsed ? "Show themes" : "Hide themes")
            if building { ProgressView().controlSize(.small) }
            Spacer()
            if !collapsed {
                Picker("Period", selection: $periodRaw) {
                    ForEach(ThemeGraph.Period.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.menu)
                Menu {
                    Toggle("Show suggested themes", isOn: $showSuggested)
                    if !voiceOver { Toggle("Show as a list", isOn: $asList) }
                    Button("All themes…", systemImage: "number") { onTheme(nil) }
                } label: { Image(systemName: "ellipsis.circle").frame(minWidth: ReleaseAppearance.touchTarget, minHeight: ReleaseAppearance.touchTarget) }
                .accessibilityLabel("Theme graph options")
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
            Text("Themes gather pages, books and highlights about one subject, such as Moon, Mercury or protection, and show here how they connect.")
                .manuscriptNote(.callout)
            Text("Tag a page on its card, write #theme by hand, give a highlight a theme while reading, or accept one Grimoire suggests.")
                .manuscriptNote()
            Button("See suggested themes", systemImage: "sparkles") { onTheme(nil) }.grimoireSecondaryButton()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Graph

    private func graph(_ snapshot: ThemeGraphSnapshot) -> some View {
        let graph = snapshot.graph
        let points = snapshot.points
        let maxCount = Double(max(1, graph.nodes.map(\.count).max() ?? 1))
        let maxShared = Double(max(1, graph.edges.map(\.shared).max() ?? 1))
        func radius(_ node: ThemeGraph.Node) -> CGFloat { CGFloat(7 + 17 * sqrt(Double(node.count) / maxCount)) }
        let neighbors = highlighted.map { Set(graph.neighbors(of: $0) + [$0]) }
        return GeometryReader { proxy in
            let size = proxy.size
            let spread = (min(size.width, size.height) / 2 - 34) * zoom
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let place = { (i: Int) -> CGPoint in
                CGPoint(x: center.x + CGFloat(points[i].x) * max(spread, 10) * (size.width / max(size.height, 1) > 1.4 ? 1.5 : 1),
                        y: center.y + CGFloat(points[i].y) * max(spread, 10))
            }
            Canvas { context, _ in
                for edge in graph.edges {
                    let faded = neighbors.map { !($0.contains(edge.a) && $0.contains(edge.b)) } ?? false
                    var path = Path(); path.move(to: place(edge.a)); path.addLine(to: place(edge.b))
                    let suggested = graph.nodes[edge.a].suggested || graph.nodes[edge.b].suggested
                    context.stroke(path, with: .color(ReleaseAppearance.accent.opacity(faded ? 0.08 : suggested ? 0.25 : 0.45)),
                                   style: StrokeStyle(lineWidth: 1 + 5 * CGFloat(Double(edge.shared) / maxShared), lineCap: .round,
                                                      dash: suggested ? [4, 4] : []))
                }
                for (i, node) in graph.nodes.enumerated() {
                    let p = place(i), r = radius(node)
                    let faded = neighbors.map { !$0.contains(i) } ?? false
                    let circle = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
                    if node.suggested {
                        context.fill(circle, with: .color(ReleaseAppearance.tile.opacity(faded ? 0.3 : 0.8)))
                        context.stroke(circle, with: .color(ReleaseAppearance.accent.opacity(faded ? 0.2 : 0.6)), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                    } else {
                        context.fill(circle, with: .color(ReleaseAppearance.accent.opacity(faded ? 0.15 : highlighted == i ? 1 : 0.8)))
                    }
                    let label = Text(node.name).font(.manuscript(.caption).weight(highlighted == i ? .bold : .regular))
                        .foregroundColor(ReleaseAppearance.ink.opacity(faded ? 0.3 : node.suggested ? 0.6 : 1))
                    context.draw(label, at: CGPoint(x: p.x, y: p.y + r + 8), anchor: .top)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { highlighted = nil }
            .overlay {
                // One target per theme, at least the 44-point touch size: tap opens, hold shows its neighbours.
                ForEach(graph.nodes.indices, id: \.self) { i in
                    Color.clear
                        .frame(width: max(44, 2 * radius(graph.nodes[i])), height: max(44, 2 * radius(graph.nodes[i])))
                        .contentShape(Circle())
                        .position(place(i))
                        .onTapGesture {
                            highlighted = nil
                            onTheme(graph.nodes[i].suggested ? nil : graph.nodes[i].name)
                        }
                        .onLongPressGesture(minimumDuration: 0.4) { highlighted = highlighted == i ? nil : i }
                        .accessibilityHidden(true)
                }
            }
            .simultaneousGesture(MagnifyGesture()
                .onChanged { zoom = min(3, max(0.5, baseZoom * $0.magnification)) }
                .onEnded { _ in baseZoom = zoom })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Theme graph, \(graph.nodes.count) themes. \(graph.nodes.prefix(5).map(\.name).joined(separator: ", "))")
            .accessibilityHint("Show as a list to reach each theme")
            .accessibilityAction(named: "Show as a list") { asList = true }
        }
        .frame(height: 300)
        .transaction { if reduceMotion { $0.animation = nil } }
    }

    // MARK: List

    private func list(_ graph: ThemeGraph) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(graph.rows) { row in
                Button { onTheme(row.node.suggested ? nil : row.node.name) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("#" + row.node.name).manuscriptText(.headline)
                            if row.node.suggested { Text("suggested").manuscriptNote(.caption) }
                            Spacer()
                            Text("\(row.node.count)").foregroundStyle(ReleaseAppearance.inkMuted).monospacedDigit()
                        }
                        if !row.connected.isEmpty {
                            Text("Connected to " + row.connected.prefix(6).joined(separator: ", ")).manuscriptNote(.caption).lineLimit(2)
                        }
                    }
                    .frame(minHeight: ReleaseAppearance.touchTarget).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(row.node.name), \(row.node.count) \(row.node.count == 1 ? "item" : "items")\(row.node.suggested ? ", suggested" : "")"
                                    + (row.connected.isEmpty ? "" : ", connected to " + row.connected.joined(separator: ", ")))
                Divider().overlay(ReleaseAppearance.border)
            }
        }
    }

    // MARK: Building

    private func reload() async {
        let root = model.root, period = self.period, suggested = showSuggested
        let scope = self.scope
        let cache = scope.space == nil ? ThemeGraphCache(notebooks: root) : nil
        if let cached = cache?.load(period, includeSuggested: suggested) { snapshot = cached } else if snapshot?.period != period { snapshot = nil }
        building = true
        defer { building = false }
        let current = model.document, ids = model.books.filter { $0 != current.id }
        let previous = snapshot
        let fresh = await Task.detached(priority: .utility) { () -> ThemeGraphSnapshot in
            let registry = scope.registry(from: ThemeStore(notebooks: root).load())
            let scan = ThemeLibrary.scan(notebooks: root, current: current, others: ids, registry: registry, includeText: suggested, scope: scope) { $0.handwritingFingerprint }
            let existing = Set(ThemeCatalog.themes(scan.items).map(\.key))
            let suggestions = suggested ? ThemeSuggester.suggest(scan.sources, existing: existing, registry: registry, boost: scan.boost,
                                                                 lemmas: NaturalLemmas.lemmas, limit: 12) : []
            let graph = ThemeGraph.build(items: scan.items, suggestions: suggestions, period: period, includeSuggested: suggested)
            let made = ThemeGraphSnapshot(period: period, includeSuggested: suggested, graph: graph, previous: previous)
            try? cache?.save(made)
            return made
        }.value
        guard !Task.isCancelled else { return }
        if fresh.graph != snapshot?.graph || fresh.xs != snapshot?.xs { snapshot = fresh; highlighted = nil }
    }
}
