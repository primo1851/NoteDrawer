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
    /// The revision recovered from an interrupted save when this window opened, if any (KAN-76).
    private(set) var recoveredAtLaunch: Int?
    /// While the Pencil is on the page, background saves wait for it to lift (KAN-76).
    var penDown = false {
        didSet { if !penDown && saveWaiting != nil { saveWaiting = nil; scheduleSave() } }
    }
    private var saveWaiting: TimeInterval?
    /// A low-space or out-of-space message for the workspace to show once as a toast (KAN-26).
    @Published var storageWarning: String?
    private var lastSpaceCheck: TimeInterval = -.infinity
    private var lastSpaceWarning: TimeInterval = -.infinity
    /// Free space for important data on the volume holding the library, or nil when unknown.
    nonisolated static func availableCapacity(at url: URL) -> Int64? {
        let values = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }
    var availableCapacity: Int64? { Self.availableCapacity(at: root) }
    /// Checks free space before a save at most once a minute and warns at most every ten minutes.
    private func checkSpaceBeforeSave() {
        let now = ProcessInfo.processInfo.systemUptime
        guard now - lastSpaceCheck >= 60 else { return }
        lastSpaceCheck = now
        guard now - lastSpaceWarning >= 600,
              let warning = StorageGuard.warning(available: availableCapacity, for: .save) else { return }
        lastSpaceWarning = now
        storageWarning = warning
    }
    private func reportSaveFailure(_ error: Error) {
        status = StorageGuard.saveFailed(error)
        if StorageGuard.isOutOfSpace(error) { storageWarning = status }
    }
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
            if resumed.recovered { recoveredAtLaunch=loaded.revision }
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
        do{try writer.flush(document,to:package(document.id));savedRevision=document.revision;tabTitles[document.id]=document.title;refresh();storeTabs();status="Saved · \(document.revision)";return true}catch{reportSaveFailure(error);return false}
    }
    func scheduleSave(){
        guard !following, savedRevision != document.revision else{return}
        let now=ProcessInfo.processInfo.systemUptime
        if SavePacing.shouldWait(penDown:penDown,waitingSince:saveWaiting,now:now){
            if saveWaiting==nil{saveWaiting=now}
            return
        }
        saveWaiting=nil
        checkSpaceBeforeSave()
        let snapshot=document
        // "Saving…" shows only when a save takes a while: setting it on every stroke redrew
        // the whole workspace twice per stroke for a word that vanished at once.
        let pending=snapshot.revision,documentID=snapshot.id
        DispatchQueue.main.asyncAfter(deadline:.now()+1){[weak self] in
            guard let self,self.document.id==documentID,(self.savedRevision ?? -1)<pending,self.status != "Saving…" else{return}
            self.status="Saving…"
        }
        if tabTitles[snapshot.id] != snapshot.title {tabTitles[snapshot.id]=snapshot.title}
        writer.submit(snapshot,to:package(snapshot.id)){[weak self] id,revision,result in
            Task { @MainActor [weak self] in
                guard let self,self.document.id==id,revision <= self.document.revision else{return}
                switch result {
                case .success:
                    if revision > (self.savedRevision ?? -1){self.savedRevision=revision}
                    if self.savedRevision==self.document.revision && self.status != "Saved" {self.status="Saved"}
                case .failure(let error):
                    if revision==self.document.revision && self.savedRevision != revision {self.reportSaveFailure(error)}
                }
            }
        }
    }
    /// When the notebook was last changed (not only turned), so the notes beside a book
    /// do not turn away from a page being written on.
    private(set) var lastEdit = Date.distantPast
    func execute(_ incoming:[DomainCommand]){
        let commands = DomainCommand.dating(incoming)
        if !commands.allSatisfy({ if case .selectPage = $0 { return true }; return false }) { lastEdit = Date() }
        if commands.allSatisfy({ if case .selectPage = $0 { return true }; return false }) && following {
            // Turning pages in a following window is allowed; it is not saved.
            do { try history.execute(commands) } catch { status = error.localizedDescription }; return
        }
        guard !refuseWhileFollowing() else { return }
        do{try history.execute(commands);scheduleSave();published()}catch{status=error.localizedDescription}
    }
    /// Like execute, but folded into the previous undo step.
    func amend(_ incoming:[DomainCommand]){lastEdit = Date();let commands = DomainCommand.dating(incoming);guard !refuseWhileFollowing() else{return};do{try history.amend(commands);scheduleSave();published()}catch{status=error.localizedDescription}}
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
        newNotebook(title: title, firstPage: firstPage, bookID: bookID)
    }

    /// A notebook that starts with a prepared first page, such as one made from a template.
    @discardableResult func newNotebook(title: String, firstPage: DomainPage, bookID: UUID? = nil) -> Bool {
        willSwitchNotebook?()
        var doc = DomainDocument()
        doc.title = String(title.prefix(200))
        doc.bookID = bookID
        var first = firstPage
        if first.created == nil { first.created = Date() }
        doc.pages = [first]
        doc.selectedPageID = first.id
        return insert(doc)
    }

    @discardableResult func createNotebook(_ document: DomainDocument) -> Bool {
        willSwitchNotebook?()
        return insert(document)
    }

    @discardableResult func newBook(title: String = "", paper: String? = nil, cover: Data? = nil) -> Bool {
        willSwitchNotebook?()
        var doc = DomainDocument()
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { doc.title = name }
        doc.coverImage = cover
        doc.pages[0].paperStyle = paper
        doc.pages[0].layers = [.vectorInk()]
        doc.pages[0].created = Date()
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
            let defaults = UserDefaults.standard
            if let stored = defaults.string(forKey: NotebookJacket.storageKey),
               let styles = try? JSONDecoder().decode([String: String].self, from: Data(stored.utf8)),
               let style = styles[id.uuidString],
               let updated = try? NotebookJacket.replacing(copy.id, with: style, in: stored) {
                defaults.set(updated, forKey: NotebookJacket.storageKey)
            }
            refresh()
            status = "Duplicated as \(name)"
            return copy.id
        } catch {
            status = "Could not duplicate the notebook. \(error.localizedDescription)"
            return nil
        }
    }
    struct SheetMove {
        let from: PageAddress
        let to: PageAddress
        /// The page as it arrived, to tell whether it has been written on since.
        let page: DomainPage
        /// Why the loose sheet is still in the Library, when it could not go to Recently Deleted.
        var kept: String?
    }

    /// Moves a loose sheet's page to the end of another notebook (SheetTransfer). The page is read
    /// back from storage before anything lets go of the sheet. Then links and desks follow it, and
    /// the sheet goes to Recently Deleted, where it can still be restored. nil means nothing
    /// moved; `status` says why.
    func moveSheet(_ address: PageAddress, to target: UUID) async -> SheetMove? {
        let sheet = address.notebookID
        guard sheet != target, books.contains(target) else { status = "That notebook is not in the Library."; return nil }
        guard !ownership.isEditedElsewhere(sheet, by: self) else {
            status = "This sheet is open in another window. Close it there, then move it."
            return nil
        }
        guard save() else { return nil }
        writer.waitUntilIdle()
        let editor = ownership.owner(of: target, besides: self) ?? self
        guard let source = snapshot(sheet), SheetTransfer.isLoose(pages: source.pages.count, bookID: source.bookID),
              let destination = editor.snapshot(target),
              let page = SheetTransfer.arriving(address, from: source, in: destination) else {
            status = "The sheet or the notebook could not be read. The sheet was not moved."
            return nil
        }
        guard editor.apply([.addPage(page)], in: target), editor.save() else {
            status = editor.status
            return nil
        }
        editor.writer.waitUntilIdle()
        let written = package(target)
        PackageCache.shared.forget(written.root)
        let arrived = await Task.detached(priority: .userInitiated) { () -> Bool in
            guard let saved = try? written.load() else { return false }
            return SheetTransfer.arrived(page, in: saved)
        }.value
        guard arrived else {
            status = "The page could not be checked in \(title(target)). The sheet was not removed."
            return nil
        }
        let new = PageAddress(notebookID: target, pageID: page.id)
        let linked = await relink(from: address, to: new, except: sheet)
        DeskStore.shared.relocate(address, to: new)
        var move = SheetMove(from: address, to: new, page: page)
        if !linked {
            move.kept = "Some links could not be updated, so the original sheet is still in the Library."
        } else if snapshot(sheet)?.pages != source.pages {
            move.kept = "The sheet changed while it was moving, so the original is still in the Library."
        } else {
            trashNotebook(sheet)
            if books.contains(sheet) { move.kept = "The original sheet is still in the Library." }
        }
        return move
    }

    /// Puts a moved sheet back: the sheet first, then desks and links, and the moved page last. A
    /// page written on since the move stays where it is, because the old sheet lacks that writing.
    @discardableResult func undoMove(_ move: SheetMove) async -> Bool {
        let target = move.to.notebookID
        func canReturn() -> Bool {
            guard let current = (ownership.owner(of: target, besides: self) ?? self).snapshot(target) else { return false }
            return SheetTransfer.canReturn(move.page, from: move.to, to: move.from, in: current)
        }
        guard canReturn() else {
            status = "The page has changed since it was moved, so it stays in \(title(target))."
            return false
        }
        if !books.contains(move.from.notebookID) { restoreTrashedNotebook(move.from.notebookID) }
        guard books.contains(move.from.notebookID) else { return false }
        guard await relink(from: move.to, to: move.from) else {
            status = "Some links could not be updated, so the page is in both places."
            return false
        }
        DeskStore.shared.relocate(move.to, to: move.from)
        guard canReturn() else {
            status = "The page changed while it was moving back, so it is in both places."
            return false
        }
        return apply([.removePages([move.to.pageID])], in: target)
    }

    /// Points links in every notebook that has any at a page's new place, leaving out a sheet
    /// about to be put away. False when one could not be saved.
    private func relink(from old: PageAddress, to new: PageAddress, except sheet: UUID? = nil) async -> Bool {
        var linking = Set<UUID>()
        var closed: [(UUID, DomainPackage)] = []
        for id in books where id != sheet {
            if let doc = ownership.owner(of: id, besides: self)?.document ?? openDocument(id) {
                if !SheetTransfer.relinked(doc, from: old, to: new).isEmpty { linking.insert(id) }
            } else { closed.append((id, package(id))) }
        }
        let packages = closed
        let found = await Task.detached(priority: .userInitiated) { () -> [UUID] in
            var out: [UUID] = []
            for (id, package) in packages {
                let pages = (try? package.knowledgePages()) ?? []
                if pages.contains(where: { $0.connections.contains(old) }) { out.append(id) }
            }
            return out
        }.value
        linking.formUnion(found)
        guard !linking.isEmpty else { return true }
        let result = await changePagesEverywhere(in: linking) { document in
            SheetTransfer.relinked(document, from: old, to: new)
        }
        return result.failed == 0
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
    /// Files a notebook under a Library space, on this iPad and inside the notebook (E10).
    func assignSpace(_ id: UUID, to space: LibrarySpace?) {
        let key = "grimoire.gallery.spaces"
        let defaults = UserDefaults.standard
        defaults.set(LibrarySpace.assigning(defaults.string(forKey: key) ?? "{}", id: id, to: space), forKey: key)
        keepSpace(space?.key, in: id)
    }

    /// Files several notebooks at once (Sort your notebooks). Their spaces are set on this iPad
    /// first, then each notebook keeps its own inside it. Every notebook is read and saved in one
    /// step, so writing in another window can't fall between the two; the screen draws in between.
    /// Returns how many could not keep it.
    func assignSpaces(_ choices: [UUID: LibrarySpace]) async -> Int {
        let key = "grimoire.gallery.spaces"
        let defaults = UserDefaults.standard
        defaults.set(LibrarySpace.assigning(defaults.string(forKey: key) ?? "{}", to: choices), forKey: key)
        var failed = 0
        for (id, space) in choices where books.contains(id) {
            await Task.yield()
            if !keepSpace(space.key, in: id) { failed += 1 }
        }
        return failed
    }

    /// Stores a space inside a notebook, open or not. False, with `status` saying why, when it
    /// could not be saved.
    @discardableResult private func keepSpace(_ name: String?, in id: UUID) -> Bool {
        if id == document.id {
            if document.space != name { execute([.setSpace(name)]) }
            return true
        }
        if let other = ownership.owner(of: id, besides: self) {
            if other.document.space != name { other.execute([.setSpace(name)]) }
            return true
        }
        do {
            if var cached = sessions[id] {
                guard cached.document.space != name else { return true }
                try cached.execute([.setSpace(name)])
                try package(id).save(cached.document)
                sessions[id] = cached
            } else {
                var stored = try DomainHistory(document: package(id).load())
                guard stored.document.space != name else { return true }
                try stored.execute([.setSpace(name)])
                try package(id).save(stored.document)
            }
            return true
        } catch {
            status = "The space could not be saved in the notebook. \(error.localizedDescription)"
            return false
        }
    }

    /// Replaces a page of any notebook (E12): the open one in an undo step, one edited in another
    /// window there, and the rest in their open tab or on disk, as a new revision.
    @discardableResult func replacePage(_ page: DomainPage, in id: UUID) -> Bool {
        apply([.replacePage(page)], in: id)
    }

    /// Runs commands on any notebook: the one open here, one open in another window, a tab kept
    /// in memory, or one on disk, which is saved straight away.
    @discardableResult func apply(_ commands: [DomainCommand], in id: UUID) -> Bool {
        if id == document.id { execute(commands); return true }
        if let other = ownership.owner(of: id, besides: self) { other.execute(commands); return true }
        do {
            if var cached = sessions[id] {
                try cached.execute(commands)
                try package(id).save(cached.document)
                sessions[id] = cached
            } else {
                var stored = try DomainHistory(document: package(id).load())
                try stored.execute(commands)
                try package(id).save(stored.document)
            }
            return true
        } catch {
            status = "The page could not be saved in its notebook. \(error.localizedDescription)"
            return false
        }
    }

    /// A new notebook holding these pages, saved without opening it (for sorting pages into).
    func newNotebook(titled title: String, pages: [DomainPage], paperFinish: String? = nil, grainPercent: Int? = nil,
                     format: NotebookPageFormat? = nil) -> UUID? {
        guard !pages.isEmpty else { return nil }
        var doc = DomainDocument()
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        doc.title = name.isEmpty ? "Untitled notebook" : name
        doc.pages = pages
        doc.selectedPageID = pages.first?.id
        doc.paperFinish = paperFinish
        doc.grainPercent = grainPercent
        doc.newPageFormat = format
        do { try package(doc.id).save(doc); refresh(); return doc.id }
        catch { status = "Notebook creation failed: \(error.localizedDescription)"; return nil }
    }

    /// Puts scanned pages in a notebook and saves it at once, in the window that edits it. True only
    /// when every page is in the notebook on disk; until then the pictures stay where they wait.
    func file(_ commands: [DomainCommand], pages: [UUID], in id: UUID) async -> Bool {
        let editor = id == document.id ? self : ownership.owner(of: id, besides: self) ?? self
        // A window that follows another adds nothing, though `apply` would answer true.
        guard editor.document.id != id || !editor.following, editor.apply(commands, in: id) else { return false }
        if editor.document.id == id, !editor.save() {
            // Not on disk, so not in the notebook either: the pages would come in twice the next time.
            if ScanFiling.arrived(pages, in: editor.document) { editor.undo() }
            return false
        }
        editor.writer.waitUntilIdle()
        guard await holds(pages, in: id) else {
            editor.apply([.removePages(pages)], in: id)
            return false
        }
        return true
    }

    /// Takes pages out of a notebook again and saves it at once, in the window that edits it. False when
    /// any is still in it. A notebook that is gone has none.
    func takeOut(_ pages: [UUID], of id: UUID) -> Bool {
        refresh()
        guard id == document.id || books.contains(id) else { return true }
        let editor = id == document.id ? self : ownership.owner(of: id, besides: self) ?? self
        guard editor.document.id != id || !editor.following else { return false }
        editor.apply([.removePages(pages)], in: id)
        guard let left = editor.snapshot(id), Set(left.pages.map(\.id)).isDisjoint(with: pages) else { return false }
        guard editor.document.id != id || editor.save() else {
            editor.undo()
            return false
        }
        return true
    }

    /// Moves a notebook to Recently Deleted. False when it is still in the Library.
    func trashed(_ id: UUID) -> Bool {
        trashNotebook(id)
        refresh()
        return !books.contains(id)
    }

    /// Whether the notebook has these pages on disk, read back rather than remembered.
    func holds(_ pages: [UUID], in id: UUID) async -> Bool {
        let written = package(id)
        PackageCache.shared.forget(written.root)
        return await Task.detached(priority: .userInitiated) { ScanFiling.arrived(pages, in: try? written.load()) }.value
    }

    /// Every notebook: those open as they are now, the rest read from disk away from the main thread.
    func allDocuments() async -> [DomainDocument] {
        let ids = books
        var open: [UUID: DomainDocument] = [:]
        for id in ids { if let doc = openDocument(id) ?? ownership.owner(of: id, besides: self)?.document { open[id] = doc } }
        let packages = ids.filter { open[$0] == nil }.map { ($0, package($0)) }
        let read = await Task.detached(priority: .userInitiated) { () -> [UUID: DomainDocument] in
            var result: [UUID: DomainDocument] = [:]
            for (id, package) in packages { result[id] = try? package.load() }
            return result
        }.value
        return ids.compactMap { open[$0] ?? read[$0] }
    }

    /// Every notebook's title, space and page dates, without its artwork: those open as they are
    /// now, the rest read from disk away from the main thread. One that can't be read is left out.
    func notebookSummaries() async -> [NotebookSummary] {
        let ids = books
        var open: [UUID: NotebookSummary] = [:]
        for id in ids {
            if let doc = openDocument(id) ?? ownership.owner(of: id, besides: self)?.document { open[id] = NotebookSummary(doc) }
        }
        let packages = ids.filter { open[$0] == nil }.map { ($0, package($0)) }
        let read = await Task.detached(priority: .userInitiated) { () -> [UUID: NotebookSummary] in
            var result: [UUID: NotebookSummary] = [:]
            for (id, package) in packages { result[id] = try? package.summary() }
            return result
        }.value
        return ids.compactMap { open[$0] ?? read[$0] }
    }

    struct TemplateUpdateResult {
        var notebooks = 0, pages = 0, failed = 0
        /// Safety copies of the notebooks changed on disk, to put them back.
        var copies: URL?
        /// Whether the open notebook changed, in one undo step.
        var openChanged = false
    }

    /// Brings pages made from a template up to date in every notebook (E8, E10). The open notebook
    /// changes in one undo step and one edited in another window changes there. The rest are read
    /// and saved away from the main thread, each copied first so the whole change can be put back.
    func updateEverywhere(_ template: PageTemplate, progress: @escaping (Int, Int) -> Void) async -> TemplateUpdateResult {
        await changePagesEverywhere(progress: progress) { document in
            let title = document.title
            return TemplateUpdate.changedPages(template, in: document) { TemplateClock.context(pageNumber: $0, notebook: title) }
        }
    }

    /// Changes pages in every notebook, or only in `notebooks`: `change` returns a notebook's
    /// changed pages. The open notebook changes in one undo step and one edited in another window
    /// changes there. The rest are read and saved away from the main thread, each copied first
    /// so the whole change can be put back (E8, E10, KAN-114).
    func changePagesEverywhere(in notebooks: Set<UUID>? = nil, progress: @escaping (Int, Int) -> Void = { _, _ in },
                               _ change: @escaping @Sendable (DomainDocument) -> [DomainPage]) async -> TemplateUpdateResult {
        var result = TemplateUpdateResult()
        refresh()
        var onDisk: [UUID] = []
        for id in books where notebooks?.contains(id) ?? true {
            if id == document.id {
                let changed = change(document)
                if !changed.isEmpty {
                    execute(changed.map { .replacePage($0) }); result.notebooks += 1; result.pages += changed.count
                    result.openChanged = true
                }
            } else if let other = ownership.owner(of: id, besides: self) {
                let changed = change(other.document)
                if !changed.isEmpty { other.execute(changed.map { .replacePage($0) }); result.notebooks += 1; result.pages += changed.count }
            } else if var cached = sessions[id] {
                let changed = change(cached.document)
                guard !changed.isEmpty else { continue }
                do {
                    try cached.execute(changed.map { .replacePage($0) })
                    try package(id).save(cached.document)
                    sessions[id] = cached
                    result.notebooks += 1; result.pages += changed.count
                } catch { result.failed += 1 }
            } else {
                onDisk.append(id)
            }
        }
        let root = self.root
        let total = onDisk.count
        let report = progress
        let background = await Task.detached(priority: .userInitiated) { () -> TemplateUpdateResult in
            var out = TemplateUpdateResult()
            let copies = NotebookSafetyCopies(notebooks: root)
            for (index, id) in onDisk.enumerated() {
                let package = DomainPackage(root: root.appendingPathComponent(id.uuidString + ".grimoire"))
                do {
                    let stored = try package.load()
                    let changed = change(stored)
                    if !changed.isEmpty {
                        if out.copies == nil { out.copies = try copies.begin() }
                        if let folder = out.copies { try copies.copy(id, into: folder) }
                        try package.save(TemplateUpdate.updated(stored, with: changed))
                        out.notebooks += 1; out.pages += changed.count
                    }
                } catch { out.failed += 1 }
                let done = index + 1
                await MainActor.run { report(done, total) }
            }
            copies.prune()
            return out
        }.value
        result.notebooks += background.notebooks
        result.pages += background.pages
        result.failed += background.failed
        result.copies = background.copies
        return result
    }

    /// Puts back notebooks from a run's safety copies, except ones open here or in another window.
    func restoreSafetyCopies(_ folder: URL) -> Int {
        let open = Set(books.filter { $0 == document.id || sessions[$0] != nil || ownership.owner(of: $0, besides: self) != nil })
        do {
            let copies = NotebookSafetyCopies(notebooks: root)
            let count = try copies.restore(from: folder, skipping: open)
            for id in copies.notebooks(in: folder) { PackageCache.shared.forget(package(id).root) }
            return count
        } catch {
            status = "The notebooks could not be put back. \(error.localizedDescription)"
            return 0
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
    /// Imports a PDF as a notebook. Returns the number of the first unreadable page when the
    /// import stopped there, so the caller can offer to import the other pages.
    @discardableResult func importPDF(_ data:Data,title:String,skipUnreadable:Bool=false)->Int? {
        let space=availableCapacity,operation=StorageGuard.Operation.importing(bytes:Int64(data.count))
        if let warning=StorageGuard.warning(available:space,for:operation){
            storageWarning=warning
            if StorageGuard.blocks(available:space,for:operation){status=warning;return nil}
        }
        do {
            let made=try PDFNotebook.make(data:data,title:title,skipUnreadable:skipUnreadable)
            if insert(made.document), let note=UnreadablePages.note(made.skipped) { status=note }
            return nil
        } catch PDFNotebook.ImportError.page(let page) where !skipUnreadable {
            status=PDFNotebook.ImportError.page(page).localizedDescription
            return page
        } catch {status=StorageGuard.failed("PDF import",error);if StorageGuard.isOutOfSpace(error){storageWarning=status};return nil}
    }
    func importData(_ data:Data){do{var doc:DomainDocument;if let envelope=try? JSONDecoder().decode(Envelope.self,from:data){_ = try envelope.decode();doc=try JSONDecoder().decode(LegacyNotebookPayload.self,from:envelope.payload).migrate()}else{doc=try JSONDecoder().decode(DomainDocument.self,from:data)};doc.assignImportedIdentity(UUID());doc.revision=0;doc.title += " (imported)";insert(doc)}catch{status="Import rejected: \(error.localizedDescription)"}}
}
