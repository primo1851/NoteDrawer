import SwiftUI

/// Settings › Apple Pencil › Gesture cheat sheet (E10): every Pencil and finger gesture in one list.
struct GestureCheatSheet: View {
    struct Entry: Identifiable {
        let gesture: String
        let does: String
        var id: String { gesture }
    }
    struct GestureGroup: Identifiable {
        let title: String
        let symbol: String
        let entries: [Entry]
        var id: String { title }
    }

    static let groups: [GestureGroup] = [
        GestureGroup(title: "Apple Pencil on the page", symbol: "applepencil", entries: [
            Entry(gesture: "Double-tap", does: "The action chosen for writing or drawing in Settings › Apple Pencil"),
            Entry(gesture: "Squeeze", does: "Opens the squeeze menu for writing, drawing or reading"),
            Entry(gesture: "Squeeze, hold and roll", does: "A dial: brush size, or steps through undo, one tick at a time"),
            Entry(gesture: "Squeeze, hold and sweep sideways", does: "Turns the page"),
            Entry(gesture: "Barrel roll", does: "Turns brushes whose tip follows the Pencil"),
        ]),
        GestureGroup(title: "Hovering", symbol: "hand.point.up.left", entries: [
            Entry(gesture: "Hold the Pencil almost flat", does: "Shows the writing guides while it stays flat"),
            Entry(gesture: "Hover still over a quote", does: "The paragraph it came from in the book"),
            Entry(gesture: "Hover still over an index line", does: "That page's fields and tags"),
            Entry(gesture: "Quick sideways sweep, held high", does: "Turns the page"),
            Entry(gesture: "Small loop, held high", does: "Opens quick actions"),
        ]),
        GestureGroup(title: "Draw a command", symbol: "scribble.variable", entries: [
            Entry(gesture: "Square", does: "Adds a checkbox"),
            Entry(gesture: "Arrow", does: "Opens links to link a page"),
            Entry(gesture: "Loop", does: "Selects what is inside it, on the current layer"),
            Entry(gesture: "Crescent", does: "Writes today's moon"),
            Entry(gesture: "Line", does: "Starts a new section"),
            Entry(gesture: "Zigzag", does: "Undoes"),
            Entry(gesture: "Your sigils", does: "A template page, a page such as an index, or a shortcut"),
        ]),
        GestureGroup(title: "Precision drawing", symbol: "pencil.and.ruler", entries: [
            Entry(gesture: "Pen: tap, or drag while placing", does: "A point, or a point with handles"),
            Entry(gesture: "Pen: tap the first point", does: "Closes the shape"),
            Entry(gesture: "Pen: double-tap a point", does: "Switches smooth and corner"),
            Entry(gesture: "Pen: drag the curve", does: "Adds a point there"),
            Entry(gesture: "Lasso handles", does: "Square corner resizes, round knob rotates and settles on right angles"),
        ]),
        GestureGroup(title: "Fingers", symbol: "hand.raised", entries: [
            Entry(gesture: "Two fingers held on the page (Page only)", does: "Turn pages, add a page or show the toolbar"),
            Entry(gesture: "Pinch and drag", does: "Zoom and move the page"),
            Entry(gesture: "Touch and hold a template", does: "Edit it, or update pages made from it"),
            Entry(gesture: "Touch and hold a paper finish", does: "Use it on this page only"),
            Entry(gesture: "Ribbon: pull down, push up", does: "Mark this page, or take the ribbon off"),
            Entry(gesture: "Tool island handle: drag, double-tap, hold", does: "Move it, send it back, or dock it to an edge"),
        ]),
        GestureGroup(title: "Reading", symbol: "book", entries: [
            Entry(gesture: "Select text", does: "Highlight, Underline, Quote to notes or Remove mark"),
            Entry(gesture: "Select on an Original PDF page", does: "The same marks, from the bar under the page"),
            Entry(gesture: "Swipe, or tap a side (page by page)", does: "Turns the page; pull past the end for the next chapter"),
            Entry(gesture: "Tap the middle of the text", does: "Shows or hides the reader's controls"),
            Entry(gesture: "Tap a note number, link or picture", does: "Shows the note, goes there, or opens the picture to zoom"),
            Entry(gesture: "Drag the scrubber", does: "Shows the chapter at that place; let go to go there"),
            Entry(gesture: "Arrow keys, space, Page Up and Down", does: "Turn pages with a keyboard"),
        ]),
    ]

    var body: some View {
        List {
            ForEach(Self.groups) { group in
                Section {
                    ForEach(group.entries) { entry in
                        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                            Text(entry.gesture).manuscriptText(.headline)
                            Text(entry.does).manuscriptNote(.callout)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Label(group.title, systemImage: group.symbol).rubricHeading()
                }
                .listRowBackground(ReleaseAppearance.panel)
            }
        }
        .manuscriptList()
        .navigationTitle("Gesture cheat sheet")
    }
}

/// A short tour of what is new, shown once after an update (E10) and kept in Settings › Help.
enum WhatsNew {
    /// Changes when a build brings new things worth a tour.
    static let edition = "scan-paper"
    static let storageKey = "grimoire.whatsnew.seen"

    struct Page: Identifiable {
        let symbol: String
        let title: String
        let text: String
        var id: String { title }
    }

    static let pages: [Page] = [
        Page(symbol: "doc.viewfinder", title: "Scan paper pages",
             text: "Pages from your paper notebooks can join the ones here. Page menu › Page › Scan paper pages uses the camera, photos or a PDF. Send each page to the notebook of its topic, then write over it with any pen. The eraser never touches the paper's own ink. Search doesn't read scans yet."),
        Page(symbol: "signpost.right", title: "Take the tour",
             text: "A walk through Grimoire a step at a time: writing, pages, reading, finding things and keeping your work safe. It picks up where you left it. Settings › Help › Take the tour, or type tour in the command palette."),
        Page(symbol: "note.text", title: "Notes on highlights",
             text: "In a book's Highlights and bookmarks, Add note writes a note on any highlight. The note travels with it into every export."),
        Page(symbol: "square.and.arrow.up", title: "Highlights out of the app",
             text: "Export a book's highlights and notes as Markdown, Markdown for Obsidian, a CSV spreadsheet or JSON. JSON from this or another copy of the book can be imported back."),
        Page(symbol: "arrow.triangle.branch", title: "Highlights that survive changes",
             text: "When a book is refreshed, highlights find their words again. One that moved says Text changed since marked; one that can't be found waits under Unanchored instead of being lost."),
        Page(symbol: "doc.on.doc", title: "One copy of each book",
             text: "Importing a book you already have opens the copy in the Library instead of making a second one."),
        Page(symbol: "circle.fill", title: "True black",
             text: "Reader › AA › Color › Black: a fully black page for reading in the dark, on top of Night and Midnight."),
        Page(symbol: "books.vertical", title: "This book or all books",
             text: "In Text and font, choose This book to keep the settings for one book, or All books for every book without settings of its own."),
        Page(symbol: "book.closed", title: "The book first",
             text: "A book fills the screen. Pull the tab at the right edge to slide in its notes, the notebook open now or another, and drag the panel's edge to choose how much it covers. The book's pages stay put underneath."),
        Page(symbol: "book.pages", title: "Real pages",
             text: "Pages are counted for the whole book, so the footer reads page 112 of 384, the contents show each chapter's page and Go to page takes you there. Your place stays put between chapters, when you rotate and when you change the type."),
        Page(symbol: "scroll", title: "Set like an old book",
             text: "Type › Set like an old book: old paper with a faint grain, Hoefler Text, a red first letter under an ornament, old-style numbers, the chapter at the head of each page and the page edges at the side."),
        Page(symbol: "photo.on.rectangle", title: "Cleaner PDF books",
             text: "PDF books keep their pictures and symbols, leave out running heads and page numbers, and set footnotes apart. In a PDF book already in the Library, More › Read the PDF again remakes it and keeps your highlights and place."),
        Page(symbol: "gauge.with.dots.needle.67percent", title: "How smooth is it",
             text: "Settings › About › Smoothness check times writing, drawing, reading or turning pages for as long as you choose, with how long each lift of the Pencil takes, and the Performance benchmark now times the book reader too."),
        Page(symbol: "moonphase.waxing.gibbous", title: "Moon widgets",
             text: "Add Grimoire's Moon widget to the Home or Lock Screen: today's moon, how much is lit, the next full or new moon and the next sabbat. Hold it and choose Edit Widget for the southern hemisphere. The Continue widget opens the page you were on."),
        Page(symbol: "square.stack.3d.up", title: "Shortcuts and Siri",
             text: "In the Shortcuts app: Today's Moon, Continue Writing, Open Notebook, New Page from Template and Open Moon Calendar. Ask Siri \u{201C}What's the moon in Grimoire\u{201D}."),
        Page(symbol: "book.pages", title: "Reading without the frame",
             text: "Tap the middle of a page to hide the controls, or let them step aside as you read. Scrolling runs on into the next chapter, and page by page can slide, curl or turn at once, with wider tap zones and keys."),
        Page(symbol: "clock", title: "Where you are in a book",
             text: "The footer shows how far through the book you are and the time left in the chapter and the book, from your own pace. Drag the scrubber to see the chapter, and Back returns you after any jump."),
        Page(symbol: "list.bullet.indent", title: "Contents, notes and bookmarks",
             text: "Contents shows sections, where you are and how much of each chapter you have read. Notes open over the text, links and pictures work, and bookmarks sit beside your highlights."),
        Page(symbol: "textformat", title: "Set the text your way",
             text: "Indented paragraphs, hyphenation, a line length, a large first letter, curly quotes, Dusk and System colors, and one or two pages side by side. Refresh an EPUB from its file to gain lists, tables and notes."),
        Page(symbol: "applepencil.and.scribble", title: "Tune the Pencil to your hand",
             text: "Settings › Apple Pencil › Pencil practice shows what the Pencil just did, how close a shape came, and a sensitivity for each gesture. The gesture cheat sheet lists them all."),
        Page(symbol: "moon.stars", title: "Moon and sabbat calendar",
             text: "Each day's moon, the eight sabbats for your hemisphere, and the pages made that day. Tap a day to open its pages or start one from a template."),
        Page(symbol: "tablecells", title: "Correspondence tables",
             text: "Sidebar › Grimoire › Correspondences: herbs, crystals, planets, colors or your own tables, with columns. Entries link to pages, index pages can show their columns, and choice fields can offer their entries."),
        Page(symbol: "seal", title: "Sacred geometry",
             text: "Figures… on the Pen and Grid tools: polygons and stars, vesica piscis, seed and flower of life, planetary squares with a sigil traced from a word, and a letter wheel, added as editable curves."),
        Page(symbol: "checklist", title: "Actions and weekly review",
             text: "Sidebar › Work › Actions gathers every checkbox from every notebook, to tick off there or on the page. Sidebar › Work › Weekly review lists the week's pages, open actions and moons, and can become a page."),
        Page(symbol: "book", title: "Reading",
             text: "Mark text on Original PDF pages, search inside every book from the Library, see how far you have read on its card, and export a book's highlights as notes pages or Markdown."),
        Page(symbol: "lifepreserver", title: "Safer changes",
             text: "Updating pages in every notebook runs in the background with a safety copy and Undo. A template edit picks up again after the app quits, and notebooks keep their Library space in backups."),
    ]
}

/// The tour as a list, for Settings › Help.
struct WhatsNewList: View {
    var body: some View {
        List(WhatsNew.pages) { page in
            Label {
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                    Text(page.title).manuscriptText(.headline)
                    Text(page.text).manuscriptNote(.callout)
                }
            } icon: { Image(systemName: page.symbol).foregroundStyle(ReleaseAppearance.accent) }
            .listRowBackground(ReleaseAppearance.panel)
        }
        .manuscriptList()
        .navigationTitle("What's new")
    }
}

struct WhatsNewView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: ReleaseAppearance.Spacing.inset) {
                TabView(selection: $index) {
                    ForEach(Array(WhatsNew.pages.enumerated()), id: \.offset) { offset, page in
                        VStack(spacing: ReleaseAppearance.Spacing.inset) {
                            Image(systemName: page.symbol)
                                .font(.grimoireSymbol(size: 54))
                                .foregroundStyle(ReleaseAppearance.gilt)
                                .accessibilityHidden(true)
                            Text(page.title).manuscriptText(.title)
                                .multilineTextAlignment(.center)
                            Text(page.text).manuscriptText(.body).foregroundStyle(ReleaseAppearance.inkMuted)
                                .multilineTextAlignment(.center).frame(maxWidth: 460)
                        }
                        .padding(ReleaseAppearance.Spacing.section)
                        .tag(offset)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: .always))
                HStack {
                    Button("Skip") { dismiss() }
                    Spacer()
                    if index + 1 < WhatsNew.pages.count {
                        Button("Next") { withAnimation(.calm(.default, reduceMotion: reduceMotion)) { index += 1 } }.grimoirePrimaryButton()
                    } else {
                        Button("Done") { dismiss() }.grimoirePrimaryButton()
                    }
                }
                .padding(.horizontal, ReleaseAppearance.Spacing.section).padding(.bottom, ReleaseAppearance.Spacing.section)
            }
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
            .grimoireSheetSurface().tint(ReleaseAppearance.accent)
            .navigationTitle("What's new")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
