import Foundation

/// The scanned pages on the review screen, and those added last, which Undo puts back there.
struct ScanBatch: Codable, Equatable {
    static let maxPages = 100

    var items: [ScanItem] = []
    var added: [ScanItem] = []

    /// These pages are in their notebooks.
    mutating func finish(_ ids: Set<UUID>) {
        added += items.filter { ids.contains($0.id) }
        items.removeAll { ids.contains($0.id) }
    }

    /// These pages, taken out of their notebooks again, wait ahead of the rest.
    mutating func putBack(_ ids: Set<UUID>) {
        items = added.filter { ids.contains($0.id) } + items
        added = []
    }

    /// Pages meant for a notebook that is no longer there ask for another.
    mutating func releaseMissing(existing: Set<UUID>) {
        for index in items.indices {
            if case let .notebook(id)? = items[index].destination, !existing.contains(id) { items[index].destination = nil }
        }
    }

    /// Every picture these pages can still go back to.
    var files: Set<String> {
        Set((items + added).flatMap { [$0.version.file, $0.whole?.file].compactMap { $0 } })
    }
}

// What the review screen does to the pages.
extension ScanBatch {
    /// How many more pages can come in.
    var room: Int { max(0, Self.maxPages - items.count) }

    static let fullNote = "Up to \(maxPages) pages can wait here, so the ones after them were left out. Add these first, then bring in the rest."

    /// A camera scan exists nowhere else once the camera closes, so all of it comes in. Photos and files stop
    /// at the most that can wait, and can be chosen again.
    func takesMore(fromCamera: Bool) -> Bool { fromCamera || room > 0 }

    /// The screen opens, from a notebook or from the Library (nil). Pages that never had anywhere to
    /// go take the open notebook. Those whose own notebook is gone ask for another.
    mutating func open(from notebook: UUID?, existing: Set<UUID>) {
        if let notebook {
            for index in items.indices where items[index].destination == nil { items[index].destination = .notebook(notebook) }
        }
        releaseMissing(existing: existing)
    }

    mutating func edit(_ ids: Set<UUID>, _ change: (inout ScanItem) -> Void) {
        for index in items.indices where ids.contains(items[index].id) { change(&items[index]) }
    }

    mutating func send(_ ids: Set<UUID>, to destination: ScanDestination) {
        edit(ids) { $0.destination = destination }
    }

    func hasPDF(in ids: Set<UUID>) -> Bool { items.contains { ids.contains($0.id) && $0.kind == .pdf } }

    /// The paper these pages share; nil when they differ.
    func paper(of ids: Set<UUID>) -> ScanPaper? {
        let papers = Set(items.filter { ids.contains($0.id) }.map(\.paper))
        return papers.count == 1 ? papers.first : nil
    }

    /// A picture has no size of its own on paper, so "As in the file" is only for pages of a PDF.
    mutating func setPaper(_ paper: ScanPaper, for ids: Set<UUID>) {
        edit(ids) { if paper != .file || $0.kind == .pdf { $0.paper = paper } }
    }

    mutating func move(_ id: UUID, by offset: Int) {
        guard let from = items.firstIndex(where: { $0.id == id }), items.indices.contains(from + offset) else { return }
        items.insert(items.remove(at: from), at: from + offset)
    }

    /// Pages dropped on another take its place, in the order they were in: ahead of it when they come
    /// from further on, behind it when they come from before, so the last place can be reached too.
    mutating func move(_ ids: Set<UUID>, to target: UUID) {
        guard !ids.contains(target), let from = items.firstIndex(where: { ids.contains($0.id) }),
              let place = items.firstIndex(where: { $0.id == target }) else { return }
        let moving = items.filter { ids.contains($0.id) }
        items.removeAll { ids.contains($0.id) }
        let landing = items.firstIndex { $0.id == target } ?? items.endIndex
        items.insert(contentsOf: moving, at: from < place ? landing + 1 : landing)
    }

    /// Cuts the open notebooks among these pages in two. Returns the same pages, now with both halves.
    mutating func split(_ ids: Set<UUID>) -> Set<UUID> {
        var chosen = ids
        items = items.flatMap { item -> [ScanItem] in
            guard ids.contains(item.id) else { return [item] }
            let halves = item.split()
            chosen.formUnion(halves.map(\.id))
            return halves
        }
        return chosen
    }

    mutating func remove(_ ids: Set<UUID>) { items.removeAll { ids.contains($0.id) } }

    /// The numbers these pages show on the screen, from 1.
    func numbers(of ids: Set<UUID>) -> [Int] {
        items.enumerated().filter { ids.contains($0.element.id) }.map { $0.offset + 1 }
    }
}

/// Where scanned pages wait on disk, so closing the app on the review screen loses nothing.
struct ScanTray {
    let folder: URL
    init(notebooks: URL) { folder = notebooks.appendingPathComponent("Scans waiting", isDirectory: true) }

    private var list: URL { folder.appendingPathComponent("waiting.json") }
    func url(_ file: String) -> URL { folder.appendingPathComponent(file) }

    /// Keeps a picture and returns its file name. It has to be put in a list with `save` to stay.
    func store(_ data: Data, ext: String) throws -> String {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = UUID().uuidString + "." + ext
        try data.write(to: url(file), options: .atomic)
        return file
    }

    /// The pages waiting. One whose picture is missing or damaged is left out; the others stay.
    func load() -> ScanBatch {
        guard var batch = saved() else { return ScanBatch() }
        func usable(_ item: ScanItem) -> Bool {
            item.isValid && FileManager.default.fileExists(atPath: url(item.source.file).path)
        }
        batch.items.removeAll { !usable($0) }
        batch.added.removeAll { !usable($0) }
        return batch
    }

    /// Writes the list, then deletes the pictures it no longer uses. A picture that was just stored
    /// and isn't in any list yet stays: more pages can be on their way in.
    func save(_ batch: ScanBatch) throws {
        let before = saved()?.files ?? []
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(batch).write(to: list, options: .atomic)
        for file in before.subtracting(batch.files) { try? FileManager.default.removeItem(at: url(file)) }
    }

    /// Deletes pictures no list uses, left when the app closed while pages were coming in.
    /// Only for when nothing is coming in.
    func clean() {
        let fm = FileManager.default
        guard let used = saved()?.files ?? (fm.fileExists(atPath: list.path) ? nil : []) else { return }
        for file in (try? fm.contentsOfDirectory(atPath: folder.path)) ?? [] where file != list.lastPathComponent && !used.contains(file) {
            try? fm.removeItem(at: url(file))
        }
    }

    private func saved() -> ScanBatch? {
        (try? Data(contentsOf: list)).flatMap { try? JSONDecoder().decode(ScanBatch.self, from: $0) }
    }
}
