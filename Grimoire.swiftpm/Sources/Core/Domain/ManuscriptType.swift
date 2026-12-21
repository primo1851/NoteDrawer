import Foundation

/// The type scale of the Illuminated manuscript look (KAN-128), as plain values so the harness
/// can check it. `Font.manuscript(_:)` turns a style into a SwiftUI font.
/// Spec: docs/superpowers/specs/2026-12-21-grimoire-design-system-design.md
enum ManuscriptTextStyle: CaseIterable {
    case display, title, title2, headline, body, callout, subheadline, footnote, caption, rubric
}

/// PostScript names of the bundled faces (Sources/Fonts).
enum ManuscriptFace: String {
    case fellRoman = "IM_FELL_English_Roman"
    case fellItalic = "IM_FELL_English_Italic"
    case garamond = "EBGaramond-Regular"
    case garamondItalic = "EBGaramond-Italic"
}

struct ManuscriptTypeSpec: Equatable {
    let face: ManuscriptFace
    /// Points at the default text size; scales with Dynamic Type like `relativeTo`.
    let size: Double
    /// The SwiftUI text style it scales with, such as "largeTitle".
    let relativeTo: String
    let weight: Int
    let smallCaps: Bool
    /// Letter spacing in em.
    let tracking: Double
}

/// What `Font.manuscript` draws a style with.
enum ManuscriptFontChoice: Equatable {
    case face(ManuscriptTypeSpec)
    case systemSerif(ManuscriptTypeSpec)
}

enum ManuscriptType {
    /// The drop capital's size as a multiple of the heading it starts.
    static let dropCapScale = 1.35

    static func spec(_ style: ManuscriptTextStyle) -> ManuscriptTypeSpec {
        func fell(_ size: Double, _ relative: String) -> ManuscriptTypeSpec {
            ManuscriptTypeSpec(face: .fellRoman, size: size, relativeTo: relative, weight: 400, smallCaps: false, tracking: 0)
        }
        func garamond(_ size: Double, _ relative: String, weight: Int = 400) -> ManuscriptTypeSpec {
            ManuscriptTypeSpec(face: .garamond, size: size, relativeTo: relative, weight: weight, smallCaps: false, tracking: 0)
        }
        switch style {
        case .display: return fell(44, "largeTitle")
        case .title: return fell(30, "title")
        case .title2: return fell(23, "title2")
        case .headline: return garamond(19, "headline", weight: 600)
        case .body: return garamond(19, "body")
        case .callout: return garamond(17, "callout")
        case .subheadline: return garamond(16, "subheadline")
        case .footnote: return garamond(15, "footnote")
        case .caption: return garamond(14, "caption")
        case .rubric:
            return ManuscriptTypeSpec(face: .garamond, size: 16, relativeTo: "subheadline", weight: 600, smallCaps: true, tracking: 0.06)
        }
    }

    /// The bundled face when it is installed; otherwise the system serif at the spec's own size,
    /// weight and text style, so a missing font changes the letterforms but not the layout.
    static func resolve(_ style: ManuscriptTextStyle, available: (String) -> Bool) -> ManuscriptFontChoice {
        let spec = spec(style)
        return available(spec.face.rawValue) ? .face(spec) : .systemSerif(spec)
    }

    /// At accessibility text sizes a drop capital would crowd the heading; it is set plain.
    static func showsDropCap(accessibilitySize: Bool) -> Bool { !accessibilitySize }
}
