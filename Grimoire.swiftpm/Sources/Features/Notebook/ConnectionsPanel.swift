import SwiftUI
import UIKit

@MainActor struct ConnectionsPanel: View {
    @ObservedObject var model: WorkspaceModel
    let pageID: UUID
    let openPage: (PageAddress) -> Bool
    let onOpenObject: (NotebookObjectLink) -> Bool
    /// Tab shown when the panel opens: Links, Objects, Tags or Graph. A binding, so the
    /// sheet reads the caller's current choice rather than a value captured earlier.
    var requestedCategory: Binding<String> = .constant("Links")
    @Environment(\.dismiss) private var dismiss
    @State private var otherPages:[KnowledgePage]=[]
    @State private var tagText=""
    @State private var query=""
    @State private var message=""
    @State private var objectPage: PageAddress?
    @State private var objectCandidates: [NotebookObject] = []
    @State private var category="Links"
    @State private var trashed: Set<UUID> = []
    private var address:PageAddress { PageAddress(notebookID:model.document.id,pageID:pageID) }
    private var page:DomainPage? { model.document.pages.first{$0.id==pageID} }
    private var graph:KnowledgeGraph { KnowledgeGraph(pages:otherPages.filter{$0.address.notebookID != model.document.id}+KnowledgeGraph([model.document]).pages) }
    private var candidates:[KnowledgePage] { graph.pages.filter { $0.address != address && !(page?.links ?? []).contains($0.address) && (query.isEmpty || ($0.notebook+" "+$0.title+" "+$0.tags.joined(separator:" ")).localizedCaseInsensitiveContains(query)) } }
    private func edit(_ action:(inout DomainPage)->Void) { guard var p=page else{return};action(&p);model.execute([.replacePage(p)]) }
    private func open(_ target:PageAddress) { guard graph.resolve(target) != nil else { message="Target page is unavailable.";return };guard openPage(target) else{message=model.status;return};dismiss() }
    private func name(_ target:PageAddress)->String { graph.resolve(target).map{"\($0.notebook) · \($0.title)"} ?? "Unavailable page" }
    private func state(_ target: PageAddress) -> LinkTargetState {
        LinkTargetState.of(target, library: Set(model.books), trashed: trashed) { id in
            model.snapshot(id).map { Set($0.pages.map(\.id)) }
        }
    }
    private func reloadLibrary() {
        trashed = Set(((try? NotebookTrash(notebooks: model.root).titles()) ?? [:]).keys)
        let ids = model.books.filter { $0 != model.document.id }
        let open = ids.compactMap { model.openDocument($0) }.flatMap { KnowledgeGraph([$0]).pages }
        let closed = ids.filter { model.openDocument($0) == nil }.map { model.package($0) }
        otherPages = open
        // Other notebooks' titles and links are read off the main thread, without artwork.
        Task {
            let read = await Task.detached(priority: .userInitiated) { () -> [KnowledgePage] in
                closed.flatMap { (try? $0.knowledgePages()) ?? [] }
            }.value
            otherPages = open + read
        }
    }
    // MARK: Link cards

    @State private var thumbnails: [PageAddress: UIImage] = [:]
    @State private var mentions: [UnlinkedMention] = []
    @State private var mentionsLoaded = false

    private func domainPage(_ target: PageAddress) -> DomainPage? {
        if target.notebookID == model.document.id {
            return model.document.pages.first { $0.id == target.pageID }
        }
        return model.snapshot(target.notebookID)?.pages.first { $0.id == target.pageID }
    }

    private func loadThumbnail(_ target: PageAddress) {
        guard thumbnails[target] == nil, let source = domainPage(target),
              let image = PageThumbnailCache.image(source, maxDimension: 160) else { return }
        thumbnails[target] = image
    }

    private func thumbnail(_ target: PageAddress) -> some View {
        Group {
            if let image = thumbnails[target] {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                Image(systemName: "doc.text").foregroundStyle(.secondary)
            }
        }
        .frame(width: 44, height: 60)
        .background(ReleaseAppearance.paper, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small).strokeBorder(ReleaseAppearance.border, lineWidth: 0.5))
        .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
        .onAppear { loadThumbnail(target) }
        .accessibilityHidden(true)
    }

    private func cardText(_ target: PageAddress, detail: String?) -> some View {
        let node = graph.resolve(target)
        return VStack(alignment: .leading, spacing: 2) {
            Text(node?.title ?? "Unavailable page").font(.body.weight(.medium)).lineLimit(1)
            Text(node?.notebook ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            if let detail {
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }

    /// One linked page as a card: thumbnail, title and notebook; tap to open.
    private func pageCard(_ target: PageAddress, detail: String? = nil) -> some View {
        Button { open(target) } label: {
            HStack(spacing: 12) {
                thumbnail(target)
                cardText(target, detail: detail)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name(target))
    }

    private func sectionHeader(_ title: String, count: Int, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).foregroundStyle(ReleaseAppearance.accent)
            Text(title)
            Text("\(count)").monospacedDigit().foregroundStyle(.secondary)
        }
    }

    private func loadMentions() {
        guard !mentionsLoaded else { return }
        mentionsLoaded = true
        let title = page?.name ?? ""
        guard UnlinkedMentions.searchable(title) else { return }
        let root = model.root
        let current = model.document
        let others = model.books.filter { $0 != current.id }
        let target = address
        let linked = Set((page?.links ?? []) + graph.backlinks(address).map(\.address))
        Task {
            let found = await Task.detached(priority: .userInitiated) { () -> [UnlinkedMention] in
                let corpus = SearchCorpus.build(notebooks: root, current: current, others: others) { $0.handwritingFingerprint }
                return UnlinkedMentions.find(title: title, target: target, entries: corpus.entries, linked: linked)
            }.value
            mentions = found
        }
    }

    @ViewBuilder private var linksSections: some View {
        let outgoing = page?.links ?? []
        let incoming = graph.backlinks(address)
        Section {
            if outgoing.isEmpty {
                Text("Link this page to another one to jump between them. Find a page below.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(outgoing) { target in
                if state(target) == .available {
                    pageCard(target)
                        .swipeActions {
                            Button("Remove link", systemImage: "link.badge.minus", role: .destructive) {
                                edit { $0.links = ($0.links ?? []).filter { $0 != target } }
                            }
                        }
                        .contextMenu {
                            Button("Remove link", systemImage: "link.badge.minus", role: .destructive) {
                                edit { $0.links = ($0.links ?? []).filter { $0 != target } }
                            }
                        }
                } else {
                    outgoingRow(target)
                }
            }
        } header: {
            sectionHeader("Links", count: outgoing.count, symbol: "arrow.up.right")
        }
        Section {
            if incoming.isEmpty {
                Text("Pages that link here will appear here.").font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(incoming) { node in pageCard(node.address) }
        } header: {
            sectionHeader("Backlinks", count: incoming.count, symbol: "arrow.down.left")
        }
        Section {
            if !UnlinkedMentions.searchable(page?.name ?? "") {
                Text("Name this page to find other pages that mention it.").font(.subheadline).foregroundStyle(.secondary)
            } else if mentions.isEmpty {
                Text("No other page mentions “\(page?.name ?? "")” in typed text or recognized handwriting.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(mentions) { mention in
                HStack(spacing: 8) {
                    pageCard(mention.address, detail: mention.snippet)
                    Button {
                        edit { $0.links = ($0.links ?? []) + [mention.address] }
                        mentions.removeAll { $0.id == mention.id }
                        Haptics.tap()
                    } label: {
                        Label("Link", systemImage: "link.badge.plus").font(.subheadline)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Link to " + mention.page)
                }
            }
        } header: {
            sectionHeader("Unlinked mentions", count: mentions.count, symbol: "text.quote")
        }
        .onAppear(perform: loadMentions)
    }

    /// An outgoing link: opens when available; otherwise says why and offers the way back.
    private func outgoingRow(_ target: PageAddress) -> some View {
        let status = state(target)
        return HStack {
            if status == .available {
                Button(name(target)) { open(target) }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text(name(target)).foregroundStyle(.secondary)
                    Text(status.explanation).font(.caption).foregroundStyle(.secondary)
                    if status == .recentlyDeleted {
                        Button("Restore notebook", systemImage: "arrow.uturn.backward") {
                            model.restoreTrashedNotebook(target.notebookID)
                            reloadLibrary()
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            Spacer()
            Button(role: .destructive) { edit { $0.links = ($0.links ?? []).filter { $0 != target } } } label: {
                Image(systemName: "link.badge.minus").frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless).grimoireTip("Remove link")
        }
    }
    private func loadObjects(_ target: PageAddress) {
        let document = model.snapshot(target.notebookID)
        objectPage = target
        objectCandidates = document?.pages.first(where: { $0.id == target.pageID })?.objects() ?? []
    }

    @ViewBuilder private var objectsSection: some View {
        Section("Linked objects") {
            ForEach(page?.objectLinks ?? []) { link in
                HStack {
                    Button("\(name(link.page)) · \(link.title)") {
                        if onOpenObject(link) { dismiss() } else { message = model.status }
                    }
                    Spacer()
                    Button(role: .destructive) {
                        edit { $0.objectLinks = ($0.objectLinks ?? []).filter { $0.id != link.id } }
                    } label: { Image(systemName: "link.badge.minus") }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove object link")
                }
            }
            if (page?.objectLinks ?? []).isEmpty { Text("No object links").foregroundStyle(.secondary) }
        }
        Section("Link to an object") {
            if let target = objectPage {
                Button("Choose another page") { objectPage = nil; query = "" }
                TextField("Find an object", text: $query)
                let existing = Set((page?.objectLinks ?? []).map(\.id))
                let matches = objectCandidates.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) }
                ForEach(matches.prefix(150)) { object in
                    let link = NotebookObjectLink(page: target, objectID: object.id, title: object.title)
                    Button(object.title, systemImage: "link.badge.plus") {
                        edit { $0.objectLinks = ($0.objectLinks ?? []) + [link] }
                    }.disabled(existing.contains(link.id))
                }
                if matches.isEmpty { Text("No matching objects").foregroundStyle(.secondary) }
            } else {
                TextField("Find a page", text: $query)
                ForEach(graph.pages.filter { query.isEmpty || "\($0.notebook) \($0.title)".localizedCaseInsensitiveContains(query) }.prefix(80)) { node in
                    Button("\(node.notebook) · \(node.title)") { query = ""; loadObjects(node.address) }
                }
            }
        }
    }

    var body: some View {
        NavigationStack { VStack(spacing:0){Picker("Connections",selection:$category){ForEach(["Links","Objects","Tags","Graph"],id:\.self){Text($0)}}.pickerStyle(.segmented).padding(12);List {
            if category == "Objects" { objectsSection }
            if category=="Tags" { Section("Tags") { TextField("Tags separated by commas",text:$tagText);Button("Save tags"){edit{$0.tags=KnowledgeGraph.tags(tagText)};tagText=(page?.tags ?? []).joined(separator:", ")};Text((page?.tags ?? []).map{"#"+$0}.joined(separator:"  ")).foregroundStyle(.secondary) }
            };if category=="Links" { linksSections
            };if category=="Graph" {
                Section("Graph") {
                    KnowledgeGraphView(graph: graph, center: address, onOpen: open)
                }
                let outgoingObjects = page?.objectLinks ?? []
                let incomingObjects = graph.pages.flatMap { node in node.objectLinks.filter { $0.page == address } }
                let connectedObjects = outgoingObjects + incomingObjects
                if !connectedObjects.isEmpty {
                    Section("Object connections") {
                        let byID = Dictionary(connectedObjects.map { ($0.id, $0) },
                                              uniquingKeysWith: { first, _ in first })
                        ForEach(byID.values.sorted { ($0.title, $0.id) < ($1.title, $1.id) }) { link in
                            Button(link.title, systemImage: "link") {
                                if onOpenObject(link) { dismiss() } else { message = model.status }
                            }
                        }
                    }
                }
            }
            if category=="Links" { Section { TextField("Find a page",text:$query);ForEach(candidates.prefix(80)){node in Button{edit{$0.links=($0.links ?? [])+[node.address]};Haptics.tap()}label:{Label("\(node.notebook) · \(node.title)",systemImage:"link.badge.plus")}};if candidates.isEmpty{Text("No matching pages").foregroundStyle(.secondary)} } header: { Text("Link to another page") }
            };if !message.isEmpty {Text(message).foregroundStyle(.orange)}
        }.scrollContentBackground(.hidden)
        }.grimoireSheetSurface().navigationTitle("Connections").navigationBarTitleDisplayMode(.inline).tint(ReleaseAppearance.accent).toolbar{Button("Done"){dismiss()}}.onAppear{category=requestedCategory.wrappedValue;tagText=(page?.tags ?? []).joined(separator:", ");reloadLibrary()} }
    }
}

/// Pages as dots and links as lines, laid out so linked pages sit together. Shows the
/// page's direct links, two steps out, or every linked page in the library.
@MainActor private struct KnowledgeGraphView: View {
    let graph: KnowledgeGraph
    let center: PageAddress
    let onOpen: (PageAddress) -> Void
    @AppStorage("grimoire.graph.scope") private var scope = 1
    @State private var focus: PageAddress?
    @State private var search = ""
    @State private var selected: PageAddress?
    @State private var laidOut = GraphNeighborhood()
    @State private var positions: [ForceLayout.Point] = []
    @State private var zoom: CGFloat = 1
    @State private var settledZoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var settledOffset: CGSize = .zero

    private static let palette: [Color] = [
        Color(red: 0.36, green: 0.55, blue: 0.80), Color(red: 0.80, green: 0.47, blue: 0.33),
        Color(red: 0.42, green: 0.66, blue: 0.45), Color(red: 0.70, green: 0.45, blue: 0.72),
        Color(red: 0.78, green: 0.64, blue: 0.30), Color(red: 0.38, green: 0.66, blue: 0.70)
    ]

    private var origin: PageAddress { focus ?? center }
    private var neighborhood: GraphNeighborhood {
        GraphNeighborhood.around(origin, in: graph, depth: scope == 0 ? nil : scope, limit: scope == 0 ? 150 : 80)
    }

    var body: some View {
        let hood = neighborhood
        let notebooks = Array(Set(hood.nodes.map(\.notebook))).sorted()
        return VStack(alignment: .leading, spacing: 10) {
            Picker("Show", selection: $scope) {
                Text("Linked").tag(1)
                Text("Two steps").tag(2)
                Text("All pages").tag(0)
            }
            .pickerStyle(.segmented)
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Highlight pages", text: $search).textInputAutocapitalization(.never)
                if focus != nil {
                    Button("Back to this page") { focus = nil; selected = nil; resetView() }
                        .font(.caption).buttonStyle(.borderless)
                }
            }
            GeometryReader { geometry in
                canvas(hood, notebooks: notebooks, size: geometry.size)
            }
            .frame(height: 420)
            .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
            .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
            .overlay(alignment: .bottomTrailing) {
                if zoom != 1 || offset != .zero {
                    Button { withAnimation(.easeOut(duration: 0.2)) { resetView() } } label: {
                        Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
                            .frame(width: 36, height: 36).background(ReleaseAppearance.panel, in: Circle())
                    }
                    .buttonStyle(.plain).padding(8).grimoireTip("Fit graph")
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Graph of \(hood.nodes.count) pages and \(hood.edges.count) links")
            .accessibilityChildren {
                ForEach(hood.nodes) { node in
                    Button("\(node.title), \(node.notebook), \(linkCount(node.degree))") { onOpen(node.address) }
                }
            }
            if let node = hood.nodes.first(where: { $0.address == selected }) {
                selection(node)
            }
            legend(notebooks, hood: hood)
        }
        .task(id: hood) {
            let next = hood
            let pin = next.nodes.first?.depth == 0
            let points = await Task.detached(priority: .userInitiated) {
                ForceLayout.positions(count: next.nodes.count, edges: next.edges, pinFirst: pin)
            }.value
            guard !Task.isCancelled else { return }
            laidOut = next
            positions = points
        }
        .onChange(of: scope) { _, _ in selected = nil; resetView() }
    }

    private func resetView() { zoom = 1; settledZoom = 1; offset = .zero; settledOffset = .zero }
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

    private func screen(_ point: ForceLayout.Point, size: CGSize) -> CGPoint {
        let radius = max(40, min(size.width, size.height) / 2 - 40) * zoom
        return CGPoint(x: size.width / 2 + CGFloat(point.x) * radius + offset.width,
                       y: size.height / 2 + CGFloat(point.y) * radius + offset.height)
    }

    private func nodeRadius(_ node: GraphNeighborhood.Node) -> CGFloat {
        node.depth == 0 ? 11 : 5 + min(7, CGFloat(node.degree) * 1.2)
    }

    private func canvas(_ hood: GraphNeighborhood, notebooks: [String], size: CGSize) -> some View {
        // Draw only a layout that belongs to the pages shown; a new one is computed off the main thread.
        let ready = laidOut == hood && positions.count == hood.nodes.count
        let nodes = ready ? hood.nodes : []
        let points = ready ? positions.map { screen($0, size: size) } : []
        let selectedIndex = nodes.firstIndex { $0.address == selected }
        var neighbors = Set<Int>()
        if let selectedIndex {
            neighbors.insert(selectedIndex)
            for edge in hood.edges where edge.a == selectedIndex || edge.b == selectedIndex { neighbors.insert(edge.a); neighbors.insert(edge.b) }
        }
        let related = neighbors
        let searching = !search.trimmingCharacters(in: .whitespaces).isEmpty
        let highlighted = Set(nodes.indices.filter { matches(nodes[$0]) })
        let focusing = selectedIndex != nil || searching
        let showAllLabels = nodes.count <= 14 || zoom >= 1.6
        // Worked out here so the drawing closure only reads plain values.
        let fills = nodes.map { $0.depth == 0 ? ReleaseAppearance.accent : notebookColor($0.notebook, in: notebooks) }
        let radii = nodes.map { nodeRadius($0) }
        return Canvas { context, _ in
            for edge in hood.edges where edge.a < points.count && edge.b < points.count {
                var line = Path(); line.move(to: points[edge.a]); line.addLine(to: points[edge.b])
                let strong = related.contains(edge.a) && related.contains(edge.b) && selectedIndex != nil
                let dim = focusing && !strong
                context.stroke(line, with: .color(strong ? ReleaseAppearance.accent : Color.secondary.opacity(dim ? 0.15 : 0.45)),
                               lineWidth: strong ? 1.8 : 1)
            }
            for (index, node) in nodes.enumerated() {
                let radius = radii[index]
                let point = points[index]
                let rect = CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
                let emphasized = related.contains(index) || highlighted.contains(index) || node.depth == 0
                let dim = focusing && !emphasized
                context.fill(Path(ellipseIn: rect), with: .color(fills[index].opacity(dim ? 0.25 : 1)))
                if index == selectedIndex || highlighted.contains(index) {
                    context.stroke(Path(ellipseIn: rect.insetBy(dx: -3, dy: -3)), with: .color(ReleaseAppearance.accent), lineWidth: 2)
                }
                if showAllLabels || emphasized {
                    let label = Text(node.title).font(node.depth == 0 ? .caption.bold() : .caption2)
                        .foregroundColor(dim ? .secondary : .primary)
                    context.draw(label, at: CGPoint(x: point.x, y: point.y + radius + 8), anchor: .top)
                }
            }
        }
        .contentShape(Rectangle())
        .gesture(
            MagnificationGesture()
                .onChanged { value in zoom = min(4, max(0.5, settledZoom * value)) }
                .onEnded { _ in settledZoom = zoom }
                .simultaneously(with: DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        offset = CGSize(width: settledOffset.width + value.translation.width,
                                        height: settledOffset.height + value.translation.height)
                    }
                    .onEnded { _ in settledOffset = offset })
        )
        .onTapGesture { location in
            let hit = points.indices.min { lhs, rhs in
                hypot(points[lhs].x - location.x, points[lhs].y - location.y) < hypot(points[rhs].x - location.x, points[rhs].y - location.y)
            }
            if let hit, hypot(points[hit].x - location.x, points[hit].y - location.y) <= max(22, nodeRadius(nodes[hit]) + 8) {
                selected = nodes[hit].address == selected ? nil : nodes[hit].address
                Haptics.selection()
            } else {
                selected = nil
            }
        }
        .overlay {
            if !ready {
                ProgressView()
            } else if hood.nodes.count <= 1 {
                VStack(spacing: 6) {
                    Image(systemName: "point.3.connected.trianglepath.dotted").font(.title2).foregroundStyle(.secondary)
                    Text(scope == 0 ? "No linked pages yet" : "This page has no links yet").font(.subheadline.weight(.semibold))
                    Text("Add a link from the Links tab, or link a page that mentions this one.")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                }
                .padding(24).allowsHitTesting(false)
            }
        }
    }

    private func selection(_ node: GraphNeighborhood.Node) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(node.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("\(node.notebook) · \(linkCount(node.degree))").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if node.address != origin {
                Button("Center") { focus = node.address == center ? nil : node.address; resetView() }
                    .buttonStyle(.bordered).grimoireTip("Show the links around this page")
            }
            if node.address != center {
                Button("Open") { onOpen(node.address) }.grimoirePrimaryButton()
            }
        }
        .padding(10)
        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
    }

    private func legend(_ notebooks: [String], hood: GraphNeighborhood) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if notebooks.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(notebooks, id: \.self) { notebook in
                            HStack(spacing: 5) {
                                Circle().fill(notebookColor(notebook, in: notebooks)).frame(width: 8, height: 8)
                                Text(notebook).font(.caption).lineLimit(1)
                            }
                        }
                    }
                }
            }
            Text(footer(hood)).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func footer(_ hood: GraphNeighborhood) -> String {
        let pages = hood.nodes.count == 1 ? "1 page" : "\(hood.nodes.count) pages"
        let links = hood.edges.count == 1 ? "1 link" : "\(hood.edges.count) links"
        let hidden = hood.hidden > 0 ? " · \(hood.hidden) more not shown" : ""
        return "\(pages), \(links)\(hidden). Tap a page to see it; pinch and drag to move around."
    }
}

@MainActor struct ReusableAssetsPanel: View {
    @ObservedObject var model:WorkspaceModel
    let pageID:UUID
    let selected:UUID?
    let onInsert:(UUID)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var assets:[ReusableAsset]=[]
    @State private var assetName=""
    @State private var message=""
    @State private var available=false
    @State private var query=""
    private var store:AssetLibrary { AssetLibrary(notebooks: model.root) }
    private var source:DomainLayer? {model.document.pages.first{$0.id==pageID}.flatMap{LayerTree.find($0.layers,selected)}}
    private func commit(_ next: [ReusableAsset]) {
        do {
            try store.save(next)
            assets = next
            model.synchronizeAssets(next)
            message = "Saved"
        } catch { message = "Asset library save failed: \(error.localizedDescription)" }
    }

    private func insert(_ asset: ReusableAsset, linked: Bool) {
        do {
            let layer = linked ? try asset.linkedInstance() : asset.instance()
            model.execute([.addLayer(pageID, layer)])
            onInsert(layer.id)
            dismiss()
        } catch { message = "Could not insert this asset. \(error.localizedDescription)" }
    }
    var body:some View { NavigationStack{ScrollView{VStack(alignment:.leading,spacing:16){
        if let source {VStack(alignment:.leading,spacing:8){Text("Save selected layer").font(.headline);Text(source.name).foregroundStyle(.secondary);TextField("Asset name",text:$assetName).textFieldStyle(.roundedBorder);Button("Save reusable copy"){let name=assetName.trimmingCharacters(in:.whitespacesAndNewlines);commit(assets+[ReusableAsset(name:name.isEmpty ? source.name:name,layer:source)])}.disabled(!available || source.kind == .group)}.padding(12).background(ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.control))}
        TextField("Search assets",text:$query).textFieldStyle(.roundedBorder)
        LazyVGrid(columns:[GridItem(.adaptive(minimum:120,maximum:180),spacing:12)],spacing:12){ForEach(assets.filter{$0.paperPreset == nil && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query))}){asset in
            VStack(spacing:8){Button{insert(asset, linked: false)}label:{VStack{if let page=model.document.pages.first(where:{$0.id==pageID}){ReleaseLayerThumbnail(page:page,layer:asset.layer).scaleEffect(1.5).frame(height:80)};Text(asset.name).lineLimit(2).font(.caption)}.frame(maxWidth:.infinity)}.buttonStyle(.plain)
                Menu {
                    Button("Insert linked", systemImage: "link") { insert(asset, linked: true) }
                        .disabled(asset.layer.kind == .group)
                    Button("Insert independent copy", systemImage: "plus.square.on.square") { insert(asset, linked: false) }
                    if let source, source.assetID == nil, source.kind == asset.layer.kind, source.kind != .group {
                        Button("Update master from selected layer", systemImage: "arrow.triangle.2.circlepath") {
                            commit(assets.map { item in
                                item.id == asset.id ? ReusableAsset(id: item.id, name: item.name, layer: source) : item
                            })
                        }
                    }
                    Button("Delete asset",role:.destructive){commit(assets.filter{$0.id != asset.id})}
                } label: {Image(systemName:"ellipsis").frame(maxWidth:.infinity,alignment:.trailing)}.grimoireTip("Asset actions")
            }.padding(10).background(ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.control))
        }}
        if !assets.contains(where: { $0.paperPreset == nil }){ContentUnavailableView("No saved assets",systemImage:"square.on.square")};if !message.isEmpty{Text(message).font(.caption)}
    }.padding(16)}.grimoireSheetSurface().navigationTitle("Reusable assets").toolbar{Button("Close"){dismiss()}}.onAppear{do{assets=try store.load();available=true}catch{message="Cannot read asset library. Existing data preserved."}}} }
}
