import Foundation

/// Spaces that can be renamed and added (KAN-122), and what each suggests for a new notebook.
func spaceListTest() throws {
    // Without a stored list there are the three original spaces, as before the update.
    var list = SpaceList()
    precondition(list.spaces == [.work, .reading, .grimoire] && !list.damaged)
    precondition(list.name(.work) == "Work" && list.symbol(.reading) == "book")
    precondition(list.space("Grimoire") == .grimoire && list.space("") == nil && list.space("Garden") == nil)

    // Renaming changes what is shown. The key inside notebooks and labels stays the same.
    let notebook = UUID(), herbs = UUID(), foreign = UUID()
    var labels = LibrarySpace.assigning("{}", id: notebook, to: .work)
    list.rename(.work, to: "  Studio ")
    precondition(list.name(.work) == "Studio" && LibrarySpace.work.key == "Work")
    precondition(LibrarySpace.decode(labels, in: list) == [notebook: .work])
    precondition(NavigationMap.path("Now", spaces: list) == "Sidebar › Studio › Now")

    // Names: something to read, short, and not used twice, whatever the case or accents.
    precondition(list.problem(with: " ") != nil && list.problem(with: "reading") != nil)
    precondition(list.problem(with: "RÉADING") != nil && list.problem(with: "All") != nil)
    precondition(list.problem(with: String(repeating: "a", count: 41)) != nil)
    precondition(list.problem(with: "Studio", for: .work) == nil && list.problem(with: "Studio") != nil)
    precondition(list.problem(with: "Work") == nil, "the old name is free again")

    // Added spaces get their own key, even when the name is an old key.
    guard let garden = list.add("Garden", symbol: "leaf"), let second = list.add("Work", symbol: "hammer") else {
        preconditionFailure("could not add a space")
    }
    precondition(garden.key == "Garden" && second.key != "Work" && list.name(second) == "Work")
    precondition(list.add("garden", symbol: "leaf") == nil && list.spaces.count == 5)
    labels = LibrarySpace.assigning(labels, id: herbs, to: garden)
    precondition(LibrarySpace.decode(labels, in: list)[herbs] == garden)

    // Switching goes through All and every space, then starts again.
    var seen: [LibrarySpace?] = []
    var current: LibrarySpace?
    for _ in 0..<6 { current = list.next(after: current); seen.append(current) }
    precondition(seen == [.work, .reading, .grimoire, garden, second, nil])

    // A label this iPad has no space for is kept while other notebooks change.
    var raw = try JSONDecoder().decode([String: String].self, from: Data(labels.utf8))
    raw[foreign.uuidString] = "Atelier"
    labels = String(decoding: try JSONEncoder().encode(raw), as: UTF8.self)
    precondition(LibrarySpace.decode(labels, in: list)[foreign] == nil)
    labels = LibrarySpace.assigning(labels, id: notebook, to: .reading)
    raw = try JSONDecoder().decode([String: String].self, from: Data(labels.utf8))
    precondition(raw[foreign.uuidString] == "Atelier" && raw[notebook.uuidString] == "Reading")

    // Removing a space leaves its notebooks in the Library. Adding it back finds them again.
    precondition(!list.remove(.grimoire), "the original three stay")
    precondition(list.remove(garden) && list.space("Garden") == nil)
    precondition(LibrarySpace.decode(labels, in: list)[herbs] == nil)
    precondition(list.add("Garden", symbol: "leaf") == garden && LibrarySpace.decode(labels, in: list)[herbs] == garden)

    // The Library, its search and its sidebar work the same in an added space.
    let scope = LibraryScope(spaceName: "Garden", spaceData: labels, list: list)
    precondition(scope.space == garden && scope.includes(herbs) && !scope.includes(notebook) && !scope.includesCorrespondences)
    precondition(LibraryScope(spaceName: "Gone", spaceData: labels, list: list).space == nil)
    precondition(NavigationMap.sidebar(for: garden).map(\.name) == NavigationMap.sidebar(for: .reading).map(\.name))
    precondition(LibrarySpace.decode(LibrarySpace.adopting("{}", from: [herbs: "Garden", foreign: "Atelier"], in: list), in: list) == [herbs: garden])

    // Suggestions for new notebooks: each original space has its own, a new one starts plain.
    precondition(list.start(garden) == NotebookStart())
    let starts = SpaceList().spaces.map { SpaceList().start($0) }
    precondition(starts.allSatisfy { $0.jacket != nil && $0.penKind != nil })
    precondition(starts[0] != starts[1] && starts[1] != starts[2] && starts[0] != starts[2])
    let blue = NotebookStart(cover: NotebookJacket(shade: .midnight, material: .kraft, binding: .spiral).style,
                             paper: PaperPreset(style: "Dotted", spacing: 20), pen: "pencil")
    list.setStart(blue, for: garden)

    // The list survives being stored, and a list that cannot be read is never overwritten silently.
    let stored = try list.encoded()
    precondition(SpaceList(stored: stored) == list && SpaceList(stored: stored).start(garden) == blue)
    let unreadable = SpaceList(stored: "{\"version\":9}")
    precondition(unreadable.damaged && unreadable.spaces == [.work, .reading, .grimoire])
    let suite = "spaces-\(UUID())"
    guard let defaults = UserDefaults(suiteName: suite) else { throw DomainError.invalid }
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set("{\"version\":9}", forKey: SpaceList.storageKey)
    try list.save(in: defaults)
    precondition(defaults.string(forKey: SpaceList.setAsideKey) == "{\"version\":9}")
    precondition(SpaceList.load(from: defaults) == list)
    var renamed = list
    renamed.rename(garden, to: "Herbs")
    try renamed.save(in: defaults)
    precondition(defaults.string(forKey: SpaceList.setAsideKey) == "{\"version\":9}", "keep the first copy")

    // A stored list missing an original space, or with a clash, still reads safely.
    let partial = SpaceList(stored: "{\"version\":1,\"spaces\":[{\"key\":\"Garden\",\"name\":\"Garden\",\"symbol\":\"leaf\"}]}")
    precondition(!partial.damaged && Set(partial.spaces.map(\.key)) == ["Garden", "Work", "Reading", "Grimoire"])
    precondition(SpaceList(stored: "{\"version\":1,\"spaces\":[{\"key\":\"A\",\"name\":\"A\",\"symbol\":\"leaf\"},{\"key\":\"A\",\"name\":\"B\",\"symbol\":\"leaf\"}]}").damaged)

    // Restoring a backup adds its spaces beside the ones here, and what is here wins.
    var here = SpaceList()
    here.rename(.work, to: "Office")
    here.merge(list)
    precondition(here.name(.work) == "Office" && here.space("Garden") == garden && here.start(garden) == blue)
    var clash = SpaceList()
    _ = clash.add("Herbs", symbol: "leaf")
    clash.merge(renamed)
    precondition(Set(clash.spaces.map { clash.name($0).lowercased() }).count == clash.spaces.count)
    print("PASS: spaces can be renamed, added and removed without changing a notebook, and survive a restore")
}

func notebookStartTest() {
    let work = SpaceList().start(.work), reading = SpaceList().start(.reading)
    // Choosing a space fills in its look. Changing the space swaps only what was suggested.
    var look = NotebookStart()
    look.follow(from: NotebookStart(), to: work)
    precondition(look == work)
    look.pen = "parallel"
    look.follow(from: work, to: reading)
    precondition(look.cover == reading.cover && look.paper == reading.paper && look.pen == "parallel")
    look.follow(from: reading, to: NotebookStart())
    precondition(look.cover == nil && look.paper == NotebookStart().paper && look.pen == "parallel")
    // Unknown values from a newer build read as the plain choice instead of failing.
    let odd = NotebookStart(cover: "v9|Silk", paper: PaperPreset(style: "Hexagon", spacing: nil), pen: "quill")
    precondition(odd.jacket == nil && odd.penKind == nil)
    print("PASS: a space suggests cover, paper and pen, and choices made by hand stay")
}
