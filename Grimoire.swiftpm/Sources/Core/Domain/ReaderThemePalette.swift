import Foundation

/// The reader themes' page, text and secondary colors (KAN-131), kept in the domain so every
/// theme can be tested for contrast. The values predate the redesign and are unchanged.
enum ReaderThemePalette {
    /// `dark` matters only for `.system`, which follows the device: Paper by day, Night by dark.
    static func hex(_ theme: BookTypography.Theme, dark: Bool) -> (background: UInt32, text: UInt32, secondary: UInt32) {
        switch theme {
        case .paper: return (0xFAF2E6, 0x2A2228, 0x6B5E68)
        case .white: return (0xFFFFFF, 0x1C1A1D, 0x66606A)
        case .sepia: return (0xF4ECD8, 0x4B3A2A, 0x7A6650)
        case .graphite: return (0x202124, 0xE4DFD5, 0xB0ABA2)
        case .midnight: return (0x090A0C, 0xC9C5BD, 0xA49F98)
        case .night: return (0x1E1B1F, 0xDAD2CE, 0x9C928F)
        case .dusk: return (0x2A231F, 0xE6D2BA, 0xA8937C)
        case .vellum: return (0xF0E3C8, 0x2B2016, 0x7A6249)
        case .black: return (0x000000, 0xCFCAC6, 0x8E8985)
        case .system: return hex(dark ? .night : .paper, dark: false)
        }
    }
}
