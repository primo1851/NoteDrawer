import Foundation

/// Six-digit RGB hex strings for ink colors, recents and palettes.
///
/// Channels are clamped to 0...1 and rounded to the nearest 8-bit value, so a
/// color read back from a stored hex string returns the same string. Truncating
/// instead lets floating-point error drift a channel down by one on each save.
enum ColorHex {
    static func string(red: Double, green: Double, blue: Double) -> String {
        String(format: "%02X%02X%02X", channel(red), channel(green), channel(blue))
    }

    static func channel(_ value: Double) -> Int {
        guard value.isFinite else { return 0 }
        return Int((min(1, max(0, value)) * 255).rounded())
    }
}
