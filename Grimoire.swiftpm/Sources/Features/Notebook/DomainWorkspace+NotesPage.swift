import SwiftUI

/// The notes panel beside a book has no top bar, so its page is adjusted from one button:
/// zoom, the paper and the size of its lines, with the guides and page setup a tap further.
extension DomainWorkspace {
    static let notesPaperStyles: [NotebookPaperStyle] = [.blank, .ruled, .grid, .dotted]
    static let notesLineRange: ClosedRange<Double> = 12...72

    var notesPageButton: some View {
        tool("doc.badge.gearshape", "Page settings", active: adjustingNotesPage) { adjustingNotesPage = true }
            .popover(isPresented: $adjustingNotesPage, arrowEdge: .top) {
                ScrollView { notesPageControls }
                    .frame(idealWidth: 340, idealHeight: 620)
                    .presentationCompactAdaptation(.popover)
            }
    }

    var notesPageControls: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("This page").font(.headline)
            notesZoomRow
            Divider()
            notesPaperRow
            if NotebookPaperStyle(stored: page.paperStyle) != .blank {
                notesLineRow
            }
            Toggle("Endless page", isOn: Binding(get: { page.kind == .infinite },
                                                 set: { on in edit { $0.kind = on ? .infinite : .fixed } }))
            Text("An endless page grows as you write near its foot.")
                .font(.caption).foregroundStyle(.secondary)
            notesPageLinks
            if readingBookID != nil {
                Divider()
                Text("Reading layout").font(.headline)
                Text("Divider position and layout are saved for this book and notebook.")
                    .font(.caption).foregroundStyle(.secondary)
                Toggle("Notes below the book", isOn: Binding(
                    get: { readingSplit.below }, set: { readingSplit.below = $0 }
                ))
                Button("Reset divider") {
                    var split = readingSplit
                    split.width = 2.0 / 3.0
                    split.height = 0.5
                    readingSplit = split
                }.frame(minHeight: 44)
                Toggle("Notes follow the book", isOn: $notesFollowBook)
                Text("When the book reaches a passage you quoted, the notes turn to its page. Not while you are writing.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(18)
    }

    var notesZoomRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Zoom").font(.subheadline.weight(.semibold))
            HStack(spacing: 10) {
                notesStepButton("minus.magnifyingglass", "Zoom out") { zoomNotes(0.8) }
                Button { NotificationCenter.default.post(name: DynamicSurface.fitPage, object: nil) } label: {
                    Text("Fit").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Fit the page")
                notesStepButton("plus.magnifyingglass", "Zoom in") { zoomNotes(1.25) }
            }
            Text("Pinch with two fingers to zoom too.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    var notesPaperRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Paper").font(.subheadline.weight(.semibold))
            Picker("Paper", selection: paperStyleBinding) {
                ForEach(Self.notesPaperStyles) { style in
                    Text(style.rawValue).tag(style)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    var notesLineRow: some View {
        let spacing = page.guideSpacing
        let millimetres = String(format: "%.1f mm", spacing / 72 * 25.4)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Line size").font(.subheadline.weight(.semibold))
            HStack(spacing: 10) {
                notesStepButton("minus", "Smaller lines") { stepNotesLines(-2) }
                Text(millimetres)
                    .font(.body.monospacedDigit())
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel("Line size \(millimetres)")
                notesStepButton("plus", "Larger lines") { stepNotesLines(2) }
            }
            PaperSpacingPicker(spacing: Binding(get: { page.paperSpacing },
                                                set: { value in edit { $0.paperSpacing = value } }))
        }
    }

    var notesPageLinks: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button("Calligraphy guides…") { openFromNotesPage { editingRuling = true } }
                .frame(minHeight: 40)
            Button("Page setup…") { openFromNotesPage { editingPageSettings = true } }
                .frame(minHeight: 40)
        }
    }

    func notesStepButton(_ symbol: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .frame(width: 52, height: 44)
        }
        .buttonStyle(.bordered)
        .accessibilityLabel(title)
    }

    /// Add page beside a book: a page like this one, or an endless page that grows as you
    /// write, for notes that run on through a chapter.
    var notesAddPageMenu: some View {
        Menu {
            Button("Page", systemImage: "doc") { newPage() }
            Button("Endless page", systemImage: "arrow.down.doc") { newEndlessPage() }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 19, weight: .medium))
                .frame(width: 44, height: 44)
                .foregroundStyle(Color.primary)
                .contentShape(Rectangle())
        }
        .grimoireTip("Add page")
        .accessibilityLabel("Add page")
    }

    func newEndlessPage() {
        newPage()
        // One undo step: the new page is endless from the start.
        var endless = page
        endless.kind = .infinite
        model.amend([.replacePage(endless)])
    }

    /// The quotes on the notes page, each a way back to its passage in the book.
    @ViewBuilder var notesQuotesMenu: some View {
        let quotes = Self.quotes(on: page)
        if !quotes.isEmpty {
            Menu {
                Section("Back to the book") {
                    ForEach(quotes, id: \.id) { quote in
                        Button(Self.quoteTitle(quote.text), systemImage: "text.quote") { notesExpanded = false; bookJump = quote.link }
                    }
                }
            } label: {
                Image(systemName: "text.quote")
                    .font(.system(size: 19, weight: .medium))
                    .frame(width: 44, height: 44)
                    .foregroundStyle(Color.primary)
                    .contentShape(Rectangle())
            }
            .grimoireTip("Quotes on this page")
            .accessibilityLabel("Quotes on this page")
        }
    }

    /// A quote's first words and where it came from, for the menu.
    static func quoteTitle(_ text: String) -> String {
        let lines = text.split(separator: "\n")
        let passage = lines.first.map(String.init) ?? text
        let trimmed = passage.trimmingCharacters(in: CharacterSet(charactersIn: "“”\" "))
        let start = trimmed.count > 48 ? String(trimmed.prefix(48)) + "…" : trimmed
        let source = lines.count > 1 ? String(lines[1]).replacingOccurrences(of: "*", with: "") : ""
        let page = source.range(of: "p. ").map { " · " + String(source[$0.lowerBound...]) } ?? ""
        return start + page
    }

    func zoomNotes(_ factor: Double) {
        NotificationCenter.default.post(name: DynamicSurface.padZoom, object: factor)
    }

    func stepNotesLines(_ step: Double) {
        let next = min(Self.notesLineRange.upperBound, max(Self.notesLineRange.lowerBound, page.guideSpacing + step))
        guard next != page.guideSpacing else { return }
        edit { $0.paperSpacing = next == 32 ? nil : next }
        Haptics.selection()
    }

    func openFromNotesPage(_ open: @escaping () -> Void) {
        adjustingNotesPage = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: open)
    }
}
