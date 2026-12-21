import SwiftUI
import UIKit

@MainActor struct ConnectionsPanel: View {
    @ObservedObject var model: WorkspaceModel
    let pageID: UUID
    let openPage: (PageAddress) -> Bool
    let onOpenObject: (NotebookObjectLink) -> Bool
    let onOpenSource: (BookLink) -> Void
    @State private var showLibraryGraph = false
    @State private var graphError: String?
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

    /// Notebooks read once for the graph's page pictures, so each closed notebook is loaded at most once.
    @State private var graphDocuments = GraphDocuments()
    final class GraphDocuments { var documents: [UUID: DomainDocument] = [:] }

    private func graphImage(_ target: PageAddress) -> UIImage? {
        let source: DomainPage?
        if target.notebookID == model.document.id {
            source = model.document.pages.first { $0.id == target.pageID }
        } else {
            if graphDocuments.documents[target.notebookID] == nil, let loaded = model.snapshot(target.notebookID) {
                graphDocuments.documents[target.notebookID] = loaded
            }
            source = graphDocuments.documents[target.notebookID]?.pages.first { $0.id == target.pageID }
        }
        return source.flatMap { PageThumbnailCache.image($0, maxDimension: 160) }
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
                Image(systemName: "doc.text").foregroundStyle(ReleaseAppearance.inkMuted)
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
        return VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
            Text(node?.title ?? "Unavailable page").manuscriptText(.headline).lineLimit(1)
            Text(node?.notebook ?? "").manuscriptNote(.caption).lineLimit(1)
            if let detail {
                Text(detail).manuscriptNote(.caption).lineLimit(2)
            }
        }
    }

    /// One linked page as a card: thumbnail, title and notebook; tap to open.
    private func pageCard(_ target: PageAddress, detail: String? = nil) -> some View {
        Button { open(target) } label: {
            HStack(spacing: ReleaseAppearance.Spacing.panel) {
                thumbnail(target)
                cardText(target, detail: detail)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.grimoireSymbol(.caption)).foregroundStyle(ReleaseAppearance.inkMuted)
            }
            .frame(minHeight: 64)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name(target))
    }

    private func sectionHeader(_ title: String, count: Int, symbol: String) -> some View {
        HStack(spacing: ReleaseAppearance.Spacing.control) {
            Image(systemName: symbol).foregroundStyle(ReleaseAppearance.gilt)
            Text(title).rubricHeading()
            Text("\(count)").monospacedDigit().manuscriptNote(.subheadline)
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
                    .manuscriptNote(.subheadline)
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
        .listRowBackground(ReleaseAppearance.panel)
        Section {
            if incoming.isEmpty {
                Text("Pages that link here will appear here.").manuscriptNote(.subheadline)
            }
            ForEach(incoming) { node in pageCard(node.address) }
        } header: {
            sectionHeader("Backlinks", count: incoming.count, symbol: "arrow.down.left")
        }
        .listRowBackground(ReleaseAppearance.panel)
        Section {
            if !UnlinkedMentions.searchable(page?.name ?? "") {
                Text("Name this page to find other pages that mention it.").manuscriptNote(.subheadline)
            } else if mentions.isEmpty {
                Text("No other page mentions “\(page?.name ?? "")” in typed text or recognized handwriting.")
                    .manuscriptNote(.subheadline)
            }
            ForEach(mentions) { mention in
                HStack(spacing: ReleaseAppearance.Spacing.control) {
                    pageCard(mention.address, detail: mention.snippet)
                    Button {
                        edit { $0.links = ($0.links ?? []) + [mention.address] }
                        mentions.removeAll { $0.id == mention.id }
                        Haptics.tap()
                    } label: {
                        Label("Link", systemImage: "link.badge.plus")
                    }
                    .grimoireSecondaryButton()
                    .accessibilityLabel("Link to " + mention.page)
                }
            }
        } header: {
            sectionHeader("Unlinked mentions", count: mentions.count, symbol: "text.quote")
        }
        .listRowBackground(ReleaseAppearance.panel)
        .onAppear(perform: loadMentions)
    }

    /// An outgoing link: opens when available; otherwise says why and offers the way back.
    private func outgoingRow(_ target: PageAddress) -> some View {
        let status = state(target)
        return HStack {
            if status == .available {
                Button(name(target)) { open(target) }
            } else {
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                    Text(name(target)).foregroundStyle(ReleaseAppearance.inkMuted)
                    Text(status.explanation).manuscriptNote(.caption)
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
                Image(systemName: "link.badge.minus").frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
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
        ManuscriptSection("Linked objects") {
            ForEach(page?.objectLinks ?? []) { link in
                HStack {
                    Button("\(name(link.page)) · \(link.title)") {
                        if onOpenObject(link) { dismiss() } else { message = model.status }
                    }
                    Spacer()
                    Button(role: .destructive) {
                        edit { $0.objectLinks = ($0.objectLinks ?? []).filter { $0.id != link.id } }
                    } label: {
                        Image(systemName: "link.badge.minus")
                            .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove object link")
                }
            }
            if (page?.objectLinks ?? []).isEmpty { Text("No object links").foregroundStyle(ReleaseAppearance.inkMuted) }
        }
        ManuscriptSection("Link to an object") {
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
                if matches.isEmpty { Text("No matching objects").foregroundStyle(ReleaseAppearance.inkMuted) }
            } else {
                TextField("Find a page", text: $query)
                ForEach(graph.pages.filter { query.isEmpty || "\($0.notebook) \($0.title)".localizedCaseInsensitiveContains(query) }.prefix(80)) { node in
                    Button("\(node.notebook) · \(node.title)") { query = ""; loadObjects(node.address) }
                }
            }
        }
    }

    private func openConnection(_ target: LocalConnections.Target) {
        switch target {
        case .page(let page):
            if page == address || openPage(page) { dismiss() }
            else { graphError = model.status }
        case .object(let link):
            if onOpenObject(link) { dismiss() }
            else { graphError = model.status }
        case .source(let link):
            // The reader checks book availability and preserves the original anchor.
            onOpenSource(link)
            dismiss()
        case .missing(let target):
            let status = state(target)
            if status == .available {
                if openPage(target) { dismiss() } else { graphError = model.status }
            } else {
                graphError = status.explanation
            }
        }
    }

    var body: some View {
        NavigationStack { VStack(spacing:0){Picker("Connections",selection:$category){ForEach(["Links","Objects","Tags","Graph"],id:\.self){Text($0)}}.pickerStyle(.segmented).padding(ReleaseAppearance.Spacing.panel);List {
            if category == "Objects" { objectsSection }
            if category=="Tags" { ManuscriptSection("Tags") { TextField("Tags separated by commas",text:$tagText);Button("Save tags"){edit{$0.tags=KnowledgeGraph.tags(tagText)};tagText=(page?.tags ?? []).joined(separator:", ")};Text((page?.tags ?? []).map{"#"+$0}.joined(separator:"  ")).foregroundStyle(ReleaseAppearance.inkMuted) }
            };if category=="Links" { linksSections
            };if category=="Graph" {
                Picker("Graph scope", selection: $showLibraryGraph) {
                    Text("Local map").tag(false)
                    Text("Library graph").tag(true)
                }.pickerStyle(.segmented)
                .listRowBackground(ReleaseAppearance.panel)
                if showLibraryGraph {
                    ManuscriptSection("Graph") {
                        KnowledgeGraphView(graph: graph, center: address, onOpen: open, pageImage: graphImage)
                    }
                } else if let page {
                    LocalConnectionsView(graph: graph, address: address, page: page, onOpen: openConnection)
                }
            }
            if category=="Links" { Section { TextField("Find a page",text:$query);ForEach(candidates.prefix(80)){node in Button{edit{$0.links=($0.links ?? [])+[node.address]};Haptics.tap()}label:{Label("\(node.notebook) · \(node.title)",systemImage:"link.badge.plus")}};if candidates.isEmpty{Text("No matching pages").foregroundStyle(ReleaseAppearance.inkMuted)} } header: { Text("Link to another page").rubricHeading() }.listRowBackground(ReleaseAppearance.panel)
            };if !message.isEmpty {Text(message).foregroundStyle(ReleaseAppearance.accent).listRowBackground(ReleaseAppearance.panel)}
        }.manuscriptList()
        .alert("Unable to open connection", isPresented: Binding(
            get: { graphError != nil }, set: { if !$0 { graphError = nil } }
        )) { Button("OK", role: .cancel) {} } message: { Text(graphError ?? "") }
        }.grimoireSheetSurface().navigationTitle("Connections").navigationBarTitleDisplayMode(.inline).tint(ReleaseAppearance.accent).toolbar{Button("Done"){dismiss()}}.onAppear{category=requestedCategory.wrappedValue;tagText=(page?.tags ?? []).joined(separator:", ");reloadLibrary()} }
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
        if let source {VStack(alignment:.leading,spacing:8){Text("Save selected layer").manuscriptText(.headline);Text(source.name).foregroundStyle(ReleaseAppearance.inkMuted);TextField("Asset name",text:$assetName).textFieldStyle(.roundedBorder);Button("Save reusable copy"){let name=assetName.trimmingCharacters(in:.whitespacesAndNewlines);commit(assets+[ReusableAsset(name:name.isEmpty ? source.name:name,layer:source)])}.disabled(!available || source.kind == .group)}.padding(ReleaseAppearance.Spacing.panel).background(ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.control))}
        TextField("Search assets",text:$query).textFieldStyle(.roundedBorder)
        LazyVGrid(columns:[GridItem(.adaptive(minimum:120,maximum:180),spacing:12)],spacing:12){ForEach(assets.filter{$0.paperPreset == nil && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query))}){asset in
            VStack(spacing:8){Button{insert(asset, linked: false)}label:{VStack{if let page=model.document.pages.first(where:{$0.id==pageID}){ReleaseLayerThumbnail(page:page,layer:asset.layer).scaleEffect(1.5).frame(height:80)};Text(asset.name).lineLimit(2).manuscriptText(.caption)}.frame(maxWidth:.infinity)}.buttonStyle(.plain)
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
            }.padding(ReleaseAppearance.Spacing.panel).background(ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.control))
        }}
        if !assets.contains(where: { $0.paperPreset == nil }){ContentUnavailableView("No saved assets",systemImage:"square.on.square")};if !message.isEmpty{Text(message).manuscriptText(.caption)}
    }.padding(ReleaseAppearance.Spacing.inset)}.manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink).tint(ReleaseAppearance.accent).grimoireSheetSurface().navigationTitle("Reusable assets").toolbar{Button("Done"){dismiss()}}.onAppear{do{assets=try store.load();available=true}catch{message="Couldn\u{2019}t open the asset library. Your files are safe; try again after restarting Grimoire."}}} }
}
