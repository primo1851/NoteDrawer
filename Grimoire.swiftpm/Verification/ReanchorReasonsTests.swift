import Foundation

func reanchorReasonsTest() {
    // KAN-81: each step of the chain, and why a mark is not attached.
    func block(_ text: String) -> BookBlock { BookBlock(kind: .paragraph, runs: [BookRun(text: text)]) }
    func at(_ c: Int, _ b: Int, _ o: Int) -> BookPosition { BookPosition(chapter: c, block: b, offset: o) }
    func marked(_ book: ReflowBook, _ s: BookPosition, _ e: BookPosition, context: Bool = true) -> BookAnnotation {
        var m = BookAnnotation(style: .highlight, colorHex: "#F3E2A6", start: s, end: e, excerpt: book.excerpt(from: s, to: e), created: Date())
        if context, let found = BookAnchoring.context(start: s, end: e, in: book) { m.prefix = found.prefix; m.suffix = found.suffix }
        m.note = "my note"
        return m
    }
    let book = ReflowBook(title: "Reasons", source: .epub, chapters: [
        BookChapter(title: "One", blocks: [block("The lantern burned low over the ledger of the old harbor master."),
                                           block("Alpha beta gamma. Alpha beta gamma.")]),
    ])

    // An unchanged book: every mark through the cheap check.
    let marks = [marked(book, at(0, 0, 4), at(0, 0, 18)), marked(book, at(0, 1, 0), at(0, 1, 16))]
    let same = BookAnchoring.reanchor(marks, in: book)
    precondition(same.byPosition == 2 && same.kept == marks && same.orphans.isEmpty)

    // The same words twice, no surroundings and no usable position: ambiguous, not guessed.
    var loose = marked(book, at(0, 1, 0), at(0, 1, 16), context: false)
    loose.start = at(0, 9, 0); loose.end = at(0, 9, 16)
    let twice = BookAnchoring.reanchor([loose], in: book)
    precondition(twice.kept.isEmpty && twice.orphans.first?.unanchored == .ambiguous)
    precondition(twice.orphans[0].suggestedStart == at(0, 1, 0), "the first place is offered")

    // Words alone with several changes: offered for review, not attached silently.
    let ledger = marked(book, at(0, 0, 0), at(0, 0, 64), context: false)
    var changed = book
    changed.chapters[0].blocks[0] = block("The lanterns burnt low over the ledger of the olde harbor master.")
    let weak = BookAnchoring.reanchor([ledger], in: changed)
    precondition(weak.kept.isEmpty && weak.orphans.first?.unanchored == .needsReview, "\(weak.orphans.map(\.unanchored))")
    precondition(weak.orphans[0].suggestedStart != nil && weak.orphans[0].note == "my note")
    // One letter changed: confident, attached and flagged as changed.
    var typo = book
    typo.chapters[0].blocks[0] = block("The lantern burned low over the ledger of the old harbour master.")
    let strong = BookAnchoring.reanchor([ledger], in: typo)
    precondition(strong.kept.first?.anchor == .fuzzy && strong.orphans.isEmpty)

    // Gone: no match.
    var gone = book
    gone.chapters[0].blocks[0] = block("Completely different words now stand in this paragraph today.")
    let lost = BookAnchoring.reanchor([ledger], in: gone)
    precondition(lost.orphans.first?.unanchored == .noMatch && lost.orphans[0].suggestedStart == nil)
    precondition(BookAnnotation.Unanchored.noMatch.explanation == "Its words are no longer in the book.")

    // Reattached to chosen text: placed there, with its surroundings, keeping its note and color.
    let chosen = BookAnchoring.reattach(lost.orphans[0], start: at(0, 0, 0), end: at(0, 0, 18), in: gone)!
    precondition(chosen.excerpt == "Completely differe" && chosen.anchor == nil && chosen.unanchored == nil)
    precondition(chosen.note == "my note" && chosen.colorHex == "#F3E2A6" && chosen.suffix?.hasPrefix("nt words") == true)
    precondition(BookAnchoring.reanchor([chosen], in: gone).byPosition == 1)
    precondition(BookAnchoring.reattach(lost.orphans[0], start: at(0, 0, 5), end: at(0, 0, 5), in: gone) == nil)

    // Old state files without the new fields still decode, and an orphan's reason survives a round trip.
    let encoded = try! JSONEncoder().encode(lost.orphans[0])
    precondition(try! JSONDecoder().decode(BookAnnotation.self, from: encoded) == lost.orphans[0])
    var legacy = try! JSONSerialization.jsonObject(with: encoded) as! [String: Any]
    legacy.removeValue(forKey: "unanchored")
    let older = try! JSONDecoder().decode(BookAnnotation.self, from: JSONSerialization.data(withJSONObject: legacy))
    precondition(older.unanchored == nil && older.anchor == .orphaned)
    print("PASS: re-anchoring reasons: cheap check, ambiguous, needs review, no match, reattach")
}
