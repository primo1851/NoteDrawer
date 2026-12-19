import Foundation

/// After a crash, say what happened to the work (KAN-76). Completed saves that never became
/// current are already picked up by `DomainPackage.resumeAfterInterruption`; this tells the
/// person, instead of the notebook silently opening at a different place.
enum SessionGuard {
    /// True while Grimoire is in front; cleared once a move to the background has saved.
    static let openKey = "grimoire.session.open"

    static func notice(previousSessionOpen: Bool, recoveredRevision: Int?) -> String? {
        guard previousSessionOpen else { return nil }
        if recoveredRevision != nil {
            return "Grimoire closed unexpectedly. Your latest saved changes were recovered."
        }
        return "Grimoire closed unexpectedly. Your notebooks are as last saved."
    }
}

/// Background saves wait while the Pencil is on the page, so a save never competes with a
/// stroke; they still run at least every `longestWait` seconds of continuous writing.
enum SavePacing {
    static let longestWait: TimeInterval = 10

    static func shouldWait(penDown: Bool, waitingSince: TimeInterval?, now: TimeInterval) -> Bool {
        guard penDown else { return false }
        guard let since = waitingSince else { return true }
        return now - since < longestWait
    }
}
