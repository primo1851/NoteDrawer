import Foundation

// Platform-independent contract for the next composition and persistence adapters.
struct DomainDocument: Codable, Equatable {
    /// Changing what a saved notebook holds? Add a notebook saved by the new format to
    /// Verification/Fixtures/Notebooks, with its expectations in notebookFormatFixturesTest (KAN-77).
    var schemaVersion = 2
    var id = UUID()
    var title = "Untitled notebook"
    var sections: [NotebookSection]?
    var setups: [ManuscriptSetup]?
    var defaultSetupID: UUID?
    /// Absent on earlier notebooks. New pages then inherit paper and use A4 portrait.
    var newPagePaper: PaperPreset?
    var newPageFormat: NotebookPageFormat?
    var coverImage: Data? = nil
    var coverAssetID: UUID? = nil
    var pages = [DomainPage()]
    var revision = 0
    var selectedPageID: UUID? = nil
    /// The page the ribbon bookmark lies across; nil when it hangs loose.
    var ribbonPageID: UUID? = nil
    /// PaperFinish raw value given to new pages; nil is Smooth.
    var paperFinish: String? = nil
    /// Independent of tint. Absent on older documents, which retain the original grain.
    var grainPercent: Int? = nil
    /// The reflowable book this notebook holds notes on (E6).
    var bookID: UUID? = nil
    /// The Library space the notebook is filed under (Work, Reading, Grimoire), kept in the
    /// notebook so backups and exports carry it (E10).
    var space: String? = nil
    /// Writing on the back of a leaf shows faintly through it (KAN-150); nil is off.
    var showsThrough: Bool? = nil
    func validate() throws {
        guard schemaVersion == 2, revision >= 0, coverAssetID == nil,
              (coverImage?.count ?? 0) <= 2_000_000,
              !pages.isEmpty, selectedPageID == nil || pages.contains(where: { $0.id == selectedPageID }) else { throw DomainError.invalid }
        if let spacing = newPagePaper?.spacing {
            guard spacing.isFinite, (4...144).contains(spacing) else { throw DomainError.invalid }
        }
        var ids: Set<UUID> = [id]
        let sectionIDs = Set((sections ?? []).map(\.id))
        let setupIDs = Set((setups ?? []).map(\.id))
        guard sectionIDs.count == (sections?.count ?? 0), setupIDs.count == (setups?.count ?? 0),
              defaultSetupID.map(setupIDs.contains) != false,
              setups?.allSatisfy(\.valid) != false else { throw DomainError.invalid }
        for page in pages {
            guard page.sectionID.map(sectionIDs.contains) != false else { throw DomainError.invalid }
            guard (page.attachments?.count ?? 0) <= PageAttachment.maxCount,
                  page.attachments?.allSatisfy(\.valid) != false else { throw DomainError.invalid }
            guard page.paperAsset == nil, (page.paperBackground?.count ?? 0) <= NotebookPaper.maxBytes else { throw DomainError.invalid }
            guard PageProperties.valid(page.properties), page.indexQuery?.valid != false else { throw DomainError.invalid }
            guard page.pdfAssetID == nil, ids.insert(page.id).inserted, page.width.isFinite, page.height.isFinite, page.width > 0, page.height > 0, page.printDPI == nil || page.rasterPixels != nil else { throw DomainError.invalid }
            try Self.validateLayers(page.layers, ids: &ids)
        }
    }
    private static func validateLayers(_ layers: [DomainLayer], ids: inout Set<UUID>) throws {
        for layer in layers {
            guard layer.textBox?.valid != false else { throw DomainError.invalid }
            guard ids.insert(layer.id).inserted, layer.opacity.isFinite, (0...1).contains(layer.opacity), (layer.kind == .group || layer.children.isEmpty), layer.vectorMask?.valid != false else { throw DomainError.invalid }
            try validateLayers(layer.children, ids: &ids)
        }
    }
}
enum DomainError: Error { case invalid, missing, stale }
enum DomainPageKind: String, Codable { case fixed, infinite }
enum DomainLayerKind: String, Codable { case raster, ink, vector, image, group, text, geometry, vectorInk }
struct DomainPage: Codable, Equatable, Identifiable {
    var id = UUID(); var name = "Page"; var kind = DomainPageKind.fixed
    var sectionID: UUID?
    var paperStyle: String? = nil
    var ruling: CalligraphyRuling? = nil
    var paperSpacing: Double? = nil
    var paperBackground: Data? = nil
    var bookmarked: Bool? = nil
    var referenceImage: Data? = nil
    var referenceOpacity: Double? = nil
    var tags: [String]? = nil
    /// PaperFinish raw value; nil is Smooth.
    var paperFinish: String? = nil
    /// Independent of tint. Absent on older documents, which retain the original grain.
    var grainPercent: Int? = nil
    /// 1 marks the page as a chapter in the table of contents, 2 as a section; nil is neither.
    var heading: Int? = nil
    /// Field values such as Book or Intent (E5), searchable and carried to the next templated page.
    var properties: [String: String]? = nil
    /// The template this page was made from, so it can update that template.
    var templateID: UUID? = nil
    /// Every template layer the page has received, so an update adds only what is new to the template
    /// and never brings back a part the person removed.
    var templateParts: [UUID]? = nil
    /// Makes this an index page: its list of matching pages is written into a generated text box.
    var indexQuery: PageIndexQuery? = nil
    /// Makes this a page of the swatch book (KAN-153), with an entry for each row that has ink.
    var swatches: [InkSwatch]? = nil
    /// Sticky notes and clipped photos lying on the page, bottom first.
    var attachments: [PageAttachment]? = nil
    var links: [PageAddress]? = nil
    var objectLinks: [NotebookObjectLink]? = nil
    var pdfBackground: Data? = nil
    /// Set when the PDF background is a scan of a paper page rather than a page of an imported PDF.
    var scan: PageScan? = nil
    // Internal package reference, hydrated before exposing a document.
    var pdfAssetID: UUID? = nil
    // Internal package reference to a shared paper image, hydrated before exposing a document.
    var paperAsset: String? = nil
    var width = 210.0 / 25.4 * 72; var height = 297.0 / 25.4 * 72
    var printDPI: Int? = 300
    var exportProfile: PageExportProfile? = nil
    var layers = [DomainLayer(name: "Paint", kind: .raster)]
    /// When the page was made (E11), for the moon calendar and the weekly review.
    var created: Date? = nil
}
struct LayerTransform: Codable, Equatable { var x = 0.0; var y = 0.0; var scale = 1.0; var rotation = 0.0 }
struct DomainLayer: Codable, Equatable, Identifiable {
    var id = UUID(); var name: String; var kind: DomainLayerKind
    var visible = true; var opacity = 1.0; var children: [DomainLayer] = []
    var payload: Data? = nil
    var brushSize: Double? = nil
    var blendMode: String? = nil
    var brushDefinition: Data? = nil
    var fromManuscriptSetup: Bool?
    var writingBrushLayer: Bool? = nil
    var vectorBrushProfile: VectorBrushProfile? = nil
    var inkRGBA: [Float]? = nil
    var transform: LayerTransform? = nil
    var alphaLocked: Bool? = nil
    var maskPNG: Data? = nil
    var vectorMask: VectorLayerMask? = nil
    var clippedToBelow: Bool? = nil
    var assetID: UUID? = nil
    var assetObjectIDs: [UUID: UUID]? = nil
    /// A text layer's box and style; nil keeps the original centred label.
    var textBox: TextBoxStyle? = nil
    /// The text with its placeholders, on text made from a template, so the page can become a template again.
    var templateText: String? = nil
    /// The template layer this one was made from, so the page can follow later template changes.
    var templateLayerID: UUID? = nil
    /// A quote's place in a reflowable book, so it opens there.
    var bookLink: BookLink? = nil
    /// The text box an index page writes its list into; it is rewritten whenever the index refreshes.
    var indexText: Bool? = nil
}
extension DomainCommand {
    /// Pages added by these commands, dated now where they have no date yet (E11).
    static func dating(_ commands: [DomainCommand], at now: Date = Date()) -> [DomainCommand] {
        commands.map { command in
            switch command {
            case .addPage(var page) where page.created == nil:
                page.created = now
                return .addPage(page)
            case .insertPage(var page, let after) where page.created == nil:
                page.created = now
                return .insertPage(page, after: after)
            default:
                return command
            }
        }
    }
}

enum DomainCommand {
    case restoreDocument(DomainDocument), removePage(UUID), movePage(UUID, Int), reorderPages(UUID, UUID), replacePage(DomainPage), renameDocument(String), selectPage(UUID), renamePage(UUID, String), addPage(DomainPage), insertPage(DomainPage, after: UUID), addLayer(UUID, DomainLayer), removeLayer(UUID, UUID)
    case setCover(Data?)
    case setRibbon(UUID?), setPaperFinish(String?)
    /// Moves several pages, in their current order, so the first lands at `to` (0 is the start;
    /// past the end is the end). Used to sort a notebook after the fact.
    case movePages([UUID], to: Int)
    /// Takes several pages out at once (moved to another notebook); at least one page stays.
    case removePages([UUID])
    /// One paper image for every page of the notebook; nil removes custom paper from all pages.
    case setNotebookPaper(Data?)
    /// Links the notebook to a reflowed book it is read beside (E8); nil unlinks it.
    case setBook(UUID?)
    /// Files the notebook under a Library space (E10); nil takes it out of any.
    case setSpace(String?)
    func apply(to document: inout DomainDocument) throws {
        switch self {
        case let .restoreDocument(snapshot):
            guard snapshot.id==document.id else{throw DomainError.invalid};let revision=document.revision;document=snapshot;document.revision=revision
        case let .removePage(id):
            guard document.pages.count > 1, let i = document.pages.firstIndex(where: {$0.id == id}) else { throw DomainError.invalid }
            document.pages.remove(at:i)
            if document.ribbonPageID == id { document.ribbonPageID = nil }
            if document.selectedPageID == id || document.selectedPageID == nil { document.selectedPageID = document.pages[min(i,document.pages.count-1)].id }
        case let .movePage(id, delta):
            guard let i = document.pages.firstIndex(where: {$0.id == id}) else { throw DomainError.missing }; let j = i + delta; guard document.pages.indices.contains(j) else { return }; document.selectedPageID = id; document.pages.swapAt(i,j)
        case let .movePages(ids, to):
            let moving = Set(ids)
            guard !moving.isEmpty, moving.allSatisfy({ id in document.pages.contains { $0.id == id } }) else { throw DomainError.missing }
            document.pages = PageOrder.moving(document.pages, ids: moving, to: to)
        case let .removePages(ids):
            let leaving = Set(ids)
            let kept = document.pages.filter { !leaving.contains($0.id) }
            guard !leaving.isEmpty, !kept.isEmpty, kept.count < document.pages.count else { throw DomainError.invalid }
            let firstGone = document.pages.firstIndex { leaving.contains($0.id) } ?? 0
            document.pages = kept
            if let ribbon = document.ribbonPageID, leaving.contains(ribbon) { document.ribbonPageID = nil }
            if document.selectedPageID.map(leaving.contains) ?? true {
                document.selectedPageID = kept[min(firstGone, kept.count - 1)].id
            }
        case let .reorderPages(from, to):
            document.pages = InterfaceLibrary.move(document.pages,from:from,to:to)
        case let .replacePage(page):
            guard let i = document.pages.firstIndex(where: {$0.id == page.id}) else { throw DomainError.missing }; document.pages[i] = page
        case let .renameDocument(name): document.title = name
        case let .setCover(image): document.coverImage = image
        case let .setRibbon(id):
            guard id.map({ page in document.pages.contains { $0.id == page } }) != false else { throw DomainError.missing }
            document.ribbonPageID = id
        case let .setPaperFinish(finish):
            // The whole notebook changes paper, and pages added later use it too.
            let stored = finish == PaperFinish.smooth.rawValue ? nil : finish
            document.paperFinish = stored
            for index in document.pages.indices {
                document.pages[index].paperFinish = stored
                document.pages[index].grainPercent = document.grainPercent
            }
        case let .setNotebookPaper(image):
            guard (image?.count ?? 0) <= NotebookPaper.maxBytes else { throw DomainError.invalid }
            // A scan is its own paper.
            for index in document.pages.indices where document.pages[index].scan == nil {
                document.pages[index].paperBackground = image
            }
        case let .setBook(id): document.bookID = id
        case let .setSpace(space):
            guard space.map({ !$0.isEmpty && $0.count <= 40 }) ?? true else { throw DomainError.invalid }
            document.space = space
        case let .selectPage(id): document.selectedPageID = id
        case let .renamePage(id, name):
            guard let i = document.pages.firstIndex(where: {$0.id == id}) else { throw DomainError.missing }; document.pages[i].name = name
        case let .addPage(page):
            var page = page
            if page.paperFinish == nil { page.paperFinish = document.paperFinish }
            if page.grainPercent == nil { page.grainPercent = document.grainPercent }
            document.pages.append(page)
        case let .insertPage(page, after):
            // Lands right after `after`; at the end when that page no longer exists.
            let i = document.pages.firstIndex { $0.id == after }.map { $0 + 1 } ?? document.pages.endIndex
            var page = page
            if page.paperFinish == nil { page.paperFinish = document.paperFinish }
            if page.grainPercent == nil { page.grainPercent = document.grainPercent }
            document.pages.insert(page, at: i)
        case let .addLayer(id, layer):
            guard let i = document.pages.firstIndex(where: {$0.id == id}) else { throw DomainError.missing }; document.pages[i].layers.append(layer)
        case let .removeLayer(id, layer):
            guard let i = document.pages.firstIndex(where: {$0.id == id}), LayerTree.siblings(&document.pages[i].layers,layer,{$0.remove(at:$1)}) else { throw DomainError.missing }
        }
    }
}
struct DomainHistory {
    private(set) var document: DomainDocument
    private var past: [DomainDocument] = []; private var future: [DomainDocument] = []
    init(document: DomainDocument) throws { try document.validate(); self.document = document }
    mutating func execute(_ commands: [DomainCommand]) throws {
        guard !commands.isEmpty else { return }
        var next = document
        for command in commands { try command.apply(to: &next) }
        guard !next.matches(document) else { return }
        next.revision += 1; try next.validate()
        if commands.allSatisfy({ if case .selectPage = $0 { return true }; return false }) { document = next; return }
        past.append(document); if past.count>60 {past.removeFirst(past.count-60)}; future.removeAll(); document = next
    }
    /// Forgets the state between the last two steps, so one undo reverts both (see `amend`).
    mutating func dropPreviousStep() { if !past.isEmpty { past.removeLast() } }
    var canUndo: Bool { !past.isEmpty }
    var canRedo: Bool { !future.isEmpty }
    mutating func undo() { guard var previous = past.popLast() else { return }; future.append(document); if let id=document.selectedPageID, previous.pages.contains(where:{$0.id==id}) {previous.selectedPageID=id}; previous.revision = document.revision + 1; document = previous }
    mutating func redo() { guard var next = future.popLast() else { return }; past.append(document); if let id=document.selectedPageID, next.pages.contains(where:{$0.id==id}) {next.selectedPageID=id}; next.revision = document.revision + 1; document = next }
}

// An empty basic drawing layer may be upgraded without changing its ID or artwork.
extension DomainPage {
    func brushTarget(preferred:UUID?) -> UUID? {
        guard let layer=LayerTree.find(layers,preferred),layer.kind == .raster,layer.brushDefinition == nil,layer.payload == nil || layer.payload == Data() || layer.payload == Data("[]".utf8) else{return nil}
        return layer.id
    }
}

/// Page order for sorting a notebook (moving several pages at once).
enum PageOrder {
    /// The pages with `ids` taken out, in their order, and put back so the first sits at `to`
    /// counted among the pages that stay (clamped to the ends).
    static func moving(_ pages: [DomainPage], ids: Set<UUID>, to: Int) -> [DomainPage] {
        let moving = pages.filter { ids.contains($0.id) }
        var rest = pages.filter { !ids.contains($0.id) }
        rest.insert(contentsOf: moving, at: min(max(0, to), rest.count))
        return rest
    }
}
