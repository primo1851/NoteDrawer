import SwiftUI
import UIKit
import CoreText

extension Font {
    /// A manuscript text style (KAN-128) that scales with Dynamic Type. If its face is not
    /// installed, the system serif at the same size, never the sans-serif default.
    static func manuscript(_ style: ManuscriptTextStyle) -> Font {
        switch ManuscriptType.resolve(style, available: ManuscriptFonts.isInstalled) {
        case .face(let spec):
            var font = Font.custom(spec.face.rawValue, size: spec.size, relativeTo: manuscriptTextStyle(spec.relativeTo))
            if spec.weight != 400 { font = font.weight(manuscriptWeight(spec.weight)) }
            return spec.smallCaps ? font.smallCaps() : font
        case .systemSerif(let spec):
            // The system serif at the spec's size, scaled for the current text size like its text style.
            let base = UIFont.systemFont(ofSize: spec.size, weight: manuscriptUIWeight(spec.weight))
            let serif = base.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: spec.size) } ?? base
            let scaled = UIFontMetrics(forTextStyle: manuscriptUITextStyle(spec.relativeTo)).scaledFont(for: serif)
            let font = Font(scaled as CTFont)
            return spec.smallCaps ? font.smallCaps() : font
        }
    }

    private static func manuscriptTextStyle(_ name: String) -> Font.TextStyle {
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

    private static func manuscriptUITextStyle(_ name: String) -> UIFont.TextStyle {
        switch name {
        case "largeTitle": return .largeTitle
        case "title": return .title1
        case "title2": return .title2
        case "title3": return .title3
        case "headline": return .headline
        case "callout": return .callout
        case "subheadline": return .subheadline
        case "footnote": return .footnote
        case "caption": return .caption1
        default: return .body
        }
    }

    private static func manuscriptUIWeight(_ value: Int) -> UIFont.Weight {
        switch value {
        case ..<450: return .regular
        case ..<550: return .medium
        case ..<650: return .semibold
        default: return .bold
        }
    }

    private static func manuscriptWeight(_ value: Int) -> Font.Weight {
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
    /// Whether a face is installed; looked up once per face, after `registerIfNeeded` ran at launch.
    static func isInstalled(_ name: String) -> Bool {
        if let known = installed[name] { return known }
        let found = UIFont(name: name, size: 12) != nil
        installed[name] = found
        return found
    }
    nonisolated(unsafe) private static var installed: [String: Bool] = [:]

    /// The lettering of the parts UIKit draws for SwiftUI: sheet titles and segmented controls.
    /// They keep one size, as the system's own do. A face that is missing leaves the system's.
    @MainActor static func styleSystemControls() {
        if let title = UIFont(name: ManuscriptFace.fellRoman.rawValue, size: 20) {
            UINavigationBar.appearance().titleTextAttributes = [.font: title]
        }
        if let segment = UIFont(name: ManuscriptFace.garamond.rawValue, size: 16) {
            UISegmentedControl.appearance().setTitleTextAttributes([.font: segment], for: .normal)
        }
    }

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
