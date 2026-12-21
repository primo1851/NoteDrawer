import SwiftUI
import UIKit

enum ReleaseAppearance {
    // The Illuminated manuscript palette (KAN-128). Every color is worked out each time it is
    // drawn, from the light or dark appearance, Increase Contrast and Calm mode, so changing any
    // of them changes the screen at once. Values and their measured contrast: ManuscriptPalette.

    /// The rubric red: section labels, links, the selected item, drop capitals; also the app tint.
    static let accent = token(.accent)
    /// Fill for primary buttons; their text is `onPrimary`.
    static let primaryFill = token(.primaryFill)
    /// Text and symbols on `primaryFill`.
    static let onPrimary = token(.onPrimary)
    /// Bars and toolbars.
    static let chrome = token(.chrome)
    /// Cards, sheets and popovers (vellum).
    static let panel = token(.panel)
    /// The screen background (parchment).
    static let shelf = token(.shelf)
    /// Wells, inactive tiles and input backgrounds.
    static let tile = token(.tile)
    /// The navigation column and page thumbnails.
    static let sidebar = token(.sidebar)
    /// Primary text and icons.
    static let ink = token(.ink)
    /// Secondary text.
    static let inkMuted = token(.inkMuted)
    /// Ornaments, symbol glyphs and pins.
    static let gilt = token(.gilt)
    /// Decorative hairlines, ornament rules and card frames; never the only mark of a control.
    static let border = token(.border)
    /// Outlines that show where a control is, such as fields and outlined buttons (3:1 or more).
    static let controlBorder = token(.controlBorder)
    /// The selected row or tool.
    static let selection = token(.selection)
    /// The notebook page's default color; unchanged until the canvas restyle (KAN-131).
    static let paper = Color(red: 0.98, green: 0.95, blue: 0.90)
    /// Behind the notebook page.
    static let desk = UIColor { traits in uiColor(.desk, traits) }
    static let deskColor = Color(uiColor: desk)

    static func scheme(_ preference: String) -> ColorScheme? {
        switch preference {
        case "Light": return .light
        case "Dark": return .dark
        default: return nil
        }
    }

    static let calmKey = "grimoire.calm"

    private static func token(_ token: PaletteToken) -> Color {
        Color(uiColor: UIColor { traits in uiColor(token, traits) })
    }

    private static func uiColor(_ token: PaletteToken, _ traits: UITraitCollection) -> UIColor {
        let variant = PaletteVariant(calm: UserDefaults.standard.bool(forKey: calmKey),
                                     increasedContrast: traits.accessibilityContrast == .high)
        return rgb(ManuscriptPalette.hex(token, traits.userInterfaceStyle == .dark ? .dark : .light, variant))
    }

    private static func rgb(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat((hex >> 16) & 255) / 255,
                green: CGFloat((hex >> 8) & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

extension View {
    /// The filled button for a screen's main action, legible in light and dark mode.
    func grimoirePrimaryButton() -> some View {
        buttonStyle(GrimoirePrimaryButtonStyle())
    }

    func grimoireSheetSurface() -> some View {
        // Small inline titles in every sheet (E17): a large title in a form sheet pushes the
        // content down for nothing.
        background(ReleaseAppearance.shelf)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(ReleaseAppearance.chrome, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}

/// A filled rubric button whose label is always `onPrimary`: the system's prominent style draws
/// white labels, which fail contrast on the light dark-mode fill.
struct GrimoirePrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.manuscript(.headline))
            .foregroundStyle(ReleaseAppearance.onPrimary)
            .padding(.horizontal, ReleaseAppearance.Spacing.inset)
            .frame(minHeight: ReleaseAppearance.touchTarget)
            .background(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).fill(ReleaseAppearance.primaryFill))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .contentShape(Rectangle())
    }
}

struct ReleasePanelTitle: View {
    let title: String
    let symbol: String

    var body: some View {
        Label(title, systemImage: symbol)
            .font(.system(.title3, design: .serif, weight: .semibold))
            .accessibilityAddTraits(.isHeader)
    }
}

struct IllustratedCoverPreview: View {
    let cover: IllustratedCover
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                ReleaseAppearance.paper
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: geometry.size.width, height: geometry.size.height)
                }
            }.clipped()
        }
        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        .task(id: cover) { image = cover.data().flatMap { UIImage(data: $0) } }
        .accessibilityHidden(true)
    }
}

struct ReleaseLayerThumbnail: View {
    let page:DomainPage
    let layer:DomainLayer
    @State private var image:UIImage?
    var body:some View {
        Group {
            if let image {Image(uiImage:image).resizable().scaledToFit()}
            else {Image(systemName:layer.kind == .group ? "folder" : "square.dashed").foregroundStyle(.secondary)}
        }.frame(width:48,height:48).background(TransparencyGrid().clipShape(RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.small)))
            .overlay(RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.small).strokeBorder(ReleaseAppearance.border,lineWidth:0.5))
            .clipShape(RoundedRectangle(cornerRadius:ReleaseAppearance.Radius.small)).accessibilityHidden(true)
            .task(id:layer) { await refresh() }
    }
    @MainActor private func refresh() async {
        guard layer.payload != nil || layer.kind == .geometry || layer.kind == .group else{image=nil;return}
        var copy=page;var item=layer;item.visible=true;item.opacity=1;item.clippedToBelow=nil;item.blendMode=nil
        copy.layers=[item];copy.paperStyle="Blank";copy.paperBackground=nil;copy.pdfBackground=nil;copy.referenceImage=nil
        // Layers that did not change keep their thumbnail when the panel reopens.
        if let hit=PageThumbnailCache.cached(copy,maxDimension:112,variant:layer.id.uuidString) {image=hit;return}
        do {if image != nil {try await Task.sleep(nanoseconds:900_000_000)};while !PencilPreviewActivity.isIdle {try await Task.sleep(nanoseconds:250_000_000)};try Task.checkCancellation()} catch {return}
        image=PageThumbnailCache.image(copy,maxDimension:112,variant:layer.id.uuidString)
    }
}

extension ReleaseAppearance {
    enum Spacing {
        static let small: CGFloat = 4
        static let control: CGFloat = 8
        static let panel: CGFloat = 12
        static let inset: CGFloat = 16
        /// Between sections of a screen.
        static let section: CGFloat = 24
        /// A screen's edge on iPad.
        static let margin: CGFloat = 40
    }

    /// Four roundings for the whole app (E17): small pieces such as swatches and thumbnails,
    /// controls and rows, cards and panels, and large floating surfaces and sheets. Sharp, like a
    /// bound book (KAN-128).
    enum Radius {
        static let small: CGFloat = 2
        static let control: CGFloat = 4
        static let card: CGFloat = 4
        static let sheet: CGFloat = 12
    }

    /// Durations for the whole app (KAN-128), ease-in-out, no springs. Always play them through
    /// `Animation.calm(_:reduceMotion:)`, so Reduce Motion makes the change instant.
    enum Motion {
        /// Presses and toggles.
        static let quick = Animation.easeInOut(duration: 0.15)
        /// Sheets and panels.
        static let standard = Animation.easeInOut(duration: 0.25)
        /// A screen appearing, such as the home page.
        static let gentle = Animation.easeInOut(duration: 0.4)
    }

    static let touchTarget: CGFloat = 44
    static let iconSize: CGFloat = 19
    static let controlRadius: CGFloat = Radius.control
    static let panelRadius: CGFloat = Radius.card
}

/// Shared by toolbar buttons and menu labels. The outline also distinguishes selection by shape.
struct ReleaseToolLabel: View {
    let symbol: String
    var title: String? = nil
    var selected = false
    var emphasized = false
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        HStack(spacing: ReleaseAppearance.Spacing.small) {
            Image(systemName: symbol)
                .font(.system(size: ReleaseAppearance.iconSize, weight: .regular))
            if let title, !textSize.isAccessibilitySize {
                Text(title).font(.subheadline.weight(.semibold)).fixedSize()
            }
        }
        .padding(.horizontal, title != nil && !textSize.isAccessibilitySize ? ReleaseAppearance.Spacing.control : 0)
        .frame(minWidth: ReleaseAppearance.touchTarget, minHeight: ReleaseAppearance.touchTarget)
        .foregroundStyle(selected || emphasized ? ReleaseAppearance.accent : Color.primary)
        .background {
            if selected || emphasized {
                RoundedRectangle(cornerRadius: ReleaseAppearance.controlRadius)
                    .fill(ReleaseAppearance.selection)
            }
        }
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: ReleaseAppearance.controlRadius)
                    .strokeBorder(ReleaseAppearance.accent, lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
    }
}

/// Reflows groups without swapping out the controls or their presentation anchors.
struct ReleaseToolbarLayout: Layout {
    private let spacing = ReleaseAppearance.Spacing.small

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let arrangement = arrange(width: bounds.width, subviews: subviews)
        for (view, frame) in zip(subviews, arrangement.frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(width: frame.width, height: frame.height))
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, frames: [CGRect]) {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widestRow: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            widestRow = max(widestRow, x + size.width)
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
        }
        return (CGSize(width: widestRow, height: y + rowHeight), frames)
    }
}

/// Light checkerboard behind layer thumbnails, so transparent areas read as transparent.
struct TransparencyGrid: View {
    var square: CGFloat = 6
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.97)))
            var path = Path()
            let columns = Int(ceil(size.width / square))
            let rows = Int(ceil(size.height / square))
            for row in 0..<rows {
                for column in 0..<columns where (row + column) % 2 == 0 {
                    path.addRect(CGRect(x: CGFloat(column) * square, y: CGFloat(row) * square, width: square, height: square))
                }
            }
            context.fill(path, with: .color(Color(white: 0.88)))
        }
        .accessibilityHidden(true)
    }
}

/// Keep floating controls legible against both paper and the dark desk.
struct WorkspacePanelStyle: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let strong = contrast == .increased
        return content
            .background {
                if reduceTransparency || strong {
                    shape.fill(ReleaseAppearance.panel)
                } else {
                    shape.fill(.regularMaterial)
                        .overlay(shape.fill(ReleaseAppearance.chrome.opacity(0.6)))
                }
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(strong ? Color.primary : ReleaseAppearance.border, lineWidth: strong ? 2 : 1)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(0.20), radius: 10, y: 4)
    }
}

extension Animation {
    /// The animation to use, or none when Reduce Motion is on. Every slide, spring or turn goes through it.
    static func calm(_ animation: Animation, reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : animation
    }
}
