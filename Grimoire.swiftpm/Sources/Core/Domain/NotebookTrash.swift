import Foundation

struct NotebookTrash {
    let notebooks: URL
    private var directory: URL { notebooks.appendingPathComponent("Recently Deleted", isDirectory: true) }

    func storedURL(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString + ".grimoire")
    }

    func moveToTrash(_ id: UUID) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = notebooks.appendingPathComponent(id.uuidString + ".grimoire")
        try FileManager.default.moveItem(at: file, to: storedURL(id))
    }

    func restore(_ id: UUID) throws {
        let file = notebooks.appendingPathComponent(id.uuidString + ".grimoire")
        try FileManager.default.moveItem(at: storedURL(id), to: file)
    }

    func titles() throws -> [UUID: String] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [:] }
        var result: [UUID: String] = [:]
        for file in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            where file.pathExtension == "grimoire" {
            if let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) {
                result[id] = (try? DomainPackage(root: file).load().title) ?? id.uuidString
            }
        }
        return result
    }
}

enum BackupNotebookConflict: String, CaseIterable, Identifiable {
    case skip = "Keep existing notebook"
    case copy = "Restore a separate copy"
    var id: Self { self }
}
