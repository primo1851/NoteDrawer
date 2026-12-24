import Foundation

private func scratch(_ name: String) -> URL {
    FileManager.default.temporaryDirectory.appendingPathComponent("grimoire-\(name)-\(UUID().uuidString)", isDirectory: true)
}

private func names(in folder: URL) -> [String] {
    ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).sorted()
}

/// A library with a notebook, a book, a template, a sigil and a correspondence table.
private struct SampleLibrary {
    let root = scratch("library")
    var notebooks: URL { root.appendingPathComponent("Notebooks", isDirectory: true) }
    var archives: URL { root.appendingPathComponent("Archives", isDirectory: true) }
    var brushes: URL { root.appendingPathComponent("Brushes", isDirectory: true) }
    var sources: AutomaticBackup.Sources { AutomaticBackup.Sources(notebooks: notebooks, archives: archives, brushes: brushes) }
    var notebook = DomainDocument(title: "Herbal")
    let book = ReflowBook(title: "Culpeper", source: .epub,
                          chapters: [BookChapter(title: "One", blocks: [BookBlock.paragraph("Mugwort")])])
    let template = PageTemplate(id: UUID(), name: "Moon page", collection: "Grimoire", from: DomainPage())
    let sigil = Sigil(name: "Waxing", samples: [[SigilPoint(0, 0), SigilPoint(50, 60), SigilPoint(100, 0)]], action: .shortcut("undo"))
    var table = CorrespondenceTable(id: UUID(), name: "Herbs", columns: ["Planet"])

    init() throws {
        table.entries = [CorrespondenceEntry(id: UUID(), name: "Mugwort", values: ["Planet": "Moon"])]
        try save(notebook)
        try BookLibrary(notebooks: notebooks).save(book, images: [:])
        try BookLibrary(notebooks: notebooks).saveIdentity(BookIdentity(sha256: "ab12", title: book.title), for: book.id)
        try TemplateLibrary(notebooks: notebooks).save(template)
        try SigilLibrary(notebooks: notebooks).save([sigil])
        try CorrespondenceLibrary(notebooks: notebooks).save([table])
    }

    func package(_ id: UUID) -> DomainPackage { DomainPackage(root: notebooks.appendingPathComponent(id.uuidString + ".grimoire")) }
    func save(_ document: DomainDocument) throws { try package(document.id).save(document) }
    func remove() { try? FileManager.default.removeItem(at: root) }
}

/// Templates, sigils, correspondences and what identifies a book travel with a backup, and a
/// restore adds them without replacing any.
func backupWholeLibraryTest() throws {
    let library = try SampleLibrary(), target = scratch("restored"), fm = FileManager.default
    defer { library.remove(); try? fm.removeItem(at: target) }
    let backup = library.root.appendingPathComponent("Backup")
    let contents = try PortableBackup.make(at: backup, notebooks: library.notebooks, archives: library.archives, brushes: library.brushes)
    precondition(contents.notebooks == [BackupContents.Item(id: library.notebook.id, title: "Herbal")])
    precondition(contents.books == [BackupContents.Item(id: library.book.id, title: "Culpeper")] && contents.leftOut.isEmpty)

    func restore(_ source: URL) throws -> String {
        try PortableBackup.restore(from: source, notebooks: target, archives: library.archives, brushes: library.brushes)
    }
    let report = try restore(backup)
    precondition(report.contains("0 failed") && !report.contains("missing"), report)
    precondition(TemplateLibrary(notebooks: target).load() == [library.template], "templates travel")
    precondition(SigilLibrary(notebooks: target).load() == [library.sigil], "sigils travel")
    precondition(CorrespondenceLibrary(notebooks: target).load() == [library.table], "tables travel, without starters nobody kept")
    precondition(BookLibrary(notebooks: target).book(withHash: "ab12") == library.book.id, "importing the same file again finds the book")

    // Restoring again, over edits made since: nothing is replaced or doubled.
    var edited = library.table; edited.name = "My herbs"
    let own = CorrespondenceTable(id: UUID(), name: "Stones", columns: [])
    try CorrespondenceLibrary(notebooks: target).save([edited, own])
    let again = try restore(backup)
    precondition(again.contains("0 failed"), again)
    precondition(CorrespondenceLibrary(notebooks: target).load() == [edited, own])
    precondition(SigilLibrary(notebooks: target).load().count == 1 && TemplateLibrary(notebooks: target).load().count == 1)

    // A file here that can't be read is left alone, and said.
    let damaged = Data("not json".utf8), sigils = SigilLibrary(notebooks: target).file
    try damaged.write(to: sigils)
    let refused = try restore(backup), kept = try Data(contentsOf: sigils)
    precondition(refused.contains("1 failed") && kept == damaged, refused)

    // A copy that only partly reached iCloud says what is missing.
    try fm.removeItem(at: backup.appendingPathComponent("Notebooks/\(library.notebook.id.uuidString).json"))
    let partial = try restore(backup)
    precondition(partial.contains("missing from this backup: Herbal"), partial)
    precondition(PortableBackup.notDownloaded(backup) == 0)
    try Data().write(to: backup.appendingPathComponent("Notebooks/.\(library.notebook.id.uuidString).json.icloud"))
    precondition(PortableBackup.notDownloaded(backup) == 1, "files still in iCloud are counted before a restore starts")
    print("PASS: KAN-59 a backup carries templates, sigils, correspondences and book identities, and a restore never replaces them")
}

/// One notebook that can't be read stops a backup made by hand, but not an automatic one.
func unreadableNotebookBackupTest() throws {
    let library = try SampleLibrary(), fm = FileManager.default
    defer { library.remove() }
    let bad = DomainDocument(title: "Torn")
    try library.save(bad)
    let package = library.package(bad.id)
    PackageCache.shared.forget(package.root)
    let pages = package.root.appendingPathComponent("page-files")
    for file in names(in: pages) { try Data("torn".utf8).write(to: pages.appendingPathComponent(file)) }

    let strict = library.root.appendingPathComponent("Strict"), lenient = library.root.appendingPathComponent("Lenient")
    var stopped = false
    do { try PortableBackup.make(at: strict, notebooks: library.notebooks, archives: library.archives, brushes: library.brushes) } catch { stopped = true }
    precondition(stopped && !fm.fileExists(atPath: strict.path))
    let contents = try PortableBackup.make(at: lenient, notebooks: library.notebooks, archives: library.archives,
                                           brushes: library.brushes, leavingOutUnreadable: true)
    precondition(contents.notebooks.map(\.title) == ["Herbal"] && contents.leftOut.count == 1, "\(contents)")
    precondition(names(in: lenient.appendingPathComponent("Notebooks")) == ["\(library.notebook.id.uuidString).json"])
    print("PASS: KAN-59 an automatic backup leaves out a notebook it can't read, and names it")
}

/// When a copy is due, and how it waits after one that failed.
func automaticBackupDueTest() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }
    func copy(_ date: Date) -> AutomaticBackup.Copy { AutomaticBackup.Copy(name: AutomaticBackup.name(for: date, calendar: calendar), made: date) }
    var plan = AutomaticBackup(bookmark: Data([1]), folder: "Backups")
    func due(_ now: Date) -> Bool { plan.isDue(now: now, calendar: calendar) }

    precondition(due(at(21, 9)), "the first copy is made straight away")
    plan.copies = [copy(at(21, 23, 50))]
    precondition(!due(at(21, 23, 59)) && due(at(22, 0, 10)), "daily means once each calendar day")
    plan.rate = .weekly
    precondition(!due(at(27, 23)) && due(at(28, 1)))
    precondition(due(at(3, 9)), "a clock set back does not stop backups for good")
    plan.rate = .daily; plan.on = false
    precondition(!due(at(29, 9)))
    plan.on = true

    // A copy that failed, or that the app did not live to finish, is not tried again at once.
    plan.begin(now: at(23, 9))
    precondition(plan.problem != nil && !due(at(23, 14, 59)) && due(at(23, 15)))
    precondition(due(at(22, 9)), "an attempt dated in the future is ignored")
    plan.finish(AutomaticBackup.Outcome(copy: copy(at(23, 15))))
    precondition(plan.problem == nil && !due(at(23, 23)) && due(at(24, 0, 5)), "a finished copy clears the problem")

    precondition(AutomaticBackup.name(for: at(5, 7, 3), calendar: calendar) == "Grimoire Backup 2026-12-05 at 07.03")
    precondition(plan.statusText(now: at(25, 8), calendar: calendar) == "Last copy made 2 days ago")
    precondition(AutomaticBackup(bookmark: Data(), folder: "").statusText(now: at(25, 8), calendar: calendar) == "No copy made yet")
    print("PASS: KAN-59 automatic backups are due once a day or week, and wait after a failure")
}

/// Copies arrive complete, and only the app's own older ones are removed, after the new one is in place.
func automaticBackupRotationTest() throws {
    var library = try SampleLibrary()
    let folder = scratch("folder"), stage = scratch("stage"), fm = FileManager.default
    defer { library.remove(); try? fm.removeItem(at: folder); try? fm.removeItem(at: stage) }
    try fm.createDirectory(at: folder, withIntermediateDirectories: true)
    // The owner's own files, one of them a backup saved by hand with a similar name.
    try fm.createDirectory(at: folder.appendingPathComponent("Grimoire Backup 2020-01-01 at 10.00"), withIntermediateDirectories: true)
    try Data([1]).write(to: folder.appendingPathComponent("Letters.txt"))
    let theirs = names(in: folder)

    var plan = AutomaticBackup(bookmark: Data(), folder: "Backups")
    let start = Date(timeIntervalSince1970: 1_797_336_000)
    @discardableResult func run(_ day: Double) throws -> AutomaticBackup.Outcome {
        plan.begin(now: start.addingTimeInterval(day * 86_400))
        let outcome = try plan.makeCopy(in: folder, stage: stage, from: library.sources, now: start.addingTimeInterval(day * 86_400))
        plan.finish(outcome)
        precondition(!fm.fileExists(atPath: stage.path), "nothing is left in the temporary folder")
        return outcome
    }
    func mine() -> [String] { names(in: folder).filter { !theirs.contains($0) } }

    // Left behind by a run that was cut off.
    try fm.createDirectory(at: stage, withIntermediateDirectories: true)
    try Data([9]).write(to: stage.appendingPathComponent("old"))
    try run(0); try run(0)
    precondition(mine().count == 2 && Set(plan.copies.map(\.name)) == Set(mine()), "two copies in one minute get different names")
    for name in mine() {
        precondition(fm.fileExists(atPath: folder.appendingPathComponent("\(name)/format.txt").path))
        precondition(!fm.fileExists(atPath: folder.appendingPathComponent("\(name)/old").path))
    }
    precondition(plan.copies.allSatisfy { $0.complete && $0.bytes > 0 })
    library.notebook.title = "Herbal II"; library.notebook.revision += 1
    try library.save(library.notebook)
    try run(1); try run(2)
    precondition(mine() == plan.copies.map(\.name).sorted() && plan.copies.count == 2, "only the newest two are kept")
    precondition(theirs.allSatisfy { fm.fileExists(atPath: folder.appendingPathComponent($0).path) }, "nothing else in the folder is touched")

    // A copy restores like any other backup.
    let back = scratch("back")
    defer { try? fm.removeItem(at: back) }
    let report = try PortableBackup.restore(from: folder.appendingPathComponent(plan.copies[1].name), notebooks: back,
                                            archives: library.archives, brushes: library.brushes)
    precondition(report.contains("0 failed"), report)
    let restored = try DomainPackage(root: back.appendingPathComponent(library.notebook.id.uuidString + ".grimoire")).load()
    precondition(restored.title == "Herbal II")

    // Once a notebook can't be read, the last complete copy may be its only good one, so it stays.
    let whole = plan.copies[1].name, package = library.package(library.notebook.id)
    PackageCache.shared.forget(package.root)
    try Data("torn".utf8).write(to: package.root.appendingPathComponent("manifest.json"))
    for day in 3...6 {
        let outcome = try run(Double(day))
        precondition(outcome.leftOut.count == 1)
    }
    precondition(plan.copies.count == 3 && plan.copies[0].name == whole && plan.copies[0].complete, "\(plan.copies)")
    precondition(mine() == plan.copies.map(\.name).sorted() && plan.leftOut.count == 1)

    // A folder that is gone, or can't take the copy, changes nothing and removes nothing.
    let before = plan.copies
    var failed = false
    do { _ = try plan.makeCopy(in: folder.appendingPathComponent("Gone"), stage: stage, from: library.sources, now: start) } catch {
        failed = (error as? AutomaticBackup.Failure) == .folderMissing
    }
    precondition(failed)
    struct Refused: Error {}
    var refused = false
    do {
        _ = try plan.makeCopy(in: folder, stage: stage, from: library.sources, now: start.addingTimeInterval(9 * 86_400)) { _, _ in throw Refused() }
    } catch is Refused { refused = true }
    precondition(refused && mine() == before.map(\.name).sorted() && !fm.fileExists(atPath: stage.path))

    // A name that isn't one of the app's own is never removed, whatever the stored list says.
    var forged = AutomaticBackup(bookmark: Data(), folder: "Backups")
    forged.copies = ["Letters.txt", "../\(folder.lastPathComponent)", "Grimoire Backup ../Letters.txt"].map { AutomaticBackup.Copy(name: $0, made: start) }
    let safe = try forged.makeCopy(in: folder, stage: stage, from: library.sources, now: start.addingTimeInterval(20 * 86_400))
    precondition(safe.removed.isEmpty && fm.fileExists(atPath: folder.appendingPathComponent("Letters.txt").path))
    print("PASS: KAN-59 automatic copies arrive whole, keep the last complete one and never remove anything else")
}

/// The plan stays on this iPad, and choosing the same folder again keeps its copies in turn.
func automaticBackupPlanTest() throws {
    let suite = "grimoire.automatic-backup-test." + UUID().uuidString, defaults = UserDefaults(suiteName: suite)!
    let library = try SampleLibrary()
    defer { defaults.removePersistentDomain(forName: suite); library.remove() }
    precondition(AutomaticBackup.load(from: defaults) == nil)
    var plan = AutomaticBackup(bookmark: Data([1, 2]), folder: "Backups")
    plan.kept = 5; plan.rate = .weekly
    plan.copies = ["Grimoire Backup A", "Grimoire Backup B"].map { AutomaticBackup.Copy(name: $0, made: Date(timeIntervalSince1970: 1_797_336_000)) }
    plan.problem = "Can't be found"
    try plan.save(in: defaults)
    precondition(AutomaticBackup.load(from: defaults) == plan)

    // The folder belongs to this iPad: another one restoring this backup must not take it over.
    defaults.set("Sepia", forKey: "grimoire.appearance")
    let backup = library.root.appendingPathComponent("Backup")
    try PortableBackup.make(at: backup, notebooks: library.notebooks, archives: library.archives, brushes: library.brushes, preferences: defaults)
    let stored = try PropertyListSerialization.propertyList(from: Data(contentsOf: backup.appendingPathComponent("Preferences.plist")), options: [], format: nil) as! [String: Any]
    precondition(stored["grimoire.appearance"] as? String == "Sepia" && stored[AutomaticBackup.storageKey] == nil)

    let moved = plan.moved(to: Data([3]), folder: "Backups") { $0 == "Grimoire Backup B" }
    precondition(moved.copies.map(\.name) == ["Grimoire Backup B"] && moved.kept == 5 && moved.rate == .weekly)
    precondition(moved.problem == nil && moved.on && moved.id != plan.id && moved.bookmark == Data([3]))
    defaults.set(Data("{}".utf8), forKey: AutomaticBackup.storageKey)
    precondition(AutomaticBackup.load(from: defaults) == nil, "a plan that can't be read is off")
    print("PASS: KAN-59 the automatic backup plan is stored on this iPad only")
}

func automaticBackupTests() throws {
    try backupWholeLibraryTest()
    try unreadableNotebookBackupTest()
    try automaticBackupDueTest()
    try automaticBackupRotationTest()
    try automaticBackupPlanTest()
}
