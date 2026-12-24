import Foundation

func featureTourTest() {
    // The walkthrough's chapters come in a fixed order, each with something to show (KAN-7).
    let chapters = FeatureTour.chapters
    precondition(chapters.map(\.id) == ["start", "write", "pages", "read", "organize", "pad", "safe"])
    precondition(chapters.allSatisfy { $0.steps.count >= 2 })
    let ids = chapters.flatMap { $0.steps.map(\.id) }
    precondition(Set(ids).count == ids.count, "step ids must be unique")
    precondition(chapters.allSatisfy { $0.steps.allSatisfy { !$0.place.isEmpty && !$0.text.isEmpty } })

    // Resuming matches ids, and anything unknown starts from the beginning.
    let p = FeatureTour.Position(chapter: 3, step: 1)
    precondition(FeatureTour.position(from: FeatureTour.stored(p)) == p)
    precondition(FeatureTour.position(from: "gone/missing") == FeatureTour.Position(chapter: 0, step: 0))
    precondition(FeatureTour.position(from: nil) == FeatureTour.Position(chapter: 0, step: 0))
    precondition(FeatureTour.position(from: "start") == FeatureTour.Position(chapter: 0, step: 0))

    // Next and Back cross chapters and stop at the ends.
    let lastOfFirst = FeatureTour.Position(chapter: 0, step: chapters[0].steps.count - 1)
    precondition(FeatureTour.next(lastOfFirst) == FeatureTour.Position(chapter: 1, step: 0))
    precondition(FeatureTour.previous(FeatureTour.Position(chapter: 1, step: 0)) == lastOfFirst)
    let final = FeatureTour.Position(chapter: chapters.count - 1, step: chapters.last!.steps.count - 1)
    precondition(FeatureTour.next(final) == nil)
    precondition(FeatureTour.previous(FeatureTour.Position(chapter: 0, step: 0)) == nil)
    precondition(FeatureTour.clamped(FeatureTour.Position(chapter: 99, step: 99)) == final)
    precondition(FeatureTour.ordinal(FeatureTour.Position(chapter: 0, step: 0)) == 1)
    precondition(FeatureTour.ordinal(final) == FeatureTour.stepCount)

    // Walking every step with Next visits each once.
    var walked = 1
    var at = FeatureTour.Position(chapter: 0, step: 0)
    while let n = FeatureTour.next(at) { at = n; walked += 1 }
    precondition(walked == FeatureTour.stepCount)

    // The reading chapter names the new reading features.
    let read = chapters.first { $0.id == "read" }!.steps.map { $0.title + " " + $0.text }.joined(separator: " ")
    for words in ["Markdown", "Obsidian", "Text changed since marked", "Unanchored", "This book", "All books"] {
        precondition(read.contains(words), "the reading chapter should mention \(words)")
    }
    // Scanning paper has its step, with the names the menus use (ADR 015).
    let scan = FeatureTour.chapters.first { $0.id == "pages" }!.steps.first { $0.title == "Scan paper pages" }
    precondition(scan?.place.contains("Page menu › Page › Scan paper pages") == true)
    precondition(scan?.place.contains("Library › + New › Scan paper pages…") == true)
    print("PASS: feature tour: chapters, resume, bounds, reading features")
}
