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
            Entry(gesture: "Swipe, or tap an edge (page by page)", does: "Turns the page; pull past the end for the next chapter"),
        ]),
    ]

    var body: some View {
        List {
            ForEach(Self.groups) { group in
                Section {
                    ForEach(group.entries) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.gesture).font(.callout.weight(.semibold))
                            Text(entry.does).font(.callout).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Label(group.title, systemImage: group.symbol)
                }
                .listRowBackground(ReleaseAppearance.panel)
            }
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("Gesture cheat sheet")
    }
}

/// A short tour of what is new, shown once after an update (E10) and kept in Settings › About.
enum WhatsNew {
    /// Changes when a build brings new things worth a tour.
    static let edition = "E10-E12"
    static let storageKey = "grimoire.whatsnew.seen"

    struct Page: Identifiable {
        let symbol: String
        let title: String
        let text: String
        var id: String { title }
    }

    static let pages: [Page] = [
        Page(symbol: "applepencil.and.scribble", title: "Tune the Pencil to your hand",
             text: "Settings › Apple Pencil › Pencil practice shows what the Pencil just did, how close a shape came, and a sensitivity for each gesture. The gesture cheat sheet lists them all."),
        Page(symbol: "moon.stars", title: "Moon and sabbat calendar",
             text: "Each day's moon, the eight sabbats for your hemisphere, and the pages made that day. Tap a day to open its pages or start one from a template."),
        Page(symbol: "tablecells", title: "Correspondence tables",
             text: "More › Correspondences: herbs, crystals, planets, colours or your own tables, with columns. Entries link to pages, index pages can show their columns, and choice fields can offer their entries."),
        Page(symbol: "seal", title: "Sacred geometry",
             text: "Figures… on the Pen and Grid tools: polygons and stars, vesica piscis, seed and flower of life, planetary squares with a sigil traced from a word, and a letter wheel, added as editable curves."),
        Page(symbol: "checklist", title: "Actions and weekly review",
             text: "More › Actions gathers every checkbox from every notebook, to tick off there or on the page. More › Weekly review lists the week's pages, open actions and moons, and can become a page."),
        Page(symbol: "book", title: "Reading",
             text: "Mark text on Original PDF pages, search inside every book from the Library, see how far you have read on its card, and export a book's highlights as notes pages or Markdown."),
        Page(symbol: "lifepreserver", title: "Safer changes",
             text: "Updating pages in every notebook runs in the background with a safety copy and Undo. A template edit picks up again after the app quits, and notebooks keep their Library space in backups."),
    ]
}

/// The tour as a list, for Settings › About.
struct WhatsNewList: View {
    var body: some View {
        List(WhatsNew.pages) { page in
            Label {
                VStack(alignment: .leading, spacing: 3) {
                    Text(page.title).font(.callout.weight(.semibold))
                    Text(page.text).font(.callout).foregroundStyle(.secondary)
                }
            } icon: { Image(systemName: page.symbol).foregroundStyle(ReleaseAppearance.accent) }
            .listRowBackground(ReleaseAppearance.panel)
        }
        .scrollContentBackground(.hidden)
        .navigationTitle("What's new")
    }
}

struct WhatsNewView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                TabView(selection: $index) {
                    ForEach(Array(WhatsNew.pages.enumerated()), id: \.offset) { offset, page in
                        VStack(spacing: 16) {
                            Image(systemName: page.symbol)
                                .font(.system(size: 54))
                                .foregroundStyle(ReleaseAppearance.accent)
                                .accessibilityHidden(true)
                            Text(page.title).font(.system(.title2, design: .serif).weight(.semibold))
                                .multilineTextAlignment(.center)
                            Text(page.text).font(.body).foregroundStyle(.secondary)
                                .multilineTextAlignment(.center).frame(maxWidth: 460)
                        }
                        .padding(24)
                        .tag(offset)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .indexViewStyle(.page(backgroundDisplayMode: .always))
                HStack {
                    Button("Skip") { dismiss() }
                    Spacer()
                    if index + 1 < WhatsNew.pages.count {
                        Button("Next") { withAnimation { index += 1 } }.buttonStyle(.borderedProminent)
                    } else {
                        Button("Done") { dismiss() }.buttonStyle(.borderedProminent)
                    }
                }
                .padding(.horizontal, 24).padding(.bottom, 20)
            }
            .navigationTitle("What's new")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
