import SwiftUI
import UIKit

/// Pages and tags laid out so linked pages sit together. Pages nearby show as small paper cards
/// with their own writing; the rest as dots in their notebook's colour. Tags shared by pages can
/// be shown as hubs. Pages can be dragged into place, and the graph opens full screen.
@MainActor struct KnowledgeGraphView: View {
    let graph: KnowledgeGraph
    let center: PageAddress
    let onOpen: (PageAddress) -> Void
    /// A small picture of a page, or nil while it cannot be drawn.
    let pageImage: (PageAddress) -> UIImage?
    /// Full screen: the graph fills the space instead of a fixed height.
    var expandedView = false

    @AppStorage("grimoire.graph.scope") private var scope = 1
    @AppStorage("grimoire.graph.tags") private var showTags = true
    @AppStorage("grimoire.graph.cards") private var showCards = true
    @AppStorage("grimoire.calm") private var calm = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var focus: PageAddress?
    @State private var search = ""
    @State private var selected: String?
    @State private var laidOut = GraphNeighborhood()
    @State private var positions: [ForceLayout.Point] = []
    /// Where each node was drawn before the newest layout, to move it smoothly from there.
    @State private var previous: [String: ForceLayout.Point] = [:]
    @State private var settling: Date?
    /// Nodes moved by hand, in layout units; kept until the pages shown change.
    @State private var moved: [String: ForceLayout.Point] = [:]
    @State private var dragging: String?
    @State private var panning = false
    @State private var zoom: CGFloat = 1
    @State private var settledZoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var settledOffset: CGSize = .zero
    @State private var images: [PageAddress: UIImage] = [:]
    @State private var expanded = false

    private static let palette: [Color] = [
        Color(red: 0.36, green: 0.55, blue: 0.80), Color(red: 0.80, green: 0.47, blue: 0.33), // content color
        Color(red: 0.42, green: 0.66, blue: 0.45), Color(red: 0.70, green: 0.45, blue: 0.72), // content color
        Color(red: 0.78, green: 0.64, blue: 0.30), Color(red: 0.38, green: 0.66, blue: 0.70) // content color
    ]
    private static let tagColor = Color(red: 0.62, green: 0.52, blue: 0.40) // content color
    private static let settleTime = 0.55

    private var origin: PageAddress { focus ?? center }
    private var neighborhood: GraphNeighborhood {
        let pages = GraphNeighborhood.around(origin, in: graph, depth: scope == 0 ? nil : scope, limit: scope == 0 ? 150 : 80)
        return showTags ? pages.addingTags() : pages
    }
    private var animates: Bool { !calm && !reduceMotion }

    var body: some View {
        let hood = neighborhood
        let notebooks = Array(Set(hood.nodes.filter { !$0.isTag }.map(\.notebook))).sorted()
        return VStack(alignment: .leading, spacing: 10) {
            Picker("Show", selection: $scope) {
                Text("Linked").tag(1)
                Text("Two steps").tag(2)
                Text("All pages").tag(0)
            }
            .pickerStyle(.segmented)
            controlsRow
            graphArea(hood, notebooks: notebooks)
            if let node = hood.nodes.first(where: { $0.id == selected }) {
                selectionCard(node, in: hood)
            }
            legend(notebooks, hood: hood)
        }
        .task(id: hood) { await layOut(hood) }
        .task(id: hood.nodes.map(\.id)) { await loadImages(hood) }
        .onChange(of: scope) { _, _ in selected = nil; resetView() }
        .fullScreenCover(isPresented: $expanded) {
            NavigationStack {
                KnowledgeGraphView(graph: graph, center: center, onOpen: { address in expanded = false; onOpen(address) },
                                   pageImage: pageImage, expandedView: true)
                    .padding(ReleaseAppearance.Spacing.inset)
                    .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink).tint(ReleaseAppearance.accent)
                    .navigationTitle("Graph")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { expanded = false }.fontWeight(.semibold) } }
                    .grimoireSheetSurface()
            }
        }
    }

    // MARK: Controls

    private var controlsRow: some View {
        // A narrow panel puts the search on its own row so the switches and full screen stay in view.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                HStack(spacing: ReleaseAppearance.Spacing.control) { searchControls }.frame(minWidth: 180)
                switchControls
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: ReleaseAppearance.Spacing.control) { searchControls }
                HStack(spacing: ReleaseAppearance.Spacing.control) {
                    Spacer(minLength: 0)
                    switchControls
                }
            }
        }
    }

    @ViewBuilder private var searchControls: some View {
        Image(systemName: "magnifyingglass").foregroundStyle(ReleaseAppearance.inkMuted)
        TextField("Highlight pages", text: $search).textInputAutocapitalization(.never)
        if focus != nil {
            Button("Back to this page") { focus = nil; selected = nil; resetView() }
                .manuscriptText(.caption).buttonStyle(.borderless)
        }
    }

    @ViewBuilder private var switchControls: some View {
        chip("Tags", symbol: "number", on: $showTags)
        chip("Pictures", symbol: "photo.on.rectangle", on: $showCards)
        if !expandedView {
            Button { expanded = true } label: {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(ReleaseAppearance.accent)
            .grimoireTip("Full screen")
            .accessibilityLabel("Open the graph full screen")
        }
    }


    private func chip(_ title: String, symbol: String, on: Binding<Bool>) -> some View {
        Button { on.wrappedValue.toggle(); Haptics.selection() } label: {
            Label(title, systemImage: symbol).manuscriptText(.caption).fontWeight(.semibold)
                .padding(.horizontal, ReleaseAppearance.Spacing.panel).frame(minHeight: 36)
                .background(on.wrappedValue ? ReleaseAppearance.selection : Color.clear, in: Capsule())
                .overlay(Capsule().strokeBorder(on.wrappedValue ? ReleaseAppearance.accent : ReleaseAppearance.controlBorder))
                .foregroundStyle(on.wrappedValue ? ReleaseAppearance.accent : ReleaseAppearance.ink)
                .frame(minHeight: ReleaseAppearance.touchTarget).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on.wrappedValue ? .isSelected : [])
        .accessibilityHint(title == "Tags" ? "Shows tags shared by pages as hubs" : "Shows nearby pages as small pictures")
    }

    // MARK: Layout

    private func layOut(_ hood: GraphNeighborhood) async {
        let next = hood
        let pin = next.nodes.first?.depth == 0
        let points = await Task.detached(priority: .userInitiated) {
            ForceLayout.positions(count: next.nodes.count, edges: next.edges, pinFirst: pin)
        }.value
        guard !Task.isCancelled else { return }
        // Start each node from where it was drawn, so a change of view moves rather than jumps.
        var before: [String: ForceLayout.Point] = [:]
        if laidOut.nodes.count == positions.count {
            for (index, node) in laidOut.nodes.enumerated() { before[node.id] = moved[node.id] ?? positions[index] }
        }
        let kept = Set(next.nodes.map(\.id))
        moved = moved.filter { kept.contains($0.key) }
        previous = before
        laidOut = next
        positions = points
        guard animates, !before.isEmpty else { settling = nil; return }
        settling = Date()
        try? await Task.sleep(nanoseconds: UInt64(Self.settleTime * 1_000_000_000))
        if !Task.isCancelled { settling = nil }
    }

    /// Pictures for the pages closest to the centre first, a few at a time.
    private func loadImages(_ hood: GraphNeighborhood) async {
        let wanted = hood.nodes.filter { !$0.isTag && images[$0.address] == nil }
            .sorted { ($0.depth < 0 ? 99 : $0.depth) < ($1.depth < 0 ? 99 : $1.depth) }
            .prefix(40)
        for node in wanted {
            guard !Task.isCancelled else { return }
            if let image = pageImage(node.address) { images[node.address] = image }
            await Task.yield()
        }
    }

    private func resetView() { zoom = 1; settledZoom = 1; offset = .zero; settledOffset = .zero }

    // MARK: Drawing

    private func graphArea(_ hood: GraphNeighborhood, notebooks: [String]) -> some View {
        GeometryReader { geometry in
            TimelineView(.animation(minimumInterval: nil, paused: settling == nil)) { timeline in
                canvas(hood, notebooks: notebooks, size: geometry.size, now: timeline.date)
            }
        }
        .frame(height: expandedView ? nil : 460)
        .frame(maxHeight: expandedView ? .infinity : nil)
        .background(
            RadialGradient(colors: [ReleaseAppearance.panel, ReleaseAppearance.tile], center: .center, startRadius: 20, endRadius: 520),
            in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card)
        )
        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
        .overlay(alignment: .bottomTrailing) {
            if zoom != 1 || offset != .zero || !moved.isEmpty {
                Button {
                    withAnimation(.calm(.easeOut(duration: 0.2), reduceMotion: reduceMotion)) { resetView() }
                    moved = [:]
                } label: {
                    Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
                        .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                        .background(ReleaseAppearance.panel, in: Circle())
                        .overlay(Circle().strokeBorder(ReleaseAppearance.border))
                }
                .buttonStyle(.plain).padding(ReleaseAppearance.Spacing.control)
                .grimoireTip("Fit graph")
                .accessibilityLabel("Fit the graph and put pages back")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Graph of \(hood.nodes.filter { !$0.isTag }.count) pages and \(hood.edges.count) links")
        .accessibilityChildren {
            ForEach(hood.nodes) { node in
                if node.isTag {
                    Button("\(node.title), tag on \(node.degree) pages") { search = node.tag ?? "" }
                } else {
                    Button("\(node.title), \(node.notebook), \(linkCount(node.degree))") { onOpen(node.address) }
                }
            }
        }
    }

    private func linkCount(_ count: Int) -> String { count == 1 ? "1 link" : "\(count) links" }

    private func notebookColor(_ notebook: String, in notebooks: [String]) -> Color {
        Self.palette[(notebooks.firstIndex(of: notebook) ?? 0) % Self.palette.count]
    }

    private func matches(_ node: GraphNeighborhood.Node) -> Bool {
        let words = search.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return false }
        let text = node.title + " " + node.notebook + " " + node.tags.joined(separator: " ")
        return words.allSatisfy { text.localizedCaseInsensitiveContains($0) }
    }

    private func spread(_ size: CGSize) -> CGFloat { max(40, min(size.width, size.height) / 2 - 48) * zoom }

    private func screen(_ point: ForceLayout.Point, size: CGSize) -> CGPoint {
        let radius = spread(size)
        return CGPoint(x: size.width / 2 + CGFloat(point.x) * radius + offset.width,
                       y: size.height / 2 + CGFloat(point.y) * radius + offset.height)
    }

    private func layoutPoint(_ point: CGPoint, size: CGSize) -> ForceLayout.Point {
        let radius = spread(size)
        return ForceLayout.Point(x: Double((point.x - size.width / 2 - offset.width) / radius),
                                 y: Double((point.y - size.height / 2 - offset.height) / radius))
    }

    /// Where each node is now: moved by hand, or on its way from the last layout to this one.
    private func currentPoints(_ hood: GraphNeighborhood, now: Date) -> [ForceLayout.Point] {
        guard laidOut == hood, positions.count == hood.nodes.count else { return [] }
        var t = 1.0
        if let start = settling { t = min(1, max(0, now.timeIntervalSince(start) / Self.settleTime)) }
        let eased = 1 - pow(1 - t, 3)
        return hood.nodes.enumerated().map { index, node in
            if let hand = moved[node.id] { return hand }
            let target = positions[index]
            guard eased < 1, let from = previous[node.id] ?? (node.depth == 0 ? nil : ForceLayout.Point(x: target.x * 0.3, y: target.y * 0.3))
            else { return target }
            return ForceLayout.Point(x: from.x + (target.x - from.x) * eased, y: from.y + (target.y - from.y) * eased)
        }
    }

    private func isCard(_ node: GraphNeighborhood.Node, count: Int) -> Bool {
        guard showCards, !node.isTag, images[node.address] != nil else { return false }
        return node.depth == 0 || node.id == selected || count <= 14 || zoom >= 1.6 || (node.depth == 1 && count <= 30)
    }

    private func cardSize(_ node: GraphNeighborhood.Node) -> CGSize {
        let grow = min(1.5, max(1, zoom * 0.85)) * (node.depth == 0 ? 1.3 : 1)
        return CGSize(width: 34 * grow, height: 46 * grow)
    }

    private func dotRadius(_ node: GraphNeighborhood.Node) -> CGFloat {
        if node.isTag { return 7 + min(6, CGFloat(node.degree)) }
        return node.depth == 0 ? 12 : 5 + min(7, CGFloat(node.degree) * 1.2)
    }

    /// The node's reach for taps and its label's offset: half the card's height, or the dot.
    private func reach(_ node: GraphNeighborhood.Node, count: Int) -> CGSize {
        if isCard(node, count: count) { let size = cardSize(node); return CGSize(width: size.width / 2, height: size.height / 2) }
        let radius = dotRadius(node)
        return CGSize(width: radius, height: radius)
    }

    private func hit(_ location: CGPoint, nodes: [GraphNeighborhood.Node], points: [CGPoint]) -> Int? {
        var best: (index: Int, distance: CGFloat)?
        for index in points.indices {
            let half = reach(nodes[index], count: nodes.count)
            let dx = max(0, abs(points[index].x - location.x) - half.width)
            let dy = max(0, abs(points[index].y - location.y) - half.height)
            let distance = hypot(dx, dy)
            if distance <= 14, distance < (best?.distance ?? .infinity) { best = (index, distance) }
        }
        return best?.index
    }

    private func canvas(_ hood: GraphNeighborhood, notebooks: [String], size: CGSize, now: Date) -> some View {
        let layout = currentPoints(hood, now: now)
        let ready = !layout.isEmpty
        let nodes = ready ? hood.nodes : []
        let points = layout.map { screen($0, size: size) }
        let drawn = self.scene(hood, nodes: nodes, points: points, notebooks: notebooks)
        return Canvas { context, _ in
            Self.render(drawn, in: &context)
        }
        .contentShape(Rectangle())
        .gesture(MagnificationGesture()
            .onChanged { value in zoom = min(4, max(0.5, settledZoom * value)) }
            .onEnded { _ in settledZoom = zoom })
        .simultaneousGesture(DragGesture(minimumDistance: 4)
            .onChanged { value in drag(value, nodes: nodes, points: points, size: size) }
            .onEnded { _ in
                if dragging != nil { Haptics.tap() }
                dragging = nil
                panning = false
                settledOffset = offset
            })
        .onTapGesture { location in
            if let index = hit(location, nodes: nodes, points: points) {
                selected = nodes[index].id == selected ? nil : nodes[index].id
                Haptics.selection()
            } else {
                selected = nil
            }
        }
        .overlay {
            if !ready {
                ProgressView()
            } else if hood.nodes.filter({ !$0.isTag }).count <= 1 {
                VStack(spacing: 6) {
                    Image(systemName: "point.3.connected.trianglepath.dotted").font(.grimoireSymbol(.title2)).foregroundStyle(ReleaseAppearance.inkMuted)
                    Text(scope == 0 ? "No linked pages yet" : "This page has no links yet").manuscriptText(.subheadline).fontWeight(.semibold)
                    Text("Add a link from the Links tab, or give pages the same tag.")
                        .manuscriptNote(.caption).multilineTextAlignment(.center)
                }
                .padding(ReleaseAppearance.Spacing.section).allowsHitTesting(false)
            }
        }
    }

    /// A drag that starts on a page moves the page; anywhere else it moves the whole graph.
    private func drag(_ value: DragGesture.Value, nodes: [GraphNeighborhood.Node], points: [CGPoint], size: CGSize) {
        if dragging == nil && !panning {
            if let index = hit(value.startLocation, nodes: nodes, points: points) {
                dragging = nodes[index].id
                selected = nodes[index].id
                Haptics.selection()
            } else {
                panning = true
            }
        }
        if let id = dragging {
            moved[id] = layoutPoint(value.location, size: size)
        } else {
            offset = CGSize(width: settledOffset.width + value.translation.width,
                            height: settledOffset.height + value.translation.height)
        }
    }

    // MARK: Scene

    /// Everything the drawing needs, worked out before the Canvas so its closure reads plain values.
    struct GraphScene {
        struct Item {
            var point: CGPoint
            var title: String
            var color: Color
            var radius: CGFloat
            var card: CGSize?
            var image: Image?
            var isTag: Bool
            var isCenter: Bool
            var ring: Bool
            var dim: Bool
            var label: Bool
        }
        struct Link {
            var from: CGPoint
            var to: CGPoint
            var colors: (Color, Color)
            var strong: Bool
            var dim: Bool
            var toTag: Bool
            var bend: CGFloat
        }
        var items: [Item] = []
        var links: [Link] = []
        var accent: Color = ReleaseAppearance.accent
    }

    private func scene(_ hood: GraphNeighborhood, nodes: [GraphNeighborhood.Node], points: [CGPoint], notebooks: [String]) -> GraphScene {
        var result = GraphScene()
        guard points.count == nodes.count else { return result }
        let selectedIndex = nodes.firstIndex { $0.id == selected }
        var related = Set<Int>()
        if let selectedIndex {
            related.insert(selectedIndex)
            for edge in hood.edges where edge.a == selectedIndex || edge.b == selectedIndex { related.insert(edge.a); related.insert(edge.b) }
        }
        let searching = !search.trimmingCharacters(in: .whitespaces).isEmpty
        let highlighted = Set(nodes.indices.filter { matches(nodes[$0]) })
        let focusing = selectedIndex != nil || searching
        let showAllLabels = nodes.count <= 18 || zoom >= 1.6
        let colors = nodes.map { node -> Color in
            if node.isTag { return Self.tagColor }
            return node.depth == 0 ? ReleaseAppearance.accent : notebookColor(node.notebook, in: notebooks)
        }
        for (number, edge) in hood.edges.enumerated() where edge.a < points.count && edge.b < points.count {
            let strong = selectedIndex != nil && related.contains(edge.a) && related.contains(edge.b)
            let lit = highlighted.contains(edge.a) || highlighted.contains(edge.b)
            result.links.append(GraphScene.Link(
                from: points[edge.a], to: points[edge.b], colors: (colors[edge.a], colors[edge.b]),
                strong: strong, dim: focusing && !strong && !lit, toTag: nodes[edge.b].isTag || nodes[edge.a].isTag,
                bend: number % 2 == 0 ? 0.12 : -0.12))
        }
        for (index, node) in nodes.enumerated() {
            let emphasized = related.contains(index) || highlighted.contains(index) || node.depth == 0
            let card = isCard(node, count: nodes.count) ? cardSize(node) : nil
            result.items.append(GraphScene.Item(
                point: points[index], title: node.title, color: colors[index], radius: dotRadius(node), card: card,
                image: card != nil ? images[node.address].map { Image(uiImage: $0) } : nil,
                isTag: node.isTag, isCenter: node.depth == 0,
                ring: index == selectedIndex || highlighted.contains(index),
                dim: focusing && !emphasized, label: showAllLabels || emphasized || card != nil))
        }
        return result
    }

    private static func render(_ scene: GraphScene, in context: inout GraphicsContext) {
        for link in scene.links { drawLink(link, accent: scene.accent, in: &context) }
        // Halo under the centre page.
        for item in scene.items where item.isCenter {
            let glow = (item.card.map { max($0.width, $0.height) } ?? item.radius * 2) * 1.4
            let rect = CGRect(x: item.point.x - glow, y: item.point.y - glow, width: glow * 2, height: glow * 2)
            context.fill(Path(ellipseIn: rect), with: .radialGradient(
                Gradient(colors: [scene.accent.opacity(0.28), scene.accent.opacity(0)]),
                center: item.point, startRadius: 0, endRadius: glow))
        }
        for item in scene.items { drawNode(item, accent: scene.accent, in: &context) }
        for item in scene.items where item.label { drawLabel(item, in: &context) }
    }

    private static func drawLink(_ link: GraphScene.Link, accent: Color, in context: inout GraphicsContext) {
        let mid = CGPoint(x: (link.from.x + link.to.x) / 2, y: (link.from.y + link.to.y) / 2)
        let dx = link.to.x - link.from.x, dy = link.to.y - link.from.y
        let control = CGPoint(x: mid.x - dy * link.bend, y: mid.y + dx * link.bend)
        var path = Path()
        path.move(to: link.from)
        path.addQuadCurve(to: link.to, control: control)
        let opacity = link.dim ? 0.12 : (link.strong ? 1 : 0.55)
        let shading: GraphicsContext.Shading = link.strong
            ? .color(accent)
            : .linearGradient(Gradient(colors: [link.colors.0.opacity(opacity), link.colors.1.opacity(opacity)]),
                              startPoint: link.from, endPoint: link.to)
        let style = StrokeStyle(lineWidth: link.strong ? 2.2 : (link.toTag ? 1 : 1.4), lineCap: .round,
                                dash: link.toTag ? [3, 4] : [])
        context.stroke(path, with: shading, style: style)
    }

    private static func drawNode(_ item: GraphScene.Item, accent: Color, in context: inout GraphicsContext) {
        let fade = item.dim ? 0.3 : 1.0
        if let size = item.card {
            let rect = CGRect(x: item.point.x - size.width / 2, y: item.point.y - size.height / 2, width: size.width, height: size.height)
            let shape = Path(roundedRect: rect, cornerRadius: ReleaseAppearance.Radius.small)
            var shadowed = context
            shadowed.addFilter(.shadow(color: .black.opacity(0.18 * fade), radius: 3, y: 1.5))
            shadowed.fill(shape, with: .color(ReleaseAppearance.paper.opacity(fade)))
            if let image = item.image {
                var inside = context
                inside.opacity = fade
                inside.clip(to: shape)
                inside.draw(image, in: rect.insetBy(dx: 1.5, dy: 1.5))
            }
            context.stroke(shape, with: .color(item.color.opacity(fade)), lineWidth: item.isCenter ? 2.5 : 1.6)
            if item.ring {
                context.stroke(Path(roundedRect: rect.insetBy(dx: -4, dy: -4), cornerRadius: ReleaseAppearance.Radius.control), with: .color(accent), lineWidth: 2)
            }
            return
        }
        let r = item.radius
        if item.isTag {
            var diamond = Path()
            diamond.move(to: CGPoint(x: item.point.x, y: item.point.y - r))
            diamond.addLine(to: CGPoint(x: item.point.x + r, y: item.point.y))
            diamond.addLine(to: CGPoint(x: item.point.x, y: item.point.y + r))
            diamond.addLine(to: CGPoint(x: item.point.x - r, y: item.point.y))
            diamond.closeSubpath()
            context.fill(diamond, with: .color(item.color.opacity(0.9 * fade)))
            context.stroke(diamond, with: .color(.white.opacity(0.8 * fade)), lineWidth: 1.2)
            if item.ring {
                let ring = CGRect(x: item.point.x - r - 5, y: item.point.y - r - 5, width: (r + 5) * 2, height: (r + 5) * 2)
                context.stroke(Path(ellipseIn: ring), with: .color(accent), lineWidth: 2)
            }
            return
        }
        let rect = CGRect(x: item.point.x - r, y: item.point.y - r, width: r * 2, height: r * 2)
        context.fill(Path(ellipseIn: rect), with: .radialGradient(
            Gradient(colors: [item.color.opacity(0.75 * fade), item.color.opacity(fade)]),
            center: CGPoint(x: item.point.x - r * 0.3, y: item.point.y - r * 0.3), startRadius: 0, endRadius: r * 1.4))
        context.stroke(Path(ellipseIn: rect), with: .color(.white.opacity(0.85 * fade)), lineWidth: 1.2)
        if item.ring {
            context.stroke(Path(ellipseIn: rect.insetBy(dx: -4, dy: -4)), with: .color(accent), lineWidth: 2)
        }
    }

    private static func drawLabel(_ item: GraphScene.Item, in context: inout GraphicsContext) {
        let caption = Font.manuscript(.caption)
        let font: Font = item.isCenter ? caption.bold() : (item.isTag ? caption.italic() : caption)
        let text = context.resolve(Text(item.title).font(font).foregroundColor(item.dim ? ReleaseAppearance.inkMuted : ReleaseAppearance.ink))
        let size = text.measure(in: CGSize(width: 150, height: 40))
        let below = (item.card?.height ?? item.radius * 2) / 2 + 5
        let box = CGRect(x: item.point.x - size.width / 2 - 6, y: item.point.y + below, width: size.width + 12, height: size.height + 4)
        context.fill(Path(roundedRect: box, cornerRadius: box.height / 2), with: .color(ReleaseAppearance.panel.opacity(item.dim ? 0.45 : 0.88)))
        context.draw(text, in: box.insetBy(dx: 6, dy: 2))
    }

    // MARK: Below the graph

    private func selectionCard(_ node: GraphNeighborhood.Node, in hood: GraphNeighborhood) -> some View {
        HStack(spacing: ReleaseAppearance.Spacing.panel) {
            if node.isTag {
                Image(systemName: "number").font(.grimoireSymbol(.title2)).foregroundStyle(Self.tagColor).frame(width: 44, height: 60)
            } else {
                Group {
                    if let image = images[node.address] {
                        Image(uiImage: image).resizable().scaledToFit()
                    } else {
                        Image(systemName: "doc.text").foregroundStyle(ReleaseAppearance.inkMuted)
                    }
                }
                .frame(width: 44, height: 60)
                .background(ReleaseAppearance.paper, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small).strokeBorder(ReleaseAppearance.border, lineWidth: 0.5))
                .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(node.title).manuscriptText(.subheadline).fontWeight(.semibold).lineLimit(1)
                Text(node.isTag ? (node.degree == 1 ? "On 1 page shown" : "On \(node.degree) pages shown")
                                : "\(node.notebook) · \(linkCount(node.degree))")
                    .manuscriptNote(.caption).lineLimit(1)
                if !node.isTag, !node.tags.isEmpty {
                    Text(node.tags.prefix(4).map { "#" + $0 }.joined(separator: "  ")).manuscriptNote(.caption).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if node.isTag {
                Button("Highlight") { search = node.tag ?? "" }.grimoireSecondaryButton()
            } else {
                if node.address != origin {
                    Button("Center") { focus = node.address == center ? nil : node.address; resetView() }
                        .grimoireSecondaryButton().grimoireTip("Show the links around this page")
                }
                if node.address != center {
                    Button("Open") { onOpen(node.address) }.grimoirePrimaryButton()
                }
            }
        }
        .padding(ReleaseAppearance.Spacing.panel)
        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
    }

    private func legend(_ notebooks: [String], hood: GraphNeighborhood) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if notebooks.count > 1 || hood.nodes.contains(where: \.isTag) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: ReleaseAppearance.Spacing.panel) {
                        ForEach(notebooks, id: \.self) { notebook in
                            HStack(spacing: 5) {
                                Circle().fill(notebookColor(notebook, in: notebooks)).frame(width: 8, height: 8)
                                Text(notebook).manuscriptText(.caption).lineLimit(1)
                            }
                        }
                        if hood.nodes.contains(where: \.isTag) {
                            HStack(spacing: 5) {
                                Rectangle().fill(Self.tagColor).frame(width: 7, height: 7).rotationEffect(.degrees(45))
                                Text("Tags").manuscriptText(.caption)
                            }
                        }
                    }
                }
            }
            Text(footer(hood)).manuscriptNote(.caption)
        }
    }

    private func footer(_ hood: GraphNeighborhood) -> String {
        let count = hood.nodes.filter { !$0.isTag }.count
        let pages = count == 1 ? "1 page" : "\(count) pages"
        let links = hood.edges.count == 1 ? "1 link" : "\(hood.edges.count) links"
        let hidden = hood.hidden > 0 ? " · \(hood.hidden) more not shown" : ""
        return "\(pages), \(links)\(hidden). Tap a page to see it; drag a page to move it; pinch and drag to look around."
    }
}
