import UIKit

/// Light, sparing feedback for moments that happen without looking at the screen.
/// Settings > Drawing > Touch can turn it off; the system setting still applies.
@MainActor enum Haptics {
    static let settingKey = "grimoire.haptics"
    static var enabled: Bool { UserDefaults.standard.object(forKey: settingKey) as? Bool ?? true }

    /// A tool or option changed.
    static func selection() {
        guard enabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    /// Undo, redo, a page added.
    static func tap() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    /// Something finished: a colour picked up, an export saved.
    static func success() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}
