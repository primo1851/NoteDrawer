import Foundation

/// How a new notebook starts: a designed cover (nil shows the first page), paper and pen (nil is
/// the standard one). Kept as names, so a value from a newer build reads as the plain choice.
struct NotebookStart: Codable, Equatable {
    static let blankPaper = PaperPreset(style: "Blank", spacing: nil)
    var cover: String?
    var paper = NotebookStart.blankPaper
    var pen: String?

    var jacket: NotebookJacket? { cover.flatMap(NotebookJacket.designed) }
    var penKind: PenKind? { pen.flatMap(PenKind.init(rawValue:)) }

    /// Takes up another space's suggestions. Anything that no longer matches the old ones was
    /// chosen by hand, and stays.
    mutating func follow(from old: NotebookStart, to new: NotebookStart) {
        if cover == old.cover { cover = new.cover }
        if paper == old.paper { paper = new.paper }
        if pen == old.pen { pen = new.pen }
    }
}

/// The Library's spaces, in order: what each is called, its symbol and how its new notebooks
/// start (KAN-122). Notebooks and labels keep a space's key, so renaming one changes no notebook.
struct SpaceList: Equatable {
    struct Entry: Codable, Equatable {
        let key: String
        var name: String
        var symbol: String
        var start: NotebookStart?
    }

    private struct Stored: Codable {
        var version = 1
        var spaces: [Entry]
    }

    static let storageKey = "grimoire.gallery.spaceList"
    static let setAsideKey = "grimoire.gallery.spaceList.setAside"
    static let maxName = 40
    /// Names the pickers use for "no space" and "every space".
    private static let reserved = ["All", "All Library", "None"]

    /// Symbols to choose from, with the names VoiceOver reads.
    static let symbols: [(symbol: String, name: String)] = [
        ("briefcase", "Briefcase"), ("book", "Book"), ("moon.stars", "Moon and stars"), ("leaf", "Leaf"),
        ("flame", "Flame"), ("sparkles", "Sparkles"), ("paintpalette", "Palette"), ("music.note", "Music note"),
        ("graduationcap", "Graduation cap"), ("house", "House"), ("heart", "Heart"), ("airplane", "Airplane"),
        ("fork.knife", "Fork and knife"), ("hammer", "Hammer"), ("cross.case", "First aid case"), ("star", "Star"),
    ]

    private static let originals: [Entry] = [
        Entry(key: LibrarySpace.work.key, name: "Work", symbol: "briefcase",
              start: NotebookStart(cover: NotebookJacket(shade: .midnight, material: .linen, binding: .sewn).style,
                                   paper: PaperPreset(style: "Dotted", spacing: nil), pen: PenKind.fineliner.rawValue)),
        Entry(key: LibrarySpace.reading.key, name: "Reading", symbol: "book",
              start: NotebookStart(cover: NotebookJacket(shade: .forest, material: .linen, binding: .sewn).style,
                                   paper: PaperPreset(style: "Ruled", spacing: nil), pen: PenKind.fountain.rawValue)),
        Entry(key: LibrarySpace.grimoire.key, name: "Grimoire", symbol: "moon.stars",
              start: NotebookStart(cover: NotebookJacket(shade: .oxblood, material: .leather, binding: .sewn).style,
                                   paper: NotebookStart.blankPaper, pen: PenKind.dip.rawValue)),
    ]

    private(set) var entries = SpaceList.originals
    /// The stored list could not be read. The original spaces stand in for it.
    private(set) var damaged = false

    init() {}

    /// "" is a list that was never changed.
    init(stored: String) {
        guard !stored.isEmpty else { return }
        guard let list = try? JSONDecoder().decode(Stored.self, from: Data(stored.utf8)), list.version == 1,
              list.spaces.allSatisfy({ !$0.key.isEmpty && !$0.name.isEmpty && !$0.symbol.isEmpty }),
              Set(list.spaces.map(\.key)).count == list.spaces.count else {
            damaged = true
            return
        }
        entries = list.spaces
        merge(SpaceList())
    }

    static func load(from defaults: UserDefaults = .standard) -> SpaceList {
        SpaceList(stored: defaults.string(forKey: storageKey) ?? "")
    }

    func encoded() throws -> String {
        String(decoding: try JSONEncoder().encode(Stored(spaces: entries)), as: UTF8.self)
    }

    /// Stores the list. One that could not be read is kept to one side first.
    func save(in defaults: UserDefaults = .standard) throws {
        let next = try encoded()
        if let old = defaults.object(forKey: Self.storageKey),
           (old as? String).map({ SpaceList(stored: $0).damaged }) ?? true,
           defaults.object(forKey: Self.setAsideKey) == nil {
            defaults.set(old, forKey: Self.setAsideKey)
        }
        defaults.set(next, forKey: Self.storageKey)
    }

    var spaces: [LibrarySpace] { entries.map { LibrarySpace(key: $0.key) } }

    /// The space stored under this key, if the list has it. "" is no space.
    func space(_ key: String) -> LibrarySpace? { spaces.first { $0.key == key } }

    func name(_ space: LibrarySpace) -> String { entry(space)?.name ?? space.key }
    func symbol(_ space: LibrarySpace) -> String { entry(space)?.symbol ?? "square.stack" }
    func start(_ space: LibrarySpace?) -> NotebookStart { space.flatMap(entry)?.start ?? NotebookStart() }

    /// The space after this one, for the keyboard shortcut. nil, all spaces, comes after the last.
    func next(after space: LibrarySpace?) -> LibrarySpace? {
        guard let space, let index = spaces.firstIndex(of: space) else { return spaces.first }
        return index + 1 < spaces.count ? spaces[index + 1] : nil
    }

    /// Why a name can't be used, or nil when it can.
    func problem(with name: String, for space: LibrarySpace? = nil) -> String? {
        let clean = Self.clean(name)
        if clean.isEmpty { return "Enter a name." }
        if clean.count > Self.maxName { return "Use up to \(Self.maxName) characters." }
        let folded = Self.folded(clean)
        if Self.reserved.contains(where: { Self.folded($0) == folded }) { return "Choose another name. Grimoire uses this one." }
        if entries.contains(where: { $0.key != space?.key && Self.folded($0.name) == folded }) { return "Another space has this name." }
        return nil
    }

    /// Adds a space. Its key is its first name, so a notebook moved to another iPad finds a space
    /// made with the same name there.
    @discardableResult mutating func add(_ name: String, symbol: String, start: NotebookStart? = nil) -> LibrarySpace? {
        guard problem(with: name) == nil else { return nil }
        let clean = Self.clean(name)
        let key = Self.unused(clean, among: entries.map(\.key))
        entries.append(Entry(key: key, name: clean, symbol: symbol, start: start))
        return LibrarySpace(key: key)
    }

    mutating func rename(_ space: LibrarySpace, to name: String) {
        guard problem(with: name, for: space) == nil else { return }
        edit(space) { $0.name = Self.clean(name) }
    }

    mutating func setSymbol(_ symbol: String, for space: LibrarySpace) { edit(space) { $0.symbol = symbol } }
    mutating func setStart(_ start: NotebookStart, for space: LibrarySpace) { edit(space) { $0.start = start } }

    /// Takes an added space off the list. Its notebooks stay in the Library and keep their label,
    /// so adding the space again brings them back to it.
    @discardableResult mutating func remove(_ space: LibrarySpace) -> Bool {
        guard !LibrarySpace.original.contains(space), entry(space) != nil else { return false }
        entries.removeAll { $0.key == space.key }
        return true
    }

    /// Adds the spaces missing here, as when restoring a backup; what is here already wins.
    mutating func merge(_ other: SpaceList) {
        for var incoming in other.entries where entry(LibrarySpace(key: incoming.key)) == nil {
            incoming.name = Self.unused(incoming.name, among: entries.map(\.name))
            entries.append(incoming)
        }
    }

    private func entry(_ space: LibrarySpace) -> Entry? { entries.first { $0.key == space.key } }

    private mutating func edit(_ space: LibrarySpace, _ change: (inout Entry) -> Void) {
        guard let index = entries.firstIndex(where: { $0.key == space.key }) else { return }
        change(&entries[index])
    }

    private static func clean(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func folded(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    /// The name itself, or with the first free number after it.
    private static func unused(_ name: String, among taken: [String]) -> String {
        let used = Set(taken.map(folded))
        guard used.contains(folded(name)) else { return name }
        var number = 2
        while used.contains(folded("\(name) \(number)")) { number += 1 }
        return "\(name) \(number)"
    }
}
