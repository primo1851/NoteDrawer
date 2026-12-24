import Foundation

// Work and reading extras (E12): action items gathered from every notebook, a weekly review,
// a book's highlights as notes or Markdown, and how far through a book the reader is.

// MARK: - Action items

/// A checkbox line in a page's text: "- [ ] Call Sam" or "☐ Call Sam", ticked as "- [x]" or "☑".
struct ActionItem: Equatable, Identifiable {
    var notebookID: UUID
    var notebookTitle: String
    var pageID: UUID
    var pageName: String
    var pageCreated: Date?
    var layerID: UUID
    /// The line of the text box the checkbox is on, counted from 0.
    var line: Int
    var text: String
    var done: Bool
    /// The tap area that is the checkbox (KAN-163), instead of a line of text; its layer is then
    /// the area itself and its line -1.
    var areaID: UUID? = nil
    var id: String {
        if let areaID { return "\(notebookID.uuidString)/\(pageID.uuidString)/area/\(areaID.uuidString)" }
        return "\(notebookID.uuidString)/\(pageID.uuidString)/\(layerID.uuidString)/\(line)"
    }
    var address: PageAddress { PageAddress(notebookID: notebookID, pageID: pageID) }
}

enum ActionItems {
    static let maxItems = 5000
    /// Markers and whether they are ticked. Markdown task boxes, and the box the square stroke adds.
    static let markers: [(marker: String, done: Bool)] = [
        ("- [ ]", false), ("- [x]", true), ("- [X]", true), ("* [ ]", false), ("* [x]", true), ("* [X]", true),
        ("☐", false), ("☑", true), ("☒", true), ("✅", true),
    ]

    static func parse(_ line: String) -> (done: Bool, text: String)? {
        let rest = line.drop { $0 == " " || $0 == "\t" }
        for (marker, done) in markers where rest.hasPrefix(marker) {
            return (done, String(rest.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces))
        }
        return nil
    }

    /// The line with its box ticked or cleared, in the same style; nil if it has no box.
    static func toggled(_ line: String) -> String? {
        let indent = line.prefix { $0 == " " || $0 == "\t" }
        let rest = line.dropFirst(indent.count)
        for (marker, done) in markers where rest.hasPrefix(marker) {
            let next: String
            if marker.hasPrefix("- ") || marker.hasPrefix("* ") {
                next = String(marker.prefix(2)) + (done ? "[ ]" : "[x]")
            } else {
                next = done ? "☐" : "☑"
            }
            return String(indent) + next + String(rest.dropFirst(marker.count))
        }
        return nil
    }

    private static func visit(_ layers: [DomainLayer], _ body: (DomainLayer) -> Void) {
        for layer in layers {
            body(layer)
            visit(layer.children, body)
        }
    }

    /// Every checkbox with text in a notebook, then the page's checkbox areas, page by page. Index pages are skipped: they only repeat.
    static func items(in document: DomainDocument) -> [ActionItem] {
        var out: [ActionItem] = []
        for page in document.pages where page.indexQuery == nil {
            visit(page.layers) { layer in
                guard layer.kind == .text, layer.indexText != true,
                      let text = layer.payload.flatMap({ String(data: $0, encoding: .utf8) }) else { return }
                for (i, line) in text.components(separatedBy: "\n").enumerated() {
                    guard out.count < maxItems, let found = parse(line), !found.text.isEmpty else { continue }
                    out.append(ActionItem(notebookID: document.id, notebookTitle: document.title, pageID: page.id,
                                          pageName: page.name, pageCreated: page.created, layerID: layer.id,
                                          line: i, text: found.text, done: found.done))
                }
            }
            for area in page.tapAreas ?? [] {
                guard out.count < maxItems, case .checkbox(let done) = area.action else { continue }
                out.append(ActionItem(notebookID: document.id, notebookTitle: document.title, pageID: page.id,
                                      pageName: page.name, pageCreated: page.created, layerID: area.id, line: -1,
                                      text: area.label ?? "Checkbox on \(page.name)", done: done, areaID: area.id))
            }
        }
        return out
    }

    /// The item's page with its box ticked or cleared; nil if the line or area changed since it was read.
    static func toggling(_ item: ActionItem, in document: DomainDocument) -> DomainPage? {
        guard var page = document.pages.first(where: { $0.id == item.pageID }) else { return nil }
        if let areaID = item.areaID {
            guard page.tapAreas?.first(where: { $0.id == areaID })?.action == .checkbox(done: item.done) else { return nil }
            return page.togglingArea(areaID)
        }
        var changed = false
        LayerTree.edit(&page.layers, item.layerID) { layer in
            guard let text = layer.payload.flatMap({ String(data: $0, encoding: .utf8) }) else { return }
            var lines = text.components(separatedBy: "\n")
            guard lines.indices.contains(item.line), let found = parse(lines[item.line]),
                  found.text == item.text, found.done == item.done, let next = toggled(lines[item.line]) else { return }
            lines[item.line] = next
            layer.payload = Data(lines.joined(separator: "\n").utf8)
            changed = true
        }
        return changed ? page : nil
    }
}

// MARK: - Weekly review

struct WeeklyReview: Equatable {
    var week: DateInterval
    var pages: [DatedPage]
    var openActions: [ActionItem]
    var doneActions: Int
    /// The seven days with their moon and any sabbat.
    var days: [MoonCalendarDay]
}

enum WeeklyReviewBuilder {
    static func week(containing date: Date, calendar: Calendar) -> DateInterval {
        calendar.dateInterval(of: .weekOfYear, for: date)
            ?? DateInterval(start: calendar.startOfDay(for: date), duration: 7 * 86_400)
    }

    /// The week's pages from every notebook, the actions still open everywhere, and the moons.
    static func review(week: DateInterval, documents: [DomainDocument], hemisphere: Hemisphere, calendar: Calendar) -> WeeklyReview {
        var pages: [DatedPage] = []
        var open: [ActionItem] = []
        var done = 0
        for document in documents {
            pages += DatedPage.all(in: document).filter { $0.created >= week.start && $0.created < week.end }
            for item in ActionItems.items(in: document) {
                if !item.done { open.append(item) } else if let created = item.pageCreated, week.contains(created) { done += 1 }
            }
        }
        pages.sort { $0.created < $1.created }
        let last = week.end.addingTimeInterval(-1)
        var days = MoonCalendar.month(containing: week.start, hemisphere: hemisphere, calendar: calendar, pages: [])
        if !calendar.isDate(week.start, equalTo: last, toGranularity: .month) {
            days += MoonCalendar.month(containing: last, hemisphere: hemisphere, calendar: calendar, pages: [])
        }
        days = days.filter { $0.day >= calendar.startOfDay(for: week.start) && $0.day < week.end }
        return WeeklyReview(week: week, pages: pages, openActions: open, doneActions: done, days: days)
    }

    private static func formatter(_ format: String, _ calendar: Calendar) -> DateFormatter {
        let f = DateFormatter()
        // The review is written in English, so its dates use the Gregorian year whatever the
        // iPad's calendar: a Japanese calendar printed "13 December 0008" (KAN-77).
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        f.calendar = gregorian
        f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = format
        return f
    }

    /// The review written out for a notes page, in the text box markup. Actions are listed as
    /// plain bullets, so the page does not gather them twice.
    static func text(_ review: WeeklyReview, calendar: Calendar) -> String {
        let day = formatter("EEE d MMM", calendar), long = formatter("d MMMM yyyy", calendar)
        func clean(_ s: String) -> String { s.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "*", with: "") }
        var lines = ["# Week of " + long.string(from: review.week.start)]
        lines.append("*\(review.pages.count) page\(review.pages.count == 1 ? "" : "s") made · \(review.openActions.count) open action\(review.openActions.count == 1 ? "" : "s") · \(review.doneActions) done*")
        lines.append("")
        lines.append("## Moon")
        let marked = review.days.filter { $0.principal != nil || $0.sabbat != nil }
        for d in marked {
            let what = [d.principal?.name, d.sabbat?.name].compactMap { $0 }.joined(separator: " · ")
            lines.append("- " + day.string(from: d.day) + " — " + what)
        }
        if marked.isEmpty, let middle = review.days.dropFirst(3).first ?? review.days.first {
            lines.append("- " + middle.phaseName + " through the week")
        }
        lines.append("")
        lines.append("## Pages")
        if review.pages.isEmpty { lines.append("- No pages made this week") }
        for p in review.pages {
            lines.append("- **\(clean(p.title))** — \(clean(p.notebookTitle)) · \(day.string(from: p.created))")
        }
        lines.append("")
        lines.append("## Open actions")
        if review.openActions.isEmpty { lines.append("- Nothing open") }
        for a in review.openActions.prefix(200) {
            lines.append("- " + clean(a.text) + " — *" + clean(a.pageName) + "*")
        }
        if review.openActions.count > 200 { lines.append("…and \(review.openActions.count - 200) more") }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Book highlights

enum BookNotesExport {
    struct Entry: Equatable {
        enum Kind: String { case highlight, underline, quote }
        var kind: Kind
        var chapter: Int
        var chapterTitle: String
        var text: String
        var sourcePage: Int?
    }

    /// Highlights, underlines and quotes in reading order. Quotes are the marks made in the quote colour.
    static func entries(book: ReflowBook, annotations: [BookAnnotation], quoteColor: String) -> [Entry] {
        annotations.sorted { $0.start < $1.start }.compactMap { mark in
            let text = mark.excerpt.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            let kind: Entry.Kind = mark.style == .underline ? .underline
                : (mark.colorHex.caseInsensitiveCompare(quoteColor) == .orderedSame ? .quote : .highlight)
            let title = book.chapters.indices.contains(mark.start.chapter) ? book.chapters[mark.start.chapter].title : ""
            return Entry(kind: kind, chapter: mark.start.chapter, chapterTitle: title, text: text,
                         sourcePage: book.sourcePage(at: mark.start))
        }
    }

    private static func summary(_ entries: [Entry]) -> String {
        let kinds: [(kind: Entry.Kind, word: String)] = [(.highlight, "highlight"), (.underline, "underline"), (.quote, "quote")]
        let counts = kinds.compactMap { pair -> String? in
            let kind = pair.kind, word = pair.word
            let n = entries.filter { $0.kind == kind }.count
            return n == 0 ? nil : "\(n) \(word)\(n == 1 ? "" : "s")"
        }
        return counts.isEmpty ? "No highlights yet" : counts.joined(separator: " · ")
    }

    /// Markdown for sharing: a heading per chapter, each passage as a block quote.
    static func markdown(book: ReflowBook, entries: [Entry]) -> String {
        var lines = ["# " + book.title]
        if let author = book.author, !author.isEmpty { lines.append("*" + author + "*") }
        lines.append("")
        lines.append(summary(entries))
        var chapter: Int?
        for entry in entries {
            if entry.chapter != chapter {
                chapter = entry.chapter
                lines.append("")
                lines.append("## " + (entry.chapterTitle.isEmpty ? "Chapter \(entry.chapter + 1)" : entry.chapterTitle))
            }
            lines.append("")
            lines += entry.text.components(separatedBy: "\n").map { "> " + $0 }
            let note = [entry.kind == .highlight ? nil : entry.kind.rawValue.capitalized, entry.sourcePage.map { "p. \($0)" }].compactMap { $0 }
            if !note.isEmpty { lines.append("> — " + note.joined(separator: ", ")) }
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Notes pages in the text box markup, a few passages to a page so each fits.
    static func notePages(book: ReflowBook, entries: [Entry], perPage: Int = 10) -> [String] {
        let size = max(1, perPage)
        let chunks = stride(from: 0, to: max(1, entries.count), by: size).map { Array(entries[min($0, entries.count)..<min(entries.count, $0 + size)]) }
        return chunks.enumerated().map { index, chunk in
            var lines = ["# " + book.title + (index == 0 ? "" : " (continued)")]
            if index == 0 {
                lines.append("*" + [book.author, summary(entries)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") + "*")
            }
            var chapter: Int?
            for entry in chunk {
                if entry.chapter != chapter {
                    chapter = entry.chapter
                    lines.append("")
                    lines.append("## " + (entry.chapterTitle.isEmpty ? "Chapter \(entry.chapter + 1)" : entry.chapterTitle))
                }
                let passage = entry.text.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "*", with: "")
                let note = [entry.kind == .highlight ? nil : entry.kind.rawValue, entry.sourcePage.map { "p. \($0)" }].compactMap { $0 }
                lines.append("- “" + passage + "”" + (note.isEmpty ? "" : " *" + note.joined(separator: ", ") + "*"))
            }
            return lines.joined(separator: "\n")
        }
    }
}

// MARK: - Reading progress

/// How far through a book a place is, by characters, so long chapters count for more.
struct BookProgress {
    let chapterStarts: [Int]
    let total: Int

    init(_ book: ReflowBook) {
        var starts: [Int] = []
        var sum = 0
        for chapter in book.chapters {
            starts.append(sum)
            sum += chapter.blocks.reduce(0) { $0 + max(1, $1.text.count) }
        }
        chapterStarts = starts
        total = sum
    }

    func fraction(at p: BookPosition, in book: ReflowBook) -> Double {
        guard total > 0, book.chapters.indices.contains(p.chapter), chapterStarts.indices.contains(p.chapter) else { return 0 }
        let blocks = book.chapters[p.chapter].blocks
        var n = chapterStarts[p.chapter]
        for b in 0..<max(0, min(p.block, blocks.count)) { n += max(1, blocks[b].text.count) }
        if blocks.indices.contains(p.block) { n += min(max(0, p.offset), blocks[p.block].text.count) }
        return min(1, max(0, Double(n) / Double(total)))
    }

    /// "42% read", or "Finished" near the end.
    static func label(_ fraction: Double) -> String {
        fraction >= 0.98 ? "Finished" : "\(Int((min(1, max(0, fraction)) * 100).rounded()))% read"
    }
}
