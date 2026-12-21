import Foundation

/// The colors of the Illuminated manuscript look (KAN-128), as plain values so the harness can
/// measure their contrast. `ReleaseAppearance` turns them into SwiftUI colors.
/// Spec: docs/superpowers/specs/2026-12-21-grimoire-design-system-design.md
enum PaletteToken: String, CaseIterable {
    case shelf, panel, chrome, tile, sidebar, desk, ink, inkMuted, accent, gilt
    case primaryFill, onPrimary, selection, border, controlBorder
}

enum PaletteAppearance { case light, dark }

struct PaletteVariant: Equatable {
    var calm: Bool
    var increasedContrast: Bool
}

enum ManuscriptPalette {
    /// Tokens drawn as text or meaningful icons: each must reach 4.5:1 on every surface.
    static let textTokens: [PaletteToken] = [.ink, .inkMuted, .accent, .gilt]
    /// Surfaces text sits on.
    static let surfaces: [PaletteToken] = [.shelf, .panel, .chrome, .tile, .sidebar, .selection]

    /// The color for a token. Increase Contrast replaces the tokens it lists and turns Calm off,
    /// since legibility comes before mood; otherwise Calm replaces the tokens it lists.
    static func hex(_ token: PaletteToken, _ appearance: PaletteAppearance, _ variant: PaletteVariant) -> UInt32 {
        let light = appearance == .light
        if variant.increasedContrast, let value = (light ? increasedLight : increasedDark)[token] { return value }
        if variant.calm && !variant.increasedContrast, let value = (light ? calmLight : calmDark)[token] { return value }
        return (light ? baseLight : baseDark)[token]!
    }

    /// WCAG 2 contrast ratio between two sRGB colors, from 1 to 21.
    static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let la = luminance(a), lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    private static func luminance(_ hex: UInt32) -> Double {
        func channel(_ shift: UInt32) -> Double {
            let c = Double((hex >> shift) & 0xFF) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
    }

    private static let baseLight: [PaletteToken: UInt32] = [
        .shelf: 0xF1E6CF, .panel: 0xF8F0DE, .chrome: 0xF4EAD4, .tile: 0xEDE0C4, .sidebar: 0xE6D6B6,
        .desk: 0xE3D5B8, .ink: 0x2B2118, .inkMuted: 0x5A4836, .accent: 0x9A2716, .gilt: 0x72500F,
        .primaryFill: 0x9A2716, .onPrimary: 0xFFF8EC, .selection: 0xEAD7B0, .border: 0xA88A5C,
        .controlBorder: 0x8A6C42,
    ]
    private static let baseDark: [PaletteToken: UInt32] = [
        .shelf: 0x1B1611, .panel: 0x251E17, .chrome: 0x201A14, .tile: 0x2E261D, .sidebar: 0x14100C,
        .desk: 0x120E0B, .ink: 0xEEE3CC, .inkMuted: 0xC2B092, .accent: 0xEE957A, .gilt: 0xDDB862,
        .primaryFill: 0xE07A5F, .onPrimary: 0x1B1611, .selection: 0x3A2E20, .border: 0x6E5935,
        .controlBorder: 0x9A8159,
    ]
    private static let calmLight: [PaletteToken: UInt32] = [
        .accent: 0x7A4238, .primaryFill: 0x7A4238, .gilt: 0x665234, .selection: 0xE8DFCC,
    ]
    private static let calmDark: [PaletteToken: UInt32] = [
        .accent: 0xE8B9AB, .primaryFill: 0xDDB0A3, .gilt: 0xD8C7A0, .selection: 0x363029,
    ]
    private static let increasedLight: [PaletteToken: UInt32] = [
        .ink: 0x1A130C, .inkMuted: 0x3D2F22, .accent: 0x7A1C0E, .primaryFill: 0x7A1C0E,
        .gilt: 0x5E420A, .border: 0x5A4836, .controlBorder: 0x5A4836,
    ]
    private static let increasedDark: [PaletteToken: UInt32] = [
        .ink: 0xFFF7E6, .inkMuted: 0xE6D7BC, .accent: 0xF7B29C, .primaryFill: 0xF2A088,
        .gilt: 0xF0CF85, .border: 0xC2B092, .controlBorder: 0xC2B092,
    ]
}
