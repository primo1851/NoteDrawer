import Foundation

struct PageAddress: Codable, Hashable, Identifiable {
    var notebookID: UUID
    var pageID: UUID
    var id: String { "\(notebookID)/\(pageID)" }
}
struct NotebookObjectLink: Codable, Equatable, Identifiable {
    var page: PageAddress
    var objectID: UUID
    var title: String
    var id: String { "\(page.id)/\(objectID)" }
}

struct NotebookObject: Identifiable, Equatable {
    let id: UUID
    let layerID: UUID
    let title: String
    var bounds: VectorBounds? = nil
}

extension DomainPage {
    func objects() -> [NotebookObject] {
        LayerTree.rows(layers).flatMap { row -> [NotebookObject] in
            let layer = row.layer
            var items = [NotebookObject(id: layer.id, layerID: layer.id, title: layer.name)]
            if layer.kind == .vectorInk, let ink = try? VectorInkArtwork.decode(layer.payload) {
                items += ink.strokes.enumerated().map { index, stroke in
                    NotebookObject(id: stroke.id, layerID: layer.id, title: "\(layer.name) · Stroke \(index + 1)",
                                   bounds: stroke.spatialBounds)
                }
            } else if layer.kind == .vector, let data = layer.payload,
                      let artwork = try? NativeSVGArtwork.decode(data) {
                items += artwork.shapes.enumerated().map { index, shape in
                    NotebookObject(id: shape.id, layerID: layer.id, title: "\(layer.name) · Path \(index + 1)",
                                   bounds: VectorBounds(shape.controlPoints, padding: shape.strokeWidth / 2))
                }
            }
            return items
        }
    }
}

struct KnowledgePage: Identifiable, Equatable {
    var address: PageAddress
    var notebook: String
    var title: String
    var tags: [String]
    var links: [PageAddress]
    var objectLinks: [NotebookObjectLink] = []
    var connections: Set<PageAddress> { Set(links + objectLinks.map(\.page)) }
    var id: String { address.id }
}
struct KnowledgeGraph {
    var pages: [KnowledgePage]
    init(_ docs: [DomainDocument]) {
        pages = docs.flatMap { doc in doc.pages.map { p in KnowledgePage(address:PageAddress(notebookID:doc.id,pageID:p.id),notebook:doc.title,title:p.name,tags:p.tags ?? [],links:p.links ?? [],objectLinks:p.objectLinks ?? []) } }
    }
    init(pages:[KnowledgePage]) { self.pages=pages }
    func resolve(_ address: PageAddress) -> KnowledgePage? { pages.first { $0.address == address } }
    func backlinks(_ address: PageAddress) -> [KnowledgePage] { pages.filter { $0.address != address && $0.connections.contains(address) } }
    func neighbors(_ address: PageAddress) -> [KnowledgePage] { let outgoing=resolve(address)?.connections ?? []; return pages.filter { $0.address != address && (outgoing.contains($0.address) || $0.connections.contains(address)) } }
    static func tags(_ raw: String) -> [String] {
        var seen=Set<String>()
        return raw.split(separator:",").map{String(String($0).trimmingCharacters(in:.whitespacesAndNewlines).prefix(80))}.filter{ !$0.isEmpty && seen.insert($0.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:Locale(identifier:"en_US_POSIX"))).inserted }.prefix(50).map{$0}
    }
}
extension DomainDocument {
    // An imported copy should point to its own pages for internal links.
    mutating func assignImportedIdentity(_ identity: UUID) {
        let old=id; id=identity
        for index in pages.indices {
            pages[index].links = pages[index].links?.map {
                $0.notebookID == old ? PageAddress(notebookID: identity, pageID: $0.pageID) : $0
            }
            pages[index].objectLinks = pages[index].objectLinks?.map { link in
                var updated = link
                if link.page.notebookID == old { updated.page.notebookID = identity }
                return updated
            }
        }
    }
}
struct ReusableAsset: Codable, Equatable, Identifiable {
    var id=UUID()
    var name: String
    var layer: DomainLayer
    var paperPreset: PaperPreset? = nil
    func instance() -> DomainLayer {
        func clone(_ layer: DomainLayer) -> DomainLayer {
            var l = layer
            l.id = UUID()
            l.detachAsset()
            l.children = l.children.map(clone)
            if l.kind == .vectorInk || l.kind == .vector { l.renewVectorIDs() }
            return l
        }
        return clone(layer)
    }

    func linkedInstance() throws -> DomainLayer {
        guard layer.kind != .group else { throw DomainError.invalid }
        var copy = instance()
        copy.assetID = id
        try updateInstance(&copy)
        return copy
    }

    func updateInstance(_ instance: inout DomainLayer) throws {
        guard instance.assetID == id, instance.kind == layer.kind, layer.kind != .group else {
            throw DomainError.invalid
        }
        var identities = instance.assetObjectIDs ?? [:]
        func instanceID(for masterID: UUID) -> UUID {
            if let existing = identities[masterID] { return existing }
            let new = UUID()
            identities[masterID] = new
            return new
        }
        var payload = layer.payload
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if layer.kind == .vectorInk, layer.payload != nil {
            var artwork = try VectorInkArtwork.decode(layer.payload)
            for index in artwork.strokes.indices {
                artwork.strokes[index].id = instanceID(for: artwork.strokes[index].id)
                artwork.strokes[index].spreadStrokeID = nil
            }
            payload = try encoder.encode(artwork)
        } else if layer.kind == .vector, let data = layer.payload {
            var artwork = try NativeSVGArtwork.decode(data)
            for index in artwork.shapes.indices {
                artwork.shapes[index].id = instanceID(for: artwork.shapes[index].id)
            }
            payload = try encoder.encode(artwork)
        }
        instance.assetObjectIDs = identities.isEmpty ? nil : identities
        instance.payload = payload
        instance.brushDefinition = layer.brushDefinition
        instance.vectorBrushProfile = layer.vectorBrushProfile
        instance.inkRGBA = layer.inkRGBA
        instance.brushSize = layer.brushSize
    }
}

struct PaperPreset: Codable, Equatable {
    let style: String?
    let spacing: Double?

    func applying(_ image: Data?, to page: inout DomainPage) {
        page.paperStyle = style
        page.paperSpacing = spacing
        page.paperBackground = image
    }
}

extension DomainLayer {
    mutating func detachAsset() {
        assetID = nil
        assetObjectIDs = nil
    }
}

extension DomainDocument {
    func updatesForLinkedAssets(_ assets: [ReusableAsset]) throws -> [DomainPage] {
        let byID = Dictionary(assets.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func update(_ layers: [DomainLayer]) throws -> [DomainLayer] {
            try layers.map { original in
                var layer = original
                layer.children = try update(layer.children)
                if let id = layer.assetID, let asset = byID[id] {
                    try asset.updateInstance(&layer)
                }
                return layer
            }
        }
        return try pages.compactMap { page in
            let updated = try update(page.layers)
            guard updated != page.layers else { return nil }
            var copy = page
            copy.layers = updated
            return copy
        }
    }
}
struct AssetLibrary {
    let file: URL
    init(file: URL) { self.file = file }
    init(notebooks: URL) { self.init(file: notebooks.appendingPathComponent("assets/library.json")) }
    func load() throws -> [ReusableAsset] {
        if !FileManager.default.fileExists(atPath:file.path) { return [] }
        return try JSONDecoder().decode([ReusableAsset].self,from:Data(contentsOf:file))
    }
    func save(_ assets:[ReusableAsset]) throws {
        guard assets.count <= 100 else {throw DomainError.invalid}
        let data=try JSONEncoder().encode(assets)
        guard data.count <= 100*1024*1024 else {throw DomainError.invalid}
        try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
        try data.write(to:file,options:.atomic)
    }
}

/// Why a saved link can or cannot be opened (GRI-902). Links keep their stable IDs in every
/// case, so a restored notebook or page makes the link work again without editing it.
enum LinkTargetState: Equatable {
    case available, removedPage, recentlyDeleted, missingNotebook

    static func of(_ target: PageAddress, library: Set<UUID>, trashed: Set<UUID>,
                   pages: (UUID) -> Set<UUID>?) -> LinkTargetState {
        if library.contains(target.notebookID) {
            guard let ids = pages(target.notebookID) else { return .missingNotebook }
            return ids.contains(target.pageID) ? .available : .removedPage
        }
        return trashed.contains(target.notebookID) ? .recentlyDeleted : .missingNotebook
    }

    var explanation: String {
        switch self {
        case .available: return "Available"
        case .removedPage: return "The page was removed from its notebook. Restoring an earlier version of that notebook brings it back."
        case .recentlyDeleted: return "The notebook is in Recently Deleted."
        case .missingNotebook: return "The notebook is not in this library. Importing it or its backup reconnects the link."
        }
    }
}
