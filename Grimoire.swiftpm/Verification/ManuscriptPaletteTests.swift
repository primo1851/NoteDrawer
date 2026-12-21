import Foundation

/// The manuscript palette (KAN-128) meets WCAG AA for every text and surface pair, in light and
/// dark, with Calm mode and with Increase Contrast.
func manuscriptPaletteTest() throws {
    let all = [PaletteVariant(calm: false, increasedContrast: false), PaletteVariant(calm: true, increasedContrast: false),
               PaletteVariant(calm: false, increasedContrast: true), PaletteVariant(calm: true, increasedContrast: true)]
    precondition(ManuscriptPalette.textTokens == [.ink, .inkMuted, .accent, .gilt])
    precondition(ManuscriptPalette.surfaces == [.shelf, .panel, .chrome, .tile, .sidebar, .selection])
    for appearance in [PaletteAppearance.light, .dark] {
        for variant in all {
            func c(_ token: PaletteToken) -> UInt32 { ManuscriptPalette.hex(token, appearance, variant) }
            for text in ManuscriptPalette.textTokens {
                for surface in ManuscriptPalette.surfaces {
                    precondition(ManuscriptPalette.contrast(c(text), c(surface)) >= 4.5, "\(text) on \(surface) \(appearance) \(variant)")
                }
            }
            precondition(ManuscriptPalette.contrast(c(.onPrimary), c(.primaryFill)) >= 4.5, "button text \(appearance) \(variant)")
            for surface in ManuscriptPalette.surfaces {
                precondition(ManuscriptPalette.contrast(c(.controlBorder), c(surface)) >= 3, "control border on \(surface) \(appearance) \(variant)")
            }
        }
    }
    // Spot values from the spec.
    let plain = all[0], calm = all[1], strong = all[2], both = all[3]
    precondition(ManuscriptPalette.hex(.accent, .light, plain) == 0x9A2716)
    precondition(ManuscriptPalette.hex(.accent, .light, calm) == 0x7A4238)
    precondition(ManuscriptPalette.hex(.primaryFill, .dark, calm) == 0xDDB0A3)
    precondition(ManuscriptPalette.hex(.ink, .dark, strong) == 0xFFF7E6)
    precondition(ManuscriptPalette.hex(.controlBorder, .dark, plain) == 0x9A8159)
    // Increase Contrast wins over Calm.
    for token in PaletteToken.allCases {
        for appearance in [PaletteAppearance.light, .dark] {
            precondition(ManuscriptPalette.hex(token, appearance, both) == ManuscriptPalette.hex(token, appearance, strong), "\(token)")
        }
    }
    // Contrast math: black on white is 21, a color on itself is 1.
    precondition(abs(ManuscriptPalette.contrast(0x000000, 0xFFFFFF) - 21) < 0.01)
    precondition(ManuscriptPalette.contrast(0x9A2716, 0x9A2716) == 1)
    print("PASS: manuscript palette meets AA in light, dark, Calm and Increase Contrast")
}
