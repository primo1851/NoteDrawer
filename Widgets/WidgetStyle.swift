import WidgetKit
import SwiftUI

// How the widgets take on the app's look (KAN-145): its palette, its lettering
// (ManuscriptFonts.swift) and its drawn moon (MoonDisk.swift), which this target compiles too.

/// The app's colors for the Home Screen in light and dark and with Increase Contrast. Calm mode is
/// a setting of the app, which a widget cannot see.
///
/// On a tinted Home Screen and on the Lock Screen the system replaces the colors and keeps only
/// how see-through each one is, so fills and outlines become see-through there; solid ones would
/// hide the words on them.
struct WidgetColors: DynamicProperty {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.widgetRenderingMode) private var mode

    init() {}

    subscript(token: PaletteToken) -> Color {
        guard mode == .fullColor else {
            switch token {
            case .shelf, .panel, .chrome, .tile, .sidebar, .desk, .selection: return Color.primary.opacity(0.15)
            case .border, .controlBorder: return Color.primary.opacity(0.5)
            case .inkMuted: return Color.primary.opacity(0.8)
            case .ink, .accent, .gilt, .primaryFill, .onPrimary: return Color.primary
            }
        }
        let hex = ManuscriptPalette.hex(token, scheme == .dark ? .dark : .light,
                                        PaletteVariant(calm: false, increasedContrast: contrast == .increased))
        return Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// A small widget that does one thing: a symbol, its name and a line below.
struct WidgetTile: View {
    let title: String
    let symbol: String
    let detail: Text
    var colors = WidgetColors()

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol).font(.system(size: 30)).foregroundStyle(colors[.accent]).widgetAccentable()
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text(title).manuscriptText(.title2).foregroundStyle(colors[.ink]).lineLimit(1).minimumScaleFactor(0.7)
            detail.manuscriptText(.caption).foregroundStyle(colors[.inkMuted]).lineLimit(2).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One half of a medium widget, opening its own place in the app.
struct WidgetButton: View {
    let title: String
    let symbol: String
    let route: AppRoute
    var colors = WidgetColors()

    var body: some View {
        Link(destination: route.url) {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.system(.title2)).foregroundStyle(colors[.accent]).widgetAccentable()
                    .accessibilityHidden(true)
                Text(title).manuscriptText(.headline).foregroundStyle(colors[.ink])
                    .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.7)
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(colors[.tile], in: RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(colors[.controlBorder]))
        }
    }
}
