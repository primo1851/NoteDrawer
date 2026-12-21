import Foundation

/// Home shows the backup line only when a backup is due and there is something to lose.
func homeBackupTest() {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    let now = Date(timeIntervalSince1970: 1_797_336_000), day = 86_400.0
    func line(_ last: Date?, notebooks: Int, pages: Int) -> String? {
        BackupReminder.homeText(last: last, now: now, notebooks: notebooks, pages: pages, calendar: calendar)
    }
    precondition(line(nil, notebooks: 1, pages: 1) == nil, "a new library is not asked on its first day")
    precondition(line(nil, notebooks: 0, pages: 0) == nil)
    precondition(line(nil, notebooks: 1, pages: 2) == "Not backed up yet")
    precondition(line(nil, notebooks: 2, pages: 1) == "Not backed up yet")
    precondition(line(now.addingTimeInterval(-13 * day), notebooks: 9, pages: 40) == nil)
    precondition(line(now.addingTimeInterval(-14 * day), notebooks: 9, pages: 40) == "Backed up 14 days ago")
    precondition(line(now.addingTimeInterval(-30 * day), notebooks: 1, pages: 1) == "Backed up 30 days ago",
                 "a library that was backed up once is always worth backing up again")
    print("PASS: Home shows the backup line only when it is due and there is something to lose")
}

/// The calendar finds the pages made each day in every notebook, reading only page outlines.
func calendarNotebooksTest() {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("grimoire-calendar-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    func at(_ day: Int, _ hour: Int) -> Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))! }

    var diary = DomainDocument(title: "Diary")
    diary.pages = [DomainPage(), DomainPage(), DomainPage()]
    diary.pages[0].name = "Full moon"; diary.pages[0].created = at(24, 21)
    diary.pages[1].name = "Page"; diary.pages[1].created = at(24, 9)
    diary.pages[2].name = "Undated"; diary.pages[2].created = nil
    var work = DomainDocument(title: "Work")
    work.pages = [DomainPage(), DomainPage()]
    work.pages[0].name = ""; work.pages[0].created = at(24, 12)
    work.pages[1].name = "Plan"; work.pages[1].created = at(24, 12)

    // From a saved notebook and from an open one, the same pages with the same names.
    let package = DomainPackage(root: root.appendingPathComponent(work.id.uuidString + ".grimoire"))
    try! package.save(work)
    PackageCache.shared.forget(package.root)
    let saved = try! package.summary()
    precondition(saved.dated == NotebookSummary(work).dated && saved == NotebookSummary(work), "read from disk")
    precondition(saved.dated.map(\.title) == ["Page 1", "Plan"], "an unnamed page goes by its number")
    let open = NotebookSummary(diary)
    precondition(open.dated.map(\.title) == ["Full moon", "Page 2"], "undated pages belong to no day")

    let month = MoonCalendar.month(containing: at(3, 0), hemisphere: .northern, calendar: calendar, pages: open.dated + saved.dated)
    let day = month.first { $0.day == at(24, 0) }!
    precondition(day.pages.count == 4 && month.reduce(0) { $0 + $1.pages.count } == 4)

    // The open notebook leads, then the rest by title; each notebook's pages in the order made.
    let shelves = MoonCalendar.notebooks(day.pages, open: work.id)
    precondition(shelves.map(\.title) == ["Work", "Diary"])
    precondition(shelves[0].pages.map(\.title) == ["Page 1", "Plan"], "made at the same moment: page order")
    precondition(shelves[1].pages.map(\.title) == ["Page 2", "Full moon"])
    precondition(shelves[1].pages[0].address == PageAddress(notebookID: diary.id, pageID: diary.pages[1].id))
    precondition(MoonCalendar.notebooks(day.pages, open: UUID()).map(\.title) == ["Diary", "Work"])
    precondition(MoonCalendar.notebooks([], open: work.id).isEmpty)
    print("PASS: the calendar finds each day's pages in every notebook")
}

/// Search counts the pages whose handwriting it cannot see: never read, or changed since.
func unreadHandwritingTest() {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("grimoire-unread-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: root) }
    func ink(_ strokes: Int) -> DomainLayer {
        var layer = DomainLayer.vectorInk()
        let stroke = VectorInkStroke(samples: [VectorInkSample(x: 1, y: 1, radius: 1), VectorInkSample(x: 9, y: 9, radius: 1)], rgba: [0, 0, 0, 1])
        layer.payload = try! JSONEncoder().encode(VectorInkArtwork(strokes: (0..<strokes).map { _ in var s = stroke; s.id = UUID(); return s }))
        return layer
    }
    func page(_ name: String, _ layers: [DomainLayer]) -> DomainPage { var p = DomainPage(); p.name = name; p.layers = layers; return p }
    var hidden = ink(2); hidden.visible = false
    var typed = DomainLayer(name: "Text", kind: .text); typed.payload = Data("Typed".utf8)
    var group = DomainLayer(name: "Group", kind: .group); group.children = [ink(1)]
    precondition(page("written", [ink(3)]).hasRecognizableArtwork)
    precondition(page("in a group", [group]).hasRecognizableArtwork)
    precondition(!page("blank", []).hasRecognizableArtwork && !page("typed", [typed]).hasRecognizableArtwork)
    precondition(!page("hidden", [hidden]).hasRecognizableArtwork)
    precondition(!page("erased", [ink(0)]).hasRecognizableArtwork, "a layer whose ink was all erased")
    group.visible = false
    precondition(!page("hidden group", [group]).hasRecognizableArtwork)

    var open = DomainDocument(title: "Open")
    open.pages = [page("new", [ink(2)]), page("typed", [typed]), page("read", [ink(1)])]
    var closed = DomainDocument(title: "Closed")
    closed.pages = [page("changed since", [ink(1)]), page("read, no words", [ink(1)]), page("blank", [])]
    let packages = [open, closed].map { DomainPackage(root: root.appendingPathComponent($0.id.uuidString + ".grimoire")) }
    try! packages[1].save(closed)
    func record(_ fingerprint: String, _ text: String) -> RecognitionRecord { RecognitionRecord(fingerprint: fingerprint, text: text, language: "English") }
    try! packages[0].recognitionStore.save(record("f", "moon"), page: open.pages[2].id)
    try! packages[1].recognitionStore.save(record("old", "sun"), page: closed.pages[0].id)
    // A drawing with no words in it was still read, so it is not counted again.
    try! packages[1].recognitionStore.save(record("f", ""), page: closed.pages[1].id)

    let built = UnifiedCorpus.build(notebooks: root, current: open, others: [closed.id]) { _ in "f" }
    precondition(built.unread == [PageAddress(notebookID: open.id, pageID: open.pages[0].id),
                                  PageAddress(notebookID: closed.id, pageID: closed.pages[0].id)])

    precondition(UnreadHandwriting.text(0) == nil)
    precondition(UnreadHandwriting.text(1) == "1 page of handwriting hasn't been read yet, so search can't find its words.")
    precondition(UnreadHandwriting.text(14) == "14 pages of handwriting haven't been read yet, so search can't find their words.")
    precondition(UnreadHandwriting.outcome(read: 14, failed: 0, stopped: false) == "Read 14 pages. Search now covers them.")
    precondition(UnreadHandwriting.outcome(read: 1, failed: 0, stopped: false) == "Read 1 page. Search now covers it.")
    precondition(UnreadHandwriting.outcome(read: 12, failed: 2, stopped: false) == "Read 12 pages. 2 could not be read.")
    precondition(UnreadHandwriting.outcome(read: 0, failed: 2, stopped: false) == "2 pages could not be read.")
    precondition(UnreadHandwriting.outcome(read: 3, failed: 0, stopped: true) == "Stopped after 3 pages. What was read is kept.")
    precondition(UnreadHandwriting.outcome(read: 0, failed: 0, stopped: true) == "Stopped.")
    precondition(UnreadHandwriting.outcome(read: 0, failed: 0, stopped: false) == "Everything has been read.")
    print("PASS: search counts the handwriting it has not read")
}
