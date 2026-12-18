import SwiftUI

/// Reading controls shared by the notebook and the notes beside a book.
extension DomainWorkspace {
    static let notesLineRange: ClosedRange<Double> = 12...72

    var notesPageButton: some View {
        tool("doc.badge.gearshape", "Page settings", active: editingPageSettings) {
            closeFloatingPanels()
            editingPageSettings = true
        }
    }

    private func splitPreview(_ layout: ReadingSplit.Layout) -> some View {
        RoundedRectangle(cornerRadius: 4)
            .fill(Color.secondary.opacity(0.25))
            .frame(width: 52, height: 22)
            .overlay(alignment: notesLeading ? .leading : .trailing) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(ReleaseAppearance.accent)
                    .frame(width: 52 * CGFloat(layout.notesShare))
            }
            .accessibilityHidden(true)
    }

    var readingLayoutControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            if readingBookID != nil {
                Text("Writing space").font(.subheadline.weight(.semibold))
                HStack {
                    ForEach(ReadingSplit.Layout.allCases, id: \.self) { layout in
                        let chosen = readingSplit.width == layout.notesShare
                            && readingSplit.height == min(ReadingSplit.heights.upperBound, layout.notesShare)
                        Button {
                            readingSplit.apply(layout)
                            notesExpanded = false
                        } label: {
                            VStack(spacing: 6) {
                                splitPreview(layout)
                                Text(layout.rawValue)
                                    .font(.subheadline.weight(chosen ? .semibold : .regular))
                            }
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(chosen ? ReleaseAppearance.selection : ReleaseAppearance.tile,
                                            in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("reading.layout." + layout.rawValue)
                        .accessibilityAddTraits(chosen ? .isSelected : [])
                    }
                }
                Text("The colored area shows your notebook. Choose Write for more room or drag the divider. This pair remembers the layout and zoom.")
                    .font(.caption).foregroundStyle(.secondary)
                LabeledContent("Notes side") {
                    Picker("Notes side", selection: $notesLeading) {
                        Text("Left").tag(workspaceDirection == .leftToRight)
                        Text("Right").tag(workspaceDirection == .rightToLeft)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 190)
                }
                Toggle("Notes below the book in portrait", isOn: Binding(
                    get: { readingSplit.below }, set: { readingSplit.below = $0 }
                ))
                Button("Reset divider") {
                    var split = readingSplit
                    split.width = 2.0 / 3.0
                    split.height = 0.5
                    readingSplit = split
                }.buttonStyle(.borderless).frame(minHeight: 44)
                Toggle("Notes follow the book", isOn: $notesFollowBook)
                Text("When the book reaches a passage you quoted, the notes turn to its page. Not while you are writing.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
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

    func openQuoteSource(_ link: BookLink) {
        // Check other destinations before leaving the current notebook.
        guard readingBookID == link.bookID || BookLibrary(notebooks: model.root).load(link.bookID) != nil else {
            showToast("Restore the original book to open this quote.", symbol: "book.closed")
            return
        }
        notesExpanded = false
        notesOpen = true
        readingBookID = link.bookID
        bookJump = link
    }

    /// The quotes on the notes page, each a way back to its passage in the book.
    @ViewBuilder var notesQuotesMenu: some View {
        let quotes = Self.quotes(on: page)
        if !quotes.isEmpty {
            Menu {
                Section("Back to the book") {
                    ForEach(quotes, id: \.id) { quote in
                        Button(Self.quoteTitle(quote.text), systemImage: "text.quote") {
                            openQuoteSource(quote.link)
                        }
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
}
