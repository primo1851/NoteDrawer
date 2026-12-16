import SwiftUI

/// The notes panel beside a book has no top bar, so its page is adjusted from one button:
/// zoom, the paper and the size of its lines, with the guides and page setup a tap further.
extension DomainWorkspace {
    static let notesPaperStyles: [NotebookPaperStyle] = [.blank, .ruled, .grid, .dotted]
    static let notesLineRange: ClosedRange<Double> = 12...72

    var notesPageButton: some View {
        tool("textformat.size", "Adjust page", active: adjustingNotesPage) { adjustingNotesPage = true }
            .popover(isPresented: $adjustingNotesPage, arrowEdge: .top) {
                notesPageControls
                    .frame(width: 320)
                    .presentationCompactAdaptation(.popover)
            }
    }

    var notesPageControls: some View {
        VStack(alignment: .leading, spacing: 16) {
            notesZoomRow
            Divider()
            notesPaperRow
            if NotebookPaperStyle(stored: page.paperStyle) != .blank {
                notesLineRow
            }
            Divider()
            notesPageLinks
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
