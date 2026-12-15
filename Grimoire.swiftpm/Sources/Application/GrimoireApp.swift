import SwiftUI
import UIKit
import PencilKit
import PhotosUI

@main struct GrimoireApp: App {
    // Each window can show its own notebook (E3); Open in new window passes the notebook's ID.
    var body: some Scene { WindowGroup(for: UUID.self) { $notebook in DomainWorkspace(requestedNotebook: notebook) } }
}
