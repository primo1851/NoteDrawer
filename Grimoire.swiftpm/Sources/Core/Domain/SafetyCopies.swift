import Foundation

/// Copies of notebooks taken just before a change made across the Library, such as updating
/// pages from a template in every notebook (E10). Each run gets its own folder; the newest few
/// runs are kept so the change can be put back.
struct NotebookSafetyCopies {
    static let folderName = "safety-copies"
    static let keptRuns = 3
    let notebooks: URL
    private var root: URL { notebooks.appendingPathComponent(Self.folderName, isDirectory: true) }
    private var fm: FileManager { .default }

    /// A new, empty folder for one run, named so runs sort oldest first.
    func begin(at date: Date = Date()) throws -> URL {
        let stamp = String(format: "%013.0f", date.timeIntervalSince1970 * 1000)
        let folder = root.appendingPathComponent("\(stamp)-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func package(_ id: UUID) -> URL { notebooks.appendingPathComponent(id.uuidString + ".grimoire", isDirectory: true) }

    /// Keeps a copy of a notebook's package in the run's folder.
    func copy(_ id: UUID, into folder: URL) throws {
        let target = folder.appendingPathComponent(id.uuidString + ".grimoire", isDirectory: true)
        guard !fm.fileExists(atPath: target.path) else { return }
        try fm.copyItem(at: package(id), to: target)
    }

    /// The notebooks a run holds copies of.
    func notebooks(in folder: URL) -> [UUID] {
        ((try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "grimoire" }
            .compactMap { UUID(uuidString: $0.deletingPathExtension().lastPathComponent) }
            .sorted { $0.uuidString < $1.uuidString }
    }

    /// Puts the copies back over the notebooks, except those in `skipping` (open ones). Returns how many.
    @discardableResult func restore(from folder: URL, skipping: Set<UUID> = []) throws -> Int {
        var restored = 0
        for id in notebooks(in: folder) where !skipping.contains(id) {
            let copy = folder.appendingPathComponent(id.uuidString + ".grimoire", isDirectory: true)
            let staged = notebooks.appendingPathComponent(".putback-" + UUID().uuidString, isDirectory: true)
            try fm.copyItem(at: copy, to: staged)
            if fm.fileExists(atPath: package(id).path) {
                try fm.removeItem(at: package(id))
                try fm.moveItem(at: staged, to: package(id))
            } else {
                try fm.moveItem(at: staged, to: package(id))
            }
            restored += 1
        }
        return restored
    }

    /// Removes all but the newest `keptRuns` runs. Returns how many were removed.
    @discardableResult func prune() -> Int {
        let runs = ((try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [])
            .filter { !$0.lastPathComponent.hasPrefix(".") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        var removed = 0
        for run in runs.dropLast(Self.keptRuns) where (try? fm.removeItem(at: run)) != nil { removed += 1 }
        return removed
    }
}
