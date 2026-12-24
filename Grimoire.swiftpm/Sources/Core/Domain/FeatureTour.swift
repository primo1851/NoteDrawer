import Foundation

/// A guided walk through the app's main features (KAN-7), chapter by chapter, that picks up
/// where it was left. Places use the same "A › B" wording as the Help guide.
enum FeatureTour {
    struct Step: Identifiable, Equatable {
        let id: String
        let symbol: String
        let title: String
        let text: String
        let place: String
    }

    struct Chapter: Identifiable, Equatable {
        let id: String
        let title: String
        let steps: [Step]
    }

    struct Position: Equatable {
        var chapter: Int
        var step: Int
    }

    /// Stores "chapterID/stepID", so a tour that gains or loses steps still resumes sensibly.
    static let progressKey = "grimoire.tour.progress"

    static let chapters: [Chapter] = [
        Chapter(id: "start", title: "Finding your way", steps: [
            Step(id: "start.library", symbol: "books.vertical", title: "Home and the Library",
                 text: "Home has the notebook to continue and recent ones. The sidebar has the Library, where every notebook and book lives, and a switcher for spaces such as Work, Reading and Grimoire. + New makes a notebook or imports a book.",
                 place: "Back, top bar far left; then the sidebar"),
            Step(id: "start.topbar", symbol: "menubar.rectangle", title: "One top bar",
                 text: "The notebook's title opens its menu. Undo and Redo sit in the middle; the pages pill, search, export and More are on the right.",
                 place: "Top bar"),
            Step(id: "start.pencil", symbol: "applepencil", title: "Pencil writes, fingers move",
                 text: "Only Apple Pencil writes, so your palm can rest on the page. Fingers pinch to zoom, drag to move, and tap with two or three fingers to undo and redo.",
                 place: "On the page"),
        ]),
        Chapter(id: "write", title: "Writing and drawing", steps: [
            Step(id: "write.pens", symbol: "pencil.tip", title: "Pens and brushes",
                 text: "Tap the pen while it is in use for pens, real pens and your brushes. Pin favorites to switch with one tap.",
                 place: "Tool island, tap the pen while it is in use"),
            Step(id: "write.parallel", symbol: "pencil.line", title: "Parallel pen",
                 text: "A flat nib for blackletter and italic, in four widths and three angles. With Apple Pencil Pro the nib can follow the barrel's turn.",
                 place: "Pen › Parallel pen"),
            Step(id: "write.lightbox", symbol: "pencil.and.outline", title: "Lightbox",
                 text: "Learn blackletter on real paper. Lay a thin sheet on the iPad and write over the letters, or just the guide lines, at the size of your 1.5 mm pen.",
                 place: "Sidebar › Lightbox"),
            Step(id: "write.color", symbol: "paintpalette", title: "Color",
                 text: "The ringed dot is the current ink. Tap it for the wheel, palettes and manuscript inks; touch and hold the page to pick a color from it.",
                 place: "Tool island, color dot"),
            Step(id: "write.eraser", symbol: "eraser", title: "Eraser",
                 text: "Erases only what it touches. Lift the Pencil for half a second after erasing your writing and the pen comes back.",
                 place: "Tool island"),
            Step(id: "write.lasso", symbol: "lasso", title: "Lasso",
                 text: "Loop round writing to move, resize or rotate it, or to copy, cut and duplicate it.",
                 place: "Tool island, Lasso, or draw a loop as a command"),
        ]),
        Chapter(id: "pages", title: "Pages and paper", steps: [
            Step(id: "pages.pill", symbol: "doc.on.doc", title: "The pages pill",
                 text: "Tap the 2 / 5 pill for page thumbnails, the outline and page layout. Swipe, or use ⌘[ and ⌘], to turn pages.",
                 place: "Top bar, the 2 / 5 pill"),
            Step(id: "pages.settings", symbol: "slider.horizontal.3", title: "Page settings",
                 text: "Size, orientation, paper style and finish for this page, and defaults for new pages in this notebook.",
                 place: "Page settings › This page"),
            Step(id: "pages.scan", symbol: "doc.viewfinder", title: "Scan paper pages",
                 text: "Bring pages of your paper notebooks in with the camera, from photos or from a PDF. Each page can go to a different notebook, and you can write over it with any pen.",
                 place: "Page menu › Page › Scan paper pages, or Library › + New › Scan paper pages…"),
            Step(id: "pages.templates", symbol: "rectangle.stack", title: "Templates",
                 text: "Make pages from templates with fields and choices. Editing a template can update every page made from it, with a safety copy and Undo.",
                 place: "Pages panel › Page template…"),
            Step(id: "pages.endless", symbol: "arrow.down.to.line", title: "Endless page",
                 text: "A page that grows as you write near its foot, so a long chapter's notes stay on one page.",
                 place: "Page settings › Endless page"),
        ]),
        Chapter(id: "read", title: "Reading", steps: [
            Step(id: "read.import", symbol: "book", title: "Bring in a book",
                 text: "Import an EPUB or PDF and Grimoire sets it in your own type, with a notes notebook of its own. Importing the same file again opens the copy you already have.",
                 place: "Library › + New › Import…"),
            Step(id: "read.notes", symbol: "rectangle.split.2x1", title: "Notes beside the book",
                 text: "Pull the tab at the right edge to write beside the book. Drag a passage into the notes to quote it, with the book's title and chapter.",
                 place: "Reader, the tab at the right edge"),
            Step(id: "read.highlights", symbol: "highlighter", title: "Highlights with notes",
                 text: "Select text to highlight, underline or quote it. In Highlights and bookmarks, Add note writes a note on any highlight.",
                 place: "Reader, highlighter icon"),
            Step(id: "read.export", symbol: "square.and.arrow.up", title: "Take your highlights anywhere",
                 text: "Export a book's highlights and notes as Markdown, Markdown for Obsidian, a CSV spreadsheet or JSON, or add them as notes pages. JSON brings them back in.",
                 place: "Highlights and bookmarks › Export"),
            Step(id: "read.changed", symbol: "arrow.triangle.branch", title: "When the text changes",
                 text: "After a book is refreshed, highlights find their words again. One that moved says Text changed since marked; one that can't be found waits under Unanchored.",
                 place: "Highlights and bookmarks"),
            Step(id: "read.type", symbol: "textformat", title: "Type for this book or all books",
                 text: "Font, size, margins and paper color, including true Black. Choose This book or All books before you tap Done.",
                 place: "Reader, AA"),
        ]),
        Chapter(id: "organize", title: "Finding and focusing", steps: [
            Step(id: "organize.search", symbol: "magnifyingglass", title: "Search",
                 text: "Search titles, typed text and recognized handwriting across every notebook.",
                 place: "Top bar, magnifier (⌘F)"),
            Step(id: "organize.palette", symbol: "command", title: "Command palette",
                 text: "Every action by name. Type a few letters and press Return.",
                 place: "More (⌘P)"),
            Step(id: "organize.favorites", symbol: "pin", title: "Pinned",
                 text: "Pin the notebooks you use most; they show on Home under Pinned and in the Library sidebar.",
                 place: "A notebook's menu in the Library › Pin"),
            Step(id: "organize.focus", symbol: "timer", title: "Focus timer",
                 text: "Drag round the ring or tap 10, 25 or 45 minutes, then Start. A notification says when it ends.",
                 place: "Sidebar › Work › Focus timer"),
        ]),
        Chapter(id: "pad", title: "Companion pad and squeeze", steps: [
            Step(id: "pad.pad", symbol: "square.grid.3x2", title: "Companion pad",
                 text: "Six buttons and a dial for your other hand. Hold Erase or Lasso and the Pencil does that until you let go.",
                 place: "Page menu › View › Companion pad"),
            Step(id: "pad.squeeze", symbol: "hand.raised", title: "Squeeze",
                 text: "With Apple Pencil Pro, squeeze for quick actions at the tip. Keep squeezing and roll for brush size, or sweep sideways to turn the page.",
                 place: "Settings › Apple Pencil"),
        ]),
        Chapter(id: "safe", title: "Keeping your work safe", steps: [
            Step(id: "safe.local", symbol: "ipad", title: "Everything stays here",
                 text: "Notebooks, books and settings stay on this iPad, saved as you write. Grimoire has no account and sends nothing over the network.",
                 place: "Settings › About"),
            Step(id: "safe.backup", symbol: "externaldrive", title: "Back up",
                 text: "A backup is the only copy anywhere else. Save one to Files or iCloud Drive; restoring never overwrites a notebook you have.",
                 place: "Notebook menu › Backup and restore"),
        ]),
    ]

    /// The stored place, matched on ids. Anything unknown starts from the beginning.
    static func position(from stored: String?) -> Position {
        guard let stored else { return Position(chapter: 0, step: 0) }
        let parts = stored.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2,
              let c = chapters.firstIndex(where: { $0.id == parts[0] }),
              let s = chapters[c].steps.firstIndex(where: { $0.id == parts[1] }) else {
            return Position(chapter: 0, step: 0)
        }
        return Position(chapter: c, step: s)
    }

    static func stored(_ p: Position) -> String {
        let p = clamped(p)
        return chapters[p.chapter].id + "/" + chapters[p.chapter].steps[p.step].id
    }

    /// The step after this one, or nil after the last step of the last chapter.
    static func next(_ p: Position) -> Position? {
        let p = clamped(p)
        if p.step + 1 < chapters[p.chapter].steps.count { return Position(chapter: p.chapter, step: p.step + 1) }
        if p.chapter + 1 < chapters.count { return Position(chapter: p.chapter + 1, step: 0) }
        return nil
    }

    /// The step before this one, or nil at the very first step.
    static func previous(_ p: Position) -> Position? {
        let p = clamped(p)
        if p.step > 0 { return Position(chapter: p.chapter, step: p.step - 1) }
        if p.chapter > 0 { return Position(chapter: p.chapter - 1, step: chapters[p.chapter - 1].steps.count - 1) }
        return nil
    }

    static func clamped(_ p: Position) -> Position {
        let c = min(max(p.chapter, 0), chapters.count - 1)
        let s = min(max(p.step, 0), chapters[c].steps.count - 1)
        return Position(chapter: c, step: s)
    }

    static func step(at p: Position) -> Step {
        let p = clamped(p)
        return chapters[p.chapter].steps[p.step]
    }

    /// Steps counted from the start, for "3 of 26".
    static func ordinal(_ p: Position) -> Int {
        let p = clamped(p)
        return chapters[..<p.chapter].reduce(0) { $0 + $1.steps.count } + p.step + 1
    }

    static var stepCount: Int { chapters.reduce(0) { $0 + $1.steps.count } }
}
