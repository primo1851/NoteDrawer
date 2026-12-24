import Foundation

// Reading stats (KAN-55): what counts as reading, the pages it covers, and minutes, pace and
// streaks from it. Reading is kept by character range, so it does not depend on the type size.

/// A stretch of a book's text, in characters through the whole book.
struct ReadingRange: Codable, Equatable {
    var from: Int
    var to: Int
    var count: Int { max(0, to - from) }
}

/// One sitting with one book.
struct ReadingSession: Codable, Equatable, Identifiable {
    static let maxRanges = 500
    var id = UUID()
    var bookID: UUID
    /// The book's title then, so a book since deleted still has a name.
    var title: String
    var start: Date
    var end: Date
    /// Time spent reading, long pauses left out.
    var seconds: Double
    /// Pages turned, or the text scrolled on or back.
    var turns: Int
    /// What was read, in order. A passage read twice is here twice.
    var ranges: [ReadingRange]
    /// Pages of the printed book or the PDF; nil when the book has no such numbers.
    var printedPages: Double? = nil

    var characters: Int { ranges.reduce(0) { $0 + $1.count } }
    /// Pages of 1,500 characters, for books without page numbers of their own.
    var standardPages: Double { Double(characters) / Double(BookProgress.charactersPerLocation) }
    var pages: Double { printedPages ?? standardPages }
    /// Opening a book for a moment, or without turning a page, is not a session.
    var counts: Bool { seconds >= 10 && turns > 0 }

    var valid: Bool {
        !title.isEmpty && title.count <= 300 && end >= start && seconds.isFinite && seconds >= 0 && turns >= 0
            && ranges.count <= Self.maxRanges && ranges.allSatisfy { $0.from >= 0 && $0.to >= $0.from }
            && (printedPages.map { $0.isFinite && $0 >= 0 } ?? true)
    }
}

/// Follows the reader's place and builds the session from it.
struct ReadingRecorder {
    /// Going on further than this at once is a jump, not reading.
    static let maxStep = 20_000
    /// After this long away, reading again is a new session.
    static let longBreak = 1800.0
    /// Faster than about 1,000 words a minute is flipping through.
    static let fastest = 5000.0

    private var session: ReadingSession
    private var place: Int
    /// When the place was reached or reading was taken up again; nil while the app is away.
    private var since: Date?
    private var pausedAt: Date?
    /// Time on this place before the app went away.
    private var held = 0.0
    private var lastStep = 0
    /// The reader's own pace, which says how long a page may take.
    var charactersPerMinute: Double

    init(book: UUID, title: String, at characters: Int, time: Date, charactersPerMinute: Double) {
        session = ReadingSession(bookID: book, title: title, start: time, end: time, seconds: 0, turns: 0, ranges: [])
        place = characters
        since = time
        self.charactersPerMinute = max(1, charactersPerMinute)
    }

    /// The reader turned a page or scrolled.
    mutating func moved(to characters: Int, at time: Date) {
        guard characters != place else { return }
        let step = characters - place, stay = stay(at: time)
        guard abs(step) <= Self.maxStep else { return jumped(to: characters, at: time) }
        session.turns += 1
        if step > 0 {
            lastStep = step
            if stay > 0, Double(step) / (stay / 60) <= Self.fastest { read(ReadingRange(from: place, to: characters)) }
        }
        arrive(at: characters, time: time)
    }

    /// The place changed another way: the contents, a link, search or the scrubber.
    mutating func jumped(to characters: Int, at time: Date) {
        guard characters != place else { return }
        arrive(at: characters, time: time)
    }

    mutating func pause(at time: Date) {
        guard since != nil else { return }
        held = stay(at: time)
        since = nil
        pausedAt = time
    }

    mutating func resume(at time: Date) {
        guard since == nil else { return }
        if let pausedAt, time.timeIntervalSince(pausedAt) > Self.longBreak {
            held = 0
            session = ReadingSession(bookID: session.bookID, title: session.title, start: time, end: time, seconds: 0, turns: 0, ranges: [])
        }
        since = time
        pausedAt = nil
    }

    /// The session so far, with the time on the present page.
    func session(at time: Date) -> ReadingSession {
        var now = session
        now.end = max(session.start, pausedAt ?? time)
        now.seconds += counted(stay(at: time))
        return now
    }

    private func stay(at time: Date) -> Double { held + (since.map { max(0, time.timeIntervalSince($0)) } ?? 0) }

    /// Time on a page counts up to twice what the page needs, so an iPad left open does not read
    /// on by itself: at least two minutes, at most ten.
    private func counted(_ stay: Double) -> Double {
        min(stay, 600, max(120, Double(lastStep) / charactersPerMinute * 120))
    }

    private mutating func arrive(at characters: Int, time: Date) {
        session.seconds += counted(stay(at: time))
        place = characters
        held = 0
        if since != nil { since = time }
    }

    private mutating func read(_ range: ReadingRange) {
        if let last = session.ranges.last, last.to == range.from {
            session.ranges[session.ranges.count - 1].to = range.to
        } else if session.ranges.count < ReadingSession.maxRanges {
            session.ranges.append(range)
        }
    }
}

/// Measures text in the pages of the printed book or the PDF, a part of a page counting in part.
struct ReadingRuler {
    /// Where each page starts, and at the end of the text the page after the last.
    private let marks: [(at: Int, page: Double)]

    /// Nil when the book has no page numbers of its own.
    init?(_ book: ReflowBook) {
        let list = book.source == .epub ? book.pageList ?? [] : []
        var marks: [(at: Int, page: Double)] = []
        var next = 0, characters = 0
        for (c, chapter) in book.chapters.enumerated() {
            for (b, block) in chapter.blocks.enumerated() {
                let length = block.text.count
                while next < list.count, list[next].position < BookPosition(chapter: c, block: b + 1, offset: 0) {
                    let inside = list[next].position.chapter == c && list[next].position.block == b
                    marks.append((characters + (inside ? min(max(0, list[next].position.offset), length) : 0), Double(next)))
                    next += 1
                }
                if book.source == .pdf, let page = block.sourcePage, Double(page) > (marks.last?.page ?? -.infinity) {
                    marks.append((characters, Double(page)))
                }
                characters += max(1, length)
            }
        }
        guard let last = marks.last else { return nil }
        marks.append((max(characters, last.at), last.page + 1))
        self.marks = marks
    }

    func pages(in ranges: [ReadingRange]) -> Double {
        ranges.reduce(0) { $0 + max(0, page(at: $1.to) - page(at: $1.from)) }
    }

    private func page(at characters: Int) -> Double {
        guard let first = marks.first, let end = marks.last else { return 0 }
        if characters <= first.at { return first.page }
        if characters >= end.at { return end.page }
        var low = 0, high = marks.count - 1
        while high - low > 1 {
            let mid = (low + high) / 2
            if marks[mid].at <= characters { low = mid } else { high = mid }
        }
        let a = marks[low], b = marks[high]
        return a.page + (b.page - a.page) * Double(characters - a.at) / Double(max(1, b.at - a.at))
    }
}

/// Minutes a day, pages an hour, streaks and the reading in each book.
struct ReadingStats: Equatable {
    /// The goals offered, in minutes a day; 0 is off.
    static let goals = [0, 10, 20, 30, 60]
    static let goalKey = "grimoire.reading.goal"
    static let span = 30
    /// Less reading than this says nothing about a pace.
    private static let enough = 300.0

    struct Day: Equatable, Identifiable {
        var day: Date
        var seconds = 0.0
        var pages = 0.0
        var id: Date { day }
    }

    struct Book: Equatable, Identifiable {
        var id: UUID
        var title: String
        var seconds: Double
        var pages: Double
        /// Whether `pages` are the printed book's or the PDF's, not 1,500 characters each.
        var printed: Bool
        var lastRead: Date
        var pagesPerHour: Double? { ReadingStats.pace(pages: pages, seconds: seconds) }
    }

    /// The last 30 days, oldest first, with the days without reading.
    var days: [Day]
    /// Over the days shown; nil until there is enough reading to tell.
    var pagesPerHour: Double?
    /// Days in a row up to today, or to yesterday while today has not counted yet.
    var currentStreak: Int
    var bestStreak: Int
    /// The last read first.
    var books: [Book]
    /// Seconds read today.
    var today: Double { days.last?.seconds ?? 0 }

    init(_ sessions: [ReadingSession], goalMinutes: Int, now: Date, calendar: Calendar) {
        let sessions = sessions.filter(\.counts)
        var all: [Date: Day] = [:]
        for session in sessions {
            for (day, share) in Self.shares(session, calendar) {
                all[day, default: Day(day: day)].seconds += session.seconds * share
                all[day, default: Day(day: day)].pages += session.pages * share
            }
        }
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int, from date: Date) -> Date {
            calendar.startOfDay(for: calendar.date(byAdding: .day, value: offset, to: date) ?? date)
        }
        let days = (0..<Self.span).map { n -> Day in
            let date = day(n + 1 - Self.span, from: today)
            return all[date] ?? Day(day: date)
        }
        self.days = days
        pagesPerHour = Self.pace(pages: days.reduce(0) { $0 + $1.pages }, seconds: days.reduce(0) { $0 + $1.seconds })

        // Half a second of slack: a goal reached in parts may add up a hair short.
        let reached = Set(all.values.filter { $0.seconds > 0 && $0.seconds + 0.5 >= Double(goalMinutes) * 60 }.map(\.day))
        var best = 0, run = 0, last: Date?
        for date in reached.sorted() {
            run = last.map { day(1, from: $0) == date } == true ? run + 1 : 1
            best = max(best, run)
            last = date
        }
        bestStreak = best
        var current = 0, date = reached.contains(today) ? today : day(-1, from: today)
        while reached.contains(date) { current += 1; date = day(-1, from: date) }
        currentStreak = current

        books = Dictionary(grouping: sessions, by: \.bookID).map { id, read in
            let latest = read.max { $0.end < $1.end }!
            // Counted one way throughout, even if the book got its page numbers later.
            let printed = read.allSatisfy { $0.printedPages != nil }
            return Book(id: id, title: latest.title, seconds: read.reduce(0) { $0 + $1.seconds },
                        pages: read.reduce(0) { $0 + (printed ? $1.pages : $1.standardPages) }, printed: printed, lastRead: latest.end)
        }
        .sorted { $0.lastRead != $1.lastRead ? $0.lastRead > $1.lastRead : $0.id.uuidString < $1.id.uuidString }
    }

    static func pagesLabel(_ pages: Double, printed: Bool) -> String {
        let whole = Int(pages.rounded()), kind = printed ? "page" : "standard page"
        return whole < 1 ? "Under a page" : "\(whole) \(kind)" + (whole == 1 ? "" : "s")
    }

    static func daysLabel(_ days: Int) -> String { "\(days) day" + (days == 1 ? "" : "s") }

    /// The top of the chart in minutes, a little above the longest day and the goal.
    func chartTop(goalMinutes: Int) -> Double {
        let longest = max(Double(goalMinutes), (days.map(\.seconds).max() ?? 0) / 60)
        return max(10, longest * 1.1)
    }

    private static func pace(pages: Double, seconds: Double) -> Double? {
        seconds >= enough && pages > 0 ? pages / (seconds / 3600) : nil
    }

    /// The days a session belongs to and how much of it each has: reading over midnight is split.
    private static func shares(_ session: ReadingSession, _ calendar: Calendar) -> [(Date, Double)] {
        var day = calendar.startOfDay(for: session.start)
        let length = session.end.timeIntervalSince(session.start)
        guard length > 0, calendar.startOfDay(for: session.end) != day else { return [(day, 1)] }
        var out: [(Date, Double)] = []
        var from = session.start
        while from < session.end, let next = calendar.date(byAdding: .day, value: 1, to: day), next > from {
            let to = min(next, session.end)
            out.append((day, to.timeIntervalSince(from) / length))
            day = calendar.startOfDay(for: next)
            from = to
        }
        return out
    }
}

/// The reading sessions, one file a month in the library's `reading` folder.
struct ReadingLog {
    static let maxBytes = 50_000_000
    let folder: URL
    init(folder: URL) { self.folder = folder }
    init(notebooks: URL) { self.init(folder: notebooks.appendingPathComponent("reading", isDirectory: true)) }

    /// Every session, oldest first. A file that cannot be read is left out.
    func sessions() -> [ReadingSession] {
        files().flatMap { read($0) ?? [] }.sorted { $0.start < $1.start }
    }

    /// Adds a session, or brings it up to date as reading goes on.
    func save(_ session: ReadingSession) throws {
        guard session.valid, session.counts else { return }
        try write([session])
    }

    /// Adds the sessions of a backup; of the same session, the longer one stays. Says how many were added.
    func merge(_ incoming: [ReadingSession]) throws -> Int {
        let known = Dictionary(sessions().map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let new = incoming.filter { $0.valid && $0.counts && $0.seconds > (known[$0.id]?.seconds ?? 0) }
        try write(new)
        return new.filter { known[$0.id] == nil }.count
    }

    /// The month files, for reading and for a backup.
    func files() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" && $0.lastPathComponent.count == 12 }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func read(_ url: URL) -> [ReadingSession]? {
        guard let data = try? Data(contentsOf: url), data.count <= Self.maxBytes,
              let sessions = try? JSONDecoder().decode([ReadingSession].self, from: data) else { return nil }
        return sessions.filter(\.valid)
    }

    private func write(_ sessions: [ReadingSession]) throws {
        for (month, added) in Dictionary(grouping: sessions, by: Self.month) {
            let url = folder.appendingPathComponent(month + ".json")
            var kept = read(url)
            if kept == nil, FileManager.default.fileExists(atPath: url.path) {
                // Set aside rather than written over.
                try FileManager.default.moveItem(at: url, to: folder.appendingPathComponent("\(month)-damaged-\(UUID().uuidString).json"))
            }
            for session in added {
                if let i = kept?.firstIndex(where: { $0.id == session.id }) { kept?[i] = session } else { kept = (kept ?? []) + [session] }
            }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            try encoder.encode(kept ?? []).write(to: url, options: .atomic)
        }
    }

    /// "2026-12", the month a session started in, the same on every iPad.
    private static func month(_ session: ReadingSession) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let parts = calendar.dateComponents([.year, .month], from: session.start)
        func padded(_ n: Int, _ width: Int) -> String { String(repeating: "0", count: max(0, width - String(n).count)) + String(n) }
        return padded(parts.year ?? 0, 4) + "-" + padded(parts.month ?? 0, 2)
    }
}
