import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import UniformTypeIdentifiers

@MainActor final class WorkspaceModel: ObservableObject {
    @Published private(set) var history: DomainHistory
    @Published private(set) var tabs=NotebookTabs()
    @Published private(set) var tabTitles:[UUID:String]=[:]
    @Published var status="Ready"
    let root=FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("GrimoireV2")
    @Published var books:[UUID]=[]
    private var sessions:[UUID:DomainHistory]=[:]
    private var savedRevision:Int?=nil
    private let writer=BackgroundSave()
    var document:DomainDocument{history.document}
    /// True while another window edits this notebook: this one shows its changes and saves nothing.
    @Published private(set) var following = false
    private var ownership: NotebookOwnership { NotebookOwnership.shared }
    init(){
        PortableBackup.removeAbandonedStages(notebooks: root)
        var initial=DomainDocument();initial.pages[0].layers=[.vectorInk()];history=try! DomainHistory(document:initial);refresh()
        if let data=UserDefaults.standard.data(forKey:"grimoire.v2.tabs"),let saved=try? JSONDecoder().decode(NotebookTabs.self,from:data){tabs=saved}
        tabs.reconcile(available:Set(books))
        let last=UserDefaults.standard.string(forKey:"grimoire.v2.last").flatMap(UUID.init(uuidString:))
        let known=([last].compactMap{$0}+tabs.ids+books).filter{books.contains($0)}
        // A new window prefers a notebook no other window is editing.
        let free=known.filter{!NotebookOwnership.shared.isEditedElsewhere($0,by:self)}
        let candidates=free+known.filter{!free.contains($0)}
        if let first=candidates.first,let other=NotebookOwnership.shared.owner(of:first,besides:self),let h=try? DomainHistory(document:other.document){
            history=h;savedRevision=h.document.revision;following=true
            if !tabs.open(first){tabs=NotebookTabs();tabs.open(first)}
            status="Following another window"
        } else if let resumed=candidates.lazy.compactMap({try? self.package($0).resumeAfterInterruption()}).first,let h=try? DomainHistory(document:resumed.document){
            let loaded=resumed.document
            history=h;savedRevision=loaded.revision
            if !tabs.open(loaded.id){tabs=NotebookTabs();tabs.open(loaded.id)}
            status=resumed.recovered ? "Recovered completed revision \(loaded.revision)" : "Opened"
        } else {tabs=NotebookTabs();tabs.open(document.id);save()}
        for id in tabs.ids {tabTitles[id] = id==document.id ? document.title : title(id)}
        storeTabs()
        NotebookOwnership.shared.register(self)
        if !following { NotebookOwnership.shared.claim(document.id, for: self) }
        synchronizeAssets()
    }
    /// Another window took this notebook over: save, then follow its changes.
    func becomeFollower() {
        _ = save()
        following = true
        status = "Following another window"
    }
    /// The editing window's latest notebook, shown here without saving.
    func follow(_ latest: DomainDocument) {
        guard following, latest.id == document.id else { return }
        var shown = latest
        // Each window keeps the page it is showing.
        if let mine = document.selectedPageID, shown.pages.contains(where: { $0.id == mine }) { shown.selectedPageID = mine }
        guard shown != document, let h = try? DomainHistory(document: shown) else { return }
        history = h
        savedRevision = latest.revision
    }
    /// Takes over editing from the other window.
    func editHere() {
        guard following else { return }
        if let other = ownership.owner(of: document.id, besides: self), other.document.revision >= document.revision,
           let h = try? DomainHistory(document: other.document) {
            history = h
        }
        ownership.claim(document.id, for: self)
        following = false
        savedRevision = document.revision
        status = "Editing here"
    }
    private func published() { ownership.publish(document, from: self) }
    private func refuseWhileFollowing() -> Bool {
        if following { status = "This notebook is being edited in another window. Tap Edit here to edit it in this one." }
        return following
    }
    func package(_ id:UUID)->DomainPackage{DomainPackage(root:root.appendingPathComponent(id.uuidString+".grimoire"))}
    func refresh(){books=((try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil)) ?? []).compactMap{UUID(uuidString:$0.deletingPathExtension().lastPathComponent)}}
    private func storeTabs(){let defaults=UserDefaults.standard;let recent=defaults.stringArray(forKey:"grimoire.gallery.recentIDs") ?? [];defaults.set(InterfaceLibrary.recent(recent,opened:document.id.uuidString),forKey:"grimoire.gallery.recentIDs");if let bytes=try? JSONEncoder().encode(tabs){UserDefaults.standard.set(bytes,forKey:"grimoire.v2.tabs")};UserDefaults.standard.set(document.id.uuidString,forKey:"grimoire.v2.last")}
    @discardableResult func save()->Bool {
        if following || savedRevision == document.revision{return true}
        do{try writer.flush(document,to:package(document.id));savedRevision=document.revision;tabTitles[document.id]=document.title;refresh();storeTabs();status="Saved · \(document.revision)";return true}catch{status="Save failed: \(error.localizedDescription)";return false}
    }
    func scheduleSave(){
        guard !following, savedRevision != document.revision else{return}
        let snapshot=document
        status="Saving…"
        tabTitles[snapshot.id]=snapshot.title
        writer.submit(snapshot,to:package(snapshot.id)){[weak self] id,revision,result in
            Task { @MainActor [weak self] in
                guard let self,self.document.id==id,revision <= self.document.revision else{return}
                switch result {
                case .success:
                    if revision > (self.savedRevision ?? -1){self.savedRevision=revision}
                    if self.savedRevision==self.document.revision {self.status="Saved"}
                case .failure(let error):
                    if revision==self.document.revision && self.savedRevision != revision {self.status="Save failed: \(error.localizedDescription)"}
                }
            }
        }
    }
    func execute(_ commands:[DomainCommand]){
        if commands.allSatisfy({ if case .selectPage = $0 { return true }; return false }) && following {
            // Turning pages in a following window is allowed; it is not saved.
            do { try history.execute(commands) } catch { status = error.localizedDescription }; return
        }
        guard !refuseWhileFollowing() else { return }
        do{try history.execute(commands);scheduleSave();published()}catch{status=error.localizedDescription}
    }
    /// Like execute, but folded into the previous undo step.
    func amend(_ commands:[DomainCommand]){guard !refuseWhileFollowing() else{return};do{try history.amend(commands);scheduleSave();published()}catch{status=error.localizedDescription}}
    /// Linked assets this notebook uses that the asset library no longer holds (GRI-903).
    @Published private(set) var missingAssets: Set<UUID> = []
    func synchronizeAssets(_ assets: [ReusableAsset]? = nil) {
        guard document.pages.contains(where: { page in
            LayerTree.rows(page.layers).contains { $0.layer.assetID != nil }
        }) else { missingAssets = []; return }
        do {
            let masters = try assets ?? AssetLibrary(notebooks: root).load()
            missingAssets = document.missingLinkedAssets(in: masters)
            let updates = try document.updatesForLinkedAssets(masters)
            if !updates.isEmpty { execute(updates.map { .replacePage($0) }) }
        } catch {
            status = "Could not update linked assets. \(error.localizedDescription)"
        }
    }
    /// Puts a missing master back in the library, rebuilt from one of its linked layers.
    func restoreMissingAsset(from layer: DomainLayer) {
        let store = AssetLibrary(notebooks: root)
        do {
            var assets = try store.load()
            let asset = try ReusableAsset.recovered(from: layer)
            guard !assets.contains(where: { $0.id == asset.id }) else { synchronizeAssets(assets); return }
            guard assets.count < 100 else { status = "The asset library is full (100 assets). Delete one, then try again."; return }
            assets.append(asset)
            try store.save(assets)
            synchronizeAssets(assets)
            status = "Restored \"\(asset.name)\" to the asset library."
        } catch {
            status = "Could not restore the asset. \(error.localizedDescription)"
        }
    }
    func undo(){guard !refuseWhileFollowing() else{return};history.undo();scheduleSave();published()}
    func redo(){guard !refuseWhileFollowing() else{return};history.redo();scheduleSave();published()}
    func cleanStorage(){
        guard save() else{return}
        do {let count=try package(document.id).removeOrphanPageFiles();status="Removed \(count) unreferenced page files. Saved revisions preserved."}catch{status="Cleanup stopped: \(error.localizedDescription)"}
    }
    private func activate(_ h:DomainHistory){
        ownership.release(document.id, by: self)
        if following { sessions.removeValue(forKey: document.id) } else { sessions[document.id]=history }
        history=h;sessions.removeValue(forKey:document.id)
        following = ownership.isEditedElsewhere(document.id, by: self)
        if !following { ownership.claim(document.id, for: self) }
        savedRevision=document.revision;tabTitles[document.id]=document.title;storeTabs();status=following ? "Following another window" : "Opened"
        synchronizeAssets()
    }
    /// Runs before the open notebook changes, so the view can save where the writer left it.
    var willSwitchNotebook: (() -> Void)?
    @discardableResult func open(_ id:UUID)->Bool {
        guard id != document.id else{return true}
        willSwitchNotebook?()
        guard save() else{return false}
        var next=tabs;guard next.open(id) else{status="Close a notebook tab before opening another (six open tabs maximum).";return false}
        do{
            let h:DomainHistory
            if let other=ownership.owner(of:id,besides:self){h=try DomainHistory(document:other.document)}
            else if let cached=sessions[id],(try? package(id).load().revision).map({ $0 <= cached.document.revision }) ?? true{h=cached}
            else{h=try DomainHistory(document:package(id).resumeAfterInterruption().document)}
            tabs=next;activate(h);return true
        }catch{status="Open failed; original preserved";return false}
    }
    func close(_ id:UUID){
        var next=tabs;guard let target=next.close(id,active:document.id) else{return}
        if target != document.id {guard open(target) else{return}}
        tabs=next;sessions.removeValue(forKey:id);tabTitles.removeValue(forKey:id);storeTabs()
    }
    @discardableResult private func insert(_ doc:DomainDocument)->Bool {
        guard save() else{return false}
        var next=tabs;guard next.open(doc.id) else{status="Close a notebook tab before creating or importing another.";return false}
        do{let h=try DomainHistory(document:doc);try package(doc.id).save(doc);tabs=next;activate(h);refresh();return true}catch{status="Notebook creation failed: \(error.localizedDescription)";return false}
    }
    @discardableResult func makeValidationNotebook(brush: NativeBrush?) -> Bool {
        do { return insert(try ReleaseValidation.fixture(brush: brush)) }
        catch { status = "Could not create the test notebook. \(error.localizedDescription)"; return false }
    }

    /// A notebook for notes on a reflowable book, opening on its book card.
    @discardableResult func newReadingNotebook(title: String, bookID: UUID, firstPage: DomainPage) -> Bool {
        willSwitchNotebook?()
        var doc = DomainDocument()
        doc.title = String(title.prefix(200))
        doc.bookID = bookID
        doc.pages = [firstPage]
        doc.selectedPageID = firstPage.id
        return insert(doc)
    }

    @discardableResult func newBook(title: String = "", paper: String? = nil, cover: Data? = nil) -> Bool {
        willSwitchNotebook?()
        var doc = DomainDocument()
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { doc.title = name }
        doc.coverImage = cover
        doc.pages[0].paperStyle = paper
        doc.pages[0].layers = [.vectorInk()]
        return insert(doc)
    }
    @discardableResult func recoverCopy(_ id:UUID)->Bool {
        do {var copy=try package(id).recover(id:id);copy.assignImportedIdentity(UUID());copy.revision=0;copy.title += " (recovered)";return insert(copy)}catch{status="No recoverable revision: \(error.localizedDescription)";return false}
    }
    /// Writes an independent copy into the Library without opening it; returns the copy's id.
    @discardableResult func duplicateNotebook(_ id: UUID) -> UUID? {
        guard save() else { return nil }
        writer.waitUntilIdle()
        guard let source = snapshot(id) else { status = "Could not read the notebook to duplicate."; return nil }
        let name = NotebookNaming.copyTitle(source.title, existing: books.map { title($0) })
        let copy = source.independentCopy(title: name)
        do {
            try package(copy.id).save(copy)
            refresh()
            status = "Duplicated as \(name)"
            return copy.id
        } catch {
            status = "Could not duplicate the notebook. \(error.localizedDescription)"
            return nil
        }
    }
    /// Renames any notebook in the Library, open or not, keeping its saved revisions.
    @discardableResult func renameNotebook(_ id: UUID, to proposed: String) -> Bool {
        guard let current = snapshot(id) else { return false }
        guard let name = NotebookNaming.rename(proposed, current: current.title) else { return true }
        if id == document.id {
            execute([.renameDocument(name)])
            tabTitles[id] = name
            return true
        }
        do {
            if var cached = sessions[id] {
                try cached.execute([.renameDocument(name)])
                try package(id).save(cached.document)
                sessions[id] = cached
            } else {
                try package(id).save(current.renamed(to: name))
            }
            tabTitles[id] = name
            status = "Renamed to \(name)"
            return true
        } catch {
            status = "Could not rename the notebook. \(error.localizedDescription)"
            return false
        }
    }
    func trashNotebook(_ id: UUID) {
        guard books.contains(id), save() else { return }
        if document.id == id {
            if let replacement = tabs.ids.first(where: { $0 != id }) ?? books.first(where: { $0 != id }) {
                guard open(replacement) else { return }
            } else {
                guard newBook() else { return }
            }
        }
        writer.waitUntilIdle()
        do {
            try NotebookTrash(notebooks: root).moveToTrash(id)
            sessions.removeValue(forKey: id)
            tabTitles.removeValue(forKey: id)
            refresh()
            tabs.reconcile(available: Set(books))
            storeTabs()
            status = "Moved to Recently Deleted"
        } catch { status = error.localizedDescription }
    }

    func restoreTrashedNotebook(_ id: UUID) {
        do {
            try NotebookTrash(notebooks: root).restore(id)
            refresh()
            status = "Notebook restored"
        } catch { status = error.localizedDescription }
    }

    func title(_ id:UUID)->String{tabTitles[id] ?? openDocument(id)?.title ?? (try? package(id).summary().title) ?? id.uuidString}
    /// A notebook already in memory (the current one or an open tab), without touching disk.
    func openDocument(_ id: UUID) -> DomainDocument? {
        if id == document.id { return document }
        return sessions[id]?.document
    }
    func snapshot(_ id: UUID) -> DomainDocument? {
        if id == document.id { return document }
        return sessions[id]?.document ?? (try? package(id).load())
    }
    func importPDF(_ data:Data,title:String){do{let doc=try PDFNotebook.make(data:data,title:title);insert(doc)}catch{status="PDF import failed: \(error.localizedDescription)"}}
    func importData(_ data:Data){do{var doc:DomainDocument;if let envelope=try? JSONDecoder().decode(Envelope.self,from:data){_ = try envelope.decode();doc=try JSONDecoder().decode(LegacyNotebookPayload.self,from:envelope.payload).migrate()}else{doc=try JSONDecoder().decode(DomainDocument.self,from:data)};doc.assignImportedIdentity(UUID());doc.revision=0;doc.title += " (imported)";insert(doc)}catch{status="Import rejected: \(error.localizedDescription)"}}
}
// The noninteractive reference view is the exact coordinate space of the canvas overlay.
// UIKit conversion avoids safe-area, split-screen, scroll and canvas zoom offsets.
private final class PencilMenuCoordinates {
    weak var view:UIView?
    @MainActor func local(_ windowPoint:CGPoint?)->CGPoint? {
        guard let windowPoint,let view,let window=view.window else{return nil}
        return view.convert(windowPoint,from:window)
    }
}
private struct PencilMenuReference:UIViewRepresentable {
    let coordinates:PencilMenuCoordinates
    func makeUIView(context:Context)->UIView {let view=UIView();view.isUserInteractionEnabled=false;view.backgroundColor = .clear;coordinates.view=view;return view}
    func updateUIView(_ uiView:UIView,context:Context){coordinates.view=uiView}
}
private struct WorkspaceFloatingPanel<Content: View>: View {
    let size: CGSize
    let opacity: Double
    let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14)
        content
            .frame(width: size.width, height: size.height)
            .background(ReleaseAppearance.panel.opacity(opacity))
            .clipShape(shape)
            .contentShape(Rectangle())
            .overlay(shape.strokeBorder(ReleaseAppearance.border).allowsHitTesting(false))
            .shadow(color: .black.opacity(0.15), radius: 12, y: 5)
    }
}

struct DomainWorkspace: View {
    private struct RecognitionRequest: Equatable {
        let id = UUID()
        let notebookID: UUID
        let pageID: UUID
    }

    @StateObject private var model=WorkspaceModel()
    /// The notebook this window was opened for (Open in new window), if any.
    private let requestedNotebook: UUID?
    init(requestedNotebook: UUID? = nil) { self.requestedNotebook = requestedNotebook }
    @Environment(\.openWindow) private var openWindow
    @Environment(\.supportsMultipleWindows) private var supportsMultipleWindows
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var notebookTools=false
    @State private var spreadMode=false
    @State private var spreadInk = false
    @State private var eraseSpreadInk = false
    @State private var spreadTurnDirection: Double = 0
    @AppStorage("grimoire.spread.animate") private var animateSpread = false
    @State private var precisionMode = false
    @State private var precisionTool: PrecisionTool = .quickShape
    @State private var precisionSnap = false
    @State private var precisionAnchor: LassoPoint?
    @State private var settingPrecisionAnchor = false
    @State private var precisionMeasurement = ""
    @State private var writingMode=false
    @State private var writingX=0.25
    @State private var writingY=0.15
    @State private var writingZoom=2.5
    @AppStorage("grimoire.writing.autoAdvance") private var writingAutoAdvance = false
    @AppStorage("grimoire.ocr.automatic") private var automaticOCR = false
    @AppStorage("grimoire.ocr.language") private var recognitionLanguage = "English + Portuguese"
    @State private var pendingRecognition: RecognitionRequest?
    @State private var pendingObject: NotebookObjectLink?
    @State private var objectFocus: CanvasObjectFocus?
    @State private var backupFolder:URL?
    @State private var backupSheet=false
    @State private var paperPhoto:PhotosPickerItem?
    @State private var notebookPaperPhoto: PhotosPickerItem?
    @State private var importingPaperFile = false
    @State private var coverPhoto: PhotosPickerItem?
    @State private var paperName = ""
    @State private var paperPresets: [ReusableAsset] = []
    @State private var creatingNotebook = false
    @State private var choosingPaper = false
    @State private var paperMessage = ""
    @State private var referencePhoto:PhotosPickerItem?
    @State private var floatingReference = false
    @State private var referenceCenter: CGPoint?
    @GestureState private var referenceDrag: CGSize = .zero
    @AppStorage("grimoire.reference.width") private var referenceWidth = 280.0
    @AppStorage("grimoire.reference.height") private var referenceHeight = 260.0
    @State private var referenceWindowPhoto: PhotosPickerItem?
    @State private var clipPhoto: PhotosPickerItem?
    @State private var openingCover: CoverOpening?
    @State private var editingAttachment: AttachmentEditTarget?
    @State private var restoreHistory=false
    @State private var precisionLength=50.0
    @State private var precisionAngle=0.0
    @State private var stencilThreshold=150.0
    @State private var stencilInvert=false
    @State private var revisions:[Int]=[]
    @State private var connected=false; @State private var assetsOpen=false; @State private var recognizing=false; @State private var searching=false; @State private var query=""; @State private var eraseInk=false; @State private var toolbarOffset=CGSize.zero; @GestureState private var toolbarDrag=CGSize.zero; @State private var library=false; @State private var studio=false; @State private var inkColor=Color(red:0.12,green:0.09,blue:0.18); @State private var selected:UUID?;@State private var fit=0;@State private var layers=false;@State private var pages=false;@State private var focus=false;@State private var photo:PhotosPickerItem?;@State private var importing=false;@State private var exporting=false;@State private var export=ExportFile(data:Data())
    var page:DomainPage{model.document.pages.first(where:{$0.id==model.document.selectedPageID}) ?? model.document.pages[0]}
    var active:UUID?{LayerTree.contains(page.layers,selected) ? selected : page.layers.last?.id}
    private func rememberPassage() {
        let source = PageAddress(notebookID: model.document.id, pageID: page.id)
        let layout: NotebookLayout = writingMode ? .writing : (spreadMode ? .spread : (continuous ? .scrolling : .single))
        returnTrail.append(Passage(address: source, position: readingPosition.surface?.captureReadingPosition(for: page.id),
                                   layout: layout, writingX: writingX, writingY: writingY, writingZoom: writingZoom))
    }

    private func followPage(_ target: PageAddress) -> Bool {
        guard model.snapshot(target.notebookID)?.pages.contains(where: { $0.id == target.pageID }) == true else {
            model.status = "This linked page is unavailable."
            return false
        }
        rememberPassage()
        guard model.open(target.notebookID) else { returnTrail.removeLast(); return false }
        selectPage(target.pageID)
        return true
    }

    private func returnToPassage() {
        guard let passage = returnTrail.last else { return }
        let address = passage.address
        guard model.snapshot(address.notebookID)?.pages.contains(where: { $0.id == address.pageID }) == true else {
            returnTrail.removeLast()
            model.status = "The previous page is unavailable."
            statusAlert = true
            return
        }
        guard model.open(address.notebookID) else { statusAlert = true; return }
        returnTrail.removeLast()
        selectPage(address.pageID)
        closePanels()
        DispatchQueue.main.async {
            guard model.document.id == address.notebookID, page.id == address.pageID else { return }
            applyNotebookLayout(passage.layout, remember: false)
            writingX = passage.writingX
            writingY = passage.writingY
            writingZoom = passage.writingZoom
            if passage.layout == .scrolling { scrollPage = address.pageID }
            readingPosition.pending = passage.position
        }
    }

    private func followObject(_ link: NotebookObjectLink) -> Bool {
        guard let target = model.snapshot(link.page.notebookID)?.pages.first(where: { $0.id == link.page.pageID }),
              target.objects().contains(where: { $0.id == link.objectID }) else {
            model.status = "The linked object is unavailable. The link is still saved."
            return false
        }
        rememberPassage()
        pendingObject = link
        return true
    }

    private func revealLinkedObject() {
        guard let link = pendingObject else { return }
        pendingObject = nil
        guard model.open(link.page.notebookID) else { statusAlert = true; return }
        closePanels()
        writingMode = false
        precisionMode = false
        spreadMode = false
        continuous = false
        model.execute([.selectPage(link.page.pageID)])
        DispatchQueue.main.async {
            guard model.document.id == link.page.notebookID, page.id == link.page.pageID,
                  let object = page.objects().first(where: { $0.id == link.objectID }) else {
                model.status = "The linked object is unavailable. The link is still saved."
                statusAlert = true
                return
            }
            applyNotebookLayout(.single, remember: false)
            selected = object.layerID
            objectFocus = CanvasObjectFocus(pageID: page.id, layerID: object.layerID, bounds: object.bounds)
        }
    }
    func edit(_ action:(inout DomainPage)->Void){var p=page;action(&p);model.execute([.replacePage(p)])}
    func importSVG(_ data:Data,name:String)throws {
        let a=try NativeSVGArtwork.parse(data,pageWidth:page.width,pageHeight:page.height)
        var l=DomainLayer(name:name.isEmpty ? "SVG artwork":name,kind:.vector);l.payload=try JSONEncoder().encode(a)
        model.execute([.addLayer(page.id,l)]);selected=l.id;closePanels();model.status="Imported \(a.shapes.count) vector paths. Artwork fitted to page."
    }
    func add(_ kind: DomainLayerKind, brushSize: Double? = nil) {
        var layer = kind == .vectorInk ? DomainLayer.vectorInk() : DomainLayer(name: kind.rawValue.capitalized, kind: kind)
        if let brushSize { layer.brushSize = brushSize }
        if kind == .text {
            // A new text box below any already on the page, opened for writing.
            let boxes = page.layers.filter { $0.kind == .text }.count
            layer.name = "Text"
            layer.payload = Data()
            layer.textBox = TextBoxStyle.standard(on: page, top: min(page.height - 120, 72 + Double(boxes % 12) * 48))
            let pageID = page.id, layerID = layer.id
            DispatchQueue.main.async { editingTextBox = TextBoxEditTarget(pageID: pageID, layerID: layerID) }
        }
        smudgeInk = false
        eraseInk = false
        var updated = page
        if let parent = currentLayer, parent.kind == .group {
            LayerTree.edit(&updated.layers, parent.id) { $0.children.append(layer) }
            collapsedGroups.remove(parent.id)
        } else if let id = active {
            LayerTree.siblings(&updated.layers, id) { $0.insert(layer, at: $1 + 1) }
        } else {
            updated.layers.append(layer)
        }
        model.execute([.replacePage(updated)])
        selected = layer.id
        soloLayer = nil
    }
    @State private var liveBrush:NativeBrush?
    @State private var selectedBrushKey:String?
    @State private var smudgeInk=false
    @AppStorage("grimoire.eraser.size") private var eraserSize=24.0
    @AppStorage("grimoire.eraser.opacity") private var eraserOpacity=1.0
    @AppStorage("grimoire.smudge.size") private var smudgeSize=24.0
    @AppStorage("grimoire.smudge.opacity") private var smudgeOpacity=0.65
    @AppStorage("grimoire.gestures.undo") private var touchUndo=true
    @AppStorage("grimoire.gestures.holdPick") private var holdToPickColor = true
    @AppStorage("grimoire.touch.palmGuard") private var palmGuard = true
    @AppStorage("grimoire.touch.fingerPages") private var fingerPages = true
    @AppStorage("grimoire.ribbon.visible") private var showRibbon = true
    @AppStorage("grimoire.pages.edges") private var showPageEdges = true
    @AppStorage("grimoire.cover.opening") private var coverOpening = true
    @AppStorage("grimoire.ink.drying") private var inkDrying = true
    @AppStorage("grimoire.sound.writing") private var writingSounds = false
    @AppStorage("grimoire.haptics") private var hapticsEnabled = true
    @AppStorage("grimoire.responsiveStrokeTracking") private var limitStrokeLag=true
    @AppStorage("grimoire.hover.outline") private var hoverOutline=true
    @AppStorage("grimoire.sidebar.position") private var sidebarPosition=0.5
    @State private var eraserBrush:NativeBrush?
    @State private var writingEraserBrush: NativeBrush?
    @State private var writingEraserKey: String?
    @State private var eraserBrushKey:String?
    @State private var smudgeBrush:NativeBrush?
    @State private var smudgeBrushKey:String?
    @State private var pickingColor = false
    @State private var brushLibraryMode: WorkspaceToolMode?
    @State private var quickActions=false
    @State private var panelPlacement:PencilPanelPlacement = .toolbar
    @State private var actionsSection: WorkspaceActionsSection?
    @State private var choosingImport = false
    @State private var backupConflict: BackupNotebookConflict = .skip
    @State private var importFormat: NotebookImportFormat?
    /// The book open beside the page, and a passage to open it at.
    @State private var readingBookID: UUID?
    /// The index page whose query is being edited, or a new one (nil page).
    @State private var editingIndex: IndexEdit?
    @State private var listingIndex = false
    @State private var bookJump: BookLink?
    @State private var choosingExport = false
    @State private var pendingExport: NotebookExportRequest?
    @State private var pendingRevision: Int?
    @State private var backupActionsExpanded=false
    @AppStorage(BackupReminder.storageKey) private var lastBackup = 0.0
    @State private var quickMenuCoordinates=PencilMenuCoordinates()
    @AppStorage("grimoire.squeeze.slots") private var squeezeSlots=PencilQuickMenu.encode(PencilQuickMenu.defaults)
    @AppStorage("grimoire.color.history") private var colorHistory=""
    private var activeEraserBrush: NativeBrush? {
        if toolMode == .write { return currentLayer?.isWritingBrushLayer == true ? writingEraserBrush : nil }
        return eraserBrush
    }

    var toolSize:Double {
        if eraseInk { return toolMode == .write ? (activeEraserBrush?.settings.size ?? 12) : eraserSize }
        return smudgeInk ? smudgeSize : sizeDraft
    }
    var toolOpacity:Double {
        if eraseInk { return toolMode == .write ? (activeEraserBrush?.settings.opacity ?? 1) : eraserOpacity }
        return smudgeInk ? smudgeOpacity : opacityDraft
    }
    var toolOpacityBinding:Binding<Double> { Binding(get:{toolOpacity},set:{v in if eraseInk {eraserOpacity=v} else if smudgeInk {smudgeOpacity=v} else {opacityDraft=v}}) }
    var toolBrush:NativeBrush? { eraseInk ? (activeEraserBrush ?? activeBrush) : (smudgeInk ? (smudgeBrush ?? activeBrush) : activeBrush) }
    func toggleEraser(){smudgeInk=false;eraseInk.toggle();studio=false}
    func rememberColor(){
        guard let hex=currentHex() else{return}
        let next=ToolInteraction.recent(hex,in:colorHistory);if next != colorHistory {colorHistory=next}
    }
    func selectSmudge(_ brush:NativeBrush){smudgeBrush=brush;smudgeSize=brush.settings.size}
    private func useLibraryBrush(_ brush: NativeBrush, key: String?) {
        if let mode = brushLibraryMode, !brush.isImportedEraser, !brush.isImportedSmudger {
            setToolMode(mode)
        }
        activeWritingPresetID = nil
        if brush.isImportedEraser || brush.isImportedSmudger {
            let canApply: (DomainLayer) -> Bool = {
                $0.kind == .raster && $0.brushDefinition != nil && $0.assetID == nil &&
                (toolMode == .draw || $0.isWritingBrushLayer) && LayerTree.isVisible(page.layers, $0.id)
            }
            let target = currentLayer.flatMap { canApply($0) ? $0 : nil }
                ?? LayerTree.rows(page.layers).map(\.layer).first(where: canApply)
            guard let target else {
                model.status = toolMode == .write
                    ? "Choose a writing brush before using this eraser or smudger."
                    : "Select a textured drawing layer to use this brush."
                statusAlert = true
                return
            }
            selected = target.id
            if brush.isImportedEraser {
                eraseInk = true
                smudgeInk = false
                if toolMode == .write {
                    writingEraserBrush = brush
                    writingEraserKey = key
                } else {
                    eraserBrush = brush
                    eraserBrushKey = key
                    eraserSize = brush.settings.size
                    eraserOpacity = brush.settings.opacity
                }
            } else {
                eraseInk = false
                smudgeInk = true
                smudgeBrushKey = key
                selectSmudge(brush)
                smudgeOpacity = brush.settings.advanced?.wetMix ?? brush.settings.opacity
            }
        } else if toolMode == .write {
            useWritingBrush(brush, key: key)
        } else if eraseInk {
            eraserBrushKey = key
            eraserBrush = brush
            eraserSize = brush.settings.size
        } else if smudgeInk {
            smudgeBrushKey = key
            selectSmudge(brush)
        } else {
            selectedBrushKey = key
            useBrush(brush)
        }
    }
    private func pickColor(at point: CGPoint, from source: DomainPage) {
        guard pickingColor else { return }
        pickingColor = false
        guard let image = ProofExport.thumbnail(source, maxDimension: 1024)?.cgImage else { return }
        let x=min(image.width-1,max(0,Int(point.x*CGFloat(image.width))))
        let y=min(image.height-1,max(0,Int(point.y*CGFloat(image.height))))
        guard let pixel=image.cropping(to:CGRect(x:x,y:y,width:1,height:1)) else{return}
        var rgba=[UInt8](repeating:0,count:4)
        let ok=rgba.withUnsafeMutableBytes{bytes -> Bool in
            guard let space=CGColorSpace(name:CGColorSpace.sRGB),let ctx=CGContext(data:bytes.baseAddress,width:1,height:1,bitsPerComponent:8,bytesPerRow:4,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else{return false}
            ctx.draw(pixel,in:CGRect(x:0,y:0,width:1,height:1));return true
        }
        if ok {inkColor=Color(red:Double(rgba[0])/255,green:Double(rgba[1])/255,blue:Double(rgba[2])/255);rememberColor()}
    }
    @State private var colors=false
    @State private var exportType:UTType = .json
    @State private var exportName = ExportNaming.fallback
    @AppStorage("grimoire.squeeze.mode.v2") private var squeezeAction="Quick actions"
    @AppStorage("grimoire.book.folders") private var folderData=""
    @State private var folderName=""
    var folders:[String:String]{(try? JSONDecoder().decode([String:String].self,from:Data(folderData.utf8))) ?? [:]}
    func assignFolder(_ id:UUID){var f=folders;f[id.uuidString]=InterfaceLibrary.folderPath(folderName);if let d=try? JSONEncoder().encode(f){folderData=String(decoding:d,as:UTF8.self)}}
    func squeeze(at windowPoint:CGPoint?){
        guard !focus,!library,!settingsOpen,!transforming else{return}
        switch squeezeAction {
        case "Quick actions":
            let next = !quickActions
            closePanels()
            if next {panelPlacement = .hover(quickMenuCoordinates.local(windowPoint));quickActions=true}
        case "Eraser":closePanels();toggleEraser()
        case "Brushes":
            let next = !studio
            closePanels()
            eraseInk = false
            smudgeInk = false
            if next { panelPlacement = .hover(quickMenuCoordinates.local(windowPoint)); studio = true }
        case "Undo":model.undo()
        default:let next = !colors;closePanels();if next {panelPlacement = .hover(quickMenuCoordinates.local(windowPoint));colors=true}
        }
    }
    private func runShortcut(_ action:PencilShortcut){
        let nextPlacement=panelPlacement.afterSelecting(action)
        if action == .smudge { setToolMode(.draw) }
        closePanels()
        panelPlacement=nextPlacement
        switch action {
        case .brush:
            if toolMode == .write && activeWritingLayer == nil { activatePen() }
            else { eraseInk = false; smudgeInk = false }
        case .brushes:eraseInk=false;smudgeInk=false;studio=true
        case .eraser:smudgeInk=false;eraseInk=true
        case .smudge:
            if currentLayer?.kind == .raster && currentLayer?.brushDefinition != nil {eraseInk=false;smudgeInk=true}
            else {model.status="Select an advanced brush layer to smudge";statusAlert=true}
        case .colors:colors=true
        case .eyedropper:pickingColor = !precisionMode
        case .layers:layers=true
        case .pages:pages=true
        case .undo:model.undo()
        case .redo:model.redo()
        case .fit:fit += 1
        case .focus:focus.toggle()
        case .newLayer:add(toolMode == .write ? .vectorInk : .raster)
        case .none:break
        }
    }
    private func shortcutEnabled(_ action:PencilShortcut)->Bool {
        switch action {
        case .none:return false
        case .undo:return model.history.canUndo
        case .redo:return model.history.canRedo
        default:return true
        }
    }
    private var squeezeMenu:some View {
        VStack(alignment:.leading,spacing:7){
            HStack{Label("Quick actions",systemImage:"sparkles").font(.caption.weight(.semibold));Spacer(minLength:0);Button{closePanels();settingsOpen=true}label:{Image(systemName:"slider.horizontal.3").frame(width:32,height:32)}.buttonStyle(.plain).grimoireTip("Customize squeeze shortcuts")}
            ScrollView {
                LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:6),count:3),spacing:6){
                    ForEach(Array(PencilQuickMenu.decode(squeezeSlots).enumerated()),id:\.offset){ item in
                        Button{runShortcut(item.element)}label:{
                            VStack(spacing:4){Image(systemName:item.element.symbol).font(.system(size:19));Text(item.element.rawValue).font(.caption2).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)}
                                .frame(maxWidth:.infinity).frame(height:56)
                                .background(ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:9))
                        }.buttonStyle(.plain).disabled(!shortcutEnabled(item.element)).opacity(shortcutEnabled(item.element) ? 1 : 0.42).grimoireTip(item.element.rawValue, detail: HoverHelp.detail(item.element.rawValue))
                    }
                }
            }.scrollBounceBehavior(.basedOnSize)
        }.padding(10)
    }
    private func slotBinding(_ index:Int)->Binding<PencilShortcut> {
        Binding(get:{PencilQuickMenu.decode(squeezeSlots)[index]},set:{squeezeSlots=PencilQuickMenu.replacing(squeezeSlots,slot:index,with:$0)})
    }
    @State private var transforming=false
    @State private var lassoMode=false
    @State private var editingTextBox: TextBoxEditTarget?
    @State private var showingContents = false
    /// When the eraser last changed a layer, so highlighter erasing from the same stroke joins its undo step.
    private final class EraseJoin { var pageID: UUID?; var time: TimeInterval = 0 }
    @State private var eraseJoin = EraseJoin()
    /// Gives a page more room at its foot. After writing on an endless page this joins the
    /// stroke's undo step; from a menu it is a step of its own.
    func extendPage(_ pid: UUID, automatic: Bool = false) {
        guard let current = model.document.pages.first(where: { $0.id == pid }) else { return }
        var sizes: [UUID: (width: Double, height: Double)] = [:]
        for row in LayerTree.rows(current.layers) where row.layer.kind == .image {
            if let data = row.layer.payload, let image = UIImage(data: data) {
                sizes[row.layer.id] = (Double(image.size.width * image.scale), Double(image.size.height * image.scale))
            }
        }
        do {
            let grown = try current.extended(by: EndlessPage.step(for: current), imageSizes: sizes)
            let joins = automatic && eraseJoin.pageID == pid && ProcessInfo.processInfo.systemUptime - eraseJoin.time < 1.2
            if joins { model.amend([.replacePage(grown)]) } else { model.execute([.replacePage(grown)]) }
            if !automatic { showToast("Added space below", symbol: "arrow.down.to.line", undo: { model.undo() }) }
        } catch {
            guard !automatic || endlessWarned != pid else { return }
            endlessWarned = pid
            model.status = error.localizedDescription
            showToast(automatic ? "This page can't grow any longer" : "Couldn't add space", symbol: "exclamationmark.triangle")
        }
    }
    @State private var endlessWarned: UUID?

    func eraseHighlights(on pid: UUID, path: [LassoPoint], radius: Double) {
        guard var updated = model.document.pages.first(where: { $0.id == pid }),
              Highlighter.erase(on: &updated, path: path, radius: radius) else { return }
        let joins = eraseJoin.pageID == pid && ProcessInfo.processInfo.systemUptime - eraseJoin.time < 0.75
        eraseJoin.pageID = nil
        if joins { model.amend([.replacePage(updated)]) } else { model.execute([.replacePage(updated)]) }
    }
    private struct PasteRecord { let changeCount: Int; let pageID: UUID; let count: Int }
    @State private var lastPaste: PasteRecord?
    @State private var pixelMode=false
    @State private var pixelSource:UIImage?
    @State private var adjustmentLayer: DomainLayer?
    @State private var adjustmentOriginal: DomainLayer?
    @State private var choosingPageTemplate = false
    @State private var savingTemplatePage: DomainPage?
    /// A replaced template whose pages in this notebook can be brought up to date.
    @State private var replacedTemplate: PageTemplate?
    @State private var offeringTemplateUpdate: PageTemplate?
    @State private var editingProperties: DomainPage?
    @State private var fillReference: DomainLayer?
    @State private var maskEditor:DomainLayer?
    @State private var lassoRegion:LassoRegion?
    @State private var lassoOriginal:DomainLayer?
    @State private var lassoTransform=LassoTransform()
    @State private var vectorWidthScale=1.0
    @State private var editingVectorHandles=false
    private var vectorHandleIndices:[Int]{guard let r=lassoRegion,let l=lassoOriginal else{return []};if l.kind == .vectorInk,let a=try? VectorInkArtwork.decode(l.payload){return a.selected(in:r).filter{a.strokes[$0].samples.count>1 && a.strokes[$0].samples.count<40000}};if l.kind == .vector,let d=l.payload,let a=try? NativeSVGArtwork.decode(d){return a.selected(in:r)};return []}
    @State private var vectorStyleColor=Color.black
    @State private var lassoCount=0
    @State private var lassoMessage="Draw a closed loop with Apple Pencil."
    func clearLasso(){vectorWidthScale=1;pixelSource=nil;lassoRegion=nil;lassoOriginal=nil;lassoTransform=LassoTransform();lassoCount=0;lassoMessage="Draw a closed loop with Apple Pencil."}
    func captureLasso(_ region:LassoRegion?){
        clearLasso();guard let region=region,let layer=currentLayer,LayerTree.isVisible(page.layers,layer.id) else{lassoMessage="Select a visible layer and draw a closed loop.";return}
        guard layer.assetID == nil else {
            lassoMessage = "Make this linked asset independent to edit its content."
            return
        }
        if pixelMode {
            guard [.raster, .ink, .image].contains(layer.kind) else {
                lassoMessage = "Select a drawing, handwriting or image layer for pixel selection."
                return
            }
            guard let image=PixelArtwork.image(layer,page:page) else{lassoMessage="Could not render this layer for pixel selection.";return}
            pixelSource=image;lassoOriginal=layer;lassoRegion=region;lassoMessage="Pixel selection: drag, scale or rotate. Apply preserves an editable hidden original.";return
        }
        do{let artwork=try LassoArtwork(layer:layer,region:region);lassoRegion=region;lassoOriginal=layer;lassoCount=artwork.count;lassoMessage="Drag the outline with Apple Pencil, or adjust scale and rotation. Apply to move the artwork."}catch{lassoMessage=error.localizedDescription}
    }
    func applyVectorStyle(recolor:Bool){
        guard let region=lassoRegion,let original=lassoOriginal,let l=currentLayer,l==original,l.kind == .vectorInk else{return}
        do {var a=try VectorInkArtwork.decode(l.payload);var rgba:[Double]?=nil
            if recolor {var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,o:CGFloat=1;guard UIColor(vectorStyleColor).getRed(&r,green:&g,blue:&b,alpha:&o) else{return};rgba=[r,g,b,o].map{Double($0)}}
            try a.restyle(indices:a.selected(in:region),widthScale:recolor ? nil:vectorWidthScale,rgba:rgba)
            let data=try JSONEncoder().encode(a);updateLayer(l.id){$0.payload=data};clearLasso();lassoMessage="Vector style updated. Select again to make another edit."
        }catch{lassoMessage=error.localizedDescription}
    }
    func applyLasso(){
        guard let region=lassoRegion,let original=lassoOriginal,let layer=currentLayer,layer==original else{clearLasso();lassoMessage="Artwork changed. Select it again.";return}
        if pixelMode {
            if lassoTransform == LassoTransform(){clearLasso();return}
            guard let source=pixelSource,let png=PixelArtwork.moved(source,page:page,region:region,transform:lassoTransform,preview:false) else{lassoMessage="Pixel transform failed.";return}
            do{var p=page;let id=try p.applyPixelSelection(layerID:layer.id,png:png);model.execute([.replacePage(p)]);selected=id;clearLasso()}catch{lassoMessage=error.localizedDescription};return
        }
        do{let artwork=try LassoArtwork(layer:layer,region:region);let data=try artwork.transformed(lassoTransform,region:region);updateLayer(layer.id){$0.payload=data};clearLasso();lassoMessage="Applied. Draw another loop or tap Done."}catch{lassoMessage=error.localizedDescription}
    }
    @AppStorage("grimoire.recent.colors") private var recentColors=""

    // MARK: Copy, cut, paste, duplicate and delete (E1)

    /// The current lasso selection with any unapplied movement already applied, so what is
    /// copied or removed is what the outline shows.
    private func liveSelection() throws -> (layer: DomainLayer, artwork: LassoArtwork, region: LassoRegion) {
        guard !pixelMode, let region = lassoRegion, let original = lassoOriginal, let layer = currentLayer, layer == original else {
            throw LassoArtwork.Failure.empty
        }
        guard lassoTransform != LassoTransform() else { return (layer, try LassoArtwork(layer: layer, region: region), region) }
        let moved = try LassoArtwork(layer: layer, region: region).transformed(lassoTransform, region: region)
        var next = layer
        next.payload = moved
        let center = region.center
        guard let outline = LassoRegion(region.points.map { lassoTransform.point($0, around: center) }) else {
            throw LassoArtwork.Failure.invalid
        }
        return (next, try LassoArtwork(layer: next, region: outline), outline)
    }

    private var canEditSelection: Bool { lassoRegion != nil && !pixelMode && lassoOriginal != nil }

    /// What Copy takes: the lasso selection, or the whole current layer when nothing is lassoed.
    private func clipForCopy() throws -> (clip: PageClip, bounds: VectorBounds?) {
        if canEditSelection {
            let selection = try liveSelection()
            var layer = selection.layer
            layer.payload = try selection.artwork.payload(keepingSelection: true)
            layer.name = selection.layer.name + " selection"
            return (PageClip(layers: [layer], sourcePageID: page.id, sourceWidth: page.width, sourceHeight: page.height),
                    selection.region.bounds)
        }
        guard lassoRegion == nil, let layer = currentLayer, layer.payload != nil || !layer.children.isEmpty else {
            throw LassoArtwork.Failure.empty
        }
        return (PageClip(layers: [layer], sourcePageID: page.id, sourceWidth: page.width, sourceHeight: page.height), nil)
    }

    func copySelection(cut: Bool = false) {
        do {
            let (clip, bounds) = try clipForCopy()
            var item: [String: Any] = [PageClip.pasteboardType: try clip.encoded()]
            if let png = clipPreviewPNG(clip, bounds: bounds) { item[UTType.png.identifier] = png }
            let whole = !canEditSelection
            UIPasteboard.general.setItems([item])
            lastPaste = nil
            if cut {
                if whole, let id = currentLayer?.id { deleteLayer(id) } else { deleteSelection(announce: false) }
                showToast("Cut", symbol: "scissors", undo: { model.undo() })
            } else {
                showToast(whole ? "Layer copied" : "Selection copied", symbol: "doc.on.doc")
            }
            Haptics.tap()
        } catch {
            if pixelMode { lassoMessage = "Copy works with ordinary selection. Turn off Pixel selection." }
            showToast("Nothing selected to copy", symbol: "exclamationmark.triangle")
        }
    }

    /// The clip as a picture, for pasting into other apps: only its artwork, cropped to the selection.
    private func clipPreviewPNG(_ clip: PageClip, bounds: VectorBounds?) -> Data? {
        var sheet = page
        sheet.layers = clip.layers
        sheet.attachments = nil
        guard let full = ProofExport.png(sheet, includePaper: false) else { return nil }
        guard let bounds, let image = UIImage(data: full)?.cgImage, page.width > 0, page.height > 0 else { return full }
        let sx = Double(image.width) / page.width, sy = Double(image.height) / page.height, margin = 12.0
        let rect = CGRect(x: (bounds.minX - margin) * sx, y: (bounds.minY - margin) * sy,
                          width: (bounds.maxX - bounds.minX + margin * 2) * sx,
                          height: (bounds.maxY - bounds.minY + margin * 2) * sy)
            .intersection(CGRect(x: 0, y: 0, width: image.width, height: image.height)).integral
        guard rect.width >= 1, rect.height >= 1, let cropped = image.cropping(to: rect) else { return full }
        return UIImage(cgImage: cropped).pngData() ?? full
    }

    func pasteClip() {
        let board = UIPasteboard.general
        var clip: PageClip?
        if let data = board.data(forPasteboardType: PageClip.pasteboardType) {
            clip = try? PageClip.decode(data)
        }
        if clip == nil, let image = board.image, let data = Self.pastedImageData(image) {
            clip = PageClip.image(data, pixelWidth: Double(image.size.width * image.scale),
                                  pixelHeight: Double(image.size.height * image.scale), on: page)
        }
        if clip == nil, let text = board.string { clip = PageClip.text(text, on: page) }
        guard let clip else {
            showToast("Nothing to paste", symbol: "doc.on.clipboard")
            return
        }
        let repeats: Int
        if let last = lastPaste, last.changeCount == board.changeCount, last.pageID == page.id {
            repeats = last.count + 1
        } else {
            repeats = 0
        }
        lastPaste = PasteRecord(changeCount: board.changeCount, pageID: page.id, count: repeats)
        if lassoRegion != nil { clearLasso() }
        var next = page
        let ids = clip.paste(onto: &next, above: currentLayer?.id, repeatCount: repeats)
        guard !ids.isEmpty else { return }
        model.execute([.replacePage(next)])
        if let top = ids.last { selected = top }
        Haptics.tap()
        showToast("Pasted", symbol: "doc.on.clipboard", undo: { model.undo() })
    }

    /// Photos from other apps, at most 2048 pixels on the long side: PNG when see-through, else JPEG.
    private static func pastedImageData(_ image: UIImage) -> Data? {
        let longest = max(image.size.width, image.size.height) * image.scale
        guard longest > 0 else { return nil }
        let factor = min(1, 2048 / longest)
        let size = CGSize(width: max(1, (image.size.width * image.scale * factor).rounded()),
                          height: max(1, (image.size.height * image.scale * factor).rounded()))
        let opaqueKinds: [CGImageAlphaInfo] = [.none, .noneSkipFirst, .noneSkipLast]
        let alpha = image.cgImage.map { !opaqueKinds.contains($0.alphaInfo) } ?? true
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = !alpha
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        if alpha {
            return renderer.pngData { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        }
        return renderer.jpegData(withCompressionQuality: 0.88) { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    }

    // MARK: Windows and drag and drop (E3)

    func openNotebookWindow(_ id: UUID) {
        _ = model.save()
        openWindow(value: id)
    }

    /// A layer dragged from the Layers panel: its ID for reordering here, and the layer as a
    /// clip for dropping onto a page in another window or notebook.
    private func layerDragProvider(_ layer: DomainLayer) -> NSItemProvider {
        let clip = PageClip(layers: [layer], sourcePageID: page.id, sourceWidth: page.width, sourceHeight: page.height)
        let provider = NotebookDrag.provider(clip: clip, name: layer.name, preview: nil)
        provider.registerObject(layer.id.uuidString as NSString, visibility: .ownProcess)
        return provider
    }

    /// A page, layers, a picture or text dropped onto the page.
    func receiveDrop(_ payload: NotebookDrag.Payload) {
        switch payload {
        case let .page(dropped):
            // A page from another notebook or window arrives as a copy after this page.
            guard !model.document.pages.contains(where: { $0.id == dropped.id }) else {
                showToast("That page is already in this notebook", symbol: "doc.on.doc"); return
            }
            var copy = dropped.duplicated()
            copy.name = dropped.name
            copy.heading = nil
            copy.sectionID = model.document.sections?.contains(where: { $0.id == dropped.sectionID }) == true ? dropped.sectionID : nil
            copy.links = nil
            copy.objectLinks = nil
            model.execute([.insertPage(copy, after: page.id)])
            selectPage(copy.id)
            showToast("Page added", symbol: "doc.badge.plus", undo: { model.undo() })
        case let .clip(clip):
            insertClip(clip, toast: "Dropped")
        case let .image(data):
            guard let image = UIImage(data: data), let png = Self.pastedImageData(image) else { return }
            if let clip = PageClip.image(png, pixelWidth: Double(image.size.width * image.scale),
                                         pixelHeight: Double(image.size.height * image.scale), on: page) {
                insertClip(clip, toast: "Image added")
            }
        case let .text(text):
            if let clip = PageClip.text(text, on: page) { insertClip(clip, toast: "Text added") }
        }
    }

    private func insertClip(_ clip: PageClip, toast: String) {
        if lassoRegion != nil { clearLasso() }
        var next = page
        let ids = clip.paste(onto: &next, above: currentLayer?.id)
        guard !ids.isEmpty else { return }
        model.execute([.replacePage(next)])
        if let top = ids.last { selected = top }
        Haptics.tap()
        showToast(toast, symbol: "square.and.arrow.down", undo: { model.undo() })
    }

    /// A contents page at the front of the notebook, listing pages marked as chapters and sections.
    func insertContentsPage() {
        guard let first = model.document.pages.first else { return }
        let contents = NotebookContents.page(for: model.document)
        model.execute([.insertPage(contents, after: first.id)])
        model.execute([.movePage(contents.id, -1)])
        selectPage(contents.id)
        showToast("Contents page added", symbol: "list.bullet.indent", undo: { model.undo(); model.undo() })
    }

    func duplicateSelection() {
        do {
            let (clip, _) = try clipForCopy()
            clearLasso()
            var next = page
            let ids = clip.paste(onto: &next, above: currentLayer?.id)
            guard !ids.isEmpty else { return }
            model.execute([.replacePage(next)])
            if let top = ids.last { selected = top }
            Haptics.tap()
            showToast("Duplicated", symbol: "plus.square.on.square", undo: { model.undo() })
        } catch {
            lassoMessage = error.localizedDescription
        }
    }

    func deleteSelection(announce: Bool = true) {
        do {
            let selection = try liveSelection()
            let remainder = try selection.artwork.payload(keepingSelection: false)
            updateLayer(selection.layer.id) { $0.payload = remainder.isEmpty ? nil : remainder }
            clearLasso()
            lassoMessage = "Deleted. Draw another loop or tap Done."
            if announce {
                Haptics.tap()
                showToast("Selection deleted", symbol: "trash", undo: { model.undo() })
            }
        } catch {
            lassoMessage = error.localizedDescription
        }
    }

    private var selectionActions: some View {
        HStack(spacing: 8) {
            Button { copySelection() } label: { Label("Copy", systemImage: "doc.on.doc") }
                .accessibilityHint("Copies the selection to paste on any page, in any notebook or in another app.")
            Button { copySelection(cut: true) } label: { Label("Cut", systemImage: "scissors") }
            Button { duplicateSelection() } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
            Button(role: .destructive) { deleteSelection() } label: { Label("Delete", systemImage: "trash") }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.bordered)
        .disabled(!canEditSelection)
    }
    func useVectorPen(){selectedBrushKey="vector:pen";useVectorProfile(nil)}
    func useVectorProfile(_ profile:VectorBrushProfile?){
        eraseInk=false;smudgeInk=false;liveBrush=nil
        let size=profile?.size ?? 3
        if let id=(currentLayer?.kind == .vectorInk && LayerTree.isVisible(page.layers,active) ? active:LayerTree.topVisible(page.layers,kind:.vectorInk)){updateLayer(id){$0.vectorBrushProfile=profile;$0.brushSize=size};selected=id}
        else{var l=DomainLayer.vectorInk();l.vectorBrushProfile=profile;l.brushSize=size;model.execute([.addLayer(page.id,l)]);selected=l.id}
        sizeDraft=size;opacityDraft=profile?.opacity ?? 1
    }
    func useBrush(_ brush:NativeBrush){
        if brush.renderingMethod == .solidVector{useVectorProfile(brush.vectorProfile);return}
        liveBrush=brush;eraseInk=false;smudgeInk=false
        if let layer = currentLayer, layer.kind == .raster, layer.brushDefinition != nil,
           !layer.isWritingBrushLayer, layer.assetID == nil, LayerTree.isVisible(page.layers, layer.id) {sizeDraft=brush.settings.size;opacityDraft=brush.settings.opacity;if let id=active{updateLayer(id){$0.brushSize=brush.settings.size}};return}
        do {
            let definition=try JSONEncoder().encode(brush)
            var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=1
            if let space=CGColorSpace(name:CGColorSpace.sRGB),let color=UIColor(inkColor).cgColor.converted(to:space,intent:.relativeColorimetric,options:nil),let values=color.components,values.count==4 {r=values[0];g=values[1];b=values[2];a=values[3]} else {UIColor(inkColor).getRed(&r,green:&g,blue:&b,alpha:&a)}
            let target=page.brushTarget(preferred:active)
            if let id=target {
                updateLayer(id){$0.brushDefinition=definition;$0.inkRGBA=[Float(r),Float(g),Float(b),Float(a)];$0.brushSize=brush.settings.size}
                selected=id
            } else {
                var l=DomainLayer(name:"Drawing",kind:.raster);l.brushDefinition=definition;l.inkRGBA=[Float(r),Float(g),Float(b),Float(a)];l.brushSize=brush.settings.size
                model.execute([.addLayer(page.id,l)]);selected=l.id
            }
            sizeDraft=brush.settings.size;opacityDraft=brush.settings.opacity
        } catch {model.status=error.localizedDescription}
    }
    @discardableResult
    private func useWritingBrush(_ source: NativeBrush, key: String?, width: Double? = nil) -> Bool {
        var brush = source
        brush.renderingMethod = .automatic
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            let definition = try encoder.encode(brush)
            let target = WorkspaceToolMode.writingLayer(in: page.layers, preferred: active, tool: .brush)
            let previousSize = LayerTree.find(page.layers, target)?.brushSize
            let range = brush.sizeRange
            let size = range.value(range.fraction(width ?? previousSize ?? min(6, brush.settings.size)))
            var next = page
            let id = next.applyWritingBrush(definition, size: size, color: nil, preferred: target)
            model.execute([.replacePage(next)])
            guard LayerTree.find(page.layers, id)?.brushDefinition == definition else {
                statusAlert = true
                return false
            }
            recentWritingBrushes.removeAll { $0.brush.id == brush.id || (key != nil && $0.key == key) }
            recentWritingBrushes.insert((brush, key), at: 0)
            if recentWritingBrushes.count > 4 { recentWritingBrushes.removeLast() }
            writingBrushCache = (definition, brush)
            writingBrushArchive = key.map { (definition, $0) }
            selected = id
            writingLayers[page.id] = id
            soloLayer = nil
            eraseInk = false
            smudgeInk = false
            sizeDraft = size
            opacityDraft = brush.settings.opacity
            closePanels()
            return true
        } catch {
            model.status = error.localizedDescription
            statusAlert = true
            return false
        }
    }

    private var writingBrushSettings: some View {
        NavigationStack {
            Form {
                if let brush = activeBrush, let layerID = activeWritingLayer {
                    Section(brush.name) {
                        let range = brush.sizeRange
                        Slider(value: $sizeDraft, in: range.lower...range.upper, onEditingChanged: { editing in
                            if !editing { updateLayer(layerID) { $0.brushSize = sizeDraft } }
                        }) { Text("Brush size") }
                            .accessibilityValue("\(sizeDraft.formatted(.number.precision(.fractionLength(0...1)))) points")
                        Text("Size \(sizeDraft.formatted(.number.precision(.fractionLength(0...1)))) pt")
                        Slider(value: $opacityDraft, in: 0.05...1) { Text("Opacity") }
                        Text("Opacity \(Int(opacityDraft * 100))%")
                    }
                }
            }
            .scrollContentBackground(.hidden).grimoireSheetSurface()
            .navigationTitle("Writing brush")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { showWritingBrushSettings = false } }
        }.presentationDetents([.medium, .large])
    }

    @AppStorage("grimoire.predictivePreview") private var predictivePreview=true
    @AppStorage("grimoire.wideGamut") private var wideGamut=false
    @AppStorage("grimoire.liveMasks") private var liveMasks = false
    @AppStorage("grimoire.pressureGamma") private var globalPressure=1.0
    @AppStorage("grimoire.notebook.sidebar") private var showSidebar = false
    @AppStorage("grimoire.appearance") private var appearance="System"
    @AppStorage("grimoire.menu.opacity") private var menuOpacity=ToolInteraction.defaultMenuOpacity
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var effectiveMenuOpacity:Double {ToolInteraction.menuOpacity(menuOpacity,reduceTransparency:reduceTransparency)}
    private var menuOpacityBinding:Binding<Double> {Binding(get:{ToolInteraction.menuOpacity(menuOpacity,reduceTransparency:false)},set:{menuOpacity=ToolInteraction.menuOpacity($0,reduceTransparency:false)})}
    @State private var settingsOpen=false
    @AppStorage("grimoire.page.rail") private var showPageRail=false
    /// Interface preference only: shows a Guides shortcut in the toolbar. Guide visibility stays a page edit.
    @AppStorage("grimoire.guides.pinned") private var guidesPinned=false
    @AppStorage("grimoire.welcome.seen") private var welcomeSeen = false
    /// Last ink and tool, restored at launch (GRI-601). See ToolResume.
    @AppStorage("grimoire.resume.ink") private var resumeInk = ""
    @AppStorage("grimoire.resume.tool") private var resumeTool = ToolResume.Tool.pen.rawValue
    @AppStorage("grimoire.resume.passages") private var storedPassages = Data()
    @State private var passageRestored = false
    @State private var toolStateRestored = false
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var maskPhoto:PhotosPickerItem?
    @State private var layerDetails=false
    @State private var flatteningLayer:UUID?
    @State private var overview=false
    @State private var statusAlert=false
    @AppStorage("grimoire.notebook.continuous") private var legacyContinuous = false
    @AppStorage("grimoire.notebook.layouts") private var notebookLayouts = "{}"
    @AppStorage("grimoire.notebook.toolModes") private var notebookToolModes = "{}"
    @State private var toolMode = WorkspaceToolMode.draw
    @State private var drawLayers: [UUID: UUID] = [:]
    @State private var writingLayers: [UUID: UUID] = [:]
    @State private var writingBrushCache: (definition: Data, brush: NativeBrush?)?
    @State private var writingBrushArchive: (definition: Data, key: String)?
    @State private var showWritingBrushSettings = false
    @AppStorage("grimoire.writing.presets") private var writingPresetsData = Data()
    @State private var showWritingPresetEditor = false
    @State private var activeWritingPresetID: UUID?
    @State private var writingPresetInkOpacity: (layer: UUID, opacity: Double)?
    @State private var showPenPresets = false
    @State private var bookmarksOnly = false
    @AppStorage("grimoire.layers.dock") private var dockLayersInLandscape = true
    @State private var showingSetups = false
    @State private var showingOutline = false
    @State private var connectionsCategory = "Links"
    @State private var pageOnlyMenu = false
    @State private var showFocusHint = false
    @AppStorage("grimoire.pageOnlyHintSeen") private var focusHintSeen = false
    private struct Passage {
        let address: PageAddress
        let position: ReadingPosition?
        let layout: NotebookLayout
        let writingX: Double
        let writingY: Double
        let writingZoom: Double
    }
    @State private var recentWritingBrushes: [(brush: NativeBrush, key: String?)] = []
    @State private var libraryPositions: [UUID: ReadingPosition] = [:]
    @State private var returnTrail: [Passage] = []
    @State private var readingPosition = ReadingPositionBridge()
    @State private var editingRuling = false
    @State private var editingPageSettings = false
    @State private var layoutBeforeWritingZoom = NotebookLayout.single
    @State private var continuous = false
    @State private var scrollPage:UUID?
    private func openLibrary() {
        libraryPositions[model.document.id] = readingPosition.surface?.captureReadingPosition(for: page.id)
        closePanels()
        library = true
    }

    private func openNotebookSetup() {
        closePanels()
        creatingNotebook = true
    }

    private func createNotebook(_ title: String, folder: String, cover: IllustratedCover?, paper: String) -> String? {
        let coverData = cover?.data()
        if cover != nil, coverData == nil { return "The selected cover could not be loaded." }
        guard model.newBook(title: title, paper: paper, cover: coverData) else { return model.status }
        rememberToolMode(.write)
        if !folder.isEmpty {
            folderName = folder
            assignFolder(model.document.id)
        }
        library = false
        return nil
    }

    func selectPage(_ id:UUID){guard id != page.id,model.document.pages.contains(where:{$0.id==id}) else{return};closePanels();model.execute([.selectPage(id)])}
    private enum NotebookLayout: String { case single, scrolling, spread, writing }
    private var storedLayouts: [String: NotebookLayout] {
        let values = (try? JSONDecoder().decode([String: String].self, from: Data(notebookLayouts.utf8))) ?? [:]
        return values.compactMapValues(NotebookLayout.init(rawValue:))
    }

    private func restoreNotebookLayout() {
        let id = model.document.id.uuidString
        let layout = storedLayouts[id] ?? (legacyContinuous ? .scrolling : .single)
        layoutBeforeWritingZoom = legacyContinuous ? .scrolling : .single
        toolMode = WorkspaceToolMode.restored(storedToolModes[id], writingZoom: layout == .writing)
        applyNotebookLayout(layout, remember: false)
        if toolMode == .write { selectWritingLayer() }
        else if let remembered = drawLayers[page.id], LayerTree.isVisible(page.layers, remembered) {
            selected = remembered
        }
        syncToolControls()
    }

    /// Applies the last ink and tool once per launch, after the notebook's own writing setup,
    /// so the writer's most recent choice wins.
    private func restoreInkAndTool() {
        guard !toolStateRestored else { return }
        defer { toolStateRestored = true }
        if let ink = ToolResume.decodeInk(resumeInk) {
            inkColor = Color(uiColor: UIColor(red: ink.red, green: ink.green, blue: ink.blue, alpha: 1))
        }
        switch ToolResume.decodeTool(resumeTool) {
        case .pen:
            break
        case .eraser:
            smudgeInk = false
            eraseInk = true
        case .smudge:
            // Smudge needs a textured layer; otherwise resume with the pen and no alert.
            if currentLayer?.kind == .raster, currentLayer?.brushDefinition != nil {
                eraseInk = false
                smudgeInk = true
            }
        }
    }

    /// Loads saved passages and queues the current notebook's position for the canvas.
    /// Falls back to the fitted page when the saved page is no longer current or was removed.
    private func restorePassageAtLaunch() {
        guard !passageRestored else { return }
        passageRestored = true
        let passages = PassageMemory.decode(storedPassages)
        libraryPositions = passages.mapValues {
            ReadingPosition(pageID: $0.pageID, center: CGPoint(x: $0.x, y: $0.y),
                            scale: CGFloat($0.scale), angle: CGFloat($0.angle))
        }
        if PassageMemory.passage(for: model.document.id, currentPage: page.id,
                                 pages: model.document.pages.map(\.id), in: passages) != nil {
            readingPosition.pending = libraryPositions[model.document.id]
            readingPosition.surface?.restoreReadingPosition()
        }
        readingPosition.settled = { rememberPassagePosition() }
        model.willSwitchNotebook = { rememberPassagePosition() }
    }

    /// Saves the current notebook's passage. Whole-page fit clears it; an unavailable or
    /// not-yet-restored viewport leaves the saved passage alone.
    private func rememberPassagePosition() {
        guard toolStateRestored, readingPosition.pending == nil, let surface = readingPosition.surface else { return }
        let notebook = model.document.id
        let stored: StoredPassage?
        switch surface.persistentViewport(for: page.id) {
        case .unavailable:
            return
        case .fitted:
            stored = nil
            libraryPositions[notebook] = nil
        case .custom(let position):
            stored = StoredPassage(pageID: position.pageID, x: Double(position.center.x), y: Double(position.center.y),
                                   scale: Double(position.scale), angle: Double(position.angle), updated: Date())
            libraryPositions[notebook] = position
        }
        let next = PassageMemory.remember(stored, for: notebook, in: PassageMemory.decode(storedPassages))
        let data = PassageMemory.encode(next)
        if data != storedPassages { storedPassages = data }
    }

    private func storeInk() {
        guard toolStateRestored else { return }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        guard UIColor(inkColor).getRed(&r, green: &g, blue: &b, alpha: &a) else { return }
        resumeInk = ToolResume.encodeInk(red: Double(r), green: Double(g), blue: Double(b))
    }

    private func storeTool() {
        guard toolStateRestored else { return }
        resumeTool = ToolResume.tool(eraser: eraseInk, smudge: smudgeInk).rawValue
    }

    private var storedToolModes: [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: Data(notebookToolModes.utf8))) ?? [:]
    }

    private func setToolMode(_ mode: WorkspaceToolMode) {
        guard mode != toolMode else { return }
        endHighlighter()
        closePanels()
        eraseInk = false
        smudgeInk = false
        soloLayer = nil
        if mode == .write {
            drawLayers[page.id] = active
            selectWritingLayer()
        } else {
            writingLayers[page.id] = activeWritingLayer
            if let previous = drawLayers[page.id], LayerTree.isVisible(page.layers, previous) {
                selected = previous
            } else if let raster = LayerTree.rows(page.layers).first(where: {
                $0.layer.kind == .raster && !$0.layer.isWritingBrushLayer &&
                $0.layer.assetID == nil && LayerTree.isVisible(page.layers, $0.id)
            }) {
                selected = raster.id
            }
        }
        toolMode = mode
        syncToolControls()
        rememberToolMode(mode)
    }

    private func rememberToolMode(_ mode: WorkspaceToolMode) {
        var entries = storedToolModes
        entries[model.document.id.uuidString] = mode.rawValue
        if let data = try? JSONEncoder().encode(entries) {
            notebookToolModes = String(decoding: data, as: UTF8.self)
        }
    }

    private var activeWritingLayer: UUID? {
        guard let layer = currentLayer, WorkspaceToolMode.acceptsWriting(layer),
              LayerTree.isVisible(page.layers, layer.id) else { return nil }
        return layer.id
    }

    private func selectWritingLayer() {
        let remembered = writingLayers[page.id].flatMap { id -> UUID? in
            guard let layer = LayerTree.find(page.layers, id), WorkspaceToolMode.acceptsWriting(layer),
                  LayerTree.isVisible(page.layers, id) else { return nil }
            return id
        }
        selected = WorkspaceToolMode.writingLayer(in: page.layers, preferred: remembered ?? active)
        if let layer = currentLayer, layer.fromManuscriptSetup == true, let rgba = layer.inkRGBA, rgba.count == 4 {
            inkColor = Color(red: Double(rgba[0]), green: Double(rgba[1]), blue: Double(rgba[2]))
            if layer.kind == .ink { writingPresetInkOpacity = (layer.id, Double(rgba[3])) }
        }
        syncToolControls()
    }

    private func openWritingZoom() {
        guard !writingMode else { return }
        layoutBeforeWritingZoom = spreadMode ? .spread : (continuous ? .scrolling : .single)
        setToolMode(.write)
        applyNotebookLayout(.writing, remember: false)
    }

    private func closeWritingZoom() {
        applyNotebookLayout(layoutBeforeWritingZoom)
    }

    private func applyNotebookLayout(_ layout: NotebookLayout, remember: Bool = true) {
        writingMode = layout == .writing
        spreadMode = layout == .spread
        continuous = layout == .scrolling
        precisionMode = false
        if layout == .writing { writingX = 0.25; writingY = 0.15 }
        if continuous { scrollPage = page.id }
        fit += 1
        guard remember else { return }
        var entries = storedLayouts
        entries[model.document.id.uuidString] = layout
        if let data = try? JSONEncoder().encode(entries.mapValues(\.rawValue)) {
            notebookLayouts = String(decoding: data, as: UTF8.self)
        }
    }

    func toggleContinuous() {
        closePanels()
        applyNotebookLayout(continuous ? .single : .scrolling)
    }

    var pageIndex:Int { model.document.pages.firstIndex(where:{$0.id==page.id}) ?? 0 }
    func navigate(_ delta:Int){let i=pageIndex+delta;guard model.document.pages.indices.contains(i) else{return};closePanels();model.execute([.selectPage(model.document.pages[i].id)])}
    func newPage() { appendPage() }

    private var templateLibrary: TemplateLibrary { TemplateLibrary(notebooks: model.root) }

    /// A page from a template, after the current one. The template's own layers come first; the
    /// pen in use gets a writing layer on top unless the template brings one.
    private func insertTemplatePage(_ template: PageTemplate, values: [String: String]) {
        let index = model.document.pages.firstIndex { $0.id == page.id } ?? (model.document.pages.count - 1)
        var made = template.instantiate(context: TemplateClock.context(pageNumber: index + 2, notebook: model.document.title), values: values)
        made.sectionID = page.sectionID
        let drawable = LayerTree.rows(made.layers).contains { row in
            [.ink, .vectorInk, .raster].contains(row.layer.kind) && row.layer.assetID == nil
        }
        if !drawable { made.layers.append(contentsOf: writingLayersForNewPage()) }
        model.execute([.insertPage(made, after: page.id), .selectPage(made.id)])
        model.synchronizeAssets()
        closePanels()
        Haptics.tap()
    }

    // MARK: Index pages

    struct IndexEdit: Identifiable {
        let id = UUID()
        let pageID: UUID?
    }

    private func saveIndex(_ query: PageIndexQuery, pageID: UUID?) {
        if let pageID, var updated = model.document.pages.first(where: { $0.id == pageID }) {
            updated.indexQuery = query
            model.execute([.replacePage(PageIndex.refreshed(updated, in: model.document))])
        } else {
            var made = PageIndex.page(query, in: model.document)
            made.sectionID = page.sectionID
            model.execute([.insertPage(made, after: page.id), .selectPage(made.id)])
        }
        Haptics.tap()
    }

    /// An index page rewrites its list when it is opened, if the pages it lists have changed.
    private func refreshIndexPage() {
        guard page.indexQuery != nil else { return }
        let refreshed = PageIndex.refreshed(page, in: model.document)
        if refreshed != page { model.execute([.replacePage(refreshed)]) }
    }

    // MARK: Books

    private func bookPane(_ id: UUID) -> some View {
        BookReaderView(library: BookLibrary(notebooks: model.root), fontsRoot: model.root, bookID: id, jump: $bookJump,
                       onQuote: { addQuote($0) }, onClose: { readingBookID = nil })
            .id(id)
    }

    private func toggleBook() {
        readingBookID = readingBookID == nil ? model.document.bookID : nil
    }

    /// Converts an EPUB or PDF to a reflowable book away from the main thread, then opens a notes notebook beside it.
    private func importBook(_ data: Data, name: String, isPDF: Bool) {
        showToast("Converting “\(name)”…", symbol: "book")
        let books = BookLibrary(notebooks: model.root)
        Task {
            do {
                let converted: (book: ReflowBook, images: [String: Data]) = try await Task.detached(priority: .userInitiated) {
                    if isPDF { return (try BookImport.pdf(data, title: name), [:]) }
                    let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("epub")
                    try data.write(to: temporary)
                    defer { try? FileManager.default.removeItem(at: temporary) }
                    return try BookImport.epub(temporary, fallback: name)
                }.value
                try books.save(converted.book, images: converted.images, original: isPDF ? data : nil)
                openReadingNotebook(for: converted.book)
            } catch {
                model.status = "The book could not be imported. \(error.localizedDescription)"
                statusAlert = true
            }
        }
    }

    private func openReadingNotebook(for book: ReflowBook) {
        let cardID = StarterTemplates.all.first { $0.name == "Book card" }?.id
        let card = templateLibrary.load().first { $0.id == cardID } ?? StarterTemplates.all.first { $0.id == cardID }
        var first = card?.instantiate(context: TemplateClock.context(pageNumber: 1, notebook: book.title),
                                      values: ["Book": book.title, "Author": book.author ?? ""]) ?? DomainPage()
        if card == nil { first.properties = ["Book": String(book.title.prefix(PageProperties.maxValueLength))] }
        let drawable = LayerTree.rows(first.layers).contains { row in
            [.ink, .vectorInk, .raster].contains(row.layer.kind) && row.layer.assetID == nil
        }
        if !drawable { first.layers.append(.vectorInk()) }
        guard model.newReadingNotebook(title: book.title, bookID: book.id, firstPage: first) else {
            statusAlert = true
            return
        }
        model.synchronizeAssets()
        readingBookID = book.id
        showToast("“\(book.title)” is ready", symbol: "book")
    }

    /// Puts a quoted passage on the current page below what is already written, linked to its place in the book.
    private func addQuote(_ quote: BookQuote) {
        guard var updated = model.document.pages.first(where: { $0.id == page.id }) else { return }
        var bottom = 0.0
        for row in LayerTree.rows(updated.layers) where row.layer.kind == .text {
            guard let box = row.layer.textBox else { continue }
            let text = row.layer.payload.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            let perLine = max(1, box.width / (box.size * 0.5))
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
                .reduce(0.0) { $0 + max(1, (Double($1.count) / perLine).rounded(.up)) }
            bottom = max(bottom, box.y + lines * box.size * 1.45)
        }
        var box = TextBoxStyle.standard(on: updated)
        box.size = 15
        box.face = .serif
        box.y = min(bottom > 0 ? bottom + 24 : box.y, max(box.y, updated.height - 160))
        let place = [quote.book.title, quote.chapter == quote.book.title ? nil : quote.chapter, quote.sourcePage.map { "p. \($0)" }]
            .compactMap { $0 }.joined(separator: ", ")
        let passage = quote.text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        var layer = DomainLayer(name: "Quote", kind: .text, payload: Data("“\(passage)”\n*— \(place)*".utf8))
        layer.textBox = box
        layer.bookLink = quote.link
        updated.layers.append(layer)
        if updated.properties?["Book"] == nil {
            var properties = updated.properties ?? [:]
            properties["Book"] = String(quote.book.title.prefix(PageProperties.maxValueLength))
            if properties.count <= PageProperties.maxCount { updated.properties = properties }
        }
        model.execute([.replacePage(updated)])
        showToast("Quote added to the page", symbol: "text.quote")
        Haptics.tap()
    }

    private func pagesMade(from template: PageTemplate) -> Int {
        model.document.pages.filter { $0.templateID == template.id }.count
    }

    /// Brings every page of this notebook made from the template up to date with it, in one undo step.
    private func updatePages(from template: PageTemplate) {
        var commands: [DomainCommand] = []
        for (index, page) in model.document.pages.enumerated() where page.templateID == template.id {
            let context = TemplateClock.context(pageNumber: index + 1, notebook: model.document.title)
            let updated = template.updating(page, context: context)
            if updated != page { commands.append(.replacePage(updated)) }
        }
        guard !commands.isEmpty else { return }
        model.execute(commands)
        model.synchronizeAssets()
        Haptics.tap()
    }

    /// Layers for the active tool on a new page.
    private func writingLayersForNewPage() -> [DomainLayer] {
        var next = DomainPage()
        if toolMode == .write {
            if let layer = currentLayer, activeWritingLayer != nil, layer.isWritingBrushLayer,
               let definition = layer.brushDefinition {
                next.layers = []
                _ = next.applyWritingBrush(definition, size: sizeDraft, color: layer.inkRGBA, preferred: nil)
            } else {
                var pen = DomainLayer.vectorInk()
                if let source = currentLayer, source.kind == .vectorInk {
                    pen.brushSize = source.brushSize
                    pen.vectorBrushProfile = source.vectorBrushProfile
                    pen.inkRGBA = source.inkRGBA
                }
                next.layers = [pen]
            }
        } else if let brush = activeBrush, let definition = try? JSONEncoder().encode(brush) {
            next.layers[0].brushDefinition = definition
            next.layers[0].brushSize = sizeDraft
            next.layers[0].name = "Drawing"
        } else {
            next.layers = [.vectorInk()]
            next.layers[0].vectorBrushProfile = currentLayer?.vectorBrushProfile
            next.layers[0].brushSize = currentLayer?.kind == .vectorInk ? sizeDraft : 3
        }
        return next.layers
    }

    private func appendPage(template: PaperPreset? = nil, image: Data? = nil) {
        // Layers for the active tool; paper, section and setup come from DomainDocument.newPage.
        let layers = writingLayersForNewPage()
        let created = model.document.newPage(following: page, layers: layers, template: template, image: image)
        if let nib = created.setupNib { writingLayers[created.page.id] = nib }
        model.execute([.addPage(created.page), .selectPage(created.page.id)])
        closePanels()
        Haptics.tap()
    }
    private var notebookSwitcher: some View {
        Menu {
            Button("Notebook outline", systemImage: "list.bullet.indent") { closePanels(); showingOutline = true }
            ForEach(model.tabs.ids, id: \.self) { id in
                Button {
                    guard id != model.document.id else { return }
                    closePanels()
                    if !model.open(id) { statusAlert = true }
                } label: {
                    let title = model.tabTitles[id] ?? "Notebook"
                    if id == model.document.id {
                        Label(title, systemImage: "checkmark")
                    } else {
                        Text(title)
                    }
                }
            }
            Button("New notebook", systemImage: "plus", action: openNotebookSetup)
            if model.tabs.ids.count > 1 {
                Button("Close current tab", systemImage: "xmark") { closePanels(); model.close(model.document.id) }
            }
        } label: {
            HStack(spacing: 4) {
                Text(model.document.title)
                    .fontDesign(.serif)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "chevron.down").font(.caption2)
            }
            .font(.subheadline.weight(.semibold))
            .frame(minWidth: 100, idealWidth: 205, maxWidth: 320, alignment: .leading)
            .frame(minHeight: ReleaseAppearance.touchTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Switch notebook")
        .accessibilityValue(model.document.title)
    }

    var notebookControls:some View {
        HStack(spacing:8){
            tool("arrow.uturn.backward","Undo"){model.undo()}.disabled(!model.history.canUndo)
            tool("arrow.uturn.forward","Redo"){model.redo()}.disabled(!model.history.canRedo)
            Divider().frame(height:22)
            Image(systemName:"lineweight").font(.caption).accessibilityHidden(true)
            Slider(value:sizeFraction,in:0...1,onEditingChanged: commitToolSize).grimoireTip("Brush size")
            Text("\(Int((controlRange.fraction(toolSize)*100).rounded()))%").font(.caption2.monospacedDigit()).frame(width:32)
            Image(systemName:"drop.halffull").font(.caption).accessibilityHidden(true)
            Slider(value:toolOpacityBinding,in:0.01...1).grimoireTip("Brush opacity")
            Text("\(Int(toolOpacity*100))%").font(.caption2.monospacedDigit()).frame(width:32)
            Menu{Button("Drawing layer"){add(.raster)};Button("Vector ink"){add(.vectorInk)};Button("PencilKit handwriting"){add(.ink)};Button("Image"){add(.image);layers=true;layerDetails=true};Button("Text"){add(.text)};Button("Geometry"){add(.geometry);layers=true;layerDetails=true}}label:{Image(systemName:"plus.circle").frame(width:32,height:36)}.grimoireTip("Insert")
        }.padding(.horizontal,8).frame(height:44).background(ReleaseAppearance.chrome)
    }
    @AppStorage("grimoire.controls.right") private var rightControls=false
    @State private var sizeDraft:Double=24
    @State private var opacityDraft:Double=1
    var currentLayer:DomainLayer? { LayerTree.find(page.layers,active) }
    func tool(_ symbol:String,_ title:String,active:Bool=false,action:@escaping ()->Void)->some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 19, weight: .medium))
                .frame(width: 44, height: 44)
                .foregroundStyle(active ? ReleaseAppearance.accent : Color.primary)
                .background(active ? ReleaseAppearance.selection : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).grimoireTip(title).accessibilityAddTraits(active ? .isSelected : [])
    }
    func closePanels(){showPenPresets=false;brushLibraryMode=nil;selectingLayers=false;selectedLayers=[];actionsSection=nil;backupActionsExpanded=false;if colors{rememberColor()};studio=false;layers=false;pages=false;colors=false;quickActions=false;panelPlacement = .toolbar;pickingColor=false;transforming=false;lassoMode=false;clearLasso()}
    private func openActions(_ section:WorkspaceActionsSection){
        let next=actionsSection != section
        closePanels()
        if next {panelPlacement = .toolbarLeft;actionsSection=section}
    }
    private func actionRow(_ title:String,_ symbol:String,action:@escaping ()->Void)->some View {
        Button{closePanels();action()}label:{
            Label(title,systemImage:symbol).font(.subheadline)
                .frame(maxWidth:.infinity,minHeight:40,alignment:.leading)
                .contentShape(Rectangle())
        }.buttonStyle(.plain).grimoireTip(title)
    }
    private var currentLayout: NotebookLayout {
        writingMode ? .writing : spreadMode ? .spread : continuous ? .scrolling : .single
    }
    /// A page layout choice that shows, and tells VoiceOver, which layout is active.
    private func layoutRow(_ title: String, _ symbol: String, _ layout: NotebookLayout) -> some View {
        let active = currentLayout == layout
        return Button { closePanels(); applyNotebookLayout(layout) } label: {
            HStack {
                Label(title, systemImage: symbol).font(.subheadline)
                Spacer(minLength: 4)
                if active { Image(systemName: "checkmark").foregroundStyle(ReleaseAppearance.accent).accessibilityHidden(true) }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .grimoireTip(title)
    }
    private func actionHeading(_ title:String)->some View {
        Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.top,6)
    }
    private func actionsPanel(_ section:WorkspaceActionsSection)->some View {
        VStack(alignment:.leading,spacing:8){
            HStack{Text(section.rawValue).font(.headline);Spacer();Button{closePanels()}label:{Image(systemName:"xmark").frame(width:44,height:44).contentShape(Rectangle())}.buttonStyle(.plain).grimoireTip("Close actions")}
            HStack(spacing:4){ForEach(WorkspaceActionsSection.allCases){tab in
                Button{actionsSection=tab;backupActionsExpanded=false}label:{
                    VStack(spacing:4){Image(systemName:tab.symbol).font(.system(size:17));Text(tab.rawValue).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)}
                        .frame(maxWidth:.infinity,minHeight:48).background(section == tab ? ReleaseAppearance.selection : ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:8))
                }.buttonStyle(.plain).accessibilityAddTraits(section == tab ? .isSelected : []).grimoireTip(tab.rawValue)
            }}
            Divider()
            ScrollView {
                VStack(alignment:.leading,spacing:2){
                    switch section {
                    case .notebook:
                        actionHeading("Document")
                        actionRow("Pages and page settings","book.closed"){panelPlacement = .toolbarLeft;pages=true}
                        actionRow("New notebook","plus.rectangle"){openNotebookSetup()}
                        actionRow("Import from Files", "square.and.arrow.down") { openImportChooser() }
                        actionRow("Save now","checkmark.circle"){model.save();statusAlert=true}
                        actionRow("Version history","clock.arrow.circlepath"){model.save();revisions=model.package(model.document.id).availableRevisions();restoreHistory=true}
                        actionRow("Paper, tracing and geometry","ruler"){notebookTools=true}
                        Divider()
                        actionRow("Export", "square.and.arrow.up") { choosingExport = true }
                        DisclosureGroup(isExpanded:$backupActionsExpanded){
                            actionRow("Export portable backup","externaldrive.badge.plus"){makeBackup()}
                            actionRow("Import portable backup", "externaldrive.badge.checkmark") { openImportChooser() }
                        }label:{Label("Backup and restore",systemImage:"externaldrive").font(.subheadline).frame(minHeight:40)}
                        actionRow("Settings","gearshape"){settingsOpen=true}
                    case .view:
                        actionHeading("Page layout")
                        layoutRow("Single page","rectangle.portrait",.single)
                        layoutRow("Continuous scrolling","rectangle.stack",.scrolling)
                        layoutRow("Two-page spread","book",.spread)
                        actionRow("Writing zoom","magnifyingglass"){openWritingZoom()}
                        Divider()
                        actionHeading("Navigation and canvas")
                        actionRow("Page overview","square.grid.2x2"){overview=true}
                        actionRow(showPageRail ? "Hide page thumbnails":"Show page thumbnails","sidebar.left"){showPageRail.toggle()}
                        actionRow("Fit canvas","arrow.up.left.and.arrow.down.right"){fit += 1}
                        actionRow("Page only","viewfinder"){focus=true}
                        actionRow("Lasso selection","lasso"){panelPlacement = .toolbarLeft;transforming=true;lassoMode=true}
                        actionRow("Settings","gearshape"){settingsOpen=true}
                    case .knowledge:
                        actionHeading("Find and connect")
                        actionRow("Search all notebooks","magnifyingglass"){searchSeed="";searching=true}
                        actionRow("Recognize handwriting","text.viewfinder"){recognizing=true}
                        actionRow("Connections and tags","point.3.connected.trianglepath.dotted"){connectionsCategory="Links";connected=true}
                        actionRow("Reusable assets","square.stack"){assetsOpen=true}
                }
                }.padding(.horizontal,2)
            }.scrollBounceBehavior(.basedOnSize)
        }.padding(12)
    }
    private func toggleLayers() {
        let next = !layers
        closePanels()
        layers = next
    }

    private func toggleSelection(lasso: Bool) {
        let next = !transforming || lassoMode != lasso
        closePanels()
        if next { panelPlacement = .toolbarLeft; transforming = true; lassoMode = lasso }
    }

    private func activatePen(width: Double? = nil) {
        closePanels()
        eraseInk = false
        smudgeInk = false
        if let id = WorkspaceToolMode.writingLayer(in: page.layers, preferred: active, tool: .pen) {
            selected = id
            if let width {
                sizeDraft = width
                updateLayer(id) { $0.brushSize = width }
            }
        } else {
            add(.vectorInk, brushSize: width)
        }
    }

    private func resumeInking() {
        closePanels()
        eraseInk = false
        smudgeInk = false
        if toolMode == .write && activeWritingLayer == nil {
            activatePen()
        } else if toolMode == .draw && !brushToolSelected && currentLayer?.kind != .ink {
            setToolMode(.write)
            if activeWritingLayer == nil { activatePen() }
        }
    }

    private func inkingTool(labeled: Bool) -> some View {
        let isBrush = activeBrush != nil
        let title = isBrush ? "Brush" : "Pen"
        let selected = !eraseInk && !smudgeInk && !transforming && !highlighting
        return Button(action: { endHighlighter(); resumeInking() }) {
            ReleaseToolLabel(symbol: isBrush ? "paintbrush.pointed" : "pencil.line",
                             title: labeled ? title : nil, selected: selected)
        }
        .buttonStyle(.plain)
        .grimoireTip(title, detail: "Resume the current pen or brush.")
        .accessibilityValue(activeBrush?.name ?? currentLayer?.vectorBrushProfile?.name ?? title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var nibTool: some View {
        Button {
            let opening = !showPenPresets
            closePanels()
            showPenPresets = opening
        } label: {
            ReleaseToolLabel(symbol: "chevron.down", selected: showPenPresets)
        }
        .buttonStyle(.plain)
        .grimoireTip("Choose pen or brush")
        .accessibilityValue(activeBrush?.name ?? currentLayer?.vectorBrushProfile?.name ?? "Pen")
        .accessibilityAddTraits(showPenPresets ? .isSelected : [])
        .popover(isPresented: $showPenPresets, arrowEdge: .top) {
            penPresetPopover.presentationCompactAdaptation(.popover)
        }
    }


    private func guidesButton(labeled: Bool) -> some View {
        let visible = page.ruling?.visible == true
        return Button(action: toggleGuides) {
            ReleaseToolLabel(symbol: "ruler", title: labeled ? "Guides" : nil, selected: visible)
        }
        .buttonStyle(.plain)
        .grimoireTip("Guides", detail: "Show or hide calligraphy guides.")
        .accessibilityValue(visible ? "On" : "Off")
        .accessibilityAddTraits(visible ? .isSelected : [])
    }

    private func toggleGuides() {
        var ruling = page.ruling ?? CalligraphyRuling()
        ruling.visible = page.ruling?.visible != true
        edit { $0.ruling = ruling }
    }

    private func addPageTool(labeled: Bool) -> some View {
        Button(action: newPage) {
            ReleaseToolLabel(symbol: "plus", title: labeled ? "Add page" : nil)
        }
        .buttonStyle(.plain)
        .grimoireTip("Add page")
    }

    private var penPresetPopover: some View {
        WritingNibPicker(presets: writingPresets.filter(\.pinned), selectedID: activeWritingPresetID,
                         select: applyWritingPreset, usePen: usePenFromPopover,
                         manage: openWritingPresetEditor, dismiss: { showPenPresets = false },
                         recent: recentWritingBrushes.map { $0.brush },
                         selectRecent: { brush in
                             setToolMode(.write)
                             activeWritingPresetID = nil
                             let key = recentWritingBrushes.first { $0.brush.id == brush.id }?.key
                             useWritingBrush(brush, key: key)
                         },
                         penWidth: activeBrush == nil && activeWritingPresetID == nil && !eraseInk && !smudgeInk ? toolSize : nil,
                         inkColor: inkColor,
                         openLibrary: { mode in openBrushLibrary(for: mode) })
    }

    private func usePenFromPopover(width: Double? = nil) {
        setToolMode(.write)
        showPenPresets = false
        activeWritingPresetID = nil
        activatePen(width: width)
    }

    private var writingPresets: [WritingPreset] {
        WritingPresetCollection.read(writingPresetsData).presets
    }

    private var writingPresetsBinding: Binding<[WritingPreset]> {
        Binding(get: { writingPresets }, set: { presets in
            if let data = try? JSONEncoder().encode(WritingPresetCollection(presets: presets)) {
                writingPresetsData = data
            }
        })
    }

    private func openWritingPresetEditor() {
        showPenPresets = false
        closePanels()
        showWritingPresetEditor = true
    }

    private func saveWritingPreset(_ name: String) -> Bool {
        let brush = activeBrush
        let rgb = UIColor(inkColor)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 1
        guard rgb.getRed(&r, green: &g, blue: &b, alpha: &alpha) else { return false }
        let color = [r, g, b].map { min(1, max(0, Double($0))) }
        var preset = WritingPreset(name: name, penProfile: currentLayer?.vectorBrushProfile,
                                   pencilKit: currentLayer?.kind == .ink ? true : nil,
                                   width: min(960, max(0.5, sizeDraft)), opacity: max(0.05, opacityDraft), color: color)
        if let brush {
            do {
                let url = NativeBrush.folder.appendingPathComponent(brush.id.uuidString).appendingPathExtension("grimoirebrush")
                if let data = try? Data(contentsOf: url), let saved = try? NativeBrush.decode(data), saved == brush {
                    preset.brushID = saved.id
                } else {
                    var snapshot = brush
                    snapshot.id = UUID()
                    try snapshot.save()
                    preset.brushID = snapshot.id
                }
            } catch {
                model.status = error.localizedDescription
                statusAlert = true
                return false
            }
        }
        writingPresetsBinding.wrappedValue = writingPresets + [preset]
        activeWritingPresetID = preset.id
        return true
    }

    private func applyWritingPreset(_ preset: WritingPreset) {
        showPenPresets = false
        if let id = preset.brushID {
            let url = NativeBrush.folder.appendingPathComponent(id.uuidString).appendingPathExtension("grimoirebrush")
            guard let data = try? Data(contentsOf: url), var brush = try? NativeBrush.decode(data) else {
                model.status = "The brush for \(preset.name) is unavailable."
                statusAlert = true
                return
            }
            setToolMode(.write)
            brush.settings.opacity = preset.opacity
            guard useWritingBrush(brush, key: "native:" + id.uuidString, width: preset.width) else { return }
        } else {
            setToolMode(.write)
            closePanels()
            var profile = preset.penProfile ?? VectorBrushProfile(name: "Pen", size: preset.width, opacity: preset.opacity,
                pressureGamma: 1, response: 1, pressureEnabled: true, curve: nil)
            profile.name = preset.name
            profile.size = preset.width
            profile.opacity = preset.opacity
            let kind: DomainLayerKind = preset.pencilKit == true ? .ink : .vectorInk
            let layers = page.layers
            let candidates = LayerTree.rows(layers).filter { row in
                row.layer.kind == kind && row.layer.assetID == nil && LayerTree.isVisible(layers, row.id)
            }
            let target = candidates.first { $0.id == active } ?? candidates.first
            if let target {
                selected = target.id
                updateLayer(target.id) {
                    if kind == .vectorInk { $0.vectorBrushProfile = profile }
                    $0.brushSize = preset.width
                }
            } else {
                var layer = kind == .vectorInk ? DomainLayer.vectorInk() : DomainLayer(name: "Handwriting", kind: .ink)
                if kind == .vectorInk { layer.vectorBrushProfile = profile }
                layer.brushSize = preset.width
                model.execute([.addLayer(page.id, layer)])
                selected = layer.id
            }
            if kind == .ink, let selected { writingPresetInkOpacity = (selected, preset.opacity) }
            eraseInk = false
            smudgeInk = false
            sizeDraft = preset.width
            opacityDraft = preset.opacity
        }
        inkColor = Color(red: preset.color[0], green: preset.color[1], blue: preset.color[2])
        activeWritingPresetID = preset.id
    }



    private func openBrushLibrary(for mode: WorkspaceToolMode) {
        closePanels()
        brushLibraryMode = mode
        studio = true
        eraseInk = false
        smudgeInk = false
    }

    private func openSmudge() {
        let was = smudgeInk, wasOpen = studio
        closePanels()
        guard currentLayer?.kind == .raster, currentLayer?.brushDefinition != nil else {
            model.status = "Select a textured drawing layer to smudge."
            statusAlert = true
            return
        }
        eraseInk = false
        smudgeInk = true
        if was { studio = !wasOpen }
    }

    private func toggleWritingZoom() {
        closePanels()
        if writingMode { closeWritingZoom() } else { openWritingZoom() }
    }

    @State private var showingToolControls = false

    // Grouped by what the action works on. Page navigation, the outline and Writing zoom
    // live in the page menu, and Redo sits beside Undo, so none are repeated here.
    private var moreTools: some View {
        Menu {
            Section("Page") {
                Button("Page setup", systemImage: "doc.badge.gearshape") { closePanels(); showingSetups = true }
                Button("Edit calligraphy guides", systemImage: "ruler") { closePanels(); editingRuling = true }
                Button("Links and backlinks", systemImage: "link") { closePanels(); connectionsCategory = "Links"; connected = true }
                if page.referenceImage != nil {
                    Button(floatingReference ? "Close reference window" : "Reference window", systemImage: "photo.on.rectangle") {
                        closePanels(); floatingReference.toggle()
                    }
                } else {
                    PhotosPicker(selection: $referenceWindowPhoto, matching: .images) {
                        Label("Reference window…", systemImage: "photo.on.rectangle")
                    }
                }
                Button("Add sticky note", systemImage: "note.text.badge.plus") { closePanels(); addStickyNote() }
                Button("Contents", systemImage: "list.bullet.indent") { closePanels(); showingContents = true }
                if supportsMultipleWindows {
                    Button("Open in new window", systemImage: "rectangle.split.2x1") { closePanels(); openNotebookWindow(model.document.id) }
                }
                Button("Paste", systemImage: "doc.on.clipboard") { closePanels(); pasteClip() }
                PhotosPicker(selection: $clipPhoto, matching: .images) {
                    Label("Clip a photo…", systemImage: "paperclip")
                }
                if !returnTrail.isEmpty {
                    Button("Back to previous passage", systemImage: "arrow.uturn.left") { returnToPassage() }
                }
                Button {
                    closePanels()
                    focus = true
                } label: {
                    Label("Page only", systemImage: "viewfinder")
                    Text("Hold two fingers for page controls")
                }
            }
            Section("Tools") {
                Button("Tool controls", systemImage: "slider.horizontal.3") { closePanels(); showingToolControls = true }
                Button("Layers", systemImage: "square.on.square", action: toggleLayers)
                Button("Lasso", systemImage: "lasso") { toggleSelection(lasso: true) }
                Button("Transform", systemImage: "arrow.up.left.and.arrow.down.right") { toggleSelection(lasso: false) }
                Button("Smudge", systemImage: "hand.draw", action: openSmudge)
                if toolMode == .write, activeWritingLayer != nil, currentLayer?.isWritingBrushLayer == true {
                    Button("Writing brush settings", systemImage: "paintbrush.pointed") {
                        closePanels()
                        eraseInk = false
                        smudgeInk = false
                        showWritingBrushSettings = true
                    }
                }
                if eraseInk && activeEraserBrush != nil {
                    Button("Use round eraser", systemImage: "circle") {
                        if toolMode == .write {
                            writingEraserBrush = nil
                            writingEraserKey = nil
                        } else {
                            eraserBrush = nil
                            eraserBrushKey = nil
                        }
                    }
                }
                Button("Recognize handwriting", systemImage: "text.viewfinder") { closePanels(); recognizing = true }
            }
            Section("Notebook") {
                Button("Go to notebook or page", systemImage: "arrow.right.circle") { closePanels(); switching = true }
                Button("Today's page", systemImage: "calendar") { openTodayPage() }
                Button("Command palette", systemImage: "command") { closePanels(); commandPaletteOpen = true }
                Button("Search notebooks", systemImage: "magnifyingglass") { closePanels(); searchSeed = ""; searching = true }
                Button("Export notebook", systemImage: "square.and.arrow.up") { closePanels(); choosingExport = true }
                Button("Switch notebook", systemImage: "rectangle.stack", action: openLibrary)
            }
            Section("Panels") {
                ForEach(WorkspaceActionsSection.allCases) { section in
                    Button(section.rawValue, systemImage: section.symbol) { openActions(section) }
                }
            }
        } label: {
            ReleaseToolLabel(symbol: "ellipsis.circle")
        }.grimoireTip("More")
    }

    private var brushToolSelected: Bool {
        guard !eraseInk && !smudgeInk && !transforming else { return false }
        if toolMode == .write { return activeWritingLayer != nil && currentLayer?.isWritingBrushLayer == true }
        return currentLayer?.kind == .raster || currentLayer?.kind == .vectorInk
    }

    // MARK: Highlighter

    @State private var highlighting = false
    @State private var toast: GrimoireToast? = nil
    @State private var beforeHighlight: HighlightReturn? = nil
    @AppStorage("grimoire.highlighter.color") private var highlighterHex = Highlighter.colors[0]

    struct HighlightReturn {
        var layer: UUID?
        var color: Color
        var size: Double
    }

    private func startHighlighter() {
        closePanels()
        if toolMode != .write { setToolMode(.write) }
        eraseInk = false
        smudgeInk = false
        let below = activeWritingLayer
        var edited = page
        let id = Highlighter.ensure(on: &edited, below: below)
        if edited != page { model.execute([.replacePage(edited)]) }
        beforeHighlight = HighlightReturn(layer: below, color: inkColor, size: sizeDraft)
        selected = id
        inkColor = swatchColor(hex: highlighterHex)
        sizeDraft = LayerTree.find(edited.layers, id)?.brushSize ?? Highlighter.size
        highlighting = true
        Haptics.selection()
    }

    private func endHighlighter() {
        guard highlighting else { return }
        highlighting = false
        if let hex = currentHex() { highlighterHex = hex }
        if let before = beforeHighlight {
            if let layer = before.layer, LayerTree.contains(page.layers, layer) { selected = layer }
            inkColor = before.color
            sizeDraft = before.size
        }
        beforeHighlight = nil
    }

    private func chooseHighlightColor(_ hex: String) {
        highlighterHex = hex
        if highlighting { inkColor = swatchColor(hex: hex) } else { startHighlighter() }
    }

    private var highlighterTool: some View {
        Button {
            if highlighting { endHighlighter() } else { startHighlighter() }
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: "highlighter").font(.system(size: 19, weight: .medium))
                    .foregroundStyle(highlighting ? ReleaseAppearance.accent : Color.primary)
                Capsule().fill(swatchColor(hex: highlighterHex))
                    .frame(width: 14, height: 5)
                    .overlay(Capsule().strokeBorder(.black.opacity(0.25), lineWidth: 0.5))
                    .offset(x: 4, y: 2)
            }
            .frame(width: 44, height: 44)
            .background(highlighting ? ReleaseAppearance.selection : Color.clear, in: RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .grimoireTip("Highlighter", detail: "Highlights stay behind your writing. Touch and hold for colors.")
        .accessibilityAddTraits(highlighting ? .isSelected : [])
        .contextMenu {
            ForEach(Highlighter.colors.indices, id: \.self) { index in
                let hex = Highlighter.colors[index]
                Button {
                    chooseHighlightColor(hex)
                } label: {
                    Label(Highlighter.colorNames[index], systemImage: hex == highlighterHex ? "checkmark.circle.fill" : "circle.fill")
                }
            }
        }
    }

    private var eraserTool: some View {
        tool("eraser", "Eraser", active: eraseInk && !transforming) {
            let was = eraseInk, wasOpen = studio
            endHighlighter()
            closePanels()
            if toolMode == .write {
                eraseInk = !was
                smudgeInk = false
            } else {
                smudgeInk = false
                eraseInk = true
                if was && currentLayer?.kind == .raster && currentLayer?.brushDefinition != nil {
                    studio = !wasOpen
                }
            }
        }
    }

    private var colorsTool: some View {
        Button {
            let next = !colors
            closePanels()
            if next { colorSection = .wheel; colors = true }
        } label: {
            Circle()
                .fill(inkColor)
                .overlay { Circle().strokeBorder(.black.opacity(0.65), lineWidth: 1) }
                .frame(width: 25, height: 25)
                .padding(2)
                .background(.white.opacity(0.86), in: Circle())
                .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                .background(colors ? ReleaseAppearance.selection : Color.clear,
                            in: RoundedRectangle(cornerRadius: ReleaseAppearance.controlRadius))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .grimoireTip("Ink color")
        .accessibilityValue(currentHex().map { "#" + $0 } ?? "Current ink")
        .accessibilityAddTraits(colors ? .isSelected : [])
    }

    private var workspaceToolbar: some View {
        ViewThatFits(in: .horizontal) {
            AnyView(workspaceToolbarRow(showsTitle: true, showsPageArrows: true))
            AnyView(workspaceToolbarRow(showsTitle: true, showsPageArrows: false))
            AnyView(workspaceToolbarRow(showsTitle: false, showsPageArrows: false))
            ReleaseToolbarLayout {
                tool("books.vertical", "Library", action: openLibrary)
                HStack(spacing: 0) { inkingTool(labeled: false); nibTool }
                highlighterTool
                eraserTool
                colorsTool
                if guidesPinned { guidesButton(labeled: false) }
                workspaceUndoTool
                workspaceRedoTool
                workspacePagesMenu
                addPageTool(labeled: false)
                AnyView(moreTools)
            }
        }
        .padding(.horizontal, ReleaseAppearance.Spacing.control)
        .frame(maxWidth: .infinity)
        .background(ReleaseAppearance.chrome)
    }

    private func workspaceToolbarRow(showsTitle: Bool, showsPageArrows: Bool) -> some View {
        HStack(spacing: 0) {
            HStack(spacing: 0) {
                tool("books.vertical", "Library", action: openLibrary)
                if showsTitle { notebookSwitcher }
            }
            Spacer(minLength: showsTitle ? 12 : 4)
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                // The drawing tools share one well, set apart from undo and redo.
                HStack(spacing: 0) {
                    inkingTool(labeled: showsPageArrows)
                    nibTool
                    highlighterTool
                    eraserTool
                    colorsTool
                    if guidesPinned { guidesButton(labeled: false) }
                }
                .padding(.horizontal, 2)
                .background(ReleaseAppearance.tile.opacity(0.7), in: RoundedRectangle(cornerRadius: ReleaseAppearance.controlRadius + 2))
                HStack(spacing: 0) {
                    workspaceUndoTool
                    workspaceRedoTool
                }
            }.fixedSize(horizontal: true, vertical: false)
            Spacer(minLength: showsTitle ? 12 : 4)
            HStack(spacing: 0) {
                if model.document.bookID != nil {
                    tool("book", readingBookID == nil ? "Read" : "Close book", active: readingBookID != nil) { toggleBook() }
                }
                if showsPageArrows {
                    tool("chevron.left", "Previous page") { navigate(-1) }.disabled(pageIndex == 0)
                }
                workspacePagesMenu
                if showsPageArrows {
                    tool("chevron.right", "Next page") { navigate(1) }
                        .disabled(pageIndex + 1 >= model.document.pages.count)
                }
                addPageTool(labeled: showsTitle)
                AnyView(moreTools)
            }.fixedSize(horizontal: true, vertical: false)
        }
    }

    private var workspaceUndoTool: some View {
        tool("arrow.uturn.backward", "Undo") { model.undo() }.disabled(!model.history.canUndo)
    }

    private var workspaceRedoTool: some View {
        tool("arrow.uturn.forward", "Redo") { model.redo() }.disabled(!model.history.canRedo)
    }

    private var workspacePagesMenu: some View {
        Menu {
            Button("Previous page", systemImage: "chevron.left") { navigate(-1) }.disabled(pageIndex == 0)
            Button("Next page", systemImage: "chevron.right") { navigate(1) }
                .disabled(pageIndex + 1 >= model.document.pages.count)
            Button("Page thumbnails") { closePanels(); panelPlacement = .toolbarLeft; pages = true }
            Button("Notebook outline") { closePanels(); showingOutline = true }
            Button("Page setup") { closePanels(); showingSetups = true }
            Button(page.ruling?.visible == true ? "Hide guides" : "Show guides", action: toggleGuides)
            Button(guidesPinned ? "Unpin guides" : "Pin guides to toolbar",
                   systemImage: guidesPinned ? "pin.slash" : "pin") { guidesPinned.toggle() }
            Button("Edit guides") { closePanels(); editingRuling = true }
            Button(writingMode ? "Close writing zoom" : "Writing zoom", systemImage: "magnifyingglass",
                   action: toggleWritingZoom)
            if !returnTrail.isEmpty {
                Divider()
                Button("Back to previous passage", systemImage: "arrow.uturn.left") { returnToPassage() }
            }
        } label: {
            Text("\(pageIndex + 1) / \(model.document.pages.count)")
                .font(.subheadline.monospacedDigit().weight(.medium))
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 6)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Pages")
        .accessibilityValue("Page \(pageIndex + 1) of \(model.document.pages.count)")
    }

    func editableCanvas(_ entry: DomainPage, embedded: Bool, partner: Bool = false) -> some View {
        let layerID: UUID?
        if toolMode == .write && !transforming {
            layerID = partner ? WorkspaceToolMode.writingLayer(in: entry.layers, preferred: nil) : activeWritingLayer
        } else if partner {
            layerID = LayerTree.rows(entry.layers).first {
                [.raster, .ink, .vectorInk].contains($0.layer.kind) && $0.layer.assetID == nil &&
                LayerTree.isVisible(entry.layers, $0.id)
            }?.id
        } else {
            layerID = active
        }
        let documentID=model.document.id
        var display=entry
        if floatingReference { display.referenceImage = nil }
        if transforming && lassoMode,let region=lassoRegion,let original=lassoOriginal,LayerTree.find(entry.layers,original.id)==original,lassoTransform != LassoTransform(){
            if pixelMode,let source=pixelSource,let preview=PixelArtwork.moved(source,page:entry,region:region,transform:lassoTransform,preview:true){LayerTree.edit(&display.layers,original.id){$0.kind = .image;$0.payload=preview;$0.brushDefinition=nil}}
            else if !pixelMode,let artwork=try? LassoArtwork(layer:original,region:region),let preview=try? artwork.transformed(lassoTransform,region:region){LayerTree.edit(&display.layers,original.id){$0.payload=preview}}
        }
        if let soloLayer,entry.id==page.id{display.layers=LayerTree.solo(display.layers,id:soloLayer)}
        let advanceWriting: ((WritingViewport) -> Void)?
        if writingMode && writingAutoAdvance && !embedded && !transforming &&
            !eraseInk && !smudgeInk && !pickingColor {
            advanceWriting = { next in
                guard model.document.id == documentID, page.id == entry.id,
                      writingMode, writingAutoAdvance else { return }
                writingX = next.x
                writingY = next.y
            }
        } else {
            advanceWriting = nil
        }

        let single = !embedded && !partner && !writingMode
        let neighbors = neighborPages(of: entry.id)
        let saveTransform: (UUID, LayerTransform) -> Void = { id, transform in
            guard model.document.id == documentID,
                  var updated = model.document.pages.first(where: { $0.id == entry.id }),
                  LayerTree.edit(&updated.layers, id, { $0.transform = transform }) else { return }
            model.execute([.replacePage(updated)])
        }

        let saveArtwork: (UUID, UUID, Data) -> Void = { pid, lid, data in
            guard !transforming, model.document.id == documentID,
                  var updated = model.document.pages.first(where: { $0.id == pid }),
                  let layer = LayerTree.find(updated.layers, lid), layer.assetID == nil,
                  LayerTree.edit(&updated.layers, lid, { $0.payload = data }) else { return }
            let previousRevision = model.document.revision
            model.execute([.replacePage(updated)])
            guard model.document.revision != previousRevision else { return }
            eraseJoin.pageID = pid; eraseJoin.time = ProcessInfo.processInfo.systemUptime
            if partner {
                model.execute([.selectPage(pid)])
                DispatchQueue.main.async {
                    if page.id == pid {
                        selected = lid
                        syncToolControls()
                    }
                }
            }
            if automaticOCR && [.ink, .vectorInk, .raster].contains(layer.kind) {
                pendingRecognition = RecognitionRequest(notebookID: documentID, pageID: pid)
            }
            if !eraseInk && !smudgeInk { rememberColor() }
        }

        // A spread partner writes with its own stored brush, width and opacity.
        let partnerBrushLayer: DomainLayer? = toolMode == .write && partner
            ? LayerTree.find(entry.layers, layerID).flatMap { $0.isWritingBrushLayer ? $0 : nil } : nil
        let writingPartnerBrush = partnerBrushLayer?.brushDefinition.flatMap { try? NativeBrush.decode($0) }
        let usesPartnerStyle = partnerBrushLayer != nil && !eraseInk && !smudgeInk
        let canvasSize = usesPartnerStyle ? (partnerBrushLayer?.brushSize ?? writingPartnerBrush?.settings.size ?? toolSize) : toolSize
        let canvasOpacity = usesPartnerStyle ? (writingPartnerBrush?.settings.opacity ?? toolOpacity) : toolOpacity
        return NotebookCanvas(
            page: display, selected: layerID, fit: fit,
            eraseInk: eraseInk, smudgeInk: smudgeInk, liveSize: canvasSize, liveOpacity: canvasOpacity,
            liveColor: UIColor(inkColor), liveBrush: usesPartnerStyle ? writingPartnerBrush : toolBrush,
            shapedEraser: eraseInk && activeEraserBrush != nil, hoverEnabled: hoverOutline,
            tapShortcuts: touchUndo, pickingColor: pickingColor,
            onUndo: { model.undo() }, onRedo: { model.redo() }, onPickColor: { point in
                guard model.document.id == documentID else { return }
                pickColor(at: point, from: display)
            },
            transforming: transforming, wideGamut: wideGamut, liveMasks: liveMasks, embedded: embedded,
            writingWindow: !focus && writingMode && !embedded ? WritingViewport(x: writingX, y: writingY, zoom: writingZoom) : nil,
            onWritingAdvance: advanceWriting, lassoEnabled: transforming && lassoMode,
            lassoRegion: lassoRegion, lassoTransform: lassoTransform,
            onLasso: { captureLasso($0) }, onLassoMove: { lassoTransform = $0 },
            onTap: { toggleEraser() }, onSqueeze: { squeeze(at: $0) }, onTransform: saveTransform,
            objectFocus: embedded ? nil : objectFocus, exitPageOnly: focus ? { focus = false } : nil,
            pageMenu: focus ? { pageOnlyMenu = true } : nil, readingPosition: partner ? nil : readingPosition,
            holdToPick: holdToPickColor && !partner,
            onHoldPickedColor: { color in
                guard model.document.id == documentID else { return }
                inkColor = Color(uiColor: color)
                rememberColor()
            },
            palmGuard: palmGuard,
            fingerMovesPage: single && fingerPages,
            neighbors: neighbors,
            onTurnPage: { offset in
                guard model.document.id == documentID else { return }
                turnPage(from: entry.id, by: offset)
            },
            ribbon: single && showRibbon ? ribbonPlacement(on: entry.id) : nil,
            onRibbon: { action in
                guard model.document.id == documentID else { return }
                handleRibbon(action, on: entry.id)
            },
            attachments: single ? entry.attachmentList : nil,
            onAttachment: { action in
                guard model.document.id == documentID else { return }
                handleAttachment(action, on: entry.id)
            },
            pageStack: single && showPageEdges ? pageStack(of: entry.id) : nil,
            riffle: single && fingerPages ? model.document.pages : [],
            onRiffle: { index in
                guard model.document.id == documentID, model.document.pages.indices.contains(index) else { return }
                selectPage(model.document.pages[index].id)
            },
            onEraseHighlights: { pid, path, radius in
                guard model.document.id == documentID else { return }
                eraseHighlights(on: pid, path: path, radius: radius)
            },
            onPencilLift: { pid, y in
                guard model.document.id == documentID, !eraseInk,
                      let current = model.document.pages.first(where: { $0.id == pid }),
                      EndlessPage.shouldGrow(current, afterWritingAt: y) else { return }
                extendPage(pid, automatic: true)
            },
            changed: saveArtwork
        ).id(entry.id)
    }
    var continuousCanvas:some View {
        GeometryReader { proxy in
            let width=max(1,min(proxy.size.width-32,900))
            ScrollView(.vertical){LazyVStack(spacing:16){
                ForEach(model.document.pages){entry in
                    VStack(spacing:4){
                        if entry.id==page.id {
                            editableCanvas(entry,embedded:true).frame(width:width,height:width*CGFloat(entry.height/entry.width))
                        }else{
                            Button{selectPage(entry.id);scrollPage=entry.id}label:{PagePreview23(page:entry,maxWidth:width,maxDimension:1024).frame(width:width,height:width*CGFloat(entry.height/entry.width))}.buttonStyle(.plain).accessibilityLabel("Edit \(entry.name)")
                        }
                        Text(entry.name).font(.caption2).foregroundStyle(entry.id==page.id ? ReleaseAppearance.accent : Color.secondary)
                    }.id(entry.id)
                }
                Button{newPage()}label:{Label("Add page",systemImage:"plus.rectangle.on.rectangle").padding(12)}.buttonStyle(.bordered)
            }.scrollTargetLayout().padding(.vertical,12).frame(maxWidth:.infinity)}
            .scrollPosition(id:$scrollPage,anchor:.center)
            .onAppear{scrollPage=page.id}
            .onChange(of:scrollPage){_,id in if let id=id,id != page.id {selectPage(id)}}
            .onChange(of:page.id){_,id in if scrollPage != id {scrollPage=id}}
        }.id(model.document.id)
    }
    var body: some View {
        AnyView(workspaceBody)
            .overlay { if let openingCover { CoverOpeningView(cover: openingCover) { self.openingCover = nil } } }
            .overlay { if library { releaseGallery } }
            .grimoireHoverHost()
            .tint(ReleaseAppearance.accent)
            .preferredColorScheme(ReleaseAppearance.scheme(appearance))
            .sheet(isPresented: $settingsOpen) { releaseSettings.grimoireHoverHost() }
            .sheet(isPresented: $showingToolControls) { workspaceToolControlsSheet }
            .onChange(of: page.id) { _, _ in pendingRecognition = nil; refreshIndexPage() }
            .sheet(item: $editingIndex) { target in
                PageIndexQuerySheet(document: model.document, templates: templateLibrary.load(),
                                    query: target.pageID.flatMap { id in model.document.pages.first { $0.id == id }?.indexQuery },
                                    indexPageID: target.pageID) { query in saveIndex(query, pageID: target.pageID) }
            }
            .sheet(isPresented: $listingIndex) {
                if let query = page.indexQuery {
                    PageIndexListSheet(query: query, rows: PageIndex.rows(model.document, query, excluding: page.id),
                                       open: { selectPage($0) }, edit: { editingIndex = IndexEdit(pageID: page.id) })
                }
            }
            .onChange(of: model.document.id) { _, _ in
                // A book stays open only beside its own notes.
                if readingBookID != model.document.bookID { readingBookID = nil; bookJump = nil }
            }
            .onAppear {
                restoreNotebookLayout()
                restoreInkAndTool()
                restorePassageAtLaunch()
                if let requestedNotebook, requestedNotebook != model.document.id, model.books.contains(requestedNotebook) {
                    openFromLibrary(requestedNotebook)
                }
            }
            .onChange(of: inkColor) { _, _ in storeInk() }
            .onChange(of: eraseInk) { _, _ in storeTool() }
            .onChange(of: smudgeInk) { _, _ in storeTool() }
            .task(id: automaticOCR && !recognizing && scenePhase == .active ? pendingRecognition : nil) {
                guard automaticOCR, !recognizing, scenePhase == .active,
                      let request = pendingRecognition else { return }
                do {
                    try await indexHandwritingAfterPause(model, notebookID: request.notebookID,
                                                         pageID: request.pageID, language: recognitionLanguage)
                } catch is CancellationError {
                    return
                } catch {
                    model.status = "Automatic recognition failed. \(error.localizedDescription)"
                }
            }
    }
    private var workspaceBody: some View {
        // Type erasure bounds SwiftUI's generic nesting; without it the runtime
        // overflows the device's main-thread stack resolving this view's type.
        AnyView(workspaceLookupSheets)
            .alert("Notebook status", isPresented: $statusAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.status)
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: importFormat?.allowedTypes ?? [.json, .pdf, .svg, .data, .folder]) { result in
                handleWorkspaceImport(result)
            }
            .fileExporter(isPresented: $exporting, document: export, contentType: exportType,
                          defaultFilename: exportName) { result in
                // Release the exported bytes whether it was saved, canceled or failed.
                export = ExportFile(data: Data())
                switch result {
                case .success:
                    showToast("Exported", symbol: "checkmark.circle.fill")
                    Haptics.success()
                case .failure(let error):
                    model.status = "Export was not saved. \(error.localizedDescription)"
                    statusAlert = true
                }
            }
    }

    // MARK: Ribbon bookmark and page turns

    private func neighborPages(of id: UUID) -> (previous: DomainPage?, next: DomainPage?) {
        let pages = model.document.pages
        guard let index = pages.firstIndex(where: { $0.id == id }) else { return (nil, nil) }
        let previous: DomainPage? = index > 0 ? pages[index - 1] : nil
        let next: DomainPage? = index + 1 < pages.count ? pages[index + 1] : nil
        return (previous, next)
    }

    private func pageStack(of id: UUID) -> (before: Int, after: Int)? {
        let pages = model.document.pages
        guard let index = pages.firstIndex(where: { $0.id == id }) else { return nil }
        return (index, pages.count - index - 1)
    }

    private func turnPage(from id: UUID, by offset: Int) {
        let pages = model.document.pages
        guard let index = pages.firstIndex(where: { $0.id == id }), pages.indices.contains(index + offset) else { return }
        selectPage(pages[index + offset].id)
    }

    private func ribbonPlacement(on id: UUID) -> RibbonView.Placement {
        guard let marked = model.document.ribbonPageID,
              model.document.pages.contains(where: { $0.id == marked }) else { return .loose }
        return marked == id ? .here : .elsewhere
    }

    private func handleRibbon(_ action: RibbonView.Action, on id: UUID) {
        guard model.document.pages.contains(where: { $0.id == id }) else { return }
        switch action {
        case .goToMarked:
            guard let marked = model.document.ribbonPageID, marked != page.id else { return }
            Haptics.tap()
            selectPage(marked)
        case .placeHere:
            let previous = model.document.ribbonPageID
            model.execute([.setRibbon(id)])
            Haptics.selection()
            showToast("Ribbon marks this page", symbol: "bookmark.fill", undo: {
                model.execute([.setRibbon(previous.flatMap { old in model.document.pages.contains { $0.id == old } ? old : nil })])
            })
        case .remove:
            model.execute([.setRibbon(nil)])
            Haptics.selection()
        }
    }

    // MARK: Sticky notes and paper clips

    private func editAttachments(on id: UUID, _ change: (inout DomainPage) -> Void) {
        guard var target = model.document.pages.first(where: { $0.id == id }) else { return }
        let before = target.attachments
        change(&target)
        guard target.attachments != before else { return }
        model.execute([.replacePage(target)])
    }

    private func handleAttachment(_ action: AttachmentAction, on id: UUID) {
        guard let source = model.document.pages.first(where: { $0.id == id }) else { return }
        switch action {
        case .edit(let item):
            guard let attachment = source.attachmentList.first(where: { $0.id == item }) else { return }
            editingAttachment = AttachmentEditTarget(pageID: id, attachment: attachment)
        case let .move(item, dx, dy):
            editAttachments(on: id) { target in
                guard let moved = target.attachmentList.first(where: { $0.id == item })?
                    .moved(by: dx, dy, pageWidth: target.width, pageHeight: target.height) else { return }
                target.updateAttachment(item) { $0 = moved }
                target.bringAttachmentToFront(item)
            }
        case .fold(let item):
            Haptics.selection()
            editAttachments(on: id) { $0.updateAttachment(item) { $0.folded = $0.folded == true ? nil : true } }
        case let .color(item, name):
            Haptics.selection()
            editAttachments(on: id) { $0.updateAttachment(item) { $0.color = name } }
        case .front(let item):
            editAttachments(on: id) { $0.bringAttachmentToFront(item) }
        case .remove(let item):
            let kind = source.attachmentList.first(where: { $0.id == item })?.kind
            editAttachments(on: id) { $0.removeAttachment(item) }
            Haptics.tap()
            showToast(kind == .clip ? "Clip removed" : "Note peeled off", symbol: "trash", undo: { model.undo() })
        }
    }

    private func addStickyNote() {
        let target = page
        guard target.attachmentList.count < PageAttachment.maxCount else {
            showToast("This page holds as many notes as it can", symbol: "exclamationmark.triangle")
            return
        }
        let count = target.attachmentList.count
        var note = PageAttachment.note(on: target, color: lastNoteColor, seed: count)
        // Each new note lands a little below the last, like a stack being fanned out.
        let offset = Double(count % 6) * 28
        note = note.moved(by: -offset, offset, pageWidth: target.width, pageHeight: target.height)
        editAttachments(on: target.id) { _ = $0.addAttachment(note) }
        Haptics.tap()
        editingAttachment = AttachmentEditTarget(pageID: target.id, attachment: note)
    }

    private var lastNoteColor: String {
        model.document.pages.lazy.flatMap(\.attachmentList).last(where: { $0.kind == .note })?.color ?? "Yellow"
    }

    private func addClip(_ item: PhotosPickerItem?) {
        guard let item else { return }
        let notebookID = model.document.id, pageID = page.id
        Task { @MainActor in
            defer { if clipPhoto == item { clipPhoto = nil } }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data), image.size.width > 0, image.size.height > 0,
                  model.document.id == notebookID,
                  let target = model.document.pages.first(where: { $0.id == pageID }) else {
                showToast("That photo could not be clipped", symbol: "exclamationmark.triangle")
                return
            }
            // Small enough to keep notebooks light, sharp enough for a close look.
            var side: CGFloat = 1400, quality: CGFloat = 0.82
            var bytes = Data()
            for _ in 0..<5 {
                let scale = min(1, side / max(image.size.width, image.size.height))
                let size = CGSize(width: max(1, (image.size.width * scale).rounded()), height: max(1, (image.size.height * scale).rounded()))
                let format = UIGraphicsImageRendererFormat()
                format.scale = 1
                format.opaque = true
                bytes = UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: quality) { _ in
                    image.draw(in: CGRect(origin: .zero, size: size))
                }
                if bytes.count <= PageAttachment.maxImageBytes { break }
                side *= 0.75
                quality = max(0.6, quality - 0.08)
            }
            guard bytes.count <= PageAttachment.maxImageBytes else { return }
            let clip = PageAttachment.clip(on: target, image: bytes, aspect: Double(image.size.width / image.size.height),
                                           seed: target.attachmentList.count)
            var added = false
            editAttachments(on: pageID) { added = $0.addAttachment(clip) }
            if added {
                Haptics.tap()
                showToast("Photo clipped to the page", symbol: "paperclip", undo: { model.undo() })
            } else {
                showToast("This page holds as many clips as it can", symbol: "exclamationmark.triangle")
            }
        }
    }

    private func showToast(_ text: String, symbol: String, undo: (() -> Void)? = nil) {
        toast = GrimoireToast(text: text, symbol: symbol, actionTitle: undo == nil ? nil : "Undo", action: undo)
    }

    private var workspaceLookupSheets: some View {
        AnyView(workspaceManuscriptSheets)
            .sheet(isPresented: $recognizing) {
                HandwritingPanel28(model: model, pageID: page.id, notebookID: model.document.id)
            }
            .sheet(isPresented: $overview) { overviewPanel }
            .sheet(isPresented: $creatingNotebook) {
                CreateNotebookSheet(folders: InterfaceLibrary.folderTree(Array(folders.values)), onCreate: createNotebook)
                    .grimoireHoverHost()
            }
            .sheet(isPresented: $choosingImport, onDismiss: finishImportSelection) {
                NotebookImportSheet(conflict: $backupConflict) { format in
                    importFormat = format
                    choosingImport = false
                }
            }
            .sheet(isPresented: $choosingExport, onDismiss: exportSelection) {
                NotebookExportSheet(title: model.document.title, dpi: page.effectiveDPI,
                                    pageCount: model.document.pages.count) { request in
                    pendingExport = request
                    choosingExport = false
                }
            }
            .sheet(isPresented: $choosingPageTemplate) {
                PageTemplateSheet(library: templateLibrary, previous: page,
                                  context: TemplateClock.context(pageNumber: (model.document.pages.firstIndex { $0.id == page.id } ?? 0) + 2,
                                                                 notebook: model.document.title),
                                  insert: { template, values in insertTemplatePage(template, values: values) },
                                  madeCount: { template in pagesMade(from: template) },
                                  updatePages: { template in updatePages(from: template) })
                    .grimoireHoverHost()
            }
            .sheet(item: $savingTemplatePage, onDismiss: {
                if let template = replacedTemplate, pagesMade(from: template) > 0 { offeringTemplateUpdate = template }
                replacedTemplate = nil
            }) { source in
                SaveTemplateSheet(library: templateLibrary, page: source) { template, replaced in
                    if replaced { replacedTemplate = template }
                }
            }
            .confirmationDialog("Update pages made from this template?",
                                isPresented: Binding(get: { offeringTemplateUpdate != nil }, set: { if !$0 { offeringTemplateUpdate = nil } }),
                                titleVisibility: .visible, presenting: offeringTemplateUpdate) { template in
                let count = pagesMade(from: template)
                Button("Update \(count) page\(count == 1 ? "" : "s")") { updatePages(from: template); offeringTemplateUpdate = nil }
                Button("Only new pages", role: .cancel) { offeringTemplateUpdate = nil }
            } message: { _ in
                Text("Paper, where text boxes sit and how they look, parts added to the template and linked components follow it. Writing, drawing and field values stay as they are. Undo puts the pages back.")
            }
            .sheet(item: $editingProperties) { source in
                PagePropertiesSheet(page: source) { properties in
                    guard var updated = model.document.pages.first(where: { $0.id == source.id }) else { return }
                    updated.properties = properties
                    model.execute([.replacePage(updated)])
                }
            }
            .sheet(isPresented: $choosingPaper) {
                AddPaperTemplateSheet(presets: paperPresets,
                                      current: PaperPreset(style: page.paperStyle, spacing: page.paperSpacing),
                                      currentHasImage: page.paperBackground != nil) { preset, image in
                    appendPage(template: preset, image: image)
                }.grimoireHoverHost()
            }
            .sheet(isPresented: $showWritingPresetEditor) {
                WritingPresetEditor(presets: writingPresetsBinding, saveCurrent: saveWritingPreset, apply: applyWritingPreset)
            }
    }

    private var workspaceManuscriptSheets: some View {
        AnyView(workspaceConnectionSheets)
            .sheet(isPresented: $showingSetups) {
                PageSetupLibrary(model: model, page: page,
                    changePaper: { style in edit { $0.paperStyle = style } },
                    changeRuling: { ruling in edit { $0.ruling = ruling } },
                    loadTexture: { loadNotebookImage($0, reference: false) },
                    removeTexture: { edit { $0.paperBackground = nil } }, capture: { name in
                    var pen = currentLayer
                    if activeWritingLayer != nil {
                        pen?.brushSize = sizeDraft
                        if pen?.kind == .vectorInk {
                            var profile = pen?.vectorBrushProfile ?? VectorBrushProfile(name: "Pen", size: sizeDraft, opacity: opacityDraft, pressureGamma: 1, response: 1, pressureEnabled: true)
                            profile.opacity = opacityDraft
                            pen?.vectorBrushProfile = profile
                        }
                        if var brush = activeBrush, pen?.isWritingBrushLayer == true {
                            brush.settings.opacity = opacityDraft
                            pen?.brushDefinition = try? JSONEncoder().encode(brush)
                        }
                    }
                    return ManuscriptSetup(name: name, page: page, pen: pen, color: guidedRGBA.map { Float($0) })
                }, apply: { setup in
                    var updated = page
                    let nib = setup.apply(to: &updated)
                    model.execute([.replacePage(updated)])
                    setToolMode(.write)
                    selected = nib
                    writingLayers[page.id] = nib
                    if let rgba = updated.layers.last?.inkRGBA, rgba.count >= 3 {
                        inkColor = Color(red: Double(rgba[0]), green: Double(rgba[1]), blue: Double(rgba[2]))
                    }
                    if let layer = updated.layers.last, layer.kind == .ink, let alpha = layer.inkRGBA?.last {
                        writingPresetInkOpacity = (nib, Double(alpha))
                    }
                    eraseInk = false
                    smudgeInk = false
                    syncToolControls()
                })
            }
            .sheet(isPresented: $showingOutline) {
                NotebookOutlinePanel(
                    model: model, current: page.id, open: selectPage,
                    openConnections: { category in
                        // Present Connections after the outline sheet has finished closing.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                            connectionsCategory = category
                            connected = true
                        }
                    },
                    backToPassage: returnTrail.isEmpty ? nil : {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { returnToPassage() }
                    }
                )
            }
            .sheet(isPresented: $editingRuling) {
                CalligraphyGuidePanel(draft: page.ruling.flatMap { $0.valid ? $0 : nil } ?? CalligraphyRuling()) { ruling in
                    edit { $0.ruling = ruling }
                }
            }
            .sheet(isPresented: $editingPageSettings) { pageSettingsPanel }
    }

    private var workspaceConnectionSheets: some View {
        AnyView(workspaceEditingSheets)
            .sheet(isPresented: $commandPaletteOpen, onDismiss: {
                let action = pendingCommand
                pendingCommand = nil
                action?()
            }) {
                CommandPaletteView(commands: paletteCommands) { command in
                    pendingCommand = command.run
                    commandPaletteOpen = false
                }
            }
            .sheet(isPresented: $switching, onDismiss: {
                if searchAfterSwitcher { searchAfterSwitcher = false; searching = true }
            }) {
                QuickSwitcherView(model: model, onOpen: { item in
                    guard model.open(item.notebookID) else { return false }
                    if let pageID = item.pageID { model.execute([.selectPage(pageID)]) }
                    return true
                }, onSearchEverything: { text in
                    searchSeed = text
                    searchAfterSwitcher = true
                    switching = false
                })
            }
            .sheet(isPresented: $searching) {
                GlobalSearch28(model: model, initialQuery: searchSeed) { hit in
                    guard model.open(hit.notebookID) else { return false }
                    model.execute([.selectPage(hit.pageID)])
                    selected = hit.layerID
                    return true
                }
            }
            .sheet(isPresented: $connected, onDismiss: revealLinkedObject) {
                ConnectionsPanel(model: model, pageID: page.id, openPage: followPage, onOpenObject: followObject,
                                 requestedCategory: $connectionsCategory).grimoireHoverHost()
            }
            .sheet(isPresented: $assetsOpen) {
                ReusableAssetsPanel(model: model, pageID: page.id, selected: active, onInsert: { selected = $0 })
                    .grimoireHoverHost()
            }
    }

    private var workspaceEditingSheets: some View {
        AnyView(workspaceSelectionEvents)
            .sheet(isPresented: $showWritingBrushSettings) { writingBrushSettings }
            .onChange(of: model.document.id) { _, _ in resetWorkspaceForNotebook() }
            .sheet(isPresented: $editingVectorHandles) {
                if let original = lassoOriginal {
                    VectorHandleEditor(layer: original, indices: vectorHandleIndices) { data in
                        guard currentLayer == original else { return }
                        updateLayer(original.id) { $0.payload = data }
                        clearLasso()
                    }
                }
            }
            .sheet(item: $adjustmentLayer) { target in
                let original = adjustmentOriginal ?? target
                ImageAdjustmentPanel(layer: target, convertsLayer: original.kind != .image) { data in
                    guard LayerTree.find(page.layers, original.id) == original else { return }
                    if original.kind == .image {
                        updateLayer(original.id) { $0.payload = data }
                    } else {
                        var flat = target
                        flat.payload = data
                        edit { p in LayerTree.edit(&p.layers, original.id) { $0 = flat } }
                        selected = original.id
                    }
                }
            }
            .sheet(item: $fillReference) { reference in
                ReferenceFillPanel(page: page, reference: reference, ink: inkColor) { data, above in
                    guard LayerTree.find(page.layers, reference.id) == reference else { return }
                    let fill = DomainLayer(name: reference.name + " fill", kind: .image, payload: data)
                    edit { page in
                        LayerTree.siblings(&page.layers, reference.id) { siblings, index in
                            siblings.insert(fill, at: above ? index + 1 : index)
                        }
                    }
                    selected = fill.id
                    soloLayer = nil
                }
            }
            .sheet(item: $maskEditor) { layer in
                PaintMaskPanel(page: page, original: layer) { data in
                    guard currentLayer == layer else { return }
                    updateLayer(layer.id) { $0.maskPNG = data }
                }
            }
    }

    private var workspaceSelectionEvents: some View {
        AnyView(workspaceNotebookSheets)
            .onChange(of: page.id) { _, _ in resetWorkspaceForPage() }
            .onChange(of: active) { _, next in updateWorkspaceSelection(next) }
            .onChange(of: currentLayer?.brushSize) { _, _ in syncSize() }
            .onChange(of: currentLayer?.brushDefinition) { _, _ in
                if toolMode == .write { syncToolControls() }
            }
    }

    private var workspaceNotebookSheets: some View {
        AnyView(workspaceSceneEvents)
            .sheet(isPresented: $notebookTools) { notebookToolsPanel }
            .sheet(isPresented: $restoreHistory) { historyPanel }
            .sheet(isPresented: $backupSheet, onDismiss: cleanupBackupExport) {
                if let folder = backupFolder {
                    BackupExportPicker(url: folder, onSaved: {
                        lastBackup = Date().timeIntervalSince1970
                        Haptics.success()
                        showToast("Backup saved", symbol: "externaldrive.badge.checkmark")
                    }, onFinished: { backupSheet = false })
                }
            }
    }

    private var workspaceSceneEvents: some View {
        AnyView(workspaceLayout)
            .onChange(of: hasWorkspacePanel) { _, visible in
                if !visible { panelPlacement = .toolbar }
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase != .active else { return }
                if panelPlacement.isContextual { closePanels() }
                rememberPassagePosition()
                model.save()
            }
    }

    /// Hardware keyboard shortcuts (GRI-1104). They are listed when ⌘ is held. No single-letter
    /// keys, so typing in a field never triggers them; undo and redo pause while a panel is open.
    private var workspaceKeyboardShortcuts: some View {
        Group {
            Button("Undo") { model.undo() }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!model.history.canUndo || hasWorkspacePanel)
            Button("Redo") { model.redo() }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!model.history.canRedo || hasWorkspacePanel)
            Button("Previous page") { navigate(-1) }
                .keyboardShortcut("[", modifiers: .command)
                .disabled(pageIndex == 0)
            Button("Next page") { navigate(1) }
                .keyboardShortcut("]", modifiers: .command)
                .disabled(pageIndex + 1 >= model.document.pages.count)
            Button("Add page") { newPage() }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("Copy") { copySelection() }
                .keyboardShortcut("c", modifiers: .command)
                .disabled(hasWorkspacePanel && !transforming)
            Button("Cut") { copySelection(cut: true) }
                .keyboardShortcut("x", modifiers: .command)
                .disabled(hasWorkspacePanel && !transforming)
            Button("Paste") { pasteClip() }
                .keyboardShortcut("v", modifiers: .command)
                .disabled(hasWorkspacePanel && !transforming)
            Button("Duplicate selection") { duplicateSelection() }
                .keyboardShortcut("d", modifiers: .command)
                .disabled(!canEditSelection)
            Button("Search notebooks") { closePanels(); searchSeed = ""; searching = true }
                .keyboardShortcut("f", modifiers: .command)
            Button("Go to notebook or page") { closePanels(); switching = true }
                .keyboardShortcut("o", modifiers: .command)
            Button("Command palette") { closePanels(); commandPaletteOpen = true }
                .keyboardShortcut("p", modifiers: .command)
            Button("Today's page") { openTodayPage() }
                .keyboardShortcut("t", modifiers: [.command, .shift])
            Button("Export") { closePanels(); choosingExport = true }
                .keyboardShortcut("e", modifiers: .command)
            Button("Library") { openLibrary() }
                .keyboardShortcut("l", modifiers: [.command, .shift])
            Button("Settings") { closePanels(); settingsOpen = true }
                .keyboardShortcut(",", modifiers: .command)
            Button(focus ? "Show toolbar" : "Page only") { focus.toggle() }
                .keyboardShortcut("f", modifiers: [.command, .control])
        }
        .frame(width: 0, height: 0)
        .opacity(0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var workspaceLayout: some View {
        VStack(spacing: 0) {
            if !focus { AnyView(workspaceHeader) }
            AnyView(workspacePageArea)
                .overlay(alignment: .bottomLeading) {
                    if !welcomeSeen && !focus { AnyView(WelcomeCard { welcomeSeen = true }.padding(16)) }
                }
                .grimoireToast($toast)
        }
        .background(AnyView(workspaceKeyboardShortcuts))
        .onChange(of: page.id) { _, _ in endHighlighter() }
        .onChange(of: referenceWindowPhoto) { _, item in openReferenceWindow(item) }
        .onChange(of: clipPhoto) { _, item in addClip(item) }
        .sheet(item: $editingTextBox) { target in
            if let source = model.document.pages.first(where: { $0.id == target.pageID }),
               let layer = LayerTree.find(source.layers, target.layerID) {
                TextBoxEditor(text: layer.payload.flatMap { String(data: $0, encoding: .utf8) } ?? "",
                              style: layer.textBox ?? TextBoxStyle.standard(on: source),
                              pageWidth: source.width,
                              openInBook: layer.bookLink.map { link -> () -> Void in { bookJump = link; readingBookID = link.bookID } },
                              note: layer.indexText == true ? "The index writes this list and rewrites it when it refreshes. Change what it lists with Edit on the index banner; the box's size and place are yours." : nil) { text, style in
                    guard var updated = model.document.pages.first(where: { $0.id == target.pageID }),
                          LayerTree.edit(&updated.layers, target.layerID, { $0.payload = Data(text.utf8); $0.textBox = style }) else { return }
                    model.execute([.replacePage(updated)])
                }
            }
        }
        .sheet(isPresented: $showingContents) {
            ContentsSheet(contents: NotebookContents(model.document), current: page.id,
                          open: { id in showingContents = false; selectPage(id) },
                          insertPage: { showingContents = false; insertContentsPage() })
        }
        .sheet(item: $editingAttachment) { target in
            AttachmentEditor(original: target.attachment, onSave: { updated in
                editAttachments(on: target.pageID) { $0.updateAttachment(updated.id) { $0 = updated } }
            }, onDelete: {
                handleAttachment(.remove(target.attachment.id), on: target.pageID)
            }, onFront: {
                editAttachments(on: target.pageID) { $0.bringAttachmentToFront(target.attachment.id) }
            })
        }
        .ignoresSafeArea(.container, edges: focus ? .all : [])
        // Fill the home-indicator inset with the desk color; content stays in the safe area.
        .background(Color(uiColor: ReleaseAppearance.desk).ignoresSafeArea())
        .onChange(of: focus) { _, active in
            if active && !focusHintSeen { showFocusHint = true; focusHintSeen = true }
        }
        .alert("Page only", isPresented: $showFocusHint) {
            Button("Continue") {}
        } message: { Text("Hold two fingers on the page to turn pages, add a page, or show the toolbar.") }
        .confirmationDialog("Page controls", isPresented: $pageOnlyMenu) {
            Button("Previous page") { navigate(-1) }.disabled(pageIndex == 0)
            Button("Next page") { navigate(1) }.disabled(pageIndex + 1 >= model.document.pages.count)
            Button("Add page") { newPage() }
            Button("Show toolbar") { focus = false }
            Button("Cancel", role: .cancel) {}
        }
        .accessibilityAction(.escape) {
            if focus { focus = false }
        }
        .statusBarHidden(focus)
        .persistentSystemOverlays(focus ? .hidden : .automatic)
    }

    private var workspaceHeader: some View {
        VStack(spacing: 0) {
            AnyView(workspaceToolbar)
            Divider()
        }
    }

    private var workspacePageArea: some View {
        GeometryReader { geometry in
            let docked = layers && dockLayersInLandscape && !focus &&
                geometry.size.width >= 980 && geometry.size.width > geometry.size.height
            HStack(spacing: 0) {
                let hasRailSpace = toolMode != .write || geometry.size.width >= 980
                let showsPages = showPageRail && !focus && horizontalSizeClass == .regular && hasRailSpace
                if let bookID = readingBookID, !focus {
                    AnyView(bookPane(bookID)).frame(width: max(360, geometry.size.width * 0.48))
                    Divider()
                }
                if showsPages && docked { AnyView(pageRail) }
                AnyView(workspaceCanvas)
                if showsPages && !docked { AnyView(pageRail) }
                if docked {
                    Divider()
                    AnyView(layerPanel).frame(width: 320).background(ReleaseAppearance.panel)
                }
            }
            .overlay(alignment: .topTrailing) { if !focus { AnyView(workspacePanelOverlay(dockedLayers: docked)) } }
        }
    }

    private var workspaceCanvas: some View {
        ZStack {
            AnyView(workspaceCanvasContent)
                .allowsHitTesting(!model.following)
                .onDrop(of: NotebookDrag.dropTypes, isTargeted: nil) { providers in
                    guard !model.following else { return false }
                    return NotebookDrag.load(providers) { payload in receiveDrop(payload) }
                }
                .overlay(alignment: .top) {
                    if model.following {
                        FollowingBanner { model.editHere() }.padding(.top, 8)
                    } else if !focus, let query = page.indexQuery {
                        PageIndexBanner(count: PageIndex.rows(model.document, query, excluding: page.id).count,
                                        open: { listingIndex = true },
                                        edit: { editingIndex = IndexEdit(pageID: page.id) })
                            .padding(.top, 8)
                    }
                }
            if !focus && toolMode == .draw && showSidebar && !precisionMode {
                AnyView(workspaceDrawingControls)
            }
            if !focus && toolMode == .write && activeWritingLayer == nil && !precisionMode && !transforming && !pickingColor {
                AnyView(workspaceWritingPrompt)
            }
            if !focus && pickingColor { AnyView(workspaceColorPrompt) }
            if !focus, floatingReference, let data = page.referenceImage, let image = UIImage(data: data) {
                AnyView(floatingReferencePanel(image))
            }
        }
    }

    @ViewBuilder
    private var workspaceCanvasContent: some View {
        if !focus && precisionMode {
            AnyView(precisionWorkspace)
        } else if !focus && writingMode {
            AnyView(writingWorkspace)
        } else if !focus && spreadMode {
            AnyView(spreadCanvas)
        } else if !focus && continuous {
            AnyView(continuousCanvas)
        } else {
            AnyView(editableCanvas(page, embedded: false))
        }
    }

    private var workspaceToolControlsSheet: some View {
        NavigationStack {
            Form {
                // Sliders in a Form hide their labels, so each gets a visible name and value.
                Section("Stroke") {
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent("Size") {
                            Text("\(toolSize.formatted(.number.precision(.fractionLength(0...1)))) pt")
                                .monospacedDigit()
                        }
                        Slider(value: sizeFraction, in: 0...1, onEditingChanged: commitToolSize) {
                            Text("Size")
                        }
                        .accessibilityValue("\(toolSize.formatted(.number.precision(.fractionLength(0...2)))) points")
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        LabeledContent(smudgeInk ? "Strength" : "Opacity") {
                            Text("\(Int((toolOpacity * 100).rounded()))%").monospacedDigit()
                        }
                        Slider(value: toolOpacityBinding, in: 0.01...1) {
                            Text(smudgeInk ? "Strength" : "Opacity")
                        }
                    }
                }
                .listRowBackground(ReleaseAppearance.panel)
                Section {
                    Toggle("Show painting controls on canvas", isOn: $showSidebar)
                    if showSidebar {
                        Picker("Painting controls side", selection: $rightControls) {
                            Text("Left").tag(false)
                            Text("Right").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityHint("Choose the side that suits your drawing hand.")
                    }
                } header: {
                    Text("Painting controls")
                } footer: {
                    Text("A size and opacity rail beside the page while painting.")
                }
                .listRowBackground(ReleaseAppearance.panel)
                if let brush = toolBrush {
                    Section("Brush") {
                        HStack(spacing: 12) {
                            BrushSwatch(source: .native(brush), width: min(toolSize, 18), opacity: toolOpacity,
                                        placeholder: Image(systemName: "paintbrush.pointed"))
                                .frame(width: 96, height: 40)
                                .accessibilityHidden(true)
                            Text(brush.name).font(.subheadline)
                        }
                        .accessibilityElement(children: .combine)
                        Button("Brush Library and Studio", systemImage: "paintbrush.pointed") {
                            showingToolControls = false
                            // Open the panel once the sheet has closed.
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { openBrushLibrary(for: toolMode) }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .grimoireSheetSurface()
            .tint(ReleaseAppearance.accent)
            .navigationTitle("Tool controls")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { showingToolControls = false }.fontWeight(.semibold) }
        }
        .presentationDetents([.medium, .large])
    }

    private func commitToolSize(_ editing: Bool) {
        guard !editing, !eraseInk, !smudgeInk, let id = active else { return }
        updateLayer(id) { $0.brushSize = sizeDraft }
    }

    private var workspaceDrawingControls: some View {
        GeometryReader { geometry in
            let panelHeight: Double = eraseInk && eraserBrush != nil ? 560 : 510
            if Double(geometry.size.height) >= panelHeight && !dynamicTypeSize.isAccessibilitySize {
                let center = ToolInteraction.sidebarCenter(
                    height: Double(geometry.size.height), panelHeight: panelHeight, fraction: sidebarPosition
                )
                sideControls
                    .frame(maxWidth: .infinity, alignment: rightControls ? .trailing : .leading)
                    .padding(.horizontal, 5)
                    .position(x: geometry.size.width / 2, y: CGFloat(center))
            } else {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    notebookControls
                }
            }
        }
    }

    private var workspaceWritingPrompt: some View {
        let hasLayer = WorkspaceToolMode.writingLayer(in: page.layers, preferred: nil) != nil
        let title = hasLayer ? "Select writing layer" : "Add writing layer"
        return VStack {
            Button(title, systemImage: "pencil.line") { activatePen() }
                .grimoirePrimaryButton()
                .controlSize(.large)
            Spacer(minLength: 0)
        }
        .padding(8)
    }

    private var workspaceColorPrompt: some View {
        VStack {
            HStack {
                Text("Tap the page to sample a color")
                    .font(.subheadline)
                Button { pickingColor = false } label: {
                    Text("Cancel")
                        .frame(minWidth: ReleaseAppearance.touchTarget, minHeight: ReleaseAppearance.touchTarget)
                        .contentShape(Rectangle())
                }
            }
            .padding(.horizontal, 12)
            .background(.regularMaterial, in: Capsule())
            Spacer(minLength: 0)
        }
        .padding(8)
        .accessibilityAction(.escape) { pickingColor = false }
    }

    private var hasWorkspacePanel: Bool {
        studio || layers || pages || colors || transforming || quickActions || actionsSection != nil
    }

    private func workspacePanelOverlay(dockedLayers: Bool) -> some View {
        GeometryReader { geometry in
            if hasWorkspacePanel && !dockedLayers {
                ZStack(alignment: .topTrailing) {
                    // A tap outside a browser dismisses it. Lasso still receives canvas input.
                    if !transforming {
                        Color.clear.contentShape(Rectangle())
                            .onTapGesture { closePanels() }
                            .accessibilityHidden(true)
                    }
                    AnyView(presentedWorkspacePanel(in: geometry.size))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            }
        }
        .background(PencilMenuReference(coordinates: quickMenuCoordinates).allowsHitTesting(false))
    }

    @ViewBuilder
    private func presentedWorkspacePanel(in available: CGSize) -> some View {
        let width = max(1, available.width - 16)
        let height = max(1, available.height - 16)
        if quickActions {
            let size = CGSize(width: min(276, width), height: min(184, height))
            WorkspaceFloatingPanel(size: size, opacity: effectiveMenuOpacity, content: AnyView(squeezeMenu))
                .position(panelPlacement.center(available: available, panel: size))
        } else if let section = actionsSection {
            let maxHeight: CGFloat = section == .notebook ? 510 : (section == .view ? 500 : 320)
            let size = CGSize(width: min(344, width), height: min(maxHeight, height))
            WorkspaceFloatingPanel(size: size, opacity: effectiveMenuOpacity, content: AnyView(actionsPanel(section)))
                .position(PencilPanelPlacement.toolbarLeft.center(available: available, panel: size))
        } else {
            let maxWidth: CGFloat = studio ? 560 : (pages ? 510 : (layers ? 400 : 350))
            let size = CGSize(width: min(maxWidth, width), height: min(studio ? 620 : 510, height))
            let opacity = studio || layers || pages ? 1 : effectiveMenuOpacity
            WorkspaceFloatingPanel(size: size, opacity: opacity, content: AnyView(workspacePanelContent))
                .position(panelPlacement.center(available: available, panel: size))
        }
    }

    @ViewBuilder
    private var workspacePanelContent: some View {
        if studio {
            workspaceBrushLibrary
        } else if layers {
            layerPanel
        } else if colors {
            colorPanel
        } else if transforming {
            transformPanel
        } else {
            pagePanel
        }
    }

    private var workspaceBrushLibrary: BrushLibraryView {
        let mode = brushLibraryMode ?? toolMode
        let vectorPenAction: (() -> Void)? = mode == .draw && !eraseInk && !smudgeInk ? {
            setToolMode(.draw)
            useVectorPen()
        } : nil
        let presets = mode == .write ? writingPresets.filter { $0.pinned && $0.brushID != nil } : []
        let onSavePreset: (() -> Void)? = toolMode == .write && mode == .write ? openWritingPresetEditor : nil
        let brushSelected = activeBrush != nil
        return BrushLibraryView(onUse: useLibraryBrush, onClose: { closePanels() }, onVectorInk: vectorPenAction,
                                activeKey: brushLibraryActiveKey, activeBrushName: brushLibraryActiveName,
                                writingPresets: presets, activeWritingPresetID: activeWritingPresetID,
                                onApplyWritingPreset: applyWritingPreset, onSaveWritingPreset: onSavePreset,
                                previewSize: brushSelected ? sizeDraft : nil,
                                previewOpacity: brushSelected ? opacityDraft : nil)
    }

    private func cleanupBackupExport() {
        if let folder = backupFolder { try? FileManager.default.removeItem(at: folder) }
        backupFolder = nil
    }

    private func resetWorkspaceForPage() {
        pickingColor = false
        if panelPlacement.isContextual { closePanels() }
        activeWritingPresetID = nil
        selected = nil
        soloLayer = nil
        collapsedGroups = []
        clearLasso()
        if toolMode == .write {
            selectWritingLayer()
        } else {
            selected = drawLayers[page.id]
            syncToolControls()
        }
    }

    private func updateWorkspaceSelection(_ next: UUID?) {
        if toolMode == .draw {
            drawLayers[page.id] = next
        } else if let writingLayer = activeWritingLayer {
            writingLayers[page.id] = writingLayer
        }
        clearLasso()
        if currentLayer?.kind == .vector || currentLayer?.kind == .vectorInk { pixelMode = false }
        if currentLayer?.brushDefinition == nil { smudgeInk = false }
        if toolMode == .draw && currentLayer?.kind == .vectorInk && currentLayer?.vectorBrushProfile == nil {
            selectedBrushKey = "vector:pen"
        }
        syncToolControls()
    }

    private func resetWorkspaceForNotebook() {
        pendingRecognition = nil
        activeWritingPresetID = nil
        writingPresetInkOpacity = nil
        bookmarksOnly = false
        writingBrushCache = nil
        writingBrushArchive = nil
        closePanels()
        selected = nil
        soloLayer = nil
        collapsedGroups = []
        liveBrush = nil
        selectedBrushKey = nil
        eraseInk = false
        smudgeInk = false
        scrollPage = page.id
        restoreNotebookLayout()
    }

    private func openImportChooser() {
        importFormat = nil
        choosingImport = true
    }

    private func finishImportSelection() {
        if let importFormat { openFileImport(importFormat) }
    }

    private func openFileImport(_ format: NotebookImportFormat) {
        importFormat = format
        importing = true
    }

    private func handleWorkspaceImport(_ result: Result<URL, Error>) {
        defer { importFormat = nil }
        do {
            let url = try result.get()
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            if try url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
                guard model.save() else { return }
                model.status = try PortableBackup.restore(
                    from: url, notebooks: model.root, archives: BrushArchiveStore.standard.folder,
                    brushes: NativeBrush.folder, preferences: UserDefaults.standard, conflict: backupConflict
                )
                model.refresh()
                model.synchronizeAssets()
            } else {
                let data = try Data(contentsOf: url)
                let name = url.deletingPathExtension().lastPathComponent
                let ext = url.pathExtension.lowercased()
                if ext == "epub" || (importFormat == .book && ext == "pdf") {
                    importBook(data, name: name, isPDF: ext == "pdf")
                    library = false
                    return
                }
                switch ext {
                case "svg": try importSVG(data, name: name)
                case "pdf": model.importPDF(data, title: name)
                default: model.importData(data)
                }
            }
            library = false
            statusAlert = true
        } catch {
            let failure = error as NSError
            if failure.domain == NSCocoaErrorDomain && failure.code == NSUserCancelledError { return }
            model.status = error.localizedDescription
            statusAlert = true
        }
    }

    @AppStorage("grimoire.colors.palettes") private var paletteJSON="[]"
    @AppStorage("grimoire.colors.activePalette") private var paletteID=""
    @State private var paletteName=""
    @State private var importingSwatches = false
    private var palettes:[NotebookPalette]{(try? JSONDecoder().decode([NotebookPalette].self,from:Data(paletteJSON.utf8))) ?? []}
    private func savePalettes(_ values:[NotebookPalette]){if let bytes=try? JSONEncoder().encode(values){paletteJSON=String(decoding:bytes,as:UTF8.self)}}
    private func currentHex()->String?{var r:CGFloat=0,g:CGFloat=0,b:CGFloat=0,a:CGFloat=0;guard UIColor(inkColor).getRed(&r,green:&g,blue:&b,alpha:&a) else{return nil};return ColorHex.string(red:Double(r),green:Double(g),blue:Double(b))}
    private enum ColorSection: String, CaseIterable, Identifiable {
        case wheel = "Wheel", values = "Values", palettes = "Palettes"
        var id: Self { self }
    }

    @State private var colorSection: ColorSection = .wheel
    @State private var colorAtOpen: String? = nil
    @State private var switching = false
    @State private var commandPaletteOpen = false
    @State private var pendingCommand: (() -> Void)? = nil
    @AppStorage("grimoire.daily.notebook") private var dailyNotebookID = ""

    // MARK: Daily note

    /// Opens today's page in the journal notebook, creating the notebook or the page when missing.
    private func openTodayPage() {
        closePanels()
        let today = DailyNote.title(for: Date())
        let remembered = UUID(uuidString: dailyNotebookID)
        guard let journal = DailyNote.notebook(ids: model.books, remembered: remembered, title: { model.title($0) }) else {
            guard model.newBook(title: DailyNote.notebookTitle, paper: "Ruled") else { return }
            rememberToolMode(.write)
            dailyNotebookID = model.document.id.uuidString
            var first = model.document.pages[0]
            first.name = today
            model.execute([.replacePage(first)])
            Haptics.tap()
            showToast("New Journal · " + today, symbol: "calendar.badge.plus")
            return
        }
        guard model.open(journal) else { return }
        dailyNotebookID = journal.uuidString
        if let existing = DailyNote.page(in: model.document, titled: today) {
            if existing != page.id { model.execute([.selectPage(existing)]) }
            showToast(today, symbol: "calendar")
            return
        }
        guard let last = model.document.pages.last else { return }
        var created = model.document.newPage(following: last, layers: [.vectorInk()]).page
        created.name = today
        model.execute([.addPage(created), .selectPage(created.id)])
        Haptics.tap()
        showToast("Today's page added", symbol: "calendar.badge.plus")
    }

    // MARK: Command palette

    private func setPaper(_ style: NotebookPaperStyle) {
        edit { $0.paperStyle = style.rawValue }
    }

    private var paletteCommands: [PaletteCommand] {
        var list: [PaletteCommand] = []
        // Page
        list.append(PaletteCommand("page.add", "Add page", section: "Page", symbol: "plus", shortcut: "⇧⌘N", keywords: ["new page"]) { newPage() })
        list.append(PaletteCommand("page.template", "Add page from template", section: "Page", symbol: "doc.richtext", keywords: ["template", "new page", "fields"]) { choosingPageTemplate = true })
        list.append(PaletteCommand("page.paper", "Add page with paper", section: "Page", symbol: "doc.on.doc", keywords: ["paper", "new page"]) { refreshPaperPresets(); choosingPaper = true })
        list.append(PaletteCommand("page.save-template", "Save page as template", section: "Page", symbol: "doc.badge.plus", keywords: ["template", "component"]) { savingTemplatePage = page })
        if model.document.bookID != nil {
            list.append(PaletteCommand("book.read", readingBookID == nil ? "Read the book" : "Close the book", section: "Book", symbol: "book", keywords: ["read", "epub", "pdf", "reader"]) { toggleBook() })
        }
        if let link = currentLayer?.bookLink {
            list.append(PaletteCommand("book.open-quote", "Open quote in the book", section: "Book", symbol: "text.quote", keywords: ["quote", "source", "passage"]) {
                bookJump = link
                readingBookID = link.bookID
            })
        }
        list.append(PaletteCommand("page.index", "New index page", section: "Page", symbol: "list.bullet.rectangle", keywords: ["index", "table", "list", "properties", "query"]) { editingIndex = IndexEdit(pageID: nil) })
        if page.indexQuery != nil {
            list.append(PaletteCommand("page.index-edit", "Edit this index", section: "Page", symbol: "slider.horizontal.3", keywords: ["index", "query"]) { editingIndex = IndexEdit(pageID: page.id) })
        }
        list.append(PaletteCommand("page.properties", "Page properties", section: "Page", symbol: "list.bullet.rectangle", keywords: ["fields", "book", "tags"]) { editingProperties = page })
        let ribbonPage = model.document.ribbonPageID.flatMap { id in model.document.pages.contains { $0.id == id } ? id : nil }
        list.append(PaletteCommand("ribbon.go", "Go to the ribbon", section: "Page", symbol: "bookmark",
                                   keywords: ["bookmark", "marker", "ribbon"], enabled: ribbonPage != nil && ribbonPage != page.id) {
            if let ribbonPage { selectPage(ribbonPage) }
        })
        list.append(PaletteCommand("ribbon.place", "Mark this page with the ribbon", section: "Page", symbol: "bookmark.fill",
                                   keywords: ["bookmark", "marker", "ribbon"], enabled: ribbonPage != page.id) {
            handleRibbon(.placeHere, on: page.id)
        })
        list.append(PaletteCommand("edit.paste", "Paste", section: "Page", symbol: "doc.on.clipboard", shortcut: "⌘V",
                                   keywords: ["clipboard", "image", "text"]) { pasteClip() })
        list.append(PaletteCommand("edit.copy-layer", "Copy current layer", section: "Page", symbol: "doc.on.doc", shortcut: "⌘C",
                                   keywords: ["clipboard", "copy"], enabled: currentLayer != nil) { copySelection() })
        list.append(PaletteCommand("page.contents", "Contents", section: "Page", symbol: "list.bullet.indent",
                                   keywords: ["table of contents", "chapters", "index", "outline"]) { showingContents = true })
        list.append(PaletteCommand("page.chapter", page.headingLevel == 1 ? "Remove page from contents" : "Mark page as a chapter",
                                   section: "Page", symbol: "bookmark.square", keywords: ["heading", "contents", "chapter"]) {
            edit { $0.heading = $0.headingLevel == 1 ? nil : 1 }
        })
        list.append(PaletteCommand("page.space", "Add space below", section: "Page", symbol: "arrow.down.to.line",
                                   keywords: ["extend", "longer", "endless", "infinite", "room"], enabled: page.pdfBackground == nil) { extendPage(page.id) })
        list.append(PaletteCommand("page.endless", page.kind == .infinite ? "Make page fixed length" : "Make page endless", section: "Page",
                                   symbol: "arrow.down.doc", keywords: ["infinite", "scroll", "grow"], enabled: page.pdfBackground == nil) {
            edit { $0.kind = $0.kind == .infinite ? .fixed : .infinite }
        })
        list.append(PaletteCommand("text.add", "Add text box", section: "Page", symbol: "textformat",
                                   keywords: ["type", "write", "heading", "list"]) { add(.text) })
        list.append(PaletteCommand("note.add", "Add sticky note", section: "Page", symbol: "note.text.badge.plus",
                                   keywords: ["post-it", "memo", "sticky"]) { addStickyNote() })
        list.append(PaletteCommand("page.today", "Today's page", section: "Page", symbol: "calendar", keywords: ["daily note", "journal", "diary", "today"]) { openTodayPage() })
        list.append(PaletteCommand("page.previous", "Previous page", section: "Page", symbol: "chevron.left", shortcut: "⌘[", enabled: pageIndex > 0) { navigate(-1) })
        list.append(PaletteCommand("page.next", "Next page", section: "Page", symbol: "chevron.right", shortcut: "⌘]", enabled: pageIndex + 1 < model.document.pages.count) { navigate(1) })
        list.append(PaletteCommand("page.settings", "Page settings", section: "Page", symbol: "doc.badge.gearshape", keywords: ["size", "resolution", "dpi"]) { editingPageSettings = true })
        list.append(PaletteCommand("page.setup", "Page setup", section: "Page", symbol: "doc.badge.gearshape", keywords: ["nib", "manuscript"]) { showingSetups = true })
        list.append(PaletteCommand("page.guides", "Edit calligraphy guides", section: "Page", symbol: "ruler", keywords: ["ruling", "x-height", "lines"]) { editingRuling = true })
        list.append(PaletteCommand("page.only", focus ? "Show toolbar" : "Page only", section: "Page", symbol: "viewfinder", shortcut: "⌃⌘F", keywords: ["focus", "full screen"]) { focus.toggle() })
        list.append(PaletteCommand("page.reference", floatingReference ? "Close reference window" : "Reference window", section: "Page", symbol: "photo.on.rectangle", keywords: ["reference", "image", "photo"], enabled: page.referenceImage != nil) { floatingReference.toggle() })
        list.append(PaletteCommand("page.zoom", "Writing zoom", section: "Page", symbol: "text.magnifyingglass", keywords: ["magnify"]) { openWritingZoom() })
        // Paper
        for style in NotebookPaperStyle.allCases {
            list.append(PaletteCommand("paper." + style.rawValue.lowercased(), style.rawValue + " paper", section: "Paper",
                                       symbol: "doc", keywords: ["paper", style.detail]) { setPaper(style) })
        }
        // Tools
        list.append(PaletteCommand("tool.pen", "Pen", section: "Tools", symbol: "pencil.line", keywords: ["write", "ink"]) { endHighlighter(); resumeInking() })
        list.append(PaletteCommand("tool.highlighter", highlighting ? "Stop highlighting" : "Highlighter", section: "Tools", symbol: "highlighter", keywords: ["marker"]) { if highlighting { endHighlighter() } else { startHighlighter() } })
        list.append(PaletteCommand("tool.eraser", "Eraser", section: "Tools", symbol: "eraser") { endHighlighter(); eraseInk = true; smudgeInk = false })
        list.append(PaletteCommand("tool.sample", "Sample a color from the page", section: "Tools", symbol: "eyedropper", keywords: ["eyedropper", "pick color"], enabled: !precisionMode) { pickingColor = true })
        list.append(PaletteCommand("tool.colors", "Colors", section: "Tools", symbol: "paintpalette", keywords: ["palette", "ink color"]) { colorSection = .wheel; colors = true })
        list.append(PaletteCommand("tool.brushes", "Brush Library", section: "Tools", symbol: "paintbrush.pointed", keywords: ["brushes", "procreate", "krita"]) { studio = true })
        list.append(PaletteCommand("tool.controls", "Tool controls", section: "Tools", symbol: "slider.horizontal.3", keywords: ["size", "opacity"]) { showingToolControls = true })
        list.append(PaletteCommand("tool.lasso", "Lasso", section: "Tools", symbol: "lasso", keywords: ["select"]) { toggleSelection(lasso: true) })
        list.append(PaletteCommand("tool.transform", "Transform", section: "Tools", symbol: "arrow.up.left.and.arrow.down.right", keywords: ["move", "scale"]) { toggleSelection(lasso: false) })
        list.append(PaletteCommand("tool.smudge", "Smudge", section: "Tools", symbol: "hand.draw", keywords: ["blend"]) { openSmudge() })
        list.append(PaletteCommand("edit.undo", "Undo", section: "Edit", symbol: "arrow.uturn.backward", shortcut: "⌘Z", enabled: model.history.canUndo) { model.undo() })
        list.append(PaletteCommand("edit.redo", "Redo", section: "Edit", symbol: "arrow.uturn.forward", shortcut: "⇧⌘Z", enabled: model.history.canRedo) { model.redo() })
        // Panels
        list.append(PaletteCommand("panel.layers", "Layers", section: "Panels", symbol: "square.on.square") { toggleLayers() })
        list.append(PaletteCommand("panel.pages", "Page thumbnails", section: "Panels", symbol: "square.grid.2x2", keywords: ["pages", "overview"]) { panelPlacement = .toolbarLeft; pages = true })
        list.append(PaletteCommand("panel.outline", "Notebook outline", section: "Panels", symbol: "list.bullet.indent", keywords: ["contents", "headings"]) { showingOutline = true })
        list.append(PaletteCommand("panel.links", "Links and backlinks", section: "Panels", symbol: "link", keywords: ["connections", "references"]) { connectionsCategory = "Links"; connected = true })
        // Notebook
        list.append(PaletteCommand("notebook.goto", "Go to notebook or page", section: "Notebook", symbol: "arrow.right.circle", shortcut: "⌘O", keywords: ["open", "switch"]) { switching = true })
        list.append(PaletteCommand("notebook.search", "Search notebooks", section: "Notebook", symbol: "magnifyingglass", shortcut: "⌘F", keywords: ["find"]) { searchSeed = ""; searching = true })
        list.append(PaletteCommand("notebook.export", "Export notebook", section: "Notebook", symbol: "square.and.arrow.up", shortcut: "⌘E", keywords: ["share", "pdf", "png", "save"]) { choosingExport = true })
        list.append(PaletteCommand("notebook.recognize", "Recognize handwriting", section: "Notebook", symbol: "text.viewfinder", keywords: ["ocr", "text"]) { recognizing = true })
        list.append(PaletteCommand("notebook.library", "Library", section: "Notebook", symbol: "books.vertical", shortcut: "⇧⌘L", keywords: ["notebooks", "home"]) { openLibrary() })
        list.append(PaletteCommand("notebook.new", "New notebook", section: "Notebook", symbol: "book.closed", keywords: ["create"]) { openNotebookSetup() })
        list.append(PaletteCommand("library.backup", "Back up all notebooks", section: "Notebook", symbol: "externaldrive.badge.plus", keywords: ["backup", "save copy", "files"]) { makeBackup() })
        list.append(PaletteCommand("app.settings", "Settings", section: "App", symbol: "gearshape", shortcut: "⌘,", keywords: ["preferences"]) { settingsOpen = true })
        return list
    }
    @State private var searchSeed = ""
    @State private var searchAfterSwitcher = false

    private func swatchColor(hex: String) -> Color {
        let n = UInt32(hex, radix: 16) ?? 0
        return Color(red: Double((n >> 16) & 255) / 255, green: Double((n >> 8) & 255) / 255,
                     blue: Double(n & 255) / 255)
    }

    /// Previous colour on the left (tap to go back to it) and the current colour on the right.
    private var colorComparison: some View {
        let previous = colorAtOpen ?? currentHex() ?? "000000"
        let current = currentHex() ?? previous
        return HStack(spacing: 10) {
            HStack(spacing: 0) {
                Button { inkColor = swatchColor(hex: previous) } label: {
                    Rectangle().fill(swatchColor(hex: previous))
                }
                .buttonStyle(.plain)
                .grimoireTip("Previous color", detail: "Go back to #" + previous)
                Rectangle().fill(inkColor).accessibilityHidden(true)
            }
            .frame(width: 96, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(ReleaseAppearance.border, lineWidth: 1))
            VStack(alignment: .leading, spacing: 0) {
                Text("#" + current).font(.subheadline.monospaced().weight(.medium))
                Text("Tap the left half to go back").font(.caption2).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Current color")
            .accessibilityValue("#" + current)
            Spacer(minLength: 0)
        }
    }

    private var recentColorStrip: some View {
        let recent = colorHistory.split(separator: ",").map(String.init)
        let current = currentHex()
        return VStack(alignment: .leading, spacing: 4) {
            Text("Recent").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            if recent.isEmpty {
                Text("Colors you use appear here.").font(.caption).foregroundStyle(.secondary)
                    .frame(minHeight: 34)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(recent, id: \.self) { hex in
                            swatch(hex, selected: hex == current).frame(width: 34)
                        }
                    }.padding(.vertical, 2)
                }
            }
        }
    }

    private var colorPanel: some View {
        VStack(spacing: 8) {
            HStack {
                ReleasePanelTitle(title: "Color", symbol: "paintpalette")
                Spacer()
                Button {
                    closePanels()
                    pickingColor = true
                } label: {
                    ReleaseToolLabel(symbol: "eyedropper", title: "Sample")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Sample page color")
                .disabled(precisionMode)
                tool("xmark", "Close colors") { closePanels() }
            }
            colorComparison
            Picker("Color controls", selection: $colorSection) {
                ForEach(ColorSection.allCases) { section in Text(section.rawValue).tag(section) }
            }.pickerStyle(.segmented)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch colorSection {
                    case .wheel: colorWheelControls
                    case .values: colorValueControls
                    case .palettes: savedPaletteControls
                    }
                }.padding(.vertical, 6)
            }
            Divider()
            recentColorStrip
        }.padding(12)
            .tint(ReleaseAppearance.accent)
            .onAppear {
                colorAtOpen = currentHex()
                rememberColor()
            }
    }

    private var colorWheelControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HueWheel(color: $inkColor)
            Text("Starter palette").font(.subheadline.weight(.semibold)).padding(.top, 4)
            colorSwatches(["000000", "FFFFFF", "777777", "B93D42", "DB8545", "E4C451",
                           "588B55", "378D91", "4277B8", "7353A6", "B46C99", "73513D"])
        }
    }

    @State private var hexDraft = ""
    private var parsedHexDraft: UInt32? {
        let text = hexDraft.trimmingCharacters(in: CharacterSet(charactersIn: "#").union(.whitespacesAndNewlines))
        return text.count == 6 ? UInt32(text, radix: 16) : nil
    }

    private var colorValueControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            ColorPicker("Precise color", selection: $inkColor, supportsOpacity: false)
            HStack {
                TextField("sRGB hex", text: $hexDraft)
                    .textFieldStyle(.roundedBorder).monospacedDigit()
                    .textInputAutocapitalization(.characters).autocorrectionDisabled()
                    .onSubmit(applyHexColor)
                Button("Apply", action: applyHexColor).disabled(parsedHexDraft == nil)
            }
            .onAppear { hexDraft = currentHex().map { "#" + $0 } ?? "" }
            .onChange(of: inkColor) { _, _ in hexDraft = currentHex().map { "#" + $0 } ?? "" }
        if wideGamut { Text("Display P3 colors").font(.caption); HStack { ForEach(0..<3,id:\.self){i in let c=Color(.displayP3,red:i==0 ? 1:0,green:i==1 ? 1:0,blue:i==2 ? 1:0); Button{inkColor=c}label:{Circle().fill(c).frame(width:30,height:30)}.buttonStyle(.plain) } }; Text("Choose Display P3 output for wide-gamut PNG export.").font(.caption2) }
        }
    }

    private func applyHexColor() {
        guard let value = parsedHexDraft else { return }
        inkColor = Color(red: Double((value >> 16) & 255) / 255,
                         green: Double((value >> 8) & 255) / 255, blue: Double(value & 255) / 255)
    }

    private func colorSwatches(_ values: [String]) -> some View {
        let current = currentHex()
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 42))], spacing: 6) {
            ForEach(values, id: \.self) { swatch($0, selected: $0 == current) }
        }
    }

    private var trimmedPaletteName: String {
        paletteName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func createPalette() {
        let name = trimmedPaletteName
        guard !name.isEmpty else { return }
        let palette = NotebookPalette(name: name)
        savePalettes(palettes + [palette])
        paletteID = palette.id.uuidString
        paletteName = ""
    }

    private func addCurrentColor(to palette: NotebookPalette) {
        guard let hex = currentHex() else { return }
        var all = palettes
        if let index = all.firstIndex(where: { $0.id == palette.id }) {
            all[index].add(hex)
            savePalettes(all)
        }
    }

    private func removeColor(_ hex: String, from palette: NotebookPalette) {
        var all = palettes
        if let index = all.firstIndex(where: { $0.id == palette.id }) {
            all[index].colors.removeAll { $0 == hex }
            savePalettes(all)
        }
    }

    private func renamePalette(_ palette: NotebookPalette) {
        let name = trimmedPaletteName
        guard !name.isEmpty else { return }
        var all = palettes
        if let index = all.firstIndex(where: { $0.id == palette.id }) {
            all[index].name = name
            savePalettes(all)
            paletteName = ""
        }
    }

    private func addSwatchTile(_ palette: NotebookPalette) -> some View {
        Button { addCurrentColor(to: palette) } label: {
            Circle()
                .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .foregroundStyle(.secondary)
                .overlay(Image(systemName: "plus").font(.caption.weight(.semibold)).foregroundStyle(.secondary))
                .frame(height: 34)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .grimoireTip("Add current color", detail: "Save the current color in " + palette.name + ".")
    }

    private func paletteCard(_ palette: NotebookPalette) -> some View {
        let current = currentHex()
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(palette.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("\(palette.colors.count)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                Spacer(minLength: 4)
                Menu {
                    Button("Rename to entered name", systemImage: "pencil") { renamePalette(palette) }
                        .disabled(trimmedPaletteName.isEmpty)
                    Divider()
                    Button("Delete palette", systemImage: "trash", role: .destructive) {
                        savePalettes(palettes.filter { $0.id != palette.id })
                        paletteID = ""
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                }
                .grimoireTip("Palette actions", detail: palette.name)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 42))], spacing: 6) {
                ForEach(palette.colors, id: \.self) { hex in
                    swatch(hex, selected: hex == current).contextMenu {
                        Button("Remove color", systemImage: "trash", role: .destructive) {
                            removeColor(hex, from: palette)
                        }
                    }
                }
                addSwatchTile(palette)
            }
            Text("Touch and hold a swatch to remove it.").font(.caption2).foregroundStyle(.secondary)
        }
        .padding(10)
        .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: 10))
    }

    private func saveCurrentColor() {
        guard let hex = currentHex() else { return }
        var list = recentColors.split(separator: ",").map(String.init)
        list.removeAll { $0 == hex }
        list.insert(hex, at: 0)
        recentColors = list.prefix(18).joined(separator: ",")
    }

    private var savedPaletteControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                TextField("New palette name", text: $paletteName).textFieldStyle(.roundedBorder)
                    .onSubmit(createPalette)
                Button(action: createPalette) {
                    Image(systemName: "plus.circle.fill").font(.title3).frame(width: 44, height: 44)
                }
                .grimoireTip("Create palette")
                .disabled(trimmedPaletteName.isEmpty)
            }
            if palettes.isEmpty {
                Text("Name a palette to start collecting colors for this project.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Picker("Palette", selection: $paletteID) {
                    Text("Choose palette").tag("")
                    ForEach(palettes) { p in Text(p.name).tag(p.id.uuidString) }
                }
                if let p = palettes.first(where: { $0.id.uuidString == paletteID }) {
                    paletteCard(p)
                }
            }
            HStack {
                Text("Saved colors").font(.subheadline.weight(.semibold))
                Spacer()
                Button("Save current", systemImage: "plus", action: saveCurrentColor).font(.subheadline)
            }
            let saved = recentColors.split(separator: ",").map(String.init)
            if saved.isEmpty {
                Text("Save a color to keep it here across notebooks.").font(.caption).foregroundStyle(.secondary)
            } else {
                colorSwatches(saved)
            }
            Button("Import Procreate palette…", systemImage: "square.and.arrow.down") { importingSwatches = true }
                .font(.subheadline)
            Text("Palettes store sRGB colors.").font(.caption2).foregroundStyle(.secondary)
        }
        .fileImporter(isPresented: $importingSwatches,
                      allowedContentTypes: [UTType(filenameExtension: "swatches") ?? .data, .json, .data]) { result in
            guard case .success(let url) = result else { return }
            importSwatches(url)
        }
    }

    private func importSwatches(_ url: URL) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let name = url.deletingPathExtension().lastPathComponent
        do {
            let json: Data
            if url.pathExtension.lowercased() == "json" {
                json = try Data(contentsOf: url)
            } else {
                guard let inner = try ZipReader(url).read("Swatches.json") else { throw ProcreateSwatches.Unreadable() }
                json = inner
            }
            let palette = try ProcreateSwatches.palette(from: json, fallbackName: name)
            savePalettes(palettes + [palette])
            paletteID = palette.id.uuidString
            Haptics.success()
            showToast("Added \(palette.name) with \(palette.colors.count) colors", symbol: "swatchpalette")
        } catch {
            model.status = "Could not import \(url.lastPathComponent). \(error.localizedDescription)"
            statusAlert = true
        }
    }
    func swatch(_ hex: String, selected: Bool = false) -> some View {
        let c = swatchColor(hex: hex)
        return Button { inkColor = c } label: {
            Circle().fill(c)
                .overlay(Circle().strokeBorder(ReleaseAppearance.border, lineWidth: 1))
                .padding(selected ? 4 : 0)
                .overlay {
                    if selected {
                        Circle().strokeBorder(ReleaseAppearance.accent, lineWidth: 2.5)
                    }
                }
                .frame(height: 34)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .grimoireTip("#" + hex, detail: "Select this color swatch.")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
    var transformPanel:some View {
        ScrollView{VStack(alignment:.leading,spacing:12){
            HStack{Text("Transform").font(.headline);Spacer();Button("Done"){closePanels()}}
            Picker("Selection",selection:$lassoMode){Text("Layer").tag(false);Text("Lasso").tag(true)}.pickerStyle(.segmented).onChange(of:lassoMode){_,_ in clearLasso()}
            if let l=currentLayer{Text(l.name).font(.subheadline)}
            if lassoMode {
                Button("Paste", systemImage: "doc.on.clipboard") { pasteClip() }.buttonStyle(.bordered)
                Toggle("Pixel selection",isOn:$pixelMode).disabled(currentLayer?.kind == .vectorInk || currentLayer?.kind == .vector).onChange(of:pixelMode){_,_ in clearLasso()}
                if pixelMode {Text("Full-resolution pixel copy; original drawing retained as a hidden layer.").font(.caption2)}
                Text(lassoMessage).font(.caption)
                if lassoRegion != nil {
                    if !pixelMode {Text("Selected elements: \(lassoCount)").font(.caption);selectionActions}
                    Text("Scale: \(Int(lassoTransform.scale*100))%")
                    Slider(value:$lassoTransform.scale,in:0.1...3)
                    Text("Rotation: \(Int(lassoTransform.rotation))°")
                    Slider(value:$lassoTransform.rotation,in:-180...180)
                    HStack{Button("Apply"){applyLasso()}.grimoirePrimaryButton();Button("Clear"){clearLasso()}.buttonStyle(.bordered)}
                    Button("Reset movement"){lassoTransform=LassoTransform()}
                    if !pixelMode && (currentLayer?.kind == .vectorInk || currentLayer?.kind == .vector) {
                        Button("Edit vector handles"){editingVectorHandles=true}.disabled(lassoTransform != LassoTransform() || vectorHandleIndices.isEmpty)
                    }
                    if !pixelMode && currentLayer?.kind == .vectorInk {
                        Divider();Text("Vector stroke style").font(.subheadline.weight(.semibold))
                        Text("Width: \(Int(vectorWidthScale*100))%").font(.caption)
                        Slider(value:$vectorWidthScale,in:0.1...3)
                        Button("Apply width"){applyVectorStyle(recolor:false)}.disabled(lassoTransform != LassoTransform())
                        ColorPicker("Stroke color",selection:$vectorStyleColor,supportsOpacity:true)
                        Button("Apply color"){applyVectorStyle(recolor:true)}.disabled(lassoTransform != LassoTransform())
                    }
                }
            } else if let l=currentLayer {
                Text("Drag on the canvas to move the selected layer.").font(.caption)
                Text("Scale");Slider(value:transformBinding(l,\.scale),in:0.1...3)
                Text("Rotation");Slider(value:transformBinding(l,\.rotation),in:-180...180)
                Button("Reset transform"){updateLayer(l.id){$0.transform=nil}}
            }
        }.padding(16)}
    }
    func transformBinding(_ l:DomainLayer,_ key:WritableKeyPath<LayerTransform,Double>)->Binding<Double>{Binding(get:{(currentLayer?.transform ?? LayerTransform())[keyPath:key]},set:{v in updateLayer(l.id){var t=$0.transform ?? LayerTransform();t[keyPath:key]=v;$0.transform=t}})}
    private var brushLibraryActiveKey: String? {
        if eraseInk { return toolMode == .write ? writingEraserKey : eraserBrushKey }
        if smudgeInk { return smudgeBrushKey }
        if toolMode == .draw { return selectedBrushKey }
        guard let record = writingBrushArchive, currentLayer?.brushDefinition == record.definition else { return nil }
        return record.key
    }

    private var brushLibraryActiveName: String? {
        if eraseInk { return activeEraserBrush?.name ?? "Round eraser" }
        if smudgeInk { return smudgeBrush?.name ?? activeBrush?.name }
        if currentLayer?.kind == .vectorInk { return currentLayer?.vectorBrushProfile?.name ?? "Vector pen" }
        return activeBrush?.name
    }

    var activeBrush: NativeBrush? {
        guard let layer = currentLayer, layer.kind == .raster, let data = layer.brushDefinition else { return nil }
        if toolMode == .write {
            guard layer.isWritingBrushLayer else { return nil }
            if let cached = writingBrushCache, cached.definition == data { return cached.brush }
            return try? NativeBrush.decode(data)
        }
        return liveBrush ?? (try? NativeBrush.decode(data))
    }
    var controlRange: BrushControlRange { eraseInk ? (eraserBrush?.sizeRange ?? BrushControlRange(minimum:nil,maximum:nil)) : (toolBrush?.sizeRange ?? BrushControlRange(minimum:nil,maximum:nil)) }
    var sizeFraction: Binding<Double> { Binding(get:{controlRange.fraction(toolSize)},set:{v in let value=controlRange.value(v);if eraseInk{eraserSize=value}else if smudgeInk{smudgeSize=value}else{sizeDraft=value}}) }
    var sideControls:some View { VStack(spacing:6){
        Image(systemName:"line.3.horizontal").font(.caption2).frame(width:44,height:44).foregroundStyle(.secondary).grimoireTip("Move sidebar").gesture(DragGesture().onChanged{_ in}.onEnded{v in sidebarPosition=ToolInteraction.movedSidebar(sidebarPosition,delta:Double(v.translation.height))})
        Text(eraseInk ? "Eraser" : (smudgeInk ? "Smudge":"Size")).font(.caption2)
        if eraseInk && eraserBrush != nil {tool("circle", "Use round eraser") { eraserBrush = nil; eraserBrushKey = nil }}
        Slider(value:sizeFraction,in:0...1,onEditingChanged: commitToolSize).frame(width:126,height:44).rotationEffect(.degrees(-90)).frame(width:44,height:126).grimoireTip("Brush size")
        Text("\(Int((controlRange.fraction(toolSize)*100).rounded()))%").font(.caption2).monospacedDigit().accessibilityValue("\(toolSize.formatted(.number.precision(.fractionLength(0...2)))) points")
        Text(smudgeInk ? "Strength":"Opacity").font(.caption2)
        Slider(value:toolOpacityBinding,in:0.01...1).frame(width:100,height:44).rotationEffect(.degrees(-90)).frame(width:44,height:100).grimoireTip("Brush opacity")
        Text("\(Int(toolOpacity*100))%").font(.caption2).monospacedDigit()
        Divider().frame(width:30)
        tool("arrow.uturn.backward","Undo"){model.undo()}.disabled(!model.history.canUndo)
        tool("arrow.uturn.forward","Redo"){model.redo()}.disabled(!model.history.canRedo)
        Menu{Button("Paint"){closePanels();add(.raster)};Button("Vector ink"){closePanels();add(.vectorInk)};Button("PencilKit handwriting"){closePanels();add(.ink)};Button("Image"){closePanels();add(.image);panelPlacement = rightControls ? .toolbar : .toolbarLeft;layers=true;layerDetails=true};Button("Text"){closePanels();add(.text)};Button("Geometry"){closePanels();add(.geometry);panelPlacement = rightControls ? .toolbar : .toolbarLeft;layers=true;layerDetails=true};Button("Vector"){closePanels();add(.vector)}}label:{Image(systemName:"plus").frame(width:36,height:36)}.grimoireTip("Insert")
    }.padding(.vertical,8).frame(width:50).background(ReleaseAppearance.panel.opacity(effectiveMenuOpacity),in:RoundedRectangle(cornerRadius:14)).overlay(RoundedRectangle(cornerRadius:14).strokeBorder(Color.primary.opacity(0.08)).allowsHitTesting(false)).shadow(color:.black.opacity(0.10),radius:4,y:2) }
    private func syncToolControls() {
        if toolMode == .write, let layer = currentLayer, layer.isWritingBrushLayer,
           let definition = layer.brushDefinition, writingBrushCache?.definition != definition {
            writingBrushCache = (definition, try? NativeBrush.decode(definition))
        }
        syncSize()
        let inkOpacity = writingPresetInkOpacity.flatMap { $0.layer == active ? $0.opacity : nil }
        opacityDraft = inkOpacity ?? currentLayer?.vectorBrushProfile?.opacity ?? activeBrush?.settings.opacity ?? 1
    }
    func syncSize(){sizeDraft=currentLayer?.brushSize ?? activeBrush?.settings.size ?? 24; let range=activeBrush?.sizeRange ?? BrushControlRange(minimum:nil,maximum:nil);sizeDraft=range.value(range.fraction(sizeDraft))}
    @ViewBuilder func linkedAssetStatus(_ l: DomainLayer) -> some View {
        if let id = l.assetID {
            if model.missingAssets.contains(id) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("Linked asset missing", systemImage: "exclamationmark.triangle").font(.caption.weight(.semibold))
                    Text("This layer links to an asset that is not in this iPad's asset library, so it no longer receives updates. Its artwork is kept.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Restore asset from this layer", systemImage: "arrow.uturn.backward") { model.restoreMissingAsset(from: l) }
                        .font(.caption)
                }
            } else {
                Label("Linked asset", systemImage: "link").font(.caption)
            }
        }
    }
    func geometryControls(_ l:DomainLayer)->some View {
        let item=l.payload.flatMap{try? JSONDecoder().decode(GeometryItem.self,from:$0)} ?? GeometryItem()
        func update(_ change:(inout GeometryItem)->Void){updateLayer(l.id){var value=$0.payload.flatMap{try? JSONDecoder().decode(GeometryItem.self,from:$0)} ?? GeometryItem();change(&value);$0.payload=try? JSONEncoder().encode(value)}}
        return VStack(alignment:.leading){Picker("Shape",selection:Binding(get:{item.shape},set:{v in update{$0.shape=v}})){ForEach(["Circle","Rectangle","Triangle","Line"],id:\.self){Text($0)}};Text("Width: \(Int(item.width)) pt (\(PhysicalLength.label(points:item.width)))");Slider(value:Binding(get:{item.width},set:{v in update{$0.width=v}}),in:10...max(10,page.width));Text("Height: \(Int(item.height)) pt (\(PhysicalLength.label(points:item.height)))");Slider(value:Binding(get:{item.height},set:{v in update{$0.height=v}}),in:0...max(10,page.height));Text("Horizontal position");Slider(value:Binding(get:{item.x},set:{v in update{$0.x=v}}),in:0...page.width);Text("Vertical position");Slider(value:Binding(get:{item.y},set:{v in update{$0.y=v}}),in:0...page.height)}
    }
    private func openFromLibrary(_ id: UUID) {
        guard model.open(id) else { statusAlert = true; return }
        if coverOpening && !UIAccessibility.isReduceMotionEnabled {
            let image = model.document.coverImage.flatMap(UIImage.init(data:))
            openingCover = CoverOpening(title: model.document.title, style: ReleaseGallery.coverStyle(id), image: image)
        }
        library = false
        let position = libraryPositions[id]
        readingPosition.pending = position?.pageID == page.id ? position : nil
        readingPosition.surface?.restoreReadingPosition()
    }

    var releaseGallery:some View {ReleaseGallery(model:model,folders:folders,onFolder:{id,name in folderName=name;assignFolder(id)},onOpen:openFromLibrary,onNew:openNotebookSetup,onImport:openImportChooser,onSettings:{settingsOpen=true},onRecover:{id in if model.recoverCopy(id){library=false}else{statusAlert=true}},onClose:{library=false},onDuplicate:duplicateFromLibrary,onBackup:{makeBackup()},onNewWindow:supportsMultipleWindows ? { id in openNotebookWindow(id) } : nil)}
    func duplicateFromLibrary(_ id: UUID) {
        guard let copy = model.duplicateNotebook(id) else { statusAlert = true; return }
        if let folder = folders[id.uuidString], !folder.isEmpty { folderName = folder; assignFolder(copy) }
    }
    @AppStorage("grimoire.hover.help") private var hoverHelpEnabled=true
    private enum SettingsCategory: String, CaseIterable, Identifiable {
        case appearance = "Appearance", drawing = "Drawing", pencil = "Pencil quick actions"
        case notebook = "Notebook", storage = "Storage", about = "About"
        var id: Self { self }
        var symbol: String {
            switch self {
            case .appearance: "circle.lefthalf.filled"
            case .drawing: "paintbrush"
            case .pencil: "applepencil"
            case .notebook: "book.closed"
            case .storage: "internaldrive"
            case .about: "info.circle"
            }
        }
    }

    @State private var settingsCategory: SettingsCategory = .appearance

    private var releaseSettings: some View {
        NavigationStack {
            GeometryReader { geometry in
                let sidebar = geometry.size.width >= 630 && !dynamicTypeSize.isAccessibilitySize
                HStack(spacing: 0) {
                    if sidebar {
                        settingsSidebar
                        Divider()
                    }
                    VStack(spacing: 0) {
                        if !sidebar {
                            Picker("Settings category", selection: $settingsCategory) {
                                ForEach(SettingsCategory.allCases) { item in
                                    Label(item.rawValue, systemImage: item.symbol).tag(item)
                                }
                            }.padding(8)
                        }
                        settingsForm
                    }
                }
            }
            .grimoireSheetSurface()
            .tint(ReleaseAppearance.accent)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { settingsOpen = false }.fontWeight(.semibold) }
        }
    }

    private var settingsSidebar: some View {
        ScrollView {
            VStack(spacing: 6) {
                ForEach(SettingsCategory.allCases) { category in
                    Button { settingsCategory = category } label: {
                        Label {
                            Text(category.rawValue)
                        } icon: {
                            Image(systemName: category.symbol)
                                .foregroundStyle(settingsCategory == category ? ReleaseAppearance.accent : Color.secondary)
                                .frame(width: 24)
                        }
                            .font(.subheadline.weight(settingsCategory == category ? .semibold : .regular))
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .padding(.horizontal, 10)
                            .background(settingsCategory == category ? ReleaseAppearance.selection : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 9))
                    }.buttonStyle(.plain).accessibilityAddTraits(settingsCategory == category ? .isSelected : [])
                }
            }.padding(12)
        }.frame(width: 211).background(ReleaseAppearance.chrome)
    }

    private var settingsForm: some View {
        Form {
            Text(settingsCategory.rawValue).font(.system(.largeTitle, design: .serif))
                .accessibilityAddTraits(.isHeader).listRowBackground(Color.clear)
            switch settingsCategory {
            case .appearance: appearanceSettings
            case .drawing: drawingSettings.listRowBackground(ReleaseAppearance.panel)
            case .pencil: pencilSettings
            case .notebook: notebookSettings
            case .storage: storageSettings
            case .about: aboutSettings
            }
        }.scrollContentBackground(.hidden)
            .frame(maxWidth: 830)
            .frame(maxWidth: .infinity)
    }

    private var appearanceSettings: some View {
        Group {
            Section("Theme") {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        themeTile("System", limited: true)
                        themeTile("Light", limited: true)
                        themeTile("Dark", limited: true)
                    }
                    VStack(spacing: 8) {
                        themeTile("System")
                        themeTile("Light")
                        themeTile("Dark")
                    }
                }
            }.listRowBackground(ReleaseAppearance.panel)
            Section("Workspace") {
                Toggle("Vertical drawing controls", isOn: $showSidebar)
                Toggle("Right-hand sidebar", isOn: $rightControls)
                Toggle("Hover descriptions", isOn: $hoverHelpEnabled)
                LabeledContent("Menu opacity", value: effectiveMenuOpacity.formatted(.percent.precision(.fractionLength(0))))
                    .monospacedDigit()
                Slider(value: menuOpacityBinding, in: ToolInteraction.minimumMenuOpacity...1, step: 0.01)
                    .grimoireTip("Menu opacity").disabled(reduceTransparency)
                Button("Reset menu opacity") { menuOpacity = ToolInteraction.defaultMenuOpacity }
                    .disabled(reduceTransparency)
                if reduceTransparency {
                    Text("Reduce Transparency is enabled in iPad settings.").font(.caption).foregroundStyle(.secondary)
                }
            }.listRowBackground(ReleaseAppearance.panel)
        }
    }

    private func themeTile(_ label: String, limited: Bool = false) -> some View {
        Button { appearance = label } label: {
            VStack(spacing: 6) {
                HStack(spacing: 0) {
                    Rectangle().fill(label == "Dark" ? Color(white: 0.19) : ReleaseAppearance.paper)
                    if label == "System" { Rectangle().fill(Color(white: 0.19)) }
                }
                .frame(height: 36)
                .overlay(alignment: .topLeading) {
                    Capsule().fill(Color(red: 0.73, green: 0.59, blue: 0.78))
                        .frame(width: 20, height: 7).padding(6)
                }
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .accessibilityHidden(true)
                Text(label).font(.subheadline.weight(.medium))
            }.padding(7)
                .frame(minWidth: limited ? 90 : 0, maxWidth: .infinity)
                .background(appearance == label ? ReleaseAppearance.selection : ReleaseAppearance.tile,
                            in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain).accessibilityAddTraits(appearance == label ? .isSelected : [])
    }

    private var pencilSettings: some View {
        Section {
            ForEach(0..<PencilQuickMenu.defaults.count, id: \.self) { index in
                Picker("Slot \(index + 1)", selection: slotBinding(index)) {
                    ForEach(PencilShortcut.allCases) { action in
                        Label(action.rawValue, systemImage: action.symbol).tag(action)
                    }
                }
            }
            Button("Reset squeeze shortcuts") { squeezeSlots = PencilQuickMenu.encode(PencilQuickMenu.defaults) }
        } header: {
            Text("Squeeze shortcuts")
        } footer: {
            Text("Squeeze while hovering over the canvas to open quick actions at the Pencil tip.")
        }.listRowBackground(ReleaseAppearance.panel)
    }

    private var notebookSettings: some View {
        Section("Layout") {
            Toggle("Page thumbnail rail", isOn: $showPageRail)
            Toggle("Continuous scrolling", isOn: Binding(get: { continuous }, set: { value in
                if value != continuous { toggleContinuous() }
            }))
            LabeledContent("New page size", value: "A4")
            LabeledContent("Default resolution", value: "300 DPI")
        }.listRowBackground(ReleaseAppearance.panel)
    }

    private var storageSettings: some View {
        Section {
            Text(model.status).foregroundStyle(.secondary)
            Button("Save now", systemImage: "checkmark.circle") { model.save() }
            Button("Clean unused page files", systemImage: "internaldrive") { model.cleanStorage() }
        } header: {
            Text("On this iPad")
        } footer: {
            Text("Portable backup and export are available in the Notebook menu.")
        }.listRowBackground(ReleaseAppearance.panel)
    }

    @State private var libraryBytes: Int64?
    private var diagnosticSummary: DiagnosticSummary {
        let info = Bundle.main.infoDictionary ?? [:]
        var system = utsname()
        uname(&system)
        let machine = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        let trash = (try? NotebookTrash(notebooks: model.root).titles().count) ?? 0
        return DiagnosticSummary(
            version: info["CFBundleShortVersionString"] as? String ?? "?",
            build: info["CFBundleVersion"] as? String ?? "?",
            system: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)",
            device: machine.isEmpty ? UIDevice.current.model : machine,
            notebooks: model.books.count, recentlyDeleted: trash,
            libraryBytes: libraryBytes ?? 0)
    }

    private var aboutSettings: some View {
        let summary = diagnosticSummary
        return Group {
            Section {
                LabeledContent("Version", value: "\(summary.version) (\(summary.build))")
                LabeledContent("iPadOS", value: summary.system)
                LabeledContent("Library on this iPad", value: libraryBytes.map(DiagnosticSummary.size) ?? "Measuring…")
            } header: {
                Text("Grimoire")
            } footer: {
                Text("Notebooks, brushes and settings stay on this iPad. Grimoire has no account and sends nothing over the network.")
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                NavigationLink {
                    DeviceBenchmarkView(header: summary.text)
                } label: {
                    Label("Performance benchmark", systemImage: "stopwatch")
                }
                NavigationLink {
                    PencilCheckView(header: summary.text)
                } label: {
                    Label("Apple Pencil check", systemImage: "applepencil")
                }
            } header: {
                Text("Performance")
            } footer: {
                Text("The benchmark times saving, opening and drawing test notebooks, so speed can be compared across builds. The Pencil check lists what this iPad's Pencil reports: pressure, tilt, roll, hover, double-tap and squeeze.")
            }.listRowBackground(ReleaseAppearance.panel)
            Section {
                Button("Copy diagnostic summary", systemImage: "doc.on.doc") {
                    UIPasteboard.general.string = summary.text
                    model.status = "Diagnostic summary copied"
                }
            } header: {
                Text("Report a problem")
            } footer: {
                Text("In a TestFlight build, take a screenshot and choose Share Beta Feedback, or open TestFlight and tap Send Beta Feedback. The summary lists the version, iPadOS, iPad model, notebook count and library size, never titles or content; paste it into your report. Back up before reinstalling: Notebook menu, Backup and restore.")
            }.listRowBackground(ReleaseAppearance.panel)
        }
        .task {
            let root = model.root
            libraryBytes = await Task.detached(priority: .utility) { DiagnosticSummary.bytes(under: root) }.value
        }
    }

    private var drawingSettings: some View {
        Group {
            Section {
                Picker("Pressure", selection: $globalPressure) {
                    Text("Very light").tag(0.65)
                    Text("Light").tag(0.8)
                    Text("Neutral").tag(1.0)
                    Text("Firm").tag(1.3)
                    Text("Very firm").tag(1.6)
                }
                Picker("Squeeze", selection: $squeezeAction) {
                    ForEach(["Colors", "Brushes", "Eraser", "Undo", "Quick actions"], id: \.self) { Text($0) }
                }
                Toggle("Pencil cursor (hover and contact)", isOn: $hoverOutline)
            } header: {
                Text("Apple Pencil")
            } footer: {
                Text("Pressure sets how hard you press for a full-width line. The cursor shows the brush size under the tip.")
            }
            Section {
                Toggle("Predictive preview", isOn: $predictivePreview)
                Toggle("Responsive stroke tracking", isOn: $limitStrokeLag)
            } header: {
                Text("Stroke")
            } footer: {
                Text("Predictive preview draws slightly ahead of the tip to hide latency; the stroke settles to the real path when you lift.")
            }
            Section {
                Toggle("Two- and three-finger tap to undo and redo", isOn: $touchUndo)
                Toggle("Touch and hold to pick a color", isOn: $holdToPickColor)
                Toggle("Ignore my palm while writing", isOn: $palmGuard)
                Toggle("One finger moves and turns pages", isOn: $fingerPages)
                Toggle("Haptic feedback", isOn: $hapticsEnabled)
                Button("Center the drawing sidebar") { sidebarPosition = 0.5 }
            } header: {
                Text("Touch")
            } footer: {
                Text("Apple Pencil is the only thing that writes. Rest your hand on the page: large touches, and fingers while the Pencil is writing or just lifted, are ignored. Drag a page corner to turn it, flick to turn quickly, slide a finger down the page's outer edge to riffle through the notebook, or drag with one finger to move a zoomed page. Hold one finger still to see the color under it in a loupe; lift to use it.")
            }
            Section {
                Toggle("Ribbon bookmark", isOn: $showRibbon)
                Toggle("Page edges", isOn: $showPageEdges)
                Toggle("Open the cover", isOn: $coverOpening)
                Toggle("Ink settles as it dries", isOn: $inkDrying)
                Toggle("Writing sounds", isOn: $writingSounds)
            } header: {
                Text("Notebook feel")
            } footer: {
                Text("Page edges show how many sheets lie before and after this one. Opening a notebook lifts its cover, fresh ink looks wet for a moment, and writing sounds follow your speed and pressure. Reduce Motion skips the cover, and sounds respect the silent switch.")
            }
            Section {
                Toggle("Wide-gamut high-precision preview", isOn: $wideGamut)
                Toggle("Live masks and clipping", isOn: $liveMasks)
            } header: {
                Text("Display")
            } footer: {
                Text("Live masks and clipping is experimental and uses more power while drawing.")
            }
            Section {
                Button("Create drawing test notebook", systemImage: "testtube.2") {
                    if model.makeValidationNotebook(brush: activeBrush) { settingsOpen = false }
                    else { statusAlert = true }
                }
            } header: {
                Text("Testing")
            } footer: {
                Text("Adds a notebook of fixed strokes and layers for checking ink and export on this iPad.")
            }
        }
    }

    var pageRail:some View {
        VStack(spacing:8){
            HStack(spacing: 0) {
                Button { overview = true } label: {
                    Image(systemName: "square.grid.2x2").frame(width: 44, height: 44)
                }.grimoireTip("Page overview")
                Button { showPageRail = false } label: {
                    Image(systemName: "sidebar.right").frame(width: 44, height: 44)
                }.grimoireTip("Hide page thumbnails")
            }.buttonStyle(.plain)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing:10){
                        ForEach(Array(model.document.pages.enumerated()), id: \.element.id) { index, entry in
                            Button{selectPage(entry.id)}label:{
                                VStack(spacing:4){
                                    PagePreview23(page:entry,maxWidth:78,maxDimension:160).overlay(RoundedRectangle(cornerRadius:4).strokeBorder(entry.id==page.id ? ReleaseAppearance.accent:Color.clear,lineWidth:2))
                                    HStack(spacing:4){Text("\(index + 1)");if entry.hasBookmark{Image(systemName:"bookmark.fill")}}.font(.caption2)
                                }.padding(5).background(entry.id == page.id ? ReleaseAppearance.selection : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                            }.buttonStyle(.plain)
                                .accessibilityLabel("Page \(index + 1), \(entry.name)")
                                .accessibilityValue(entry.hasBookmark ? "Bookmarked" : "")
                                .accessibilityAddTraits(entry.id == page.id ? .isSelected : []).id(entry.id)
                        }
                        Button(action: newPage) {
                            Image(systemName: "plus")
                                .frame(width: 70, height: 48)
                                .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: 8))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 8)
                                        .strokeBorder(ReleaseAppearance.border, style: StrokeStyle(dash: [4, 3]))
                                }
                                .contentShape(Rectangle())
                        }.buttonStyle(.plain).grimoireTip("Add page")
                    }.padding(.bottom,8)
                }.onAppear{reader.scrollTo(page.id)}.onChange(of:page.id){_,id in reader.scrollTo(id)}
            }
        }.frame(width: 96).background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: 14))
            .padding(5).background(Color(uiColor: ReleaseAppearance.desk))
    }
    var overviewPanel:some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView { LazyVGrid(columns:[GridItem(.adaptive(minimum:140,maximum:240),spacing:18)],spacing:20) {
                    ForEach(model.document.pages){entry in
                        VStack(spacing:8){
                            Button{selectPage(entry.id);overview=false}label:{
                                PagePreview23(page:entry,maxWidth:220,maxDimension:280)
                                    .overlay(RoundedRectangle(cornerRadius:5).strokeBorder(entry.id==page.id ? ReleaseAppearance.accent : Color.clear,lineWidth:3))
                            }.buttonStyle(.plain)
                            HStack{Text("\((model.document.pages.firstIndex(where:{$0.id==entry.id}) ?? 0)+1) · \(entry.name)").lineLimit(1);Spacer();if entry.hasBookmark{Image(systemName:"bookmark.fill")}}
                                .font(.caption)
                        }.padding(8).background(ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:10)).id(entry.id)
                        .draggable(entry.id.uuidString).dropDestination(for:String.self){items,_ in
                            guard let raw=items.first,let source=UUID(uuidString:raw),source != entry.id,model.document.pages.contains(where:{$0.id==source}) else{return false}
                            model.execute([.reorderPages(source,entry.id)]);return true
                        }
                    }
                    Button{newPage()}label:{VStack{Image(systemName:"plus").font(.title);Text("Add page")}.frame(maxWidth:.infinity,minHeight:160).background(ReleaseAppearance.tile,in:RoundedRectangle(cornerRadius:10))}.buttonStyle(.plain)
                }.padding(20)}.onAppear{proxy.scrollTo(page.id,anchor:.top)}
            }.grimoireSheetSurface().navigationTitle("Page overview").toolbar{Button("Close"){overview=false}}
        }
    }
    private var filteredPageEntries: [DomainPage] {
        model.document.pages.filter { !bookmarksOnly || $0.hasBookmark }
    }

    private var pagePanel: some View {
        NavigationStack {
            VStack(spacing: 8) {
                pageBrowserControls
                if filteredPageEntries.isEmpty {
                    ContentUnavailableView("No bookmarked pages", systemImage: "bookmark")
                } else {
                    pageBrowserGrid
                }
            }
            .grimoireSheetSurface()
            .navigationTitle("Pages")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { closePanels(); overview = true } label: {
                        Image(systemName: "square.grid.2x2").frame(width: 44, height: 44)
                    }.grimoireTip("Page overview")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { closePanels() } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }.grimoireTip("Close pages")
                }
            }
        }
        .tint(ReleaseAppearance.accent)
        .task { refreshPaperPresets() }
    }

    private var pageBrowserControls: some View {
        VStack(spacing: 4) {
            Picker("Page filter", selection: $bookmarksOnly) {
                Text("All Pages").tag(false)
                Text("Bookmarks").tag(true)
            }.pickerStyle(.segmented)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    addPageButton
                    addPageTemplateMenu
                }.fixedSize(horizontal: true, vertical: false)
                VStack(spacing: 0) {
                    addPageButton
                    addPageTemplateMenu
                }
            }.font(.subheadline)
        }.padding(.horizontal, 12)
    }

    private var addPageButton: some View {
        Button("Add page", systemImage: "plus") { newPage() }
            .grimoirePrimaryButton().frame(minHeight: 44)
    }

    private var addPageTemplateMenu: some View {
        Menu {
            Button("Page template…", systemImage: "doc.richtext") { closePanels(); choosingPageTemplate = true }
            Button("Index page…", systemImage: "list.bullet.rectangle") { closePanels(); editingIndex = IndexEdit(pageID: nil) }
            Button("Paper…", systemImage: "doc.on.doc") {
                refreshPaperPresets()
                closePanels()
                choosingPaper = true
            }
        } label: {
            Label("From template", systemImage: "doc.on.doc")
        }.buttonStyle(.bordered).frame(minHeight: 44)
    }

    private var pageBrowserGrid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 125), spacing: 12)], spacing: 12) {
                ForEach(filteredPageEntries) { entry in pageBrowserCard(entry) }
            }.padding(.horizontal, 12)
        }
    }

    private func pageBrowserCard(_ entry: DomainPage) -> some View {
        let index = model.document.pages.firstIndex { $0.id == entry.id } ?? 0
        let selected = entry.id == page.id
        let count = model.document.pages.count
        return VStack(spacing: 4) {
            Button {
                selectPage(entry.id)
                closePanels()
            } label: {
                PagePreview23(page: entry, maxWidth: 108, maxDimension: 220)
                    .overlay(alignment: .bottomLeading) {
                        // The page number sits on the page, as in a printed book's margin.
                        Text("\(index + 1)")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(selected ? Color.white : Color.primary)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(selected ? ReleaseAppearance.accent : ReleaseAppearance.panel.opacity(0.92), in: Capsule())
                            .padding(5)
                    }
                    .overlay(alignment: .topTrailing) {
                        if entry.hasBookmark {
                            Image(systemName: "bookmark.fill")
                                .font(.caption)
                                .foregroundStyle(ReleaseAppearance.accent)
                                .padding(.trailing, 6)
                                .offset(y: -1)
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        // The ribbon lies across the page it marks, as on the canvas.
                        if model.document.ribbonPageID == entry.id {
                            Rectangle()
                                .fill(Color(red: 0.55, green: 0.12, blue: 0.17))
                                .frame(width: 5, height: 30)
                                .padding(.trailing, 22)
                                .accessibilityLabel("Ribbon bookmark")
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 3)
                            .strokeBorder(selected ? ReleaseAppearance.accent : ReleaseAppearance.border,
                                          lineWidth: selected ? 2 : 1)
                    }
                    .shadow(color: .black.opacity(0.10), radius: 3, y: 2)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onDrag { NotebookDrag.provider(page: entry) }
            .accessibilityLabel("Page \(index + 1), \(entry.name)")
            .accessibilityValue(entry.hasBookmark ? "Bookmarked" : "")
            .accessibilityAddTraits(selected ? .isSelected : [])
            HStack(spacing: 0) {
                Text(entry.name).font(.caption).lineLimit(1)
                    .foregroundStyle(selected ? ReleaseAppearance.accent : Color.primary)
                    .accessibilityHidden(true)
                Spacer(minLength: 2)
                Menu {
                    Button("Add space below", systemImage: "arrow.down.to.line") { extendPage(entry.id) }
                        .disabled(entry.pdfBackground != nil)
                    Button("Properties…", systemImage: "list.bullet.rectangle") { editingProperties = entry }
                    Button("Save as template…", systemImage: "doc.badge.plus") { savingTemplatePage = entry }
                        .disabled(entry.pdfBackground != nil)
                    Menu("In contents", systemImage: "list.bullet.indent") {
                        Picker("In contents", selection: Binding(get: { entry.headingLevel ?? 0 }, set: { level in
                            var updated = entry
                            updated.heading = level == 0 ? nil : level
                            model.execute([.replacePage(updated)])
                        })) {
                            Text("Not listed").tag(0)
                            Text("Chapter").tag(1)
                            Text("Section").tag(2)
                        }
                    }
                    Button(entry.hasBookmark ? "Remove bookmark" : "Bookmark page",
                           systemImage: entry.hasBookmark ? "bookmark.slash" : "bookmark") {
                        var updated = entry
                        updated.bookmarked = !entry.hasBookmark
                        model.execute([.replacePage(updated)])
                    }
                    Divider()
                    Button("Move earlier", systemImage: "arrow.left") { model.execute([.movePage(entry.id, -1)]) }
                        .disabled(index == 0)
                    Button("Move later", systemImage: "arrow.right") { model.execute([.movePage(entry.id, 1)]) }
                        .disabled(index + 1 >= count)
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        let copy = entry.duplicated()
                        model.execute([.insertPage(copy, after: entry.id)])
                    }
                    Divider()
                    Button("Page settings", systemImage: "slider.horizontal.3") {
                        selectPage(entry.id)
                        closePanels()
                        editingPageSettings = true
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 36, height: 36).contentShape(Rectangle())
                }
                .grimoireTip("Page options", detail: entry.name)
            }
        }
        .padding(6)
        .background(selected ? ReleaseAppearance.selection : Color.clear,
                    in: RoundedRectangle(cornerRadius: 10))
    }

    private var paperStyleBinding: Binding<NotebookPaperStyle> {
        Binding(get: { NotebookPaperStyle(stored: page.paperStyle) },
                set: { style in edit { $0.paperStyle = style.rawValue } })
    }

    private var pageSettingsPanel: some View {
        NavigationStack {
            Form {
                Section("Page") {
                    TextField("Page name", text: Binding(get: { page.name }, set: { name in edit { $0.name = name } }))
                    TextField("Notebook name", text: Binding(get: { model.document.title }, set: { model.execute([.renameDocument($0)]) }))
                    PaperStylePicker(selection: paperStyleBinding, spacing: page.guideSpacing, previewHeight: 84)
                    if page.paperStyle != nil && page.paperStyle != "Blank" {
                        PaperSpacingPicker(spacing: Binding(get: { page.paperSpacing }, set: { value in edit { $0.paperSpacing = value } }))
                    }
                    Text("\(page.width / 72 * 25.4, specifier: "%.1f") × \(page.height / 72 * 25.4, specifier: "%.1f") mm")
                }
                Section {
                    PaperFinishPicker(selection: PaperFinish(stored: page.paperFinish),
                                      onNotebook: { finish in model.execute([.setPaperFinish(finish.rawValue)]); Haptics.selection() },
                                      onPage: { finish in edit { $0.paperFinish = finish == .smooth ? nil : finish.rawValue } })
                } header: {
                    Text("Paper finish")
                } footer: {
                    Text("Tap to change the paper for the whole notebook; new pages use it too. Touch and hold for this page only.")
                }
                Section("Resolution") {
                    Picker("PNG output profile", selection: Binding(get: { page.exportProfile ?? .sRGB },
                                                                     set: { profile in edit { $0.exportProfile = profile } })) {
                        ForEach(PageExportProfile.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("DPI", selection: Binding(get: { page.effectiveDPI }, set: setPageDPI)) {
                        ForEach(RasterLimits.supportedDPI, id: \.self) { Text("\($0)").tag($0) }
                    }
                    Text(page.rasterPixels.map { "\($0.width) × \($0.height) px" } ?? "Too large")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Page order") {
                    Button("Move page earlier") { movePage(-1) }.disabled(pageIndex == 0)
                    Button("Move page later") { movePage(1) }.disabled(pageIndex + 1 == model.document.pages.count)
                    Button("Duplicate page", action: duplicateCurrentPage)
                    Button("Delete page", role: .destructive) { deleteCurrentPage() }.disabled(model.document.pages.count < 2)
                }
            }
            .scrollContentBackground(.hidden).grimoireSheetSurface()
            .navigationTitle("Page options")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { editingPageSettings = false } }
        }
    }

    /// Deletes at once and offers Undo, rather than asking first.
    private func deleteCurrentPage() {
        guard model.document.pages.count > 1 else { return }
        let number = pageIndex + 1
        model.execute([.removePage(page.id)])
        editingPageSettings = false
        Haptics.tap()
        showToast("Page \(number) deleted", symbol: "trash") { model.undo() }
    }

    private func deleteLayer(_ id: UUID) {
        let name = LayerTree.find(page.layers, id)?.name ?? "Layer"
        model.execute([.removeLayer(page.id, id)])
        if selected == id { selected = nil }
        soloLayer = nil
        Haptics.tap()
        showToast("“" + name + "” deleted", symbol: "trash") { model.undo() }
    }

    private func setPageDPI(_ value: Int) {
        var candidate = page
        candidate.printDPI = value
        if candidate.rasterPixels != nil {
            model.execute([.replacePage(candidate)])
        } else {
            model.status = "Page exceeds raster resolution limit."
        }
    }

    private func duplicateCurrentPage() {
        let copy = page.duplicated()
        model.execute([.insertPage(copy, after: page.id), .selectPage(copy.id)])
        editingPageSettings = false
    }

    private func refreshPaperPresets() {
        do {
            paperPresets = try AssetLibrary(notebooks: model.root).load().filter { $0.paperPreset != nil }
        } catch {
            paperMessage = error.localizedDescription
        }
    }

    func movePage(_ delta:Int){model.execute([.movePage(page.id,delta)])}
    func cloneLayer(_ layer:DomainLayer)->DomainLayer{layer.cloned()}
    func layerIcon(_ kind:DomainLayerKind)->String {
        switch kind {case .vectorInk:return "pencil.line";case .raster:return "paintbrush.pointed";case .ink:return "pencil.line";case .image:return "photo";case .text:return "textformat";case .geometry:return "square.on.circle";case .vector:return "scribble";case .group:return "folder"}
    }
    /// Image layers are adjusted in place; ink and vector layers are flattened first, at page resolution.
    private func adjustColours(_ layer: DomainLayer) {
        adjustmentOriginal = layer
        if layer.kind == .image { adjustmentLayer = layer; return }
        guard let flat = LayerEffectRendering.flatten(layer, page: page) else {
            layerActionMessage = "This layer could not be prepared for colour adjustment."
            return
        }
        adjustmentLayer = flat
    }
    private func flattenLayer(_ id:UUID){
        guard let original=LayerTree.find(page.layers,id),original.assetID == nil,let flat=LayerEffectRendering.flatten(original,page:page) else{layerActionMessage="Flattening failed. Original artwork was not changed.";return}
        edit{p in LayerTree.edit(&p.layers,id){$0=flat}};selected=id;soloLayer=nil;clearLasso()
    }
    func updateLayer(_ id: UUID, _ change: (inout DomainLayer) -> Void) {
        edit { page in
            LayerTree.edit(&page.layers, id) { original in
                var updated = original
                change(&updated)
                if original.assetID != nil, updated.assetID != nil,
                   updated.payload != original.payload || updated.kind != original.kind {
                    model.status = "Make this linked asset independent to edit its content."
                    return
                }
                original = updated
            }
        }
    }
    func reorderLayer(_ id:UUID,_ delta:Int){edit{p in LayerTree.reorder(&p.layers,id:id,delta:delta)}}
    func duplicateLayer(_ id:UUID){guard let l=LayerTree.find(page.layers,id) else{return};var copy=cloneLayer(l);copy.name += " copy";edit{p in LayerTree.siblings(&p.layers,id){$0.insert(copy,at:$1+1)}};selected=copy.id}
    @State private var selectingLayers=false
    @State private var selectedLayers:Set<UUID>=[]
    @State private var collapsedGroups:Set<UUID>=[]
    @State private var soloLayer:UUID?
    @State private var layerActionMessage:String?
    private func toggleLayerSelection(_ id:UUID){if !selectedLayers.insert(id).inserted{selectedLayers.remove(id)}}
    private func bulkVisibility(_ visible:Bool){let ids=selectedLayers;edit{p in for id in ids{LayerTree.edit(&p.layers,id){$0.visible=visible}}}}
    private func groupSelected(){var p=page;let id=UUID();guard LayerTree.group(&p.layers,ids:selectedLayers,id:id) else{layerActionMessage="Select adjacent layers in the same group, including complete clipping chains, to preserve stacking order.";return};model.execute([.replacePage(p)]);selectingLayers=false;selectedLayers=[];selected=id}
    private func ungroup(_ id:UUID){var p=page;guard LayerTree.ungroup(&p.layers,id:id) else{layerActionMessage="Ungroup requires a visible group at 100% opacity, with no mask, transform, blend mode or layer clipped to it.";return};model.execute([.replacePage(p)]);selected=nil}
    private func mergeDown(_ id:UUID){var p=page;do{let result=try LayerTree.mergeDown(&p.layers,id:id);model.execute([.replacePage(p)]);selected=result}catch{layerActionMessage="Merge down requires two adjacent layers of the same vector type with no masks, transforms, linked assets or dependent clipping layers."}}
    private func moveLayerBetweenGroups(_ id: UUID, destination: LayerTree.GroupMove) -> Bool {
        var updated = page
        guard LayerTree.moveBetweenGroups(&updated.layers, id: id, destination: destination) else {
            layerActionMessage = "This move would change a clipping base or place a group inside its own clipping chain."
            return false
        }
        model.execute([.replacePage(updated)])
        if case .into(let groupID) = destination {
            collapsedGroups = collapsedGroups.filter { id in
                guard id != groupID else { return false }
                return !LayerTree.contains(LayerTree.find(updated.layers, id)?.children ?? [], groupID)
            }
        }
        return true
    }

    private func dropLayer(_ items: [String], onto target: DomainLayer) -> Bool {
        guard let raw = items.first, let id = UUID(uuidString: raw), id != target.id,
              LayerTree.contains(page.layers, id) else { return false }
        var updated = page
        if LayerTree.move(&updated.layers, from: id, to: target.id) {
            model.execute([.replacePage(updated)])
            return true
        }
        guard target.kind == .group else { return false }
        return moveLayerBetweenGroups(id, destination: .into(target.id))
    }

    @ViewBuilder
    private func groupMoveActions(_ row: LayerTree.Row, groups: [LayerTree.Row]) -> some View {
        let destinations = groups.filter { group in
            group.id != row.id && group.id != row.parent && !LayerTree.contains(row.layer.children, group.id)
        }
        if !destinations.isEmpty {
            Menu {
                ForEach(destinations) { group in
                    Button(group.layer.name) {
                        _ = moveLayerBetweenGroups(row.id, destination: .into(group.id))
                    }
                }
            } label: {
                Label("Move into group", systemImage: "folder.badge.plus")
            }
        }
        if let parent = row.parent {
            Button("Move out of group", systemImage: "arrow.up.left") {
                _ = moveLayerBetweenGroups(row.id, destination: .outOf(parent))
            }
        }
    }

    /// Small status badges, as in a painting app's layer docker: blend mode, clipping, masks,
    /// locked transparency, linked asset and isolation. Only what applies is shown.
    @ViewBuilder
    private func layerBadges(_ layer: DomainLayer) -> some View {
        let blend = LayerBlend.resolve(layer.blendMode)
        let showsBlend = blend != nil && blend != .normal
        let masked = layer.maskPNG != nil || layer.vectorMask != nil
        if showsBlend || layer.clippedToBelow == true || masked || layer.alphaLocked == true
            || layer.assetID != nil || soloLayer == layer.id {
            HStack(spacing: 4) {
                if let blend, showsBlend { layerBadge(blend.title, symbol: "circle.lefthalf.filled") }
                if layer.clippedToBelow == true { layerBadge("Clipped", symbol: "arrow.turn.down.right") }
                if masked { layerBadge("Mask", symbol: "rectangle.inset.filled") }
                if layer.alphaLocked == true { layerBadge("Alpha lock", symbol: "lock.fill") }
                if layer.assetID != nil { layerBadge("Linked", symbol: "link") }
                if soloLayer == layer.id { layerBadge("Isolated", symbol: "eye.circle") }
            }
        }
    }

    private func layerBadge(_ title: String, symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .labelStyle(.titleAndIcon)
            .font(.caption2.weight(.medium))
            .foregroundStyle(ReleaseAppearance.accent)
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(ReleaseAppearance.selection, in: Capsule())
            .lineLimit(1)
            .fixedSize()
    }

    private func layerRow(_ row: LayerTree.Row, groups: [LayerTree.Row]) -> some View {
        let layer = row.layer
        let highlighted = selectingLayers ? selectedLayers.contains(layer.id) : active == layer.id
        let collapsed = collapsedGroups.contains(layer.id)

        return HStack(spacing: 2) {
            if layer.kind == .group {
                Button {
                    if !collapsedGroups.insert(layer.id).inserted { collapsedGroups.remove(layer.id) }
                } label: {
                    Image(systemName: collapsed ? "chevron.right" : "chevron.down").font(.caption)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).grimoireTip(collapsed ? "Expand group" : "Collapse group", detail: layer.name)
            }
            Button { updateLayer(layer.id) { $0.visible.toggle() } } label: {
                Image(systemName: layer.visible ? "eye" : "eye.slash")
                    .foregroundStyle(layer.visible ? Color.primary : Color.secondary)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .grimoireTip(layer.visible ? "Hide layer" : "Show layer", detail: layer.name)
                .accessibilityValue(layer.visible ? "Visible" : "Hidden")
                .onLongPressGesture { soloLayer = soloLayer == layer.id ? nil : layer.id }
                // The long press has a named VoiceOver and Switch Control equivalent.
                .accessibilityAction(named: soloLayer == layer.id ? "Show all layers" : "Show only this layer") {
                    soloLayer = soloLayer == layer.id ? nil : layer.id
                }
            Button {
                if selectingLayers {
                    toggleLayerSelection(layer.id)
                } else {
                    selected = layer.id
                    if layer.brushDefinition == nil { smudgeInk = false }
                }
            } label: {
                HStack(spacing: 6) {
                    if !dynamicTypeSize.isAccessibilitySize {
                        ReleaseLayerThumbnail(page: page, layer: layer)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(layer.name).font(.subheadline.weight(highlighted ? .semibold : .regular))
                            .lineLimit(3)
                        let detail = layer.opacity < 0.995
                            ? layer.representation + " · \(Int((layer.opacity * 100).rounded()))%" : layer.representation
                        Text(detail).font(.caption).foregroundStyle(.secondary)
                        layerBadges(layer)
                    }
                    // Hidden layers read as hidden at a glance.
                    .opacity(layer.visible ? 1 : 0.5)
                    Spacer(minLength: 0)
                    if highlighted {
                        Image(systemName: selectingLayers ? "checkmark.circle.fill" : "checkmark")
                            .foregroundStyle(ReleaseAppearance.accent).accessibilityHidden(true)
                    }
                }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityAddTraits(highlighted ? .isSelected : [])

            Menu {
                Button("Properties", systemImage: "slider.horizontal.3") {
                    selected = layer.id
                    layerDetails = true
                }
                if layer.assetID == nil && layer.kind != .group && layer.kind != .text {
                    Button("Adjust colours…", systemImage: "camera.filters") { adjustColours(layer) }
                }
                Divider()
                Button("Fill…", systemImage: "drop.fill") {
                    fillReference = layer
                }.disabled(!layer.visible || layer.clippedToBelow == true || layer.kind == .group)
                Button("Paint mask", systemImage: "rectangle.inset.filled") {
                    selected = layer.id
                    maskEditor = layer
                }
                Button(layer.clippedToBelow == true ? "Release clipping mask" : "Clip to layer below",
                       systemImage: "arrow.turn.down.right") {
                    updateLayer(layer.id) { $0.clippedToBelow = layer.clippedToBelow != true }
                }.disabled(layer.clippedToBelow != true && !LayerEffects.canClip(page.layers, id: layer.id))
                Divider()
                Button("Duplicate", systemImage: "plus.square.on.square") { duplicateLayer(layer.id) }
                Button(soloLayer == layer.id ? "Exit isolation" : "Isolate", systemImage: "eye.circle") {
                    soloLayer = soloLayer == layer.id ? nil : layer.id
                }
                if layer.kind == .group { Button("Ungroup", systemImage: "folder") { ungroup(layer.id) } }
                if layer.kind == .vectorInk || layer.kind == .vector {
                    Button("Merge down (vector)", systemImage: "square.stack") { mergeDown(layer.id) }
                }
                if layer.assetID != nil {
                    Button("Make independent", systemImage: "link.badge.minus") { updateLayer(layer.id) { $0.detachAsset() } }
                }
                Divider()
                groupMoveActions(row, groups: groups)
                Button("Move up", systemImage: "arrow.up") { reorderLayer(layer.id, 1) }
                Button("Move down", systemImage: "arrow.down") { reorderLayer(layer.id, -1) }
                Divider()
                Button("Flatten to image", systemImage: "square.stack.3d.down.right", role: .destructive) {
                    flatteningLayer = layer.id
                }.disabled(layer.assetID != nil)
                Button("Delete", systemImage: "trash", role: .destructive) { deleteLayer(layer.id) }
            } label: {
                Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
            }.grimoireTip("Layer actions", detail: layer.name)
        }.padding(.vertical, 4)
            .padding(.leading, CGFloat(min(row.depth, 3)) * 12)
            .background(highlighted ? ReleaseAppearance.selection : ReleaseAppearance.tile,
                        in: RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .leading) {
                // Layers inside a group hang from a thin guide, like a folder tree.
                if row.depth > 0 {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(ReleaseAppearance.accent.opacity(0.35))
                        .frame(width: 2)
                        .padding(.vertical, 6)
                        .padding(.leading, CGFloat(min(row.depth, 3)) * 12 - 6)
                        .allowsHitTesting(false)
                }
            }
            .overlay {
                if highlighted {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(ReleaseAppearance.accent.opacity(0.6), lineWidth: 1)
                        .allowsHitTesting(false)
                }
            }
            .onDrag { layerDragProvider(layer) }
            .dropDestination(for: String.self) { items, _ in dropLayer(items, onto: layer) }
    }

    private var layerPanelHeader: some View {
        HStack(spacing: 2) {
            ReleasePanelTitle(title: "Layers", symbol: "square.stack")
            Spacer(minLength: 4)
            Button {
                selectingLayers.toggle()
                selectedLayers = []
            } label: {
                Text(selectingLayers ? "Cancel" : "Select").font(.subheadline).frame(minWidth: 44, minHeight: 44)
            }
            layerAddMenu
            tool("xmark", "Close layers") { closePanels() }
        }.buttonStyle(.plain).padding(.horizontal, 12)
    }

    private var layerAddMenu: some View {
        Menu {
            Section("Add layer") {
            Button("Drawing", systemImage: "paintbrush") { add(.raster) }
            Button("Vector ink", systemImage: "pencil.line") { add(.vectorInk) }
            Button("PencilKit handwriting", systemImage: "scribble") { add(.ink) }
            Button("Image", systemImage: "photo") { add(.image); layerDetails = true }
            Button("Text", systemImage: "textformat") { add(.text) }
            Button("Geometry", systemImage: "square.on.circle") { add(.geometry); layerDetails = true }
            Button("Group", systemImage: "folder.badge.plus") { add(.group) }
            }
            Section("Panel") {
                Toggle("Dock on wide screens", isOn: $dockLayersInLandscape)
            }
        } label: {
            Image(systemName: "plus").frame(width: 44, height: 44)
        }.grimoireTip("Add layer")
    }

    var layerPanel:some View {
        let groups = LayerTree.rows(page.layers).filter { $0.layer.kind == .group }
        return VStack(alignment:.leading,spacing:0){
            layerPanelHeader
            Divider()
            if soloLayer != nil {Button("Exit layer isolation",systemImage:"eye.circle"){soloLayer=nil}.font(.caption).padding(8)}
            ScrollView {VStack(spacing:4){
                ForEach(LayerTree.rows(page.layers, collapsed: collapsedGroups)) { row in
                    layerRow(row, groups: groups)
                }
                HStack{Image(systemName:"doc");Text("Paper");Spacer();Image(systemName:"lock.fill").font(.caption)}.font(.caption).foregroundStyle(.secondary).padding(12)
            }.padding(8)}
            if selectingLayers {
                Divider();HStack{Text("\(selectedLayers.count) selected").font(.caption);Spacer();Button("Group"){groupSelected()}.disabled(selectedLayers.count<2);Button("Show"){bulkVisibility(true)};Button("Hide"){bulkVisibility(false)}}.font(.subheadline).padding(12).disabled(selectedLayers.isEmpty)
            }else if let l=currentLayer {
                Divider()
                DisclosureGroup("Layer properties",isExpanded:$layerDetails){ScrollView{VStack(alignment:.leading,spacing:10){
                    linkedAssetStatus(l); TextField("Layer name",text:Binding(get:{currentLayer?.name ?? l.name},set:{v in updateLayer(l.id){$0.name=v}})).textFieldStyle(.roundedBorder)
                    HStack{Text("Opacity");Spacer();Text("\(Int(l.opacity*100))%").monospacedDigit()}.font(.caption)
                    Slider(value:Binding(get:{currentLayer?.opacity ?? l.opacity},set:{v in updateLayer(l.id){$0.opacity=v}}),in:0...1)
                    Picker("Blend mode",selection:Binding(get:{LayerBlend.resolve(currentLayer?.blendMode) ?? .normal},set:{mode in updateLayer(l.id){$0.blendMode=mode.rawValue}})){ForEach(LayerBlend.allCases,id:\.self){mode in Text(mode.title).tag(mode)}}
                    Toggle("Clip to layer below",isOn:Binding(get:{currentLayer?.clippedToBelow == true},set:{v in updateLayer(l.id){$0.clippedToBelow=v}})).disabled(l.clippedToBelow != true && !LayerEffects.canClip(page.layers,id:l.id))
                    if LayerEffects.needsComposite(page.layers){Text("Blend and clipping preview settles after Pencil lift. Drawing remains responsive.").font(.caption2).foregroundStyle(.secondary)}
                    if l.kind == .raster && l.brushDefinition != nil {Toggle("Alpha lock",isOn:Binding(get:{currentLayer?.alphaLocked == true},set:{v in updateLayer(l.id){$0.alphaLocked=v}}));if l.alphaLocked == true {Text("Paint and smudge preserve existing transparency. Erasing is disabled.").font(.caption2).foregroundStyle(.secondary)}}
                    if l.kind == .group {Text("Group changes affect all child layers. Select a child to draw, or use + to add to this group.").font(.caption2).foregroundStyle(.secondary)}
                    Group {Button("Paint mask"){maskEditor=l};PhotosPicker(l.maskPNG == nil ? "Import grayscale mask" : "Replace grayscale mask",selection:$maskPhoto,matching:.images);if l.maskPNG != nil {Button("Remove mask",role:.destructive){updateLayer(l.id){$0.maskPNG=nil}}};Text("White reveals, black hides; mask fills the layer.").font(.caption2).foregroundStyle(.secondary)}
                    VectorMaskControls(mask:l.vectorMask,onChange:{mask in updateLayer(l.id){$0.vectorMask=mask}})
                    if l.kind == .text {
                        Button(l.textBox == nil ? "Make a text box…" : "Edit text box…", systemImage: "textformat") {
                            editingTextBox = TextBoxEditTarget(pageID: page.id, layerID: l.id)
                        }
                        .buttonStyle(.bordered)
                    }
                    if l.kind == .geometry {geometryControls(l)}
                    if l.kind == .image {PhotosPicker("Choose image",selection:$photo,matching:.images)}
                }.padding(.vertical,8)}.frame(maxHeight:300)}.padding(12)
            }
        }.alert("Layer action",isPresented:Binding(get:{layerActionMessage != nil},set:{if !$0{layerActionMessage=nil}})){Button("OK",role:.cancel){layerActionMessage=nil}}message:{Text(layerActionMessage ?? "")}
        .confirmationDialog("Flatten to image?",isPresented:Binding(get:{flatteningLayer != nil},set:{if !$0{flatteningLayer=nil}}),titleVisibility:.visible){Button("Flatten at page DPI",role:.destructive){if let id=flatteningLayer{flattenLayer(id)};flatteningLayer=nil};Button("Cancel",role:.cancel){flatteningLayer=nil}}message:{Text("Replaces this layer or group with a transparent bitmap at the page resolution. Vector and brush editability will be lost in this layer. Content outside the local page bounds is cropped. Undo restores the original.")}
        .onChange(of:maskPhoto){_,item in guard let item,let lid=active else{return};let pid=page.id,did=model.document.id;Task{if let data=try? await item.loadTransferable(type:Data.self),let mask=LayerMaskImage.make(data),model.document.id==did,let source=model.document.pages.first(where:{$0.id==pid}),LayerTree.contains(source.layers,lid){var updated=source;LayerTree.edit(&updated.layers,lid){$0.maskPNG=mask};model.execute([.replacePage(updated)])}else{model.status="Mask import failed or the source page changed"};maskPhoto=nil}}
        .onChange(of:photo){_,item in let pid=page.id;let lid=active;Task{if let d=try? await item?.loadTransferable(type:Data.self),let image=UIImage(data:d),let data=image.pngData(),page.id==pid{if let lid{updateLayer(lid){$0.payload=data}}}}}
    }
}

// Beta 31/32 tools are grouped in Actions rather than changing the main toolbar.
extension DomainWorkspace {
    private var writingWorkspace:some View {
        GeometryReader{g in
            VStack(spacing:8){
                GeometryReader{area in
                    let w=max(1,min(area.size.width-20,max(1,(area.size.height-12)*CGFloat(page.width/page.height))))
                    let h=w*CGFloat(page.height/page.width)
                    ZStack{
                        PagePreview23(page:page,maxWidth:w,maxDimension:640).frame(width:w,height:h)
                        Circle().strokeBorder(ReleaseAppearance.accent,lineWidth:2).frame(width:16,height:16).position(x:w*CGFloat(writingX),y:h*CGFloat(writingY)).allowsHitTesting(false)
                    }.frame(width:w,height:h).contentShape(Rectangle())
                        .gesture(SpatialTapGesture().onEnded { event in
                            let x = event.location.x / w
                            let y = event.location.y / h
                            if pickingColor {
                                pickColor(at: CGPoint(x: x, y: y), from: page)
                            } else {
                                writingX = min(0.95, max(0.05, Double(x)))
                                writingY = min(0.95, max(0.05, Double(y)))
                            }
                        })
                        .frame(maxWidth:.infinity,maxHeight:.infinity)
                }.accessibilityLabel("Page overview. Tap to choose writing position.")
                VStack(spacing:0){writingControls;editableCanvas(page,embedded:false).frame(height:max(100,min(260,g.size.height*0.34))).clipped()}
                    .background(ReleaseAppearance.panel,in:RoundedRectangle(cornerRadius:12)).clipShape(RoundedRectangle(cornerRadius:12)).padding(8)
            }.background(Color(uiColor:ReleaseAppearance.desk))
        }
    }
    private var writingControls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                writingZoomSettings.frame(minWidth: 240)
                writingRegionButtons
            }.fixedSize(horizontal: true, vertical: false)
            VStack(spacing: 0) {
                writingZoomSettings
                writingRegionButtons
            }
        }.padding(.horizontal, 8)
    }

    private var writingZoomSettings: some View {
        HStack(spacing: 4) {
            tool("xmark", "Exit writing zoom", action: closeWritingZoom)
            tool("arrow.right.circle", "Automatic writing advance", active: writingAutoAdvance) {
                writingAutoAdvance.toggle()
            }.accessibilityValue(writingAutoAdvance ? "On" : "Off")
            Slider(value: $writingZoom, in: 1.5...5)
                .frame(minHeight: 44)
                .grimoireTip("Writing magnification")
                .accessibilityValue("\(writingZoom.formatted(.number.precision(.fractionLength(0...1)))) times")
        }
    }

    private var writingRegionButtons: some View {
        HStack(spacing: 2) {
            tool("chevron.left", "Previous writing region") { writingX = max(0.1, writingX - 0.2) }
            tool("chevron.right", "Next writing region") { writingX = min(0.9, writingX + 0.2) }
            tool("chevron.up", "Previous line") { writingY = max(0.05, writingY - page.guideSpacing / page.height) }
            tool("arrow.turn.down.left", "Next line") {
                let next = WritingViewport(x: writingX, y: writingY, zoom: writingZoom)
                    .nextLine(pageHeight: page.height, spacing: page.guideSpacing)
                writingX = next.x
                writingY = next.y
            }
        }
    }

    private var spreadCanvas: some View {
        let start = (pageIndex / 2) * 2
        let pair = Array(model.document.pages.dropFirst(start).prefix(2))
        return VStack(spacing: 8) {
            HStack {
                Button { turnSpread(-1) } label: { Image(systemName: "chevron.left").padding(8) }
                    .accessibilityLabel("Previous spread")
                    .disabled(start == 0)
                Spacer(minLength: 4)
                Text("Spread \(start / 2 + 1)")
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 35).onEnded { drag in
                        let x = drag.translation.width
                        guard abs(x) > abs(drag.translation.height) else { return }
                        turnSpread(x < 0 ? 1 : -1)
                    })
                Spacer(minLength: 4)
                Button { turnSpread(1) } label: { Image(systemName: "chevron.right").padding(8) }
                    .accessibilityLabel("Next spread")
                    .disabled(start + 2 >= model.document.pages.count)
            }
            ViewThatFits(in: .horizontal) {
                HStack { spreadInkControls(available: pair.count == 2) }.fixedSize(horizontal: true, vertical: false)
                VStack { spreadInkControls(available: pair.count == 2) }
            }
            GeometryReader { proxy in
                let totalWidth = pair.reduce(0.0) { $0 + $1.width }
                let tallest = pair.map(\.height).max() ?? 1
                let scale = max(0.001, min(Double(proxy.size.width - 16) / totalWidth,
                                           Double(proxy.size.height - 16) / tallest))
                spreadDrawing(pair, scale: scale)
                    .id(pair.map(\.id))
                    .transition(spreadTransition)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.padding(.horizontal, 8).font(.caption)
    }

    @ViewBuilder private func spreadInkControls(available: Bool) -> some View {
        Toggle("Cross-gutter ink", isOn: $spreadInk)
            .toggleStyle(.button)
            .disabled(!available)
            .onChange(of: spreadInk) { _, active in if !active { eraseSpreadInk = false } }
        if available && spreadInk {
            Toggle("Erase shared stroke", isOn: $eraseSpreadInk)
                .toggleStyle(.button)
                .accessibilityHint("Tap either side of a shared stroke with Apple Pencil")
        }
    }

    private var spreadTransition: AnyTransition {
        guard animateSpread, !reduceMotion, spreadTurnDirection != 0 else { return .identity }
        let next = spreadTurnDirection > 0
        return .asymmetric(insertion: .move(edge: next ? .trailing : .leading).combined(with: .opacity),
                           removal: .move(edge: next ? .leading : .trailing).combined(with: .opacity))
    }

    private func turnSpread(_ offset: Int) {
        let target = (pageIndex / 2) * 2 + offset * 2
        guard model.document.pages.indices.contains(target) else { return }
        let id = model.document.pages[target].id
        spreadTurnDirection = Double(offset)
        withAnimation(animateSpread && !reduceMotion ? .easeInOut(duration: 0.2) : nil) { selectPage(id) }
    }

    private func spreadDrawing(_ pair: [DomainPage], scale: Double) -> some View {
        let notebookID = model.document.id
        let spanning = spreadInk && pair.count == 2 && !transforming && !pickingColor
        let erasing = eraseSpreadInk
        let rgba = guidedRGBA
        let width = pair.reduce(0.0) { $0 + $1.width } * scale
        let height = (pair.map(\.height).max() ?? 1) * scale
        return ZStack(alignment: .topLeading) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(pair) { entry in
                    let partner = entry.id != page.id
                    editableCanvas(entry, embedded: true, partner: partner)
                        .frame(width: entry.width * scale, height: entry.height * scale)
                        .clipped()
                        .allowsHitTesting(!spanning && (!partner || (!transforming && !pickingColor)))
                        .overlay(alignment: .bottomTrailing) {
                            if partner && !spanning {
                                Button {
                                    selectPage(entry.id)
                                } label: {
                                    Image(systemName: "pencil").padding(8).background(.regularMaterial, in: Circle())
                                }.accessibilityLabel("Select \(entry.name)").padding(8)
                            }
                        }
                }
            }
            if spanning {
                GuidedPencilInput(pointsPerScreenPoint: 1 / scale, radius: guidedRadius,
                                  color: guidedColor, paths: { erasing ? [] : [$0] }) { samples in
                    let start = (pageIndex / 2) * 2
                    let visibleIDs = model.document.pages.dropFirst(start).prefix(2).map(\.id)
                    guard model.document.id == notebookID, visibleIDs == pair.map(\.id) else { return }
                    if erasing {
                        guard let point = samples.last?.point else { return }
                        eraseSharedStroke(at: point, in: pair, tolerance: 10 / scale)
                        return
                    }
                    var x = 0.0
                    var commands: [DomainCommand] = []
                    do {
                        let stroke = VectorInkStroke(samples: samples, rgba: rgba)
                        guard stroke.valid else { return }
                        for entry in pair {
                            guard var target = model.document.pages.first(where: { $0.id == entry.id }),
                                  target.width == entry.width, target.height == entry.height else { return }
                            let fragments = SpreadPageFrame(x: x, width: target.width, height: target.height)
                                .fragments(of: stroke)
                            x += target.width
                            if !fragments.isEmpty {
                                _ = try target.appendGuidedInk(fragments, layerName: "Spread ink")
                                commands.append(.replacePage(target))
                            }
                        }
                        model.execute(commands)
                        if !commands.isEmpty { rememberColor() }
                    } catch { model.status = "Could not save the spread stroke. \(error.localizedDescription)" }
                }
            }
        }.frame(width: width, height: height)
    }

    private func eraseSharedStroke(at point: LassoPoint, in pair: [DomainPage], tolerance: Double) {
        let pages = pair.compactMap { entry in model.document.pages.first { $0.id == entry.id } }
        guard pages.count == 2, let left = pages.first, let right = pages.last else { return }
        let onLeft = point.x < left.width
        let target = onLeft ? left : right
        let local = LassoPoint(x: onLeft ? point.x : point.x - left.width, y: point.y)
        guard (0...target.width).contains(local.x), (0...target.height).contains(local.y),
              let id = target.spreadStroke(at: local, tolerance: tolerance) else { return }
        do {
            let commands: [DomainCommand] = try model.document.pages.compactMap { page in
                var updated = page
                try updated.removeSpreadStroke(id)
                return updated == page ? nil : .replacePage(updated)
            }
            model.execute(commands)
        } catch { model.status = "Could not erase the shared stroke. \(error.localizedDescription)" }
    }

    private var guidedRadius: Double { max(0.25, min(100, sizeDraft / 2)) }
    private var guidedColor: UIColor { UIColor(inkColor).withAlphaComponent(CGFloat(opacityDraft)) }
    private var guidedRGBA: [Double] {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 1
        guidedColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha].map { min(1, max(0, Double($0))) }
    }

    private var precisionWorkspace: some View {
        VStack(spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack { precisionControls }.fixedSize(horizontal: true, vertical: false)
                VStack { precisionControls }
            }.font(.caption).padding(.horizontal, 8)
            if [.ruler, .protractor, .symmetry, .isometric].contains(precisionTool) {
                HStack {
                    Text("Axis \(precisionAngle, specifier: "%.0f")°").monospacedDigit()
                    Slider(value: $precisionAngle, in: -180...180, step: 1)
                        .accessibilityLabel("Guide angle")
                }.font(.caption).padding(.horizontal, 12)
            }
            if settingPrecisionAnchor { Text("Tap the page with Apple Pencil to move the guide origin.").font(.caption) }
            GeometryReader { proxy in
                let scale = max(0.001, min(Double(proxy.size.width - 16) / page.width,
                                           Double(proxy.size.height - 16) / page.height))
                precisionDrawing(page, scale: scale)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onChange(of: page.id) { _, _ in precisionAnchor = nil; precisionMeasurement = "" }
        .onChange(of: precisionTool) { _, _ in precisionMeasurement = "" }
    }

    @ViewBuilder private var precisionControls: some View {
        HStack {
            Button("Done") { precisionMode = false }
            Picker("Precision tool", selection: $precisionTool) {
                ForEach(PrecisionTool.allCases) { Text($0.rawValue).tag($0) }
            }
        }
        HStack {
            Toggle("Snap", isOn: $precisionSnap).toggleStyle(.button)
                .accessibilityHint("Snap lengths to the paper spacing and protractor angles to five degrees")
            Button(settingPrecisionAnchor ? "Cancel origin" : "Set origin") { settingPrecisionAnchor.toggle() }
        }
        if !precisionMeasurement.isEmpty { Text(precisionMeasurement).monospacedDigit() }
    }

    private func precisionDrawing(_ entry: DomainPage, scale: Double) -> some View {
        let notebookID = model.document.id
        let origin = precisionAnchor ?? LassoPoint(x: entry.width / 2, y: entry.height / 2)
        let angle = precisionAngle * .pi / 180
        let tool = precisionTool
        let settingOrigin = settingPrecisionAnchor
        let spacing = precisionSnap ? entry.guideSpacing : nil
        let rgba = guidedRGBA
        let vanishingPoints = [LassoPoint(x: 0, y: origin.y), LassoPoint(x: entry.width, y: origin.y)]
        func guidedPaths(_ samples: [VectorInkSample]) -> [[VectorInkSample]] {
            guard !settingOrigin else { return [] }
            let points = samples.map(\.point)
            return tool.paths(for: points, origin: origin, angle: angle, spacing: spacing,
                                       vanishingPoints: vanishingPoints).map { path in
                if path == points { return samples }
                if path.count == samples.count && tool == .symmetry {
                    return zip(path, samples).map { point, sample in
                        var reflected = sample
                        reflected.x = point.x
                        reflected.y = point.y
                        return reflected
                    }
                }
                let radius = samples.last?.radius ?? guidedRadius
                return path.map { VectorInkSample(x: $0.x, y: $0.y, radius: radius) }
            }
        }
        return ZStack {
            editableCanvas(entry, embedded: true).allowsHitTesting(false)
            PrecisionGuides(tool: precisionTool, origin: origin, angle: angle, vanishingPoints: vanishingPoints, scale: scale)
                .allowsHitTesting(false)
            GuidedPencilInput(pointsPerScreenPoint: 1 / scale, radius: guidedRadius, color: guidedColor,
                              paths: guidedPaths) { samples in
                guard model.document.id == notebookID, page.id == entry.id, let point = samples.last?.point else { return }
                if settingOrigin {
                    precisionAnchor = LassoPoint(x: min(entry.width, max(0, point.x)), y: min(entry.height, max(0, point.y)))
                    settingPrecisionAnchor = false
                    return
                }
                let strokes = guidedPaths(samples).map { VectorInkStroke(samples: $0, rgba: rgba) }.filter(\.valid)
                guard !strokes.isEmpty else { return }
                if let first = strokes[0].samples.first, let last = strokes[0].samples.last {
                    let dx = last.x - first.x, dy = last.y - first.y
                    if tool == .compass {
                        precisionMeasurement = String(format: "Radius %.1f mm", hypot(first.x - origin.x, first.y - origin.y) * 25.4 / 72)
                    } else if [.ruler, .protractor, .perspective, .isometric].contains(tool) {
                        precisionMeasurement = String(format: "%.1f mm · %.0f°", hypot(dx, dy) * 25.4 / 72, atan2(dy, dx) * 180 / .pi)
                    } else {
                        precisionMeasurement = ""
                    }
                }
                do {
                    var target = page
                    let layer = try target.appendGuidedInk(strokes, layerName: "Precision ink")
                    model.execute([.replacePage(target)])
                    selected = layer
                    rememberColor()
                } catch { model.status = "Could not save the precision stroke. \(error.localizedDescription)" }
            }
        }.frame(width: entry.width * scale, height: entry.height * scale)
    }

    private var notebookToolsPanel:some View {
        NavigationStack {
            Form {
                Section("Reading and writing") {
                    Toggle("Animate spread turns", isOn: $animateSpread)
                    Button("Writing zoom window"){applyNotebookLayout(.writing);notebookTools=false}
                    Button(spreadMode ? "Return to single page" : "Two-page spread"){applyNotebookLayout(spreadMode ? .single : .spread);notebookTools=false}
                    Toggle("Bookmark this page",isOn:Binding(get:{page.hasBookmark},set:{v in edit{$0.bookmarked=v}}))
                    Picker("In contents", selection: Binding(get: { page.headingLevel ?? 0 }, set: { level in edit { $0.heading = level == 0 ? nil : level } })) {
                        Text("Not listed").tag(0); Text("Chapter").tag(1); Text("Section").tag(2)
                    }
                    Toggle("Endless page", isOn: Binding(get: { page.kind == .infinite }, set: { on in edit { $0.kind = on ? .infinite : .fixed } }))
                        .disabled(page.pdfBackground != nil)
                    Text("Writing near the foot of an endless page adds room below, about half a page at a time.")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Add space below", systemImage: "arrow.down.to.line") { extendPage(page.id) }
                        .disabled(page.pdfBackground != nil)
                    ForEach(model.document.pages.filter(\.hasBookmark)){p in Button(p.name,systemImage:"bookmark.fill"){selectPage(p.id);notebookTools=false}}
                }
                Section("Notebook cover") {
                    PhotosPicker(selection: $coverPhoto, matching: .images) {
                        Label("Choose cover image", systemImage: "book.closed")
                    }
                    Menu("Illustrated covers", systemImage: "photo.artframe") {
                        ForEach(IllustratedCover.allCases) { cover in
                            Button(cover.title) {
                                if let data = cover.data() { model.execute([.setCover(data)]) }
                                else { model.status = "Could not load the cover."; statusAlert = true }
                            }
                        }
                    }
                    if model.document.coverImage != nil {
                        Button("Remove cover image", role: .destructive) { model.execute([.setCover(nil)]) }
                    }
                }
                Section("Paper template") {
                    PaperStylePicker(selection: paperStyleBinding, spacing: page.guideSpacing, previewHeight: 84)
                    Text("Spacing: \(page.guideSpacing/72*25.4,specifier:"%.1f") mm")
                    Slider(value:Binding(get:{page.guideSpacing},set:{v in edit{$0.paperSpacing=v}}),in:8...72)
                    PhotosPicker(selection: $notebookPaperPhoto, matching: .images) {
                        Label("Custom paper for every page…", systemImage: "doc.richtext")
                    }
                    Button("Custom paper from Files…", systemImage: "folder") { importingPaperFile = true }
                    PhotosPicker(selection:$paperPhoto,matching:.images){Label("Custom paper for this page only…",systemImage:"photo")}
                    Text("A scanned or photographed sheet, such as a paper texture, stretched to fill each page. New pages use it too, and it appears in exports.")
                        .font(.caption).foregroundStyle(.secondary)
                    if page.paperBackground != nil {Button("Remove custom paper from this page",role:.destructive){edit{$0.paperBackground=nil}}}
                    if model.document.pagesWithPaper > 1 {
                        Button("Remove custom paper from every page", role: .destructive) { model.execute([.setNotebookPaper(nil)]) }
                    }
                    TextField("Template name", text: $paperName)
                    Button("Save current paper as template") { savePaperPreset() }
                        .disabled(paperName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if !paperPresets.isEmpty {
                        Menu("Apply saved template") {
                            ForEach(paperPresets) { preset in
                                Button(preset.name) { edit { target in preset.paperPreset?.applying(preset.layer.payload, to: &target) } }
                            }
                        }
                    }
                    if !paperMessage.isEmpty { Text(paperMessage).font(.caption) }
                    Text("New pages inherit the current page's paper style, spacing and custom image.").font(.caption)
                }
                Section("Reference and tracing") {
                    PhotosPicker(selection:$referencePhoto,matching:.images){Label("Import tracing reference",systemImage:"photo.on.rectangle")}
                    if page.referenceImage != nil {
                        Button(floatingReference ? "Show tracing overlay" : "Open floating reference") {
                            floatingReference.toggle()
                            notebookTools = false
                        }
                        Text("Overlay opacity: \(Int(page.tracingOpacity*100))%")
                        Slider(value:Binding(get:{page.tracingOpacity},set:{v in edit{$0.referenceOpacity=v}}),in:0...1)
                        Button("Remove reference",role:.destructive){edit{$0.referenceImage=nil}}
                    }
                    Text("The non-interactive tracing overlay appears above artwork but is excluded from PNG, PDF and SVG exports.").font(.caption)
                }
                Section("Precision geometry") {
                    Button("Open interactive precision tools", systemImage: "ruler") {
                        writingMode = false
                        spreadMode = false
                        continuous = false
                        precisionAnchor = nil
                        precisionMeasurement = ""
                        settingPrecisionAnchor = false
                        closePanels()
                        precisionMode = true
                        notebookTools = false
                    }
                    Text("Length / diameter: \(precisionLength,specifier:"%.1f") mm")
                    Slider(value:$precisionLength,in:1...max(1,min(page.width,page.height)/72*25.4))
                    Text("Angle: \(precisionAngle,specifier:"%.0f")°")
                    Slider(value:$precisionAngle,in:-180...180,step:1)
                    Button("Insert measured line (ruler)"){insertPrecision(circle:false)}
                    Button("Insert measured circle (compass)"){insertPrecision(circle:true)}
                    Text("The angle sets the line direction. Inserted geometry is editable and exportable as SVG.").font(.caption)
                }
                Section("Stencil export") {
                    Text("Threshold: \(Int(stencilThreshold)) / 255")
                    Slider(value:$stencilThreshold,in:1...255,step:1)
                    Toggle("Invert black and white",isOn:$stencilInvert)
                    Button("Export stencil PNG"){if let data=ProofExport.stencil(page,threshold:UInt8(stencilThreshold),invert:stencilInvert){exportType = .png;exportName=ExportNaming.filename(title:model.document.title,scope:.page(pageIndex+1,variant:"stencil"));export=ExportFile(data:data);notebookTools=false;exporting=true}else{model.status="Stencil export failed";statusAlert=true}}
                    Text("A monochrome 300 DPI template when the page uses 300 DPI. No automatic bridges or STL generation.").font(.caption)
                }
            }.scrollContentBackground(.hidden).grimoireSheetSurface().navigationTitle("Notebook tools").toolbar{Button("Done"){notebookTools=false}}
        }.onChange(of:paperPhoto){_,item in loadNotebookImage(item,reference:false)}
        .onChange(of: notebookPaperPhoto) { _, item in loadNotebookPaper(item) }
        .fileImporter(isPresented: $importingPaperFile, allowedContentTypes: [.image]) { result in
            guard case let .success(url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { model.status = "Could not read that image."; statusAlert = true; return }
            applyNotebookPaper(data)
        }.onChange(of:referencePhoto){_,item in loadNotebookImage(item,reference:true)}
            .onChange(of: coverPhoto) { _, item in loadCover(item) }
            .onAppear {
                do { paperPresets = try AssetLibrary(notebooks: model.root).load().filter { $0.paperPreset != nil } }
                catch { paperMessage = "Could not read saved paper templates." }
            }
    }

    private func savePaperPreset() {
        let name = paperName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let store = AssetLibrary(notebooks: model.root)
        do {
            var assets = try store.load()
            var layer = DomainLayer(name: name, kind: .image)
            layer.payload = page.paperBackground
            let preset = PaperPreset(style: page.paperStyle, spacing: page.paperSpacing)
            assets.append(ReusableAsset(name: name, layer: layer, paperPreset: preset))
            try store.save(assets)
            paperPresets = assets.filter { $0.paperPreset != nil }
            paperName = ""
            paperMessage = "Template saved."
        } catch { paperMessage = "Could not save the paper template." }
    }

    private func loadCover(_ item: PhotosPickerItem?) {
        guard let item else { return }
        let notebookID = model.document.id
        Task { @MainActor in
            defer { if coverPhoto == item { coverPhoto = nil } }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data), image.size.width > 0, image.size.height > 0,
                  model.document.id == notebookID, coverPhoto == item else { return }
            let scale = min(1, 1024 / max(image.size.width, image.size.height))
            let size = CGSize(width: max(1, image.size.width * scale), height: max(1, image.size.height * scale))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let renderer = UIGraphicsImageRenderer(size: size, format: format)
            let bytes = renderer.jpegData(withCompressionQuality: 0.85) { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
            model.execute([.setCover(bytes)])
        }
    }

    private func floatingReferencePanel(_ image: UIImage) -> some View {
        ReferenceWindow(image: image, center: $referenceCenter,
                        size: Binding(get: { CGSize(width: referenceWidth, height: referenceHeight) },
                                      set: { referenceWidth = $0.width; referenceHeight = $0.height }),
                        onPick: { color in
                            inkColor = Color(uiColor: color)
                            rememberColor()
                        },
                        onClose: { floatingReference = false })
    }

    private func openReferenceWindow(_ item: PhotosPickerItem?) {
        guard let item else { return }
        floatingReference = true
        loadNotebookImage(item, reference: true)
        referenceWindowPhoto = nil
    }
    private func insertPrecision(circle:Bool){
        let layer=DomainLayer.measured(circle:circle,millimetres:precisionLength,angle:precisionAngle,on:page)
        model.execute([.addLayer(page.id,layer)]);selected=layer.id;notebookTools=false
    }
    private func loadNotebookPaper(_ item: PhotosPickerItem?) {
        guard let item else { return }
        let did = model.document.id
        Task { @MainActor in
            notebookPaperPhoto = nil
            guard let data = try? await item.loadTransferable(type: Data.self), model.document.id == did else { return }
            applyNotebookPaper(data)
        }
    }
    /// Paper is opaque, so it is kept as a JPEG at most 4096 pixels on the long side: a
    /// full-page scan stays a few megabytes, stored once for the whole notebook.
    private func applyNotebookPaper(_ data: Data) {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else {
            model.status = "That file is not an image Grimoire can read."; statusAlert = true; return
        }
        let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        let factor = min(1, 4096 / max(pixels.width, pixels.height))
        let size = CGSize(width: max(1, (pixels.width * factor).rounded()), height: max(1, (pixels.height * factor).rounded()))
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        var quality: CGFloat = 0.9
        var jpeg = renderer.jpegData(withCompressionQuality: quality) { _ in
            UIColor.white.setFill(); UIRectFill(CGRect(origin: .zero, size: size))
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        while jpeg.count > NotebookPaper.maxBytes, quality > 0.4 {
            quality -= 0.15
            jpeg = renderer.jpegData(withCompressionQuality: quality) { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        }
        guard jpeg.count <= NotebookPaper.maxBytes else { model.status = "That image is too large to use as paper."; statusAlert = true; return }
        model.execute([.setNotebookPaper(jpeg)])
        showToast("Custom paper on every page", symbol: "doc.richtext", undo: { model.undo() })
    }
    private func loadNotebookImage(_ item:PhotosPickerItem?,reference:Bool){
        guard let item=item else{return};let pid=page.id,did=model.document.id
        Task { @MainActor in
            guard let data=try? await item.loadTransferable(type:Data.self),let image=UIImage(data:data),image.size.width>0,image.size.height>0,model.document.id==did,var p=model.document.pages.first(where:{$0.id==pid}) else{return}
            let factor=min(1,4096/max(image.size.width,image.size.height));let format=UIGraphicsImageRendererFormat();format.scale=1
            let size=CGSize(width:max(1,image.size.width*factor),height:max(1,image.size.height*factor))
            let result=UIGraphicsImageRenderer(size:size,format:format).image{_ in image.draw(in:CGRect(origin:.zero,size:size))}.pngData()
            guard let png=result else{return}
            if reference {p.referenceImage=png;p.referenceOpacity=0.35;referencePhoto=nil}else{p.paperBackground=png;paperPhoto=nil}
            model.execute([.replacePage(p)])
        }
    }
    private func makeBackup(){
        guard model.save() else{statusAlert=true;return}
        let folder=FileManager.default.temporaryDirectory.appendingPathComponent("Grimoire-Backup-\(UUID().uuidString)",isDirectory:true)
        do {try PortableBackup.make(at:folder,notebooks:model.root,archives:BrushArchiveStore.standard.folder,brushes:NativeBrush.folder,preferences:UserDefaults.standard);backupFolder=folder;backupSheet=true}catch{model.status="Backup failed: \(error.localizedDescription)";statusAlert=true}
    }
    private func exportSelection() {
        guard let request = pendingExport else { return }
        pendingExport = nil
        let format = request.format
        var exportPage = page
        if let dpi = request.imageDPI { exportPage.printDPI = dpi }
        let data: Data?
        switch format {
        case .pdf:
            let pages = model.document.pages
            if let range = request.pageRange, range.lowerBound >= 1, range.upperBound <= pages.count {
                data = ProofExport.pdf(Array(pages[(range.lowerBound - 1)..<range.upperBound]), includeGuides: request.includeGuides)
            } else if request.pageRange == nil {
                data = ProofExport.pdf(pages, includeGuides: request.includeGuides)
            } else {
                data = nil
            }
        case .png: data = ProofExport.png(exportPage, includeGuides: request.includeGuides)
        case .transparent: data = ProofExport.png(exportPage, includePaper: false)
        case .highDepth: data = ProfessionalExport.png16(exportPage)
        case .ink: data = try? VectorInkSVG.data(page)
        case .paths: data = try? NativeSVGArtwork.pageSVG(page)
        case .geometry: data = GeometrySVG.data(page)
        case .editable: data = try? JSONEncoder().encode(model.document)
        }
        if let data {
            exportType = format.contentType
            exportName = ExportNaming.filename(title: model.document.title, scope: exportScope(format, range: request.pageRange))
            export = ExportFile(data: data)
            exporting = true
        } else {
            model.status = format.failure
            statusAlert = true
        }
    }

    private func exportScope(_ format: NotebookExportFormat, range: ClosedRange<Int>?) -> ExportNaming.Scope {
        let number = pageIndex + 1
        switch format {
        case .pdf: return range.map { .pages($0) } ?? .notebook
        case .editable: return .notebook
        case .png: return .page(number, variant: nil)
        case .transparent: return .page(number, variant: "transparent")
        case .highDepth: return .page(number, variant: "16-bit")
        case .ink: return .page(number, variant: "ink")
        case .paths: return .page(number, variant: "paths")
        case .geometry: return .page(number, variant: "geometry")
        }
    }

    private var historyPanel: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Current revision", value: String(model.document.revision))
                }.listRowBackground(ReleaseAppearance.panel)
                Section("Saved versions") {
                    ForEach(revisions, id: \.self) { revision in
                        Button {
                            pendingRevision = revision
                        } label: {
                            LabeledContent("Revision \(revision)") {
                                Image(systemName: revision == model.document.revision ? "checkmark" : "arrow.counterclockwise")
                            }
                        }.disabled(revision == model.document.revision)
                    }
                }.listRowBackground(ReleaseAppearance.panel)
            }
            .scrollContentBackground(.hidden).grimoireSheetSurface()
            .navigationTitle("Version history")
            .toolbar { Button("Done") { restoreHistory = false } }
            .confirmationDialog("Restore this revision?", isPresented: Binding(
                get: { pendingRevision != nil }, set: { if !$0 { pendingRevision = nil } }
            ), titleVisibility: .visible, presenting: pendingRevision) { revision in
                Button("Restore revision \(revision)") { restoreRevision(revision) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in
                Text("The restored content becomes a new revision. The current revision stays in history.")
            }
        }
    }

    private func restoreRevision(_ revision: Int) {
        do {
            guard model.save() else { statusAlert = true; return }
            let old = try model.package(model.document.id).readRevision(revision)
            model.execute([.restoreDocument(old)])
            if model.save() { restoreHistory = false }
            else { statusAlert = true }
        } catch {
            model.status = "Revision unavailable: \(error.localizedDescription)"
            statusAlert = true
        }
    }
}

struct BackupExportPicker:UIViewControllerRepresentable {
    let url:URL
    var onSaved:()->Void = {}
    let onFinished:()->Void
    final class Coordinator:NSObject,UIDocumentPickerDelegate {
        let onSaved:()->Void
        let onFinished:()->Void
        init(_ onSaved:@escaping ()->Void, _ onFinished:@escaping ()->Void){self.onSaved=onSaved;self.onFinished=onFinished}
        func documentPickerWasCancelled(_ controller:UIDocumentPickerViewController){onFinished()}
        func documentPicker(_ controller:UIDocumentPickerViewController,didPickDocumentsAt urls:[URL]){onSaved();onFinished()}
    }
    func makeCoordinator()->Coordinator{Coordinator(onSaved, onFinished)}
    func makeUIViewController(context:Context)->UIDocumentPickerViewController{let picker=UIDocumentPickerViewController(forExporting:[url],asCopy:true);picker.delegate=context.coordinator;return picker}
    func updateUIViewController(_ uiViewController:UIDocumentPickerViewController,context:Context){}
}

/// Shown once, over the corner of the page, until dismissed (GRI-1202). Non-modal: the page
/// and toolbar stay usable, and nothing here starts a tour or asks for anything.
private struct WelcomeCard: View {
    let dismiss: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Welcome to Grimoire").font(.system(.title3, design: .serif, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            tip("Apple Pencil writes and draws. Your finger never leaves ink.", "applepencil")
            tip("Pinch to zoom. Double-tap with a finger to fit the page.", "hand.tap")
            tip("Tap the page counter for pages, outline and paper. Notebooks live in the Library.", "book")
            tip("Settings › About shows the version and how to report a problem.", "info.circle")
            HStack {
                Spacer()
                Button("Got it", action: dismiss)
                    .grimoirePrimaryButton()
                    .frame(minHeight: 44)
            }
        }
        .font(.subheadline)
        .padding(16)
        .frame(maxWidth: 420, alignment: .leading)
        .background(ReleaseAppearance.panel, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(ReleaseAppearance.border))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Welcome to Grimoire")
    }

    private func tip(_ text: String, _ symbol: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(ReleaseAppearance.accent).frame(width: 22)
                .accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}
