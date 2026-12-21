import SwiftUI
import UIKit
import CoreText

extension Font {
    /// A manuscript text style (KAN-128) that scales with Dynamic Type. If its face is not
    /// installed, the system serif at the same text style, never the sans-serif default.
    static func manuscript(_ style: ManuscriptTextStyle) -> Font {
        let fallback = ManuscriptType.spec(style)
        guard let spec = ManuscriptType.resolve(style, available: { UIFont(name: $0, size: 12) != nil }) else {
            var font = Font.system(textStyle(fallback.relativeTo), design: .serif).weight(weight(fallback.weight))
            if fallback.smallCaps { font = font.smallCaps() }
            return font
        }
        var font = Font.custom(spec.face.rawValue, size: spec.size, relativeTo: textStyle(spec.relativeTo))
        if spec.weight != 400 { font = font.weight(weight(spec.weight)) }
        if spec.smallCaps { font = font.smallCaps() }
        return font
    }

    private static func textStyle(_ name: String) -> Font.TextStyle {
        switch name {
        case "largeTitle": return .largeTitle
        case "title": return .title
        case "title2": return .title2
        case "title3": return .title3
        case "headline": return .headline
        case "callout": return .callout
        case "subheadline": return .subheadline
        case "footnote": return .footnote
        case "caption": return .caption
        default: return .body
        }
    }

    private static func weight(_ value: Int) -> Font.Weight {
        switch value {
        case ..<450: return .regular
        case ..<550: return .medium
        case ..<650: return .semibold
        default: return .bold
        }
    }
}

extension View {
    /// The style's font plus its letter spacing (only the rubric has any).
    func manuscriptText(_ style: ManuscriptTextStyle) -> some View {
        let spec = ManuscriptType.spec(style)
        return font(.manuscript(style)).tracking(spec.size * spec.tracking)
    }
}

enum ManuscriptFonts {
    private static let files = ["IMFellEnglish-Roman", "IMFellEnglish-Italic", "EBGaramond-Variable", "EBGaramond-Italic-Variable"]

    /// Registers the bundled faces when the app's Info.plist did not (the Swift Playgrounds
    /// build). A face that still fails falls back to the system serif in `Font.manuscript`.
    static func registerIfNeeded() {
        let faces: [ManuscriptFace] = [.fellRoman, .fellItalic, .garamond, .garamondItalic]
        guard faces.contains(where: { UIFont(name: $0.rawValue, size: 12) == nil }) else { return }
        var bundles = [Bundle.main]
        #if SWIFT_PACKAGE
        bundles.append(Bundle.module)
        #endif
        for name in files {
            let url = bundles.lazy.compactMap { $0.url(forResource: name, withExtension: "ttf") ?? $0.url(forResource: name, withExtension: "ttf", subdirectory: "Fonts") }.first
            if let url { CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil) }
        }
    }
}
