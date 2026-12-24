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

    /// The pages added last wait again, ahead of the rest.
    mutating func putBack() {
        items = added + items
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
