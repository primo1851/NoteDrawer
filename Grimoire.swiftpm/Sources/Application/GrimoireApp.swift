import SwiftUI
import UIKit
import PencilKit
import PhotosUI
import UserNotifications

@main struct GrimoireApp: App {
    init() {
        // Gestures read the sensitivities set on the Pencil practice screen (E10).
        PencilSensitivity.current = PencilSensitivity.decode(UserDefaults.standard.string(forKey: PencilSensitivity.storageKey) ?? "")
        // A reminder's notification opens its page (E19).
        UNUserNotificationCenter.current().delegate = ReminderNotificationDelegate.shared
        // The manuscript faces (KAN-128), when Info.plist did not load them.
        ManuscriptFonts.registerIfNeeded()
        MainActor.assumeIsolated { ManuscriptFonts.styleSystemControls() }
    }
    // Each window can show its own notebook (E3); Open in new window passes the notebook's ID.
    var body: some Scene { WindowGroup(for: UUID.self) { $notebook in DomainWorkspace(requestedNotebook: notebook).tint(ReleaseAppearance.accent) }
        .commands { GrimoireCommands() } }
}
