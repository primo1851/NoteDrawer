import Foundation

/// What takes space in the library, by category, for Settings › Storage (KAN-27).
struct StorageUsage: Equatable {
    var notebooks: Int64 = 0        // the current version of every notebook
    var history: Int64 = 0          // earlier versions kept for Version history
    var books: Int64 = 0            // converted books, their pictures and original files
    var recentlyDeleted: Int64 = 0
    var other: Int64 = 0            // brush archives, indexes and everything else in the library folder
    var total: Int64 { notebooks + history + books + recentlyDeleted + other }

    static func measure(library root: URL) -> StorageUsage {
        let fm = FileManager.default
        var usage = StorageUsage()
        let books = BookLibrary(notebooks: root).folder.standardizedFileURL
        let trash = NotebookTrash(notebooks: root).folder.standardizedFileURL
        for item in (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey])) ?? [] {
            let url = item.standardizedFileURL
            if url == books { usage.books += DiagnosticSummary.bytes(under: url) }
            else if url == trash { usage.recentlyDeleted += DiagnosticSummary.bytes(under: url) }
            else if url.pathExtension == "grimoire", UUID(uuidString: url.deletingPathExtension().lastPathComponent) != nil {
                let package = DomainPackage(root: url).usage()
                usage.notebooks += package.current
                usage.history += package.history
            } else if (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
                usage.other += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            } else { usage.other += DiagnosticSummary.bytes(under: url) }
        }
        return usage
    }

    /// Clears the history of every notebook in the library, keeping each one's current version.
    /// A notebook that cannot be read is left untouched. Returns bytes freed and notebooks skipped.
    static func clearHistory(library root: URL, now: Date = Date()) -> (freed: Int64, skipped: Int) {
        var freed: Int64 = 0, skipped = 0
        for url in (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
            where url.pathExtension == "grimoire" && UUID(uuidString: url.deletingPathExtension().lastPathComponent) != nil {
            do { freed += try DomainPackage(root: url).removeOldRevisions(now: now) } catch { skipped += 1 }
        }
        return (freed, skipped)
    }
}

extension NotebookTrash {
    var folder: URL { notebooks.appendingPathComponent("Recently Deleted", isDirectory: true) }

    /// Deletes every notebook in Recently Deleted for good. Returns how many were removed.
    @discardableResult func empty() throws -> Int {
        let fm = FileManager.default
        guard fm.fileExists(atPath: folder.path) else { return 0 }
        var removed = 0
        for file in try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) where file.pathExtension == "grimoire" {
            try fm.removeItem(at: file)
            removed += 1
        }
        return removed
    }
}
