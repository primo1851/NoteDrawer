import SwiftUI
import UIKit

// Key commands (KAN-129, fixing KAN-92): the workspace's shortcuts as real menu commands, which
// the iPad lists in its keyboard shortcut overlay and menu bar, instead of zero-size buttons
// hidden in the page. The keys come from KeyCommandMap; the workspace says what each does.

/// What the focused window's workspace runs for a key command, and whether it can now.
struct WorkspaceCommandActions {
    /// While a book shows, ⌘F and ⌘D are the book's (KAN-171).
    let bookShowing: Bool
    let run: (String) -> Void
    let isEnabled: (String) -> Bool
}

private struct WorkspaceCommandsKey: FocusedValueKey {
    typealias Value = WorkspaceCommandActions
}

extension FocusedValues {
    var workspaceCommands: WorkspaceCommandActions? {
        get { self[WorkspaceCommandsKey.self] }
        set { self[WorkspaceCommandsKey.self] = newValue }
    }
}

@MainActor struct GrimoireCommands: Commands {
    @FocusedValue(\.workspaceCommands) private var actions

    var body: some Commands {
        CommandGroup(replacing: .undoRedo) { items(.edit, ids: ["edit.undo", "edit.redo"]) }
        CommandGroup(replacing: .pasteboard) {
            items(.edit, ids: ["edit.cut", "edit.copy", "edit.paste", "edit.duplicate", "book.bookmark"])
            // The group replaced held Select All for text fields; it stays theirs.
            Button("Select All") {
                UIApplication.shared.sendAction(#selector(UIResponderStandardEditActions.selectAll(_:)), to: nil, from: nil, for: nil)
            }
            .keyboardShortcut("a", modifiers: .command)
        }
        CommandMenu(KeyCommandMenu.go.rawValue) { items(.go) }
        CommandMenu(KeyCommandMenu.notebook.rawValue) { items(.notebook) }
        CommandMenu(KeyCommandMenu.view.rawValue) { items(.view) }
    }

    @ViewBuilder private func items(_ menu: KeyCommandMenu, ids: [String]? = nil) -> some View {
        let commands = KeyCommandMap.commands(bookShowing: actions?.bookShowing ?? false).filter { $0.menu == menu && (ids?.contains($0.id) ?? true) }
        ForEach(commands, id: \.id) { command in
            Button(command.title) { perform(command.id) }
                .keyboardShortcut(Self.equivalent(command.key), modifiers: Self.modifiers(command.modifiers))
                .disabled(!enabled(command.id))
        }
    }

    /// Edit commands stay on: a text field may want them even when the page has nothing to do.
    private func enabled(_ id: String) -> Bool {
        if id.hasPrefix("edit.") { return true }
        return actions?.isEnabled(id) ?? false
    }

    private func perform(_ id: String) {
        let workspace = {
            guard let actions, actions.isEnabled(id) else { return }
            actions.run(id)
        }
        if id.hasPrefix("edit.") { EditCommandRouter.perform(id, workspace: workspace) } else { workspace() }
    }

    static func equivalent(_ key: String) -> KeyEquivalent {
        key == "escape" ? .escape : KeyEquivalent(Character(key))
    }

    static func modifiers(_ set: Set<KeyModifier>) -> EventModifiers {
        var result: EventModifiers = []
        if set.contains(.command) { result.insert(.command) }
        if set.contains(.shift) { result.insert(.shift) }
        if set.contains(.control) { result.insert(.control) }
        if set.contains(.option) { result.insert(.option) }
        return result
    }
}

/// Undo, cut, copy and paste go to the text being typed, if any, and to the page otherwise.
@MainActor enum EditCommandRouter {
    static func perform(_ id: String, workspace: () -> Void) {
        guard let responder = UIResponder.current, responder is UITextInput else { return workspace() }
        switch id {
        case "edit.undo": responder.undoManager?.undo()
        case "edit.redo": responder.undoManager?.redo()
        case "edit.cut": UIApplication.shared.sendAction(#selector(UIResponderStandardEditActions.cut(_:)), to: nil, from: nil, for: nil)
        case "edit.copy": UIApplication.shared.sendAction(#selector(UIResponderStandardEditActions.copy(_:)), to: nil, from: nil, for: nil)
        case "edit.paste": UIApplication.shared.sendAction(#selector(UIResponderStandardEditActions.paste(_:)), to: nil, from: nil, for: nil)
        default: break
        }
    }
}

extension UIResponder {
    private static weak var captured: UIResponder?

    /// The first responder, found by sending an action to nil, which UIKit delivers to it.
    static var current: UIResponder? {
        captured = nil
        UIApplication.shared.sendAction(#selector(captureFirstResponder), to: nil, from: nil, for: nil)
        return captured
    }

    @objc private func captureFirstResponder() { UIResponder.captured = self }
}
