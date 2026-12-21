import Foundation

/// Reader themes (KAN-131): names and colors unchanged, and every theme's text and secondary text
/// readable against its page, light and dark.
func readerThemeContrastTest() throws {
    typealias Theme = BookTypography.Theme
    precondition(Theme.allCases.map(\.rawValue) ==
                 ["paper", "white", "sepia", "night", "dusk", "system", "vellum", "black", "graphite", "midnight"])
    for theme in Theme.allCases {
        for dark in [false, true] {
            let c = ReaderThemePalette.hex(theme, dark: dark)
            precondition(ManuscriptPalette.contrast(c.text, c.background) >= 4.5, "\(theme) text, dark \(dark)")
            precondition(ManuscriptPalette.contrast(c.secondary, c.background) >= 4.5, "\(theme) secondary, dark \(dark)")
        }
    }
    func same(_ a: (background: UInt32, text: UInt32, secondary: UInt32), _ b: (UInt32, UInt32, UInt32)) -> Bool {
        a.background == b.0 && a.text == b.1 && a.secondary == b.2
    }
    precondition(same(ReaderThemePalette.hex(.paper, dark: false), (0xFAF2E6, 0x2A2228, 0x6B5E68)))
    precondition(same(ReaderThemePalette.hex(.midnight, dark: false), (0x090A0C, 0xC9C5BD, 0xA49F98)))
    precondition(same(ReaderThemePalette.hex(.sepia, dark: true), (0xF4ECD8, 0x4B3A2A, 0x7A6650)))
    precondition(ReaderThemePalette.hex(.vellum, dark: true).secondary == 0x7A6249)
    let systemDark = ReaderThemePalette.hex(.system, dark: true), night = ReaderThemePalette.hex(.night, dark: false)
    precondition(same(systemDark, (night.background, night.text, night.secondary)))
    let systemLight = ReaderThemePalette.hex(.system, dark: false), paper = ReaderThemePalette.hex(.paper, dark: false)
    precondition(same(systemLight, (paper.background, paper.text, paper.secondary)))
    print("PASS: reader themes keep their names and colors, and every theme's text and secondary text read at 4.5:1 or more")
}
