import PhotosUI
import SwiftUI
import VisionKit

/// Opens Scan paper pages.
struct ScanRequest: Identifiable {
    let id = UUID()
    /// The page the scans go after; nil over Home or the Library.
    let open: PageAddress?
}

/// What Add did.
struct ScanOutcome {
    struct Added {
        var notebook: UUID
        var title: String
        var pages: [UUID]
        /// Made for these pages, so Undo takes the notebook away too.
        var created: Bool
        /// The waiting pages these came from, which Undo puts back.
        var items: Set<UUID> = []
    }

    /// The page that was open, or nil from the Library.
    var open: PageAddress?
    var added: [Added] = []
    var items: Set<UUID> { added.reduce(into: []) { $0.formUnion($1.items) } }

    var message: String {
        ScanFiling.message(added.map { (notebook: $0.notebook == open?.notebookID ? nil : $0.title, pages: $0.pages.count) })
    }
}

/// The scanned pages that wait to be added (ADR 015). There is one list for the whole app, so two
/// windows never keep two. Every change is saved as it happens.
@MainActor final class ScanSession: ObservableObject {
    static let shared = ScanSession()

    /// Where new pages go, and the paper they were written on.
    struct Setup {
        var destination: ScanDestination?
        var paper: ScanPaper
    }

    private struct Full: Error {}

    @Published private(set) var batch = ScanBatch()
    /// What is happening now, such as "Preparing page 2 of 4…"; nil when nothing is.
    @Published private(set) var working: String?
    /// Pages are going into notebooks, so nothing on the screen may change.
    @Published private(set) var adding = false
    /// What could not come in or go out, and why.
    @Published var notices: [String] = []
    private(set) var tray: ScanTray?
    private var task: Task<Void, Never>?

    /// Reads the pages that wait. Only the first call does anything.
    func attach(notebooks: URL) {
        guard tray == nil else { return }
        let tray = ScanTray(notebooks: notebooks)
        self.tray = tray
        batch = tray.load()
        // Nothing is left to undo from the last time the app was open.
        change { $0.added = [] }
        tray.clean()
    }

    func change(_ edit: (inout ScanBatch) -> Void) {
        var next = batch
        edit(&next)
        guard next != batch else { return }
        batch = next
        do { try tray?.save(next) } catch { say(StorageGuard.failed("Keeping these pages", error)) }
    }

    private func say(_ notice: String) {
        if !notices.contains(notice) { notices.append(notice) }
    }

    // MARK: Coming in

    func take(_ scan: VNDocumentCameraScan, _ setup: Setup) {
        bringIn { session, tray in
            // The camera's pages are nowhere else, so one that can't be read doesn't stop the others,
            // and all of them come in, even past the most that can wait.
            for index in 0..<scan.pageCount {
                try await session.leavingOut("Page \(index + 1) of the scan", fromCamera: true) {
                    try session.receive(try await ScanIntake.camera(scan.imageOfPage(at: index), tray: tray), setup, fromCamera: true)
                }
            }
        }
    }

    func take(_ photos: [PhotosPickerItem], _ setup: Setup) {
        bringIn { session, tray in
            for (index, photo) in photos.enumerated() {
                try await session.leavingOut("Photo \(index + 1)") {
                    guard let data = try await photo.loadTransferable(type: Data.self) else { throw ScanIntake.Failure.picture }
                    try session.receive(try await ScanIntake.photo(data, tray: tray), setup)
                }
            }
        }
    }

    func take(_ files: [URL], _ setup: Setup) {
        bringIn { session, tray in
            for url in files {
                let name = "“" + url.lastPathComponent + "”"
                try await session.leavingOut(name) {
                    let file = try await ScanIntake.file(url)
                    guard file.isPDF else {
                        try session.receive(try await ScanIntake.photo(file.data, tray: tray), setup)
                        return
                    }
                    let skipped = try await ScanIntake.pdf(file.data, tray: tray) { try session.receive($0, setup) }
                    if let note = UnreadablePages.note(skipped) { session.say(name + ": " + note) }
                }
            }
        }
    }

    /// Stops bringing pages in. Those already in stay.
    func stop() { task?.cancel() }

    private func bringIn(_ work: @escaping @MainActor (ScanSession, ScanTray) async throws -> Void) {
        guard working == nil, let tray else { return }
        notices = []
        working = "Bringing pages in…"
        change { $0.added = [] }
        let before = batch.items.count
        task = Task {
            do {
                try await work(self, tray)
            } catch is CancellationError {
            } catch is Full {
                say(ScanBatch.fullNote)
            } catch {
                say(StorageGuard.failed("Bringing pages in", error))
            }
            working = nil
            task = nil
            // Said before Add, as for a PDF import. Add itself stops only when they can't fit.
            if let warning = StorageGuard.warning(available: WorkspaceModel.availableCapacity(at: tray.folder), for: room(for: batch.items, in: tray)) {
                say(warning)
            }
            let count = batch.items.count - before
            if count > 0 { UIAccessibility.post(notification: .announcement, argument: count == 1 ? "1 page came in" : "\(count) pages came in") }
        }
    }

    /// A photo or file that can't be used is named and left out, and the others go on. Stopping, the
    /// hundredth page and a full iPad end it for all of them.
    private func leavingOut(_ name: String, fromCamera: Bool = false, _ work: @MainActor () async throws -> Void) async throws {
        try Task.checkCancellation()
        guard batch.takesMore(fromCamera: fromCamera) else { throw Full() }
        do {
            try await work()
        } catch {
            if error is CancellationError || error is Full || StorageGuard.isOutOfSpace(error) { throw error }
            say(name + " was left out. " + error.localizedDescription)
        }
    }

    private func receive(_ item: ScanItem, _ setup: Setup, fromCamera: Bool = false) throws {
        guard batch.takesMore(fromCamera: fromCamera) else {
            // It is in no list yet, so nothing else would delete its pictures.
            for file in [item.version.file, item.whole?.file].compactMap({ $0 }) {
                if let tray { try? FileManager.default.removeItem(at: tray.url(file)) }
            }
            throw Full()
        }
        var item = item
        if item.kind == .picture { item.paper = setup.paper }
        // From the Library a notebook is asked for once: later pages follow the ones before them.
        item.destination = setup.destination ?? batch.items.last?.destination
        change { $0.items.append(item) }
        working = "Bringing page \(batch.items.count) in…"
    }

    // MARK: Going into notebooks

    /// Adds every waiting page to its notebook. A page leaves the list only when the notebook that
    /// received it is on disk, so whatever fails is still here, with the reason in `notices`.
    func add(to model: WorkspaceModel, after open: PageAddress?) async -> ScanOutcome {
        var outcome = ScanOutcome(open: open)
        guard working == nil, let tray else { return outcome }
        notices = []
        release(missingFrom: model)
        change { $0.added = [] }
        guard let groups = ScanFiling.groups(batch.items), !groups.isEmpty else { return outcome }
        let need = room(for: batch.items, in: tray)
        if StorageGuard.blocks(available: model.availableCapacity, for: need) {
            say(StorageGuard.warning(available: model.availableCapacity, for: need) ?? "There isn't enough free space on this iPad.")
            return outcome
        }
        adding = true
        working = "Adding pages…"
        defer { adding = false; working = nil }
        let waiting = batch.items
        var tooLong: Set<UUID> = [], unreadable: Set<UUID> = [], done = 0
        for group in groups {
            var pages: [DomainPage] = [], ready: Set<UUID> = []
            for id in group.items {
                guard let item = waiting.first(where: { $0.id == id }) else { continue }
                done += 1
                working = "Preparing page \(done) of \(waiting.count)…"
                do {
                    var page = try ScanFiling.page(pdf: try await ScanIntake.background(item, tray: tray), item: item)
                    page.created = Date()
                    pages.append(page)
                    ready.insert(id)
                } catch DomainError.invalid {
                    tooLong.insert(id)
                } catch {
                    unreadable.insert(id)
                }
            }
            guard let first = waiting.first(where: { ready.contains($0.id) }),
                  var added = await file(pages, to: group.destination, format: first.paper.format, model: model, open: open) else { continue }
            change { $0.finish(ready) }
            added.items = ready
            outcome.added.append(added)
        }
        if !tooLong.isEmpty { say(ScanFiling.tooLong(batch.numbers(of: tooLong))) }
        if !unreadable.isEmpty { say(ScanFiling.pageList(batch.numbers(of: unreadable)) + " could not be read, so nothing was added for it.") }
        forget(outcome.items)
        return outcome
    }

    /// Pages meant for a notebook deleted meanwhile ask for another.
    func release(missingFrom model: WorkspaceModel) {
        model.refresh()
        change { $0.releaseMissing(existing: Set(model.books + [model.document.id])) }
    }

    private func file(_ pages: [DomainPage], to destination: ScanDestination, format: NotebookPageFormat?,
                      model: WorkspaceModel, open: PageAddress?) async -> ScanOutcome.Added? {
        let ids = pages.map(\.id)
        switch destination {
        case .new(let name):
            guard let made = model.newNotebook(titled: name, pages: pages, format: format) else {
                say("“\(name)” couldn't be made, so its pages are still here.")
                return nil
            }
            guard await model.holds(ids, in: made) else {
                model.trashNotebook(made)
                say("“\(name)” couldn't be saved, so its pages are still here.")
                return nil
            }
            return ScanOutcome.Added(notebook: made, title: model.title(made), pages: ids, created: true)
        case .notebook(let id):
            let title = model.title(id)
            if id == model.document.id, model.following {
                say("“\(title)” is open in another window. Add these pages there, or close that window.")
                return nil
            }
            guard let document = model.snapshot(id) else {
                say("“\(title)” couldn't be opened, so its pages are still here.")
                return nil
            }
            let after = open?.notebookID == id ? open?.pageID : nil
            guard await model.file(ScanFiling.commands(pages, in: document, after: after), pages: ids, in: id) else {
                say("“\(title)” couldn't be saved, so its pages are still here.")
                return nil
            }
            return ScanOutcome.Added(notebook: id, title: title, pages: ids, created: false)
        }
    }

    /// The space these pages need in their notebooks.
    private func room(for items: [ScanItem], in tray: ScanTray) -> StorageGuard.Operation {
        .importing(bytes: Set(items.map(\.source.file)).reduce(0) { total, file in
            total + Int64((try? tray.url(file).resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        })
    }

    // MARK: Undo

    /// Takes the pages out of their notebooks again, to wait here. Those that couldn't be taken out don't
    /// wait too, or they would go in twice. Returns what to tell the person when any stayed, and why.
    func undo(_ outcome: ScanOutcome, model: WorkspaceModel) -> String? {
        guard working == nil, holds(outcome.items) else { return "More pages came in since, so these stay in their notebooks." }
        var back: Set<UUID> = [], stayed: [String] = []
        for entry in outcome.added {
            if entry.created ? model.trashed(entry.notebook) : model.takeOut(entry.pages, of: entry.notebook) {
                back.formUnion(entry.items)
            } else {
                stayed.append(entry.title)
            }
        }
        change { $0.putBack(back) }
        return stayed.isEmpty ? nil : ScanFiling.stayed(stayed)
    }

    private func holds(_ items: Set<UUID>) -> Bool { !items.isEmpty && Set(batch.added.map(\.id)) == items }

    /// The message with Undo is gone in seconds. After that the pictures would only take up space.
    private func forget(_ items: Set<UUID>) {
        guard !items.isEmpty else { return }
        Task {
            try? await Task.sleep(for: .seconds(30))
            if working == nil, holds(items) { change { $0.added = [] } }
        }
    }

    /// Simulator tests only: "-grimoire.uitest.scans YES" puts three drawn A5 pages on the screen.
    func seedTestPagesIfAsked(notebooks: URL) {
        #if targetEnvironment(simulator)
        guard UserDefaults.standard.bool(forKey: "grimoire.uitest.scans"), tray == nil else { return }
        attach(notebooks: notebooks)
        guard let tray else { return }
        let size = CGSize(width: 874, height: 1240)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let items = (1...3).compactMap { number -> ScanItem? in
            let picture = UIGraphicsImageRenderer(size: size, format: format).image { context in
                UIColor.white.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                ("Paper page \(number)" as NSString).draw(at: CGPoint(x: 120, y: 120), withAttributes: [.font: UIFont.systemFont(ofSize: 60)])
            }
            guard let data = picture.jpegData(compressionQuality: 0.9), let file = try? tray.store(data, ext: "jpg") else { return nil }
            return ScanItem(version: .init(file: file, width: size.width, height: size.height))
        }
        change { $0.items = items }
        #endif
    }
}
