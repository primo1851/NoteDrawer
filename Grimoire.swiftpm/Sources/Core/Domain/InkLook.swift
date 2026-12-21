import Foundation

/// How saved ink is shown at this moment. It only ever changes the look of a page: the strokes
/// saved in the notebook stay as they were written.
struct InkLook: Hashable {
    /// Light and dark within strokes (KAN-147).
    var shades = true

    /// One flat, full-strength color per stroke: for reading handwriting, and wherever ink must
    /// be as dark and easy to read as it can be.
    static let plain = InkLook(shades: false)

    /// The switch for ink that behaves like ink, for the whole app.
    static let switchKey = "grimoire.ink.living"

    /// The look the settings ask for. Calm mode and Increase Contrast always show plain ink.
    static func chosen(calm: Bool, highContrast: Bool, in defaults: UserDefaults = .standard) -> InkLook {
        guard !calm, !highContrast, defaults.object(forKey: switchKey) as? Bool ?? true else { return .plain }
        return InkLook()
    }
}
