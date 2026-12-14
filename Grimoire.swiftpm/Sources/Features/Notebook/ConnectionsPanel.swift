import SwiftUI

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
        otherPages = model.books.filter { $0 != model.document.id }.flatMap { id in
            model.snapshot(id).map { KnowledgeGraph([$0]).pages } ?? []
        }
        trashed = Set(((try? NotebookTrash(notebooks: model.root).titles()) ?? [:]).keys)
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
            };if category=="Links" { Section("Outgoing links") { if (page?.links ?? []).isEmpty {Text("No links yet").foregroundStyle(.secondary)};ForEach(page?.links ?? []) { target in outgoingRow(target) } }
            Section("Backlinks") { if graph.backlinks(address).isEmpty {Text("No backlinks").foregroundStyle(.secondary)};ForEach(graph.backlinks(address)){ node in Button("\(node.notebook) · \(node.title)"){open(node.address)} } }
            };if category=="Graph" {
                Section("Local knowledge graph") {
                    KnowledgeGraphView(center:graph.resolve(address)?.title ?? "Page",neighbors:graph.neighbors(address),onOpen:open)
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
            if category=="Links" { Section("Link to another page") { TextField("Find a page",text:$query);ForEach(candidates.prefix(80)){node in Button{edit{$0.links=($0.links ?? [])+[node.address]}}label:{Label("\(node.notebook) · \(node.title)",systemImage:"link.badge.plus")}};if candidates.isEmpty{Text("No matching pages").foregroundStyle(.secondary)} }
            };if !message.isEmpty {Text(message).foregroundStyle(.orange)}
        }.scrollContentBackground(.hidden)
        }.grimoireSheetSurface().navigationTitle("Connections").toolbar{Button("Done"){dismiss()}}.onAppear{category=requestedCategory.wrappedValue;tagText=(page?.tags ?? []).joined(separator:", ");reloadLibrary()} }
    }
}

private struct KnowledgeGraphView: View {
    let center:String
    let neighbors:[KnowledgePage]
    let onOpen:(PageAddress)->Void
    var body:some View {
        let nodes=Array(neighbors.prefix(10))
        return VStack { GeometryReader{g in
            let c=CGPoint(x:g.size.width/2,y:g.size.height/2)
            let radius=max(20,min(g.size.width,g.size.height)/2-42)
            ZStack {
                Path{path in for i in nodes.indices {let a=Double(i)*2*Double.pi/Double(max(1,nodes.count)) - Double.pi/2;path.move(to:c);path.addLine(to:CGPoint(x:c.x+radius*CGFloat(cos(a)),y:c.y+radius*CGFloat(sin(a))))}}.stroke(Color.secondary.opacity(0.6),lineWidth:1)
                Text(center).font(.caption.bold()).lineLimit(2).padding(8).background(ReleaseAppearance.selection,in:RoundedRectangle(cornerRadius:8)).frame(maxWidth:100).position(c)
                ForEach(Array(nodes.enumerated()),id:\.element.id){entry in
                    let a=Double(entry.offset)*2*Double.pi/Double(max(1,nodes.count)) - Double.pi/2
                    Button{onOpen(entry.element.address)}label:{Text(entry.element.title).font(.caption2).lineLimit(2).frame(minWidth: 74, maxWidth: 74, minHeight: 44)
                        .padding(.horizontal, 4).background(ReleaseAppearance.panel, in: Capsule())
                        .overlay(Capsule().strokeBorder(ReleaseAppearance.border))}.buttonStyle(.plain).position(x:c.x+radius*CGFloat(cos(a)),y:c.y+radius*CGFloat(sin(a)))
                }
            }
        }.frame(height: 300)
            .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: 12));if neighbors.count>10 {Text("Showing 10 of \(neighbors.count) connected pages").font(.caption)};if neighbors.isEmpty {Text("Add a link to start connecting pages.").font(.caption)} }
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
        if let source {VStack(alignment:.leading,spacing:8){Text("Save selected layer").font(.headline);Text(source.name).foregroundStyle(.secondary);TextField("Asset name",text:$assetName).textFieldStyle(.roundedBorder);Button("Save reusable copy"){let name=assetName.trimmingCharacters(in:.whitespacesAndNewlines);commit(assets+[ReusableAsset(name:name.isEmpty ? source.name:name,layer:source)])}.disabled(!available || source.kind == .group)}.padding(12).background(ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:10))}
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
            }.padding(10).background(ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:10))
        }}
        if !assets.contains(where: { $0.paperPreset == nil }){ContentUnavailableView("No saved assets",systemImage:"square.on.square")};if !message.isEmpty{Text(message).font(.caption)}
    }.padding(16)}.grimoireSheetSurface().navigationTitle("Reusable assets").toolbar{Button("Close"){dismiss()}}.onAppear{do{assets=try store.load();available=true}catch{message="Cannot read asset library. Existing data preserved."}}} }
}
