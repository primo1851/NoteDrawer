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
    precondition(NavigationMap.sidebar(for: .grimoire).map(\.name) == ["Home", "Library", "Calendar", "Search", "Correspondences"])
    precondition(NavigationMap.sidebar(for: .reading).map(\.name) == ["Home", "Library", "Calendar", "Search"])
    precondition(NavigationMap.sidebar(for: nil).count == 4 + 1 + 5)
    precondition(NavigationMap.footer.map(\.name) == ["Return to notebook", "Settings"])
    precondition(NavigationMap.pageMenu(.tools).first?.name == "Tool controls")
    precondition(NavigationMap.notebookMenu.first?.name == "Notebook outline")
    precondition(NavigationMap.path("Layers") == "Page menu › Tools › Layers")
    precondition(NavigationMap.path("Now") == "Sidebar › Work › Now")
    precondition(NavigationMap.path("Export notebook") == "Notebook title › Export notebook")
    precondition(NavigationMap.path("Calendar") == "Sidebar › Calendar")
    precondition(ShellPlace.atLaunch(startsAtHome: true) == .home && ShellPlace.atLaunch(startsAtHome: false) == nil)
    // Home: Continue first, then up to six; an empty space gives nothing.
    let ids = (0..<9).map { _ in UUID() }
    let home = ShellHome.recent(recent: ids.map(\.uuidString), available: ids, spaces: [:], in: nil)
    precondition(home.continuing == ids[0] && home.others == Array(ids[1...6]))
    let empty = ShellHome.recent(recent: ids.map(\.uuidString), available: ids, spaces: [:], in: .reading)
    precondition(empty.continuing == nil && empty.others.isEmpty)
    // Key commands: the 18 existing keys kept, ⌘K added, no combination used twice.
    let keys = KeyCommandMap.commands
    precondition(keys.count == 19)
    precondition(Set(keys.map { "\($0.key)|\($0.modifiers.map { "\($0)" }.sorted())" }).count == keys.count)
    precondition(keys.filter { $0.title == "Command palette" }.map(\.key).sorted() == ["k", "p"])
    print("PASS: navigation map: two taps, every former More item placed, spaces, Home and key commands")
}
