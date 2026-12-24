import Foundation

// The navigation inventory (KAN-129): every place and tool outside the canvas, where it lives,
// how many taps it takes from its root, and the palette command that also opens it. The shell's
// sidebar and the notebook's menus are drawn from this list.

/// The shell's places drawn in its content area. nil in the workspace means the notebook.
enum ShellPlace: String, CaseIterable {
    case home = "Home", desks = "Desks", library = "Library", lightbox = "Lightbox"

    /// Home at launch, unless the owner (or a UI test) turned that off.
    static func atLaunch(startsAtHome: Bool) -> ShellPlace? { startsAtHome ? .home : nil }

    /// The stored switch, which a launch argument delivers as the string "NO" or "YES"; unset
    /// means Home.
    static func startsAtHome(_ stored: Any?) -> Bool {
        switch stored {
        case let value as Bool: return value
        case let value as NSNumber: return value.boolValue
        case let value as Int: return value != 0
        case let value as String: return !["NO", "no", "false", "0"].contains(value)
        default: return true
        }
    }
}

/// Where taps are counted from.
enum NavigationRoot { case home, notebook }

/// The sections of the notebook's page menu (⋯).
enum PageMenuSection: String, CaseIterable { case page = "Page", tools = "Tools", view = "View" }

enum NavigationPlacement: Equatable {
    /// A sidebar row shown in every space.
    case shellPlace
    /// A sidebar row shown under its space, and under All.
    case spacePlace(LibrarySpace)
    /// The sidebar's space picker.
    case spacePicker
    /// The rows at the foot of the sidebar.
    case shellFooter
    /// The Library's header: New, Themes, Back up.
    case libraryHeader
    /// Inside Settings.
    case settings
    /// The notebook title's menu.
    case notebookMenu
    /// A section of the page menu.
    case pageMenu(PageMenuSection)
    /// The Pages menu in the notebook toolbar.
    case pagesMenu

    var root: NavigationRoot {
        switch self {
        case .shellPlace, .spacePlace, .spacePicker, .shellFooter, .libraryHeader, .settings: return .home
        case .notebookMenu, .pageMenu, .pagesMenu: return .notebook
        }
    }

    var taps: Int {
        switch self {
        case .shellPlace, .spacePlace, .shellFooter: return 1
        case .spacePicker, .libraryHeader, .settings, .notebookMenu, .pageMenu, .pagesMenu: return 2
        }
    }
}

struct NavigationDestination: Equatable {
    let name: String
    let symbol: String
    let placement: NavigationPlacement
    let paletteID: String
}

enum NavigationMap {
    /// Ids the map names that are not palette commands: the palette itself.
    static let paletteExempt: Set<String> = ["app.palette"]

    static let destinations: [NavigationDestination] = {
        func group(_ placement: NavigationPlacement, _ rows: [(String, String, String)]) -> [NavigationDestination] {
            rows.map { NavigationDestination(name: $0.0, symbol: $0.1, placement: placement, paletteID: $0.2) }
        }
        return group(.shellPlace, [
            ("Home", "house", "shell.home"),
            ("Desks", "rectangle.on.rectangle", "shell.desks"),
            ("Library", "books.vertical", "notebook.library"),
            ("Lightbox", "pencil.and.outline", "shell.lightbox"),
            ("Calendar", "moon.stars", "notebook.calendar"),
            ("Search", "magnifyingglass", "notebook.search"),
        ]) + group(.spacePlace(.grimoire), [
            ("Correspondences", "tablecells", "notebook.correspondences"),
        ]) + group(.spacePlace(.work), [
            ("Actions", "checklist", "notebook.actions"),
            ("Weekly review", "calendar.badge.checkmark", "notebook.review"),
            ("Now", "checklist.checked", "work.now"),
            ("Capture", "square.and.pencil", "work.capture"),
            ("Focus timer", "timer", "work.focus-timer"),
        ]) + group(.spacePicker, [
            ("Edit spaces", "pencil", "shell.spaces"),
        ]) + group(.shellFooter, [
            ("Return to notebook", "book", "shell.notebook"),
            ("Settings", "gearshape", "app.settings"),
        ]) + group(.libraryHeader, [
            ("New notebook", "plus", "notebook.new"),
            ("Import", "square.and.arrow.down", "library.import"),
            ("Themes", "number", "library.themes"),
            ("Back up all notebooks", "externaldrive.badge.plus", "library.backup"),
        ]) + group(.settings, [
            ("Help", "questionmark.circle", "app.help"),
            ("Take the tour", "signpost.right", "help.tour"),
        ]) + group(.notebookMenu, [
            ("Notebook outline", "list.bullet.indent", "panel.outline"),
            ("Contents", "list.bullet.indent", "page.contents"),
            ("Go to notebook or page", "arrow.right.circle", "notebook.goto"),
            ("Today's page", "calendar", "page.today"),
            ("Search notebooks", "magnifyingglass", "notebook.search"),
            ("Export notebook", "square.and.arrow.up", "notebook.export"),
            ("Replay page", "play.circle", "notebook.replay"),
            ("Open in new window", "rectangle.split.2x1", "notebook.new-window"),
            ("Notebook panel", WorkspaceActionsSection.notebook.symbol, "panel.notebook-actions"),
            ("View panel", WorkspaceActionsSection.view.symbol, "panel.view"),
            ("Knowledge panel", WorkspaceActionsSection.knowledge.symbol, "panel.knowledge"),
            ("Back to previous passage", "arrow.uturn.left", "page.back-passage"),
        ]) + group(.pageMenu(.page), [
            ("Page card", "sidebar.right", "view.page-card"),
            ("Page setup", "doc.badge.gearshape", "page.settings"),
            ("Calligraphy guides", "ruler", "page.guides"),
            ("Add sticky note", "note.text.badge.plus", "note.add"),
            ("Clip a photo", "paperclip", "page.clip"),
            ("Paste", "doc.on.clipboard", "edit.paste"),
            ("Links and backlinks", "link", "panel.links"),
            ("Reference window", "photo.on.rectangle", "page.reference"),
        ]) + group(.pageMenu(.tools), [
            ("Tool controls", "slider.horizontal.3", "tool.controls"),
            ("Layers", "square.on.square", "panel.layers"),
            ("Transform", "arrow.up.left.and.arrow.down.right", "tool.transform"),
            ("Smudge", "hand.draw", "tool.smudge"),
            ("Writing brush settings", "paintbrush.pointed", "tool.writing-brush"),
            ("Use round eraser", "circle", "tool.round-eraser"),
            ("Recognize handwriting", "text.viewfinder", "notebook.recognize"),
        ]) + group(.pageMenu(.view), [
            ("Companion pad", "circle.grid.2x2", "view.companion-pad"),
            ("Page only", "viewfinder", "page.only"),
            ("Command palette", "command", "app.palette"),
        ]) + group(.pagesMenu, [
            ("Page thumbnails", "square.grid.2x2", "panel.pages"),
            ("Writing zoom", "magnifyingglass", "page.zoom"),
        ])
    }()

    /// The sidebar's rows for a space: the shared places, then the space's own (every space's
    /// for All).
    static func sidebar(for space: LibrarySpace?) -> [NavigationDestination] {
        let spaces = space.map { [$0] } ?? LibrarySpace.original
        return destinations.filter { $0.placement == .shellPlace }
            + spaces.flatMap { space in destinations.filter { $0.placement == .spacePlace(space) } }
    }

    /// Whether running a palette command from Home or the Library should first close the shell:
    /// everything but the shell's own places, which open over it.
    static func closesShell(_ paletteID: String) -> Bool {
        // Every shell command acts on the shell itself, switching spaces included.
        if paletteExempt.contains(paletteID) || paletteID.hasPrefix("shell.") { return false }
        return !destinations.contains { $0.paletteID == paletteID && $0.placement.root == .home }
    }

    static var footer: [NavigationDestination] { destinations.filter { $0.placement == .shellFooter } }

    static func pageMenu(_ section: PageMenuSection) -> [NavigationDestination] {
        destinations.filter { $0.placement == .pageMenu(section) }
    }

    static var notebookMenu: [NavigationDestination] { destinations.filter { $0.placement == .notebookMenu } }

    /// Where a destination lives, in the words help uses ("Page menu › Tools › Layers").
    static func path(_ name: String, spaces: SpaceList = SpaceList()) -> String? {
        guard let found = destinations.first(where: { $0.name == name }) else { return nil }
        let prefix: String
        switch found.placement {
        case .shellPlace, .shellFooter: prefix = "Sidebar"
        case .spacePlace(let space): prefix = "Sidebar › " + spaces.name(space)
        case .spacePicker: prefix = "Sidebar › Space"
        case .libraryHeader: prefix = "Library"
        case .settings: prefix = "Settings"
        case .notebookMenu: prefix = "Notebook title"
        case .pageMenu(let section): prefix = "Page menu › " + section.rawValue
        case .pagesMenu: prefix = "Pages"
        }
        return prefix + " › " + name
    }
}

/// Home's lists: the notebook to continue, then up to six more, in the chosen space.
enum ShellHome {
    static func recent(recent: [String], available: [UUID], spaces: [UUID: LibrarySpace],
                       in space: LibrarySpace?) -> (continuing: UUID?, others: [UUID]) {
        let ids = LibrarySpace.continuing(recent: recent, available: available, spaces: spaces, in: space, limit: 7)
        return (ids.first, Array(ids.dropFirst()))
    }
}

enum KeyModifier: Hashable { case command, shift, control, option }

/// The menus key commands appear under in the keyboard shortcut overlay.
enum KeyCommandMenu: String, CaseIterable { case edit = "Edit", go = "Go", notebook = "Notebook", view = "View" }

struct KeyCommand: Equatable {
    let id: String
    let title: String
    /// One character, or "escape".
    let key: String
    let modifiers: Set<KeyModifier>
    let menu: KeyCommandMenu
}

/// The workspace's key commands: the keys the hidden shortcut buttons had (KAN-92), ⌘K, and
/// the space switch (KAN-122).
enum KeyCommandMap {
    /// Whether a key works while Home or the Library covers the notebook: keys that change the
    /// page or its ink wait for the notebook.
    static func worksInShell(_ id: String) -> Bool {
        !(id.hasPrefix("page.") || id.hasPrefix("edit."))
    }

    static let commands: [KeyCommand] = [
        KeyCommand(id: "edit.undo", title: "Undo", key: "z", modifiers: [.command], menu: .edit),
        KeyCommand(id: "edit.redo", title: "Redo", key: "z", modifiers: [.command, .shift], menu: .edit),
        KeyCommand(id: "edit.copy", title: "Copy", key: "c", modifiers: [.command], menu: .edit),
        KeyCommand(id: "edit.cut", title: "Cut", key: "x", modifiers: [.command], menu: .edit),
        KeyCommand(id: "edit.paste", title: "Paste", key: "v", modifiers: [.command], menu: .edit),
        KeyCommand(id: "edit.duplicate", title: "Duplicate selection", key: "d", modifiers: [.command], menu: .edit),
        KeyCommand(id: "page.previous", title: "Previous page", key: "[", modifiers: [.command], menu: .go),
        KeyCommand(id: "page.next", title: "Next page", key: "]", modifiers: [.command], menu: .go),
        KeyCommand(id: "page.add", title: "Add page", key: "n", modifiers: [.command, .shift], menu: .notebook),
        KeyCommand(id: "page.today", title: "Today's page", key: "t", modifiers: [.command, .shift], menu: .go),
        KeyCommand(id: "notebook.goto", title: "Go to notebook or page", key: "o", modifiers: [.command], menu: .go),
        KeyCommand(id: "notebook.search", title: "Search notebooks", key: "f", modifiers: [.command], menu: .go),
        KeyCommand(id: "app.palette", title: "Command palette", key: "p", modifiers: [.command], menu: .view),
        KeyCommand(id: "app.palette-k", title: "Command palette", key: "k", modifiers: [.command], menu: .view),
        KeyCommand(id: "notebook.export", title: "Export notebook", key: "e", modifiers: [.command], menu: .notebook),
        KeyCommand(id: "notebook.library", title: "Library", key: "l", modifiers: [.command, .shift], menu: .go),
        KeyCommand(id: "shell.next-space", title: "Next space", key: "s", modifiers: [.command, .shift], menu: .go),
        KeyCommand(id: "app.settings", title: "Settings", key: ",", modifiers: [.command], menu: .view),
        KeyCommand(id: "page.only", title: "Page only", key: "f", modifiers: [.command, .control], menu: .view),
        KeyCommand(id: "page.show-toolbar", title: "Show toolbar", key: "escape", modifiers: [], menu: .view),
    ]

    /// The key commands as they are now (KAN-171): each key does one thing at a time. While a book
    /// shows, ⌘F and ⌘D are the book's, and the menus and the shortcut list say so.
    static func commands(bookShowing: Bool) -> [KeyCommand] {
        guard bookShowing else { return commands }
        return commands.map { command in
            switch command.id {
            case "notebook.search":
                return KeyCommand(id: "book.search", title: "Search in book", key: command.key, modifiers: command.modifiers, menu: command.menu)
            case "edit.duplicate":
                return KeyCommand(id: "book.bookmark", title: "Bookmark page", key: command.key, modifiers: command.modifiers, menu: command.menu)
            default:
                return command
            }
        }
    }
}
