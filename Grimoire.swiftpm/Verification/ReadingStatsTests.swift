import Foundation

private var utc: Calendar {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "UTC")!
    return c
}

private func moment(_ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
    utc.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}

private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.001 }

func readingRecorderTest() {
    let book = UUID(), start = moment(1)
    func recorder() -> ReadingRecorder { ReadingRecorder(book: book, title: "Herbal", at: 1000, time: start, charactersPerMinute: 1000) }

    // Two pages of 1,500 characters, 90 seconds each, then a minute on the third.
    var reading = recorder()
    reading.moved(to: 2500, at: start + 90)
    reading.moved(to: 4000, at: start + 180)
    var session = reading.session(at: start + 240)
    precondition(session.bookID == book && session.title == "Herbal" && session.start == start && session.end == start + 240)
    precondition(session.turns == 2 && close(session.seconds, 240) && session.ranges == [ReadingRange(from: 1000, to: 4000)])
    precondition(session.characters == 3000 && session.counts)

    // Asking for the session changes nothing: the same minute is not counted twice.
    reading.moved(to: 5500, at: start + 270)
    session = reading.session(at: start + 270)
    precondition(close(session.seconds, 270) && session.turns == 3 && session.characters == 4500)

    // A session needs 10 seconds and a page turn.
    precondition(!recorder().session(at: start + 300).counts)
    var short = recorder()
    short.moved(to: 1100, at: start + 6)
    precondition(!short.session(at: start + 9).counts && short.session(at: start + 11).counts)

    // Flipping through is no reading: the time counts, the pages do not.
    var flipping = recorder()
    for i in 1...10 { flipping.moved(to: 1000 + i * 1500, at: start + Double(i) * 2) }
    session = flipping.session(at: start + 20)
    precondition(session.turns == 10 && session.characters == 0 && close(session.seconds, 20))

    // Turning back is a turn, and what is read again counts again.
    var back = recorder()
    back.moved(to: 2500, at: start + 90)
    back.moved(to: 1000, at: start + 100)
    back.moved(to: 2500, at: start + 190)
    session = back.session(at: start + 190)
    precondition(session.turns == 3 && session.characters == 3000 && close(session.seconds, 190))

    // A jump is not reading, near or far; the time before it is.
    var jumping = recorder()
    jumping.jumped(to: 2000, at: start + 30)
    jumping.moved(to: 90_000, at: start + 60)
    session = jumping.session(at: start + 60)
    precondition(session.turns == 0 && session.characters == 0 && close(session.seconds, 60))
    // Showing the place again after a jump is no turn.
    jumping.moved(to: 90_000, at: start + 65)
    precondition(jumping.session(at: start + 65).turns == 0 && close(jumping.session(at: start + 65).seconds, 65))

    // An iPad left open: a page counts for twice the time it needs, at least two minutes and at most ten.
    var left = recorder()
    left.moved(to: 1500, at: start + 3600)
    precondition(close(left.session(at: start + 3600).seconds, 120))
    left.moved(to: 5500, at: start + 7200)
    precondition(close(left.session(at: start + 7200).seconds, 120 + 480))
    left.moved(to: 15_500, at: start + 10_800)
    precondition(close(left.session(at: start + 10_800).seconds, 600 + 600))

    // Leaving the app stops the clock; coming back soon goes on with the same page and session.
    var paused = recorder()
    let id = paused.session(at: start).id
    paused.pause(at: start + 60)
    precondition(close(paused.session(at: start + 600).seconds, 60) && paused.session(at: start + 600).end == start + 60)
    paused.pause(at: start + 700)
    paused.resume(at: start + 900)
    paused.moved(to: 2500, at: start + 930)
    session = paused.session(at: start + 930)
    precondition(session.id == id && close(session.seconds, 90) && session.characters == 1500)
    // After half an hour away it is a new session.
    paused.pause(at: start + 1000)
    paused.resume(at: start + 1000 + 1801)
    session = paused.session(at: start + 2811)
    precondition(session.id != id && session.start == start + 2801 && session.turns == 0 && close(session.seconds, 10) && session.ranges.isEmpty)

    // A clock set back never takes time away.
    var clock = recorder()
    clock.moved(to: 2500, at: start - 500)
    precondition(clock.session(at: start - 500).seconds == 0)
    print("PASS: reading sessions count time on the page, turns and characters read, not jumps, flipping or an iPad left open")
}

func readingRulerTest() {
    func block(_ count: Int, page: Int? = nil) -> BookBlock {
        BookBlock(kind: .paragraph, runs: [BookRun(text: String(repeating: "a", count: count))], sourcePage: page)
    }
    // No page numbers: pages of 1,500 characters.
    var book = ReflowBook(title: "Plain", source: .epub, chapters: [BookChapter(title: "One", blocks: [block(3000)])])
    precondition(ReadingRuler(book) == nil)
    precondition(close(ReadingSession(bookID: UUID(), title: "Plain", start: moment(1), end: moment(1), seconds: 60, turns: 1,
                                      ranges: [ReadingRange(from: 0, to: 3000)]).pages, 2))

    // An EPUB's page list: page i starts at 0, 1 at 1,000, 2 at 1,500 in the second chapter, up to the end at 2,500.
    book.chapters = [BookChapter(title: "One", blocks: [block(500), block(1000)]), BookChapter(title: "Two", blocks: [block(1000)])]
    book.pageList = [BookPageLabel(label: "i", position: BookPosition(chapter: 0, block: 0, offset: 0)),
                     BookPageLabel(label: "1", position: BookPosition(chapter: 0, block: 1, offset: 500)),
                     BookPageLabel(label: "2", position: BookPosition(chapter: 1, block: 0, offset: 0))]
    let printed = ReadingRuler(book)!
    precondition(close(printed.pages(in: [ReadingRange(from: 0, to: 2500)]), 3))
    precondition(close(printed.pages(in: [ReadingRange(from: 0, to: 500)]), 0.5))
    precondition(close(printed.pages(in: [ReadingRange(from: 1000, to: 1500), ReadingRange(from: 1500, to: 2000)]), 1.5))
    precondition(close(printed.pages(in: [ReadingRange(from: 2400, to: 9000)]), 0.1))

    // A PDF's own pages; page 3 is a picture, so the text of page 2 carries both.
    var pdf = ReflowBook(title: "Scan", source: .pdf, chapters: [BookChapter(title: "One", blocks: [block(1000, page: 1), block(400, page: 2), block(600), block(1000, page: 4)])])
    precondition(close(ReadingRuler(pdf)!.pages(in: [ReadingRange(from: 0, to: 3000)]), 4))
    precondition(close(ReadingRuler(pdf)!.pages(in: [ReadingRange(from: 1000, to: 2000)]), 2))
    pdf.chapters[0].blocks = [block(1000)]
    precondition(ReadingRuler(pdf) == nil)
    print("PASS: pages read are the printed book's or the PDF's when known, otherwise 1,500 characters each")
}

func readingStatsTest() {
    let herbal = UUID(), stars = UUID()
    func session(_ book: UUID, _ title: String, _ start: Date, minutes: Double, characters: Int, printed: Double? = nil) -> ReadingSession {
        ReadingSession(bookID: book, title: title, start: start, end: start + minutes * 60, seconds: minutes * 60, turns: 3,
                       ranges: [ReadingRange(from: 0, to: characters)], printedPages: printed)
    }
    func stats(_ sessions: [ReadingSession], goal: Int = 0, now: Date) -> ReadingStats {
        ReadingStats(sessions, goalMinutes: goal, now: now, calendar: utc)
    }

    let empty = stats([], now: moment(20))
    precondition(empty.days.count == 30 && empty.days.allSatisfy { $0.seconds == 0 } && empty.days.last?.day == moment(20, 0))
    precondition(empty.pagesPerHour == nil && empty.currentStreak == 0 && empty.bestStreak == 0 && empty.books.isEmpty && empty.today == 0)

    // Days 1, 2, 3 and 5, 6; the 7th has not been read on yet.
    let sessions = [
        session(herbal, "Herbal", moment(1), minutes: 30, characters: 30_000),
        session(herbal, "Herbal", moment(2), minutes: 12, characters: 15_000),
        session(stars, "Stars", moment(3), minutes: 60, characters: 60_000, printed: 25),
        session(stars, "Stars", moment(5), minutes: 25, characters: 25_000, printed: 11),
        session(herbal, "The Herbal", moment(6), minutes: 21, characters: 21_000)
    ]
    var made = stats(sessions.shuffled(), now: moment(7))
    precondition(made.bestStreak == 3 && made.currentStreak == 2 && made.today == 0)
    // Reading today adds a day at once; a day without reading ends the run.
    precondition(stats(sessions + [session(stars, "Stars", moment(7, 8), minutes: 1, characters: 900)], now: moment(7)).currentStreak == 3)
    precondition(stats(sessions, now: moment(8)).currentStreak == 0)
    // With a goal, only days that reach it count, across all books.
    made = stats(sessions + [session(herbal, "Herbal", moment(2, 20), minutes: 8, characters: 8000)], goal: 20, now: moment(7))
    precondition(made.bestStreak == 3 && made.currentStreak == 2)
    precondition(stats(sessions, goal: 20, now: moment(7)).bestStreak == 2 && stats(sessions, goal: 60, now: moment(7)).bestStreak == 1)

    // Pages an hour over the 30 days shown; each book in its own pages, the last read first.
    made = stats(sessions, now: moment(7))
    precondition(close(made.pagesPerHour!, (20 + 10 + 25 + 11 + 14) / (148.0 / 60)))
    precondition(made.books.map(\.title) == ["The Herbal", "Stars"] && made.books.map(\.printed) == [false, true])
    precondition(close(made.books[0].pages, 44) && close(made.books[1].pages, 36) && close(made.books[1].seconds, 85 * 60))
    precondition(close(made.books[1].pagesPerHour!, 36 / (85.0 / 60)) && made.books[0].lastRead == moment(6, 12, 21))
    // A book whose page numbers came later is counted one way throughout.
    let mixed = stats([session(stars, "Stars", moment(3), minutes: 30, characters: 30_000),
                       session(stars, "Stars", moment(5), minutes: 30, characters: 30_000, printed: 11)], now: moment(7)).books[0]
    precondition(!mixed.printed && close(mixed.pages, 40))
    // Too little reading for a speed, and old reading outside the 30 days.
    precondition(stats([session(stars, "Stars", moment(7, 1), minutes: 4, characters: 9000)], now: moment(7)).pagesPerHour == nil)
    let old = stats([session(stars, "Stars", moment(1) - 60 * 86_400, minutes: 40, characters: 9000)], now: moment(7))
    precondition(old.pagesPerHour == nil && old.days.allSatisfy { $0.seconds == 0 } && old.bestStreak == 1 && old.books.count == 1)

    // Reading over midnight belongs to both days.
    made = stats([session(herbal, "Herbal", moment(9, 23, 50), minutes: 40, characters: 40_000)], now: moment(10))
    precondition(close(made.days[28].seconds, 600) && close(made.days[29].seconds, 1800) && close(made.today, 1800) && made.currentStreak == 2)
    precondition(close(made.days[28].pages + made.days[29].pages, 40_000 / 1500.0))
    // Sessions that do not count are left out.
    var turnless = session(herbal, "Herbal", moment(7, 1), minutes: 30, characters: 100)
    turnless.turns = 0
    precondition(stats([turnless], now: moment(7)).books.isEmpty)

    // The day changes with daylight saving without losing or doubling a day.
    var london = Calendar(identifier: .gregorian)
    london.timeZone = TimeZone(identifier: "Europe/London")!
    let spring = (0..<5).map { n in
        session(herbal, "Herbal", london.date(from: DateComponents(year: 2026, month: 3, day: 27 + n, hour: 21))!, minutes: 20, characters: 9000)
    }
    let shifted = ReadingStats(spring, goalMinutes: 20, now: london.date(from: DateComponents(year: 2026, month: 3, day: 31, hour: 22))!, calendar: london)
    precondition(shifted.currentStreak == 5 && Set(shifted.days.map(\.day)).count == 30)
    // Words for the screen: a page is only called printed when it is one.
    precondition(ReadingStats.pagesLabel(0.4, printed: true) == "Under a page" && ReadingStats.pagesLabel(1.2, printed: true) == "1 page")
    precondition(ReadingStats.pagesLabel(84.4, printed: true) == "84 pages" && ReadingStats.pagesLabel(84.6, printed: false) == "85 standard pages")
    precondition(ReadingStats.pagesLabel(1, printed: false) == "1 standard page")
    precondition(ReadingStats.daysLabel(0) == "0 days" && ReadingStats.daysLabel(1) == "1 day" && ReadingStats.daysLabel(12) == "12 days")
    // The chart's top: never a few seconds tall, and the goal line always fits.
    precondition(empty.chartTop(goalMinutes: 0) == 10 && empty.chartTop(goalMinutes: 60) == 66)
    precondition(close(stats(sessions, now: moment(7)).chartTop(goalMinutes: 20), 66))
    print("PASS: minutes a day, pages an hour, streaks with and without a goal, and the reading in each book")
}

func readingLogTest() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let log = ReadingLog(notebooks: root.appendingPathComponent("Notebooks"))
    precondition(log.sessions().isEmpty)
    var first = ReadingSession(bookID: UUID(), title: "Herbal", start: moment(1), end: moment(1, 13), seconds: 600, turns: 4,
                               ranges: [ReadingRange(from: 0, to: 6000)], printedPages: 3.5)
    let next = ReadingSession(bookID: UUID(), title: "Stars", start: moment(40), end: moment(40, 13), seconds: 300, turns: 2, ranges: [])
    try log.save(first)
    try log.save(next)
    // The same session saved again as reading goes on stays one.
    first.seconds = 900
    try log.save(first)
    precondition(log.sessions() == [first, next])
    // One that does not count is not written, and a session too odd to be true is refused on reading.
    var idle = next
    idle.id = UUID(); idle.turns = 0
    try log.save(idle)
    precondition(log.sessions().count == 2)

    // A damaged month is set aside, not written over, and the other months stay.
    let files = try FileManager.default.contentsOfDirectory(at: log.folder, includingPropertiesForKeys: nil).sorted { $0.path < $1.path }
    precondition(files.map(\.lastPathComponent) == ["2026-12.json", "2027-01.json"])
    try Data("not json".utf8).write(to: files[0])
    precondition(log.sessions() == [next])
    try log.save(first)
    precondition(log.sessions() == [first, next])
    let names = try FileManager.default.contentsOfDirectory(atPath: log.folder.path)
    precondition(names.contains { $0.hasPrefix("2026-12-damaged") })

    // A backup carries the log; restoring adds what is missing and keeps the longer of the same session.
    let backup = root.appendingPathComponent("Backup"), target = root.appendingPathComponent("Restored")
    let archives = root.appendingPathComponent("Archives"), brushes = root.appendingPathComponent("Brushes")
    try PortableBackup.make(at: backup, notebooks: log.folder.deletingLastPathComponent(), archives: archives, brushes: brushes)
    var shorter = first
    shorter.seconds = 60
    let restored = ReadingLog(notebooks: target)
    try restored.save(shorter)
    let report = try PortableBackup.restore(from: backup, notebooks: target, archives: archives, brushes: brushes)
    precondition(report.contains("0 failed") && restored.sessions() == [first, next])
    _ = try PortableBackup.restore(from: backup, notebooks: target, archives: archives, brushes: brushes)
    precondition(restored.sessions() == [first, next])
    print("PASS: reading sessions are kept by month, survive a damaged file, and travel with a backup")
}
