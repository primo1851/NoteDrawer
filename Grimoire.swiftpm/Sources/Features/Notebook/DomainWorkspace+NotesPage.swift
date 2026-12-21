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

    private func layoutGeometry(_ preset: ReadingSplit.Layout? = nil) -> ReadingGeometry {
        var split = readingSplit
        if let preset { split.apply(preset) }
        return ReadingGeometry(width: readingAreaSize.width, height: readingAreaSize.height, split: split)
    }

    private func splitPreview(_ geometry: ReadingGeometry, chosen: Bool) -> some View {
        let vertical = geometry.axis == .vertical
        let edge: Alignment = vertical ? .bottom : (notesLeading ? .leading : .trailing)
        let share = CGFloat(geometry.panelShare)
        return RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card)
            .fill(ReleaseAppearance.inkMuted.opacity(0.25))
            .frame(width: 52, height: 30)
            .overlay(alignment: edge) {
                RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card)
                    .fill(ReleaseAppearance.accent)
                    .frame(width: vertical ? 52 : 52 * share, height: vertical ? 30 * share : 30)
            }
            .overlay {
                if chosen {
                    RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card).inset(by: -3)
                        .stroke(ReleaseAppearance.ink, lineWidth: 1.5)
                }
            }
            .accessibilityHidden(true)
    }

    private func presetButton(_ layout: ReadingSplit.Layout) -> some View {
        let geometry = layoutGeometry(layout)
        let chosen = readingSplit.width == layout.notesShare
            && readingSplit.height == min(ReadingSplit.heights.upperBound, layout.notesShare)
        let extent = Int(geometry.contentExtent.rounded())
        let axis = geometry.axis == .vertical ? "high" : "wide"
        return Button {
            readingSplit.apply(layout)
            notesExpanded = false
        } label: {
            VStack(spacing: 6) {
                splitPreview(geometry, chosen: chosen)
                Text(layout.rawValue).manuscriptText(.subheadline).fontWeight(chosen ? .semibold : .regular)
                Text("\(extent) pt").manuscriptText(.caption).monospacedDigit().foregroundStyle(ReleaseAppearance.inkMuted)
            }
            .padding(.vertical, ReleaseAppearance.Spacing.control)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(chosen ? ReleaseAppearance.selection : ReleaseAppearance.tile,
                        in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(layout.rawValue)
        .accessibilityValue("Notebook \(extent) points \(axis)")
        .accessibilityIdentifier("reading.layout." + layout.rawValue)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    @ViewBuilder private var writingSpaceOptions: some View {
        let current = layoutGeometry()
        if current.axis == .overlay {
            Text("Notes already fill this window.").manuscriptText(.subheadline)
        } else {
            let limited = layoutGeometry(.study).contentExtent.rounded() == layoutGeometry(.write).contentExtent.rounded()
            let row = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
            row {
                ForEach(ReadingSplit.Layout.allCases, id: \.self) { layout in
                    presetButton(layout)
                }
            }
            if limited {
                Text("Study and Write use the same space in this window.")
                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                if !notesExpanded && notesOpen {
                    Button("Expand notes", systemImage: "arrow.up.left.and.arrow.down.right") {
                        editingPageSettings = false
                        notesExpanded = true
                    }
                    .buttonStyle(.borderless)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("reading.layout.expand")
                }
            } else {
                Text(current.axis == .vertical ? "Notebook height below the book, excluding the divider." :
                        "Notebook width beside the book, excluding the divider.")
                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
        }
    }

    var readingLayoutControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            if readingBookID != nil {
                Text("Writing space").manuscriptText(.subheadline).fontWeight(.semibold)
                if readingAreaSize != .zero { writingSpaceOptions }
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
                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
        }
    }

    var notesZoomRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Zoom").manuscriptText(.subheadline).fontWeight(.semibold)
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
                .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
        }
    }

    var notesLineRow: some View {
        let spacing = page.guideSpacing
        let millimetres = String(format: "%.1f mm", spacing / 72 * 25.4)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Line size").manuscriptText(.subheadline).fontWeight(.semibold)
            HStack(spacing: 10) {
                notesStepButton("minus", "Smaller lines") { stepNotesLines(-2) }
                Text(millimetres)
                    .manuscriptText(.body).monospacedDigit()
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
                .font(.grimoireSymbol(size: 18, weight: .medium))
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
                .font(.grimoireSymbol(size: 19, weight: .medium))
                .frame(width: 44, height: 44)
                .foregroundStyle(ReleaseAppearance.ink)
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
                    .font(.grimoireSymbol(size: 19, weight: .medium))
                    .frame(width: 44, height: 44)
                    .foregroundStyle(ReleaseAppearance.ink)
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
