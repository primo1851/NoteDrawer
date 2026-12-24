import Foundation

/// The navigation inventory (KAN-129): every destination two taps or fewer from its root, every
/// former More item placed, the sidebar per space, Home's Continue and Recent, and key commands.
func navigationMapTest() throws {
    let all = NavigationMap.destinations
    precondition(all.allSatisfy { $0.placement.taps <= 2 }, "two taps")
    precondition(Set(all.map { "\($0.placement)|\($0.name)" }).count == all.count, "unique per place")
    precondition(Set(all.map { "\($0.placement)|\($0.paletteID)" }).count == all.count)
    precondition(all.allSatisfy { !$0.paletteID.isEmpty && !$0.symbol.isEmpty })
    // Every former More item has a home.
    let former = ["Page card", "Page setup", "Calligraphy guides", "Add sticky note", "Clip a photo", "Paste",
                  "Links and backlinks", "Contents", "Reference window", "Tool controls", "Layers", "Transform",
                  "Smudge", "Writing brush settings", "Use round eraser", "Recognize handwriting", "Calendar",
                  "Correspondences", "Actions", "Weekly review", "Now", "Capture", "Focus timer", "Companion pad",
                  "Go to notebook or page", "Today's page", "Search notebooks", "Export notebook", "Replay page",
                  "Open in new window", "Back to previous passage", "Notebook panel", "View panel",
                  "Knowledge panel", "Command palette", "Page only"]
    for name in former { precondition(all.contains { $0.name == name }, name) }
    precondition(NavigationMap.sidebar(for: .grimoire).map(\.name) == ["Home", "Desks", "Library", "Lightbox", "Calendar", "Search", "Correspondences"])
    precondition(NavigationMap.sidebar(for: .reading).map(\.name) == ["Home", "Desks", "Library", "Lightbox", "Calendar", "Search"])
    precondition(NavigationMap.sidebar(for: nil).count == 6 + 1 + 5)
    precondition(NavigationMap.footer.map(\.name) == ["Return to notebook", "Settings"])
    precondition(NavigationMap.pageMenu(.tools).first?.name == "Tool controls")
    precondition(NavigationMap.notebookMenu.first?.name == "Notebook outline")
    precondition(NavigationMap.path("Layers") == "Page menu › Tools › Layers")
    precondition(NavigationMap.path("Now") == "Sidebar › Work › Now")
    precondition(NavigationMap.path("Export notebook") == "Notebook title › Export notebook")
    precondition(NavigationMap.path("Edit spaces") == "Sidebar › Space › Edit spaces")
    precondition(NavigationMap.path("Calendar") == "Sidebar › Calendar")
    precondition(NavigationMap.path("Lightbox") == "Sidebar › Lightbox")
    precondition(ShellPlace.atLaunch(startsAtHome: true) == .home && ShellPlace.atLaunch(startsAtHome: false) == nil)
    // Scan paper pages: in the page menu, and from the Library without opening a notebook first (ADR 015).
    precondition(all.filter { $0.name == "Scan paper pages" }.map(\.placement) == [.libraryHeader, .pageMenu(.page)])
    precondition(!NavigationMap.closesShell("page.scan"), "from the Library no notebook opens until the pages are in")
    // Home: Continue first, then up to six; an empty space gives nothing.
    let ids = (0..<9).map { _ in UUID() }
    let home = ShellHome.recent(recent: ids.map(\.uuidString), available: ids, spaces: [:], in: nil)
    precondition(home.continuing == ids[0] && home.others == Array(ids[1...6]))
    let empty = ShellHome.recent(recent: ids.map(\.uuidString), available: ids, spaces: [:], in: .reading)
    precondition(empty.continuing == nil && empty.others.isEmpty)
    // Key commands: the 18 existing keys kept, ⌘K and the space switch added, no combination used twice.
    let keys = KeyCommandMap.commands
    precondition(keys.count == 20)
    precondition(Set(keys.map { "\($0.key)|\($0.modifiers.map { "\($0)" }.sorted())" }).count == keys.count)
    precondition(keys.filter { $0.title == "Command palette" }.map(\.key).sorted() == ["k", "p"])
    // The launch switch reads a launch argument's "NO" as off (review fix 1).
    precondition(ShellPlace.startsAtHome(nil) == true)
    precondition(ShellPlace.startsAtHome("NO") == false && ShellPlace.startsAtHome("YES") == true)
    precondition(ShellPlace.startsAtHome(false) == false && ShellPlace.startsAtHome(true) == true)
    precondition(ShellPlace.startsAtHome("0") == false && ShellPlace.startsAtHome(0) == false)
    // Commands that act on the notebook close the shell first; the shell's own places don't
    // (review fix 3).
    for id in ["panel.layers", "page.add", "page.today", "view.page-card", "tool.pen"] {
        precondition(NavigationMap.closesShell(id), id)
    }
    for id in ["notebook.calendar", "work.focus-timer", "app.settings", "notebook.search", "shell.home",
               "notebook.library", "shell.lightbox", "library.themes", "library.autobackup", "app.palette",
               "shell.next-space", "shell.spaces"] {
        precondition(!NavigationMap.closesShell(id), id)
    }
    // Keys that change the page do nothing while the shell covers it.
    for id in ["page.next", "page.previous", "page.add", "page.today", "edit.undo", "edit.paste", "page.only"] {
        precondition(!KeyCommandMap.worksInShell(id), id)
    }
    for id in ["app.palette", "app.palette-k", "notebook.goto", "notebook.search", "app.settings", "notebook.library", "shell.next-space"] {
        precondition(KeyCommandMap.worksInShell(id), id)
    }
    print("PASS: navigation map: two taps, every former More item placed, spaces, Home and key commands")
}
