import SwiftUI
import UIKit

/// The page as it might look in 1, 50, 150 or 300 years (KAN-149). It shows pictures of the page,
/// so nothing in the notebook changes and closing it leaves the page as it was.
@MainActor struct AgedPageSheet: View {
    let page: DomainPage
    /// Exports the page as shown: how it looks, its age in words, and the format.
    let export: (InkLook, String, NotebookExportFormat) -> Void
    @Environment(\.dismiss) private var dismiss
    /// The page's own look when the sheet opened, so that every picture has the same start.
    @State private var look = InkLook.current
    @State private var position = 0.0
    /// The page at each of `PageAge.stops`. An age between two is one laid over the other, so
    /// dragging draws nothing.
    @State private var pictures: [Int: UIImage] = [:]
    @AppStorage(InkLook.switchKey) private var livingInk = true

    private var years: Double { PageAge.years(at: position) }

    var body: some View {
        NavigationStack {
            VStack(spacing: ReleaseAppearance.Spacing.inset) {
                preview
                controls
            }
            .padding(ReleaseAppearance.Spacing.inset)
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
            .grimoireSheetSurface().tint(ReleaseAppearance.accent)
            .navigationTitle("Age the page")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Menu {
                        Button("Page PDF", systemImage: NotebookExportFormat.pdf.symbol) { send(.pdf) }
                        Button("Page PNG", systemImage: NotebookExportFormat.png.symbol) { send(.png) }
                    } label: { Label("Export at this age", systemImage: "square.and.arrow.up") }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .task { await drawPictures() }
    }

    private var preview: some View {
        let mix = PageAge.mix(years)
        return ZStack {
            if let from = pictures[mix.stop] {
                Image(uiImage: from).resizable().aspectRatio(contentMode: .fit)
                if let to = pictures[mix.stop + 1] {
                    Image(uiImage: to).resizable().aspectRatio(contentMode: .fit).opacity(mix.share)
                } else if mix.share > 0 {
                    ProgressView()
                }
            } else {
                ReleaseAppearance.panel.aspectRatio(CGFloat(page.width / page.height), contentMode: .fit)
                    .overlay { ProgressView() }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(page.name)
        .accessibilityValue(PageAge.name(years))
        .accessibilityAddTraits(.isImage)
    }

    private var controls: some View {
        VStack(spacing: ReleaseAppearance.Spacing.panel) {
            Text(PageAge.name(years)).manuscriptText(.title2).monospacedDigit()
                .accessibilityHidden(true)
            Slider(value: $position, in: 0...1)
                .accessibilityLabel("Age of the page")
                .accessibilityValue(PageAge.name(years))
            Picker("Age", selection: Binding(get: { chosenStop }, set: { position = PageAge.position(PageAge.stops[max(0, $0)]) })) {
                ForEach(PageAge.stops.indices, id: \.self) { stop in
                    Text(PageAge.name(PageAge.stops[stop])).tag(stop)
                }
            }
            .pickerStyle(.segmented)
            Text(note).manuscriptNote(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The labeled age the slider is on, or -1 between them.
    private var chosenStop: Int {
        PageAge.stops.firstIndex { abs(PageAge.position($0) - position) < 0.001 } ?? -1
    }

    private var note: String {
        if look.ages {
            return "This is only a view: your page doesn't change. The paper warms and the manuscript inks turn as conservators describe. Other colors, text and pictures stay as they are."
        }
        return livingInk
            ? "This is only a view: your page doesn't change. Calm mode or Increase Contrast keeps the ink dark, so only the paper ages."
            : "This is only a view: your page doesn't change. Only the paper ages, because Living ink is off in Settings › Drawing."
    }

    private func drawPictures() async {
        for stop in PageAge.stops.indices where pictures[stop] == nil {
            pictures[stop] = look.aged(PageAge.stops[stop]).drawing { ProofExport.thumbnail(page, maxDimension: 1400) }
            // Lets the slider move while the rest are drawn.
            try? await Task.sleep(nanoseconds: 5_000_000)
            if Task.isCancelled { return }
        }
    }

    private func send(_ format: NotebookExportFormat) {
        export(look.aged(years), PageAge.name(years), format)
    }
}
