import SwiftUI

/// Shown on a page of the swatch book: how to add an ink, and the list to choose from.
struct SwatchBookBanner: View {
    let count: Int
    let full: Bool
    let choose: () -> Void
    let addPage: () -> Void

    var body: some View {
        HStack(spacing: ReleaseAppearance.Spacing.panel) {
            Image(systemName: "swatchpalette").foregroundStyle(ReleaseAppearance.accent).accessibilityHidden(true)
            Text(full ? "Swatch book · every row is used" : "Swatch book · write in an empty row to add your pen")
                .manuscriptText(.subheadline).fontWeight(.semibold)
                .fixedSize(horizontal: false, vertical: true)
            if count > 0 { Button("Choose a pen", action: choose).grimoireSecondaryButton() }
            if full { Button("New page", action: addPage).grimoireSecondaryButton() }
        }
        .padding(.horizontal, ReleaseAppearance.Spacing.panel).padding(.vertical, ReleaseAppearance.Spacing.control)
        .background(ReleaseAppearance.chrome, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card).strokeBorder(ReleaseAppearance.border).allowsHitTesting(false))
        .foregroundStyle(ReleaseAppearance.ink)
        .accessibilityElement(children: .contain)
    }
}

/// The page's swatches as a list: the way to pick one up with the Pencil or VoiceOver.
struct SwatchListSheet: View {
    @Environment(\.dismiss) private var dismiss
    let swatches: [InkSwatch]
    let pick: (InkSwatch) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(swatches) { swatch in
                        Button {
                            dismiss()
                            pick(swatch)
                        } label: {
                            row(swatch)
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityHint("Picks up this ink and pen")
                    }
                } footer: {
                    Text("On the page, tap a swatch with a finger to pick it up.").manuscriptNote()
                }
                .listRowBackground(ReleaseAppearance.panel)
            }
            .manuscriptList()
            .navigationTitle("Choose a pen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .grimoireSheetSurface()
    }

    private func row(_ swatch: InkSwatch) -> some View {
        HStack(spacing: ReleaseAppearance.Spacing.panel) {
            PenStrokeSample(kind: swatch.profile?.pen ?? .fountain, width: min(18, max(1.5, swatch.width)),
                            angle: swatch.profile?.nib.map { -$0.angle * 180 / .pi } ?? PenFeel.blackletterAngle)
                .fill(ink(swatch))
                .frame(width: 72, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                Text(swatch.inkName).manuscriptText(.body)
                Text(swatch.detail()).manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
            Spacer(minLength: ReleaseAppearance.Spacing.control)
            Text(swatch.day()).manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
        }
        .frame(minHeight: ReleaseAppearance.touchTarget)
        .contentShape(Rectangle())
    }

    private func ink(_ swatch: InkSwatch) -> Color {
        guard swatch.rgb.count == 3 else { return ReleaseAppearance.ink }
        return Color(red: swatch.rgb[0], green: swatch.rgb[1], blue: swatch.rgb[2]) // content color
    }
}

extension DomainWorkspace {
    /// The list of swatches, kept apart from the workspace's own long chain of sheets.
    var swatchBookLayer: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .sheet(isPresented: $choosingSwatch) {
                SwatchListSheet(swatches: page.swatches ?? [], pick: { pickUpSwatch($0) })
            }
            .onChange(of: activeWritingPresetID) { _, id in
                // Another pen was chosen on the swatch page: that is the one to keep.
                if page.swatches != nil, id != carriedSwatch?.id { carriedSwatch = nil }
            }
    }

    /// Opens this notebook's swatch book, or starts one after the current page.
    func openSwatchBook() {
        closePanels()
        if let book = model.document.swatchPage {
            if book.id == page.id { showToast("Write in an empty row to add the pen you hold", symbol: "swatchpalette") } else { selectPage(book.id) }
        } else {
            addSwatchPage()
        }
    }

    func addSwatchPage() {
        var pen = DomainLayer.vectorInk()
        if let layer = currentLayer, layer.kind == .vectorInk, !Highlighter.isHighlighter(layer) {
            pen.vectorBrushProfile = layer.vectorBrushProfile
            pen.brushSize = layer.brushSize
        }
        let made = SwatchBook.page(like: page, pen: pen)
        model.execute([.insertPage(made, after: page.id), .selectPage(made.id)])
        setToolMode(.write)
        Haptics.tap()
    }

    /// Writing that was moved or undone while another page was open is listed again.
    func refreshSwatches() {
        guard page.swatches != nil else { return }
        let refreshed = SwatchBook.refreshed(page)
        if refreshed != page { model.execute([.replacePage(refreshed)]) }
    }

    func pickUpSwatch(at point: CGPoint, on pageID: UUID) {
        guard !transforming, !drawingCommand, let book = model.document.pages.first(where: { $0.id == pageID }),
              let swatch = SwatchBook.swatch(atHeight: Double(point.y) * book.height, in: book) else { return }
        pickUpSwatch(swatch)
    }

    /// The same ink, width and nib. The pen belongs to a page's layer, so it is also taken along to
    /// the next page that is opened.
    func pickUpSwatch(_ swatch: InkSwatch) {
        let preset = swatch.preset
        guard preset.valid else { return }
        endHighlighter()
        carriedSwatch = preset
        applyWritingPreset(preset)
        Haptics.selection()
        showToast("Picked up \(swatch.inkName), \(swatch.detail())", symbol: "pencil.tip")
    }

    func carrySwatch() {
        guard carriedSwatch != nil else { return }
        // After the page has chosen its own layer and pen.
        DispatchQueue.main.async {
            guard page.swatches == nil, let preset = carriedSwatch else { return }
            carriedSwatch = nil
            applyWritingPreset(preset)
        }
    }
}
