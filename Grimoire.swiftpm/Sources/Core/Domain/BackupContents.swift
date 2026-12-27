import Foundation

/// What a portable backup holds, written into it just before it is finished. A copy that only
/// partly reached iCloud Drive or another disk is then noticed when it is restored (KAN-59).
struct BackupContents: Codable, Equatable {
    struct Item: Codable, Equatable {
        var id: UUID
        var title: String
    }

    static let fileName = "Contents.json"

    var made: Date
    var notebooks: [Item] = []
    var books: [Item] = []
    /// What could not be read, so is not in the backup.
    var leftOut: [String] = []

    static func read(from backup: URL) -> BackupContents? {
        guard let data = try? Data(contentsOf: backup.appendingPathComponent(fileName)) else { return nil }
        return try? JSONDecoder().decode(BackupContents.self, from: data)
    }

    func write(to backup: URL) throws {
        try JSONEncoder().encode(self).write(to: backup.appendingPathComponent(Self.fileName), options: .atomic)
    }

    /// Titles of the notebooks and books listed here that the backup folder doesn't hold.
    func missing(from backup: URL) -> [String] {
        func lacks(_ path: String) -> Bool { !FileManager.default.fileExists(atPath: backup.appendingPathComponent(path).path) }
        return notebooks.filter { lacks("Notebooks/\($0.id.uuidString).json") }.map(\.title)
            + books.filter { lacks("Books/\($0.id.uuidString)/book.json") }.map(\.title)
    }
}

/// Page templates, sigils and correspondence tables in a portable backup. A restore adds what
/// this iPad doesn't have and replaces nothing.
extension PortableBackup {
    struct Tally {
        var imported = 0
        var skipped = 0
        var failed = 0
    }

    private static let templatesFolder = "Templates"
    private static let sigilsFile = "Sigils.json"
    private static let tablesFile = "Correspondences.json"

    private static func templateFiles(_ folder: URL) -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).filter {
            $0.pathExtension == "json" && UUID(uuidString: $0.deletingPathExtension().lastPathComponent) != nil
        }
    }

    static func copyLibraryFiles(from notebooks: URL, to backup: URL) throws {
        let fm = FileManager.default
        let templates = templateFiles(TemplateLibrary(notebooks: notebooks).folder)
        if !templates.isEmpty {
            let folder = backup.appendingPathComponent(templatesFolder, isDirectory: true)
            try fm.createDirectory(at: folder, withIntermediateDirectories: true)
            for url in templates { try fm.copyItem(at: url, to: folder.appendingPathComponent(url.lastPathComponent)) }
        }
        for (file, name) in [(SigilLibrary(notebooks: notebooks).file, sigilsFile),
                             (CorrespondenceLibrary(notebooks: notebooks).file, tablesFile)] where fm.fileExists(atPath: file.path) {
            try fm.copyItem(at: file, to: backup.appendingPathComponent(name))
        }
    }

    static func restoreLibraryFiles(from backup: URL, to notebooks: URL) -> Tally {
        var tally = Tally()
        restoreTemplates(from: backup.appendingPathComponent(templatesFolder, isDirectory: true),
                         to: TemplateLibrary(notebooks: notebooks), tally: &tally)
        add(from: backup.appendingPathComponent(sigilsFile), to: SigilLibrary(notebooks: notebooks).file,
            limit: SigilLibrary.maxSigils, valid: { (sigil: Sigil) in sigil.valid }, tally: &tally)
        add(from: backup.appendingPathComponent(tablesFile), to: CorrespondenceLibrary(notebooks: notebooks).file,
            limit: CorrespondenceLibrary.maxTables, valid: { (table: CorrespondenceTable) in table.valid }, tally: &tally)
        return tally
    }

    private static func restoreTemplates(from folder: URL, to library: TemplateLibrary, tally: inout Tally) {
        let fm = FileManager.default
        let files = templateFiles(folder)
        guard !files.isEmpty else { return }
        let readable = TemplateLibrary(folder: folder).load()
        tally.failed += files.count - readable.count
        var count = templateFiles(library.folder).count
        for template in readable {
            let name = template.id.uuidString + ".json", target = library.folder.appendingPathComponent(name)
            if fm.fileExists(atPath: target.path) { tally.skipped += 1; continue }
            do {
                guard count < TemplateLibrary.maxCount else { throw DomainError.invalid }
                try fm.createDirectory(at: library.folder, withIntermediateDirectories: true)
                try fm.copyItem(at: folder.appendingPathComponent(name), to: target)
                count += 1
                tally.imported += 1
            } catch { tally.failed += 1 }
        }
    }

    /// Adds the backup's items this iPad doesn't have. A list here that can't be read is left alone.
    private static func add<Item: Codable & Identifiable>(from source: URL, to file: URL, limit: Int,
                                                          valid: (Item) -> Bool, tally: inout Tally) where Item.ID == UUID {
        let fm = FileManager.default
        guard fm.fileExists(atPath: source.path) else { return }
        do {
            let incoming = try JSONDecoder().decode([Item].self, from: Data(contentsOf: source)).filter(valid)
            var items = fm.fileExists(atPath: file.path) ? try JSONDecoder().decode([Item].self, from: Data(contentsOf: file)) : []
            var known = Set(items.map(\.id))
            let additions = incoming.filter { known.insert($0.id).inserted }
            tally.skipped += incoming.count - additions.count
            guard !additions.isEmpty else { return }
            items += additions
            guard items.count <= limit else { throw DomainError.invalid }
            try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(items).write(to: file, options: .atomic)
            tally.imported += additions.count
        } catch { tally.failed += 1 }
    }

    /// How many of a backup's files are still only in iCloud. Until a file is downloaded, iCloud
    /// Drive can show a hidden ".name.icloud" in its place, which a restore would pass over.
    static func notDownloaded(_ backup: URL) -> Int {
        guard let items = FileManager.default.enumerator(at: backup, includingPropertiesForKeys: nil) else { return 0 }
        var count = 0
        for case let url as URL in items where url.lastPathComponent.hasPrefix(".") && url.pathExtension == "icloud" { count += 1 }
        return count
    }
}
