import Foundation

/// Everything in the library in one folder that can be read without Grimoire, made into a ZIP by
/// the app (KAN-59). A backup is for putting a library back, with its settings and brushes; an
/// archive is for keeping, reading and taking elsewhere.
enum LibraryArchive {
    /// What the archive holds, with each file's path inside it. Links in notebooks and highlights
    /// name notebooks and books by the ids given here.
    struct Manifest: Codable, Equatable {
        struct Notebook: Codable, Equatable {
            var id: UUID
            var title: String
            var pages: Int
            var space: String? = nil
            /// The book its notes are about.
            var book: UUID? = nil
            /// The whole notebook, which Grimoire can import.
            var file: String
            /// Its pages as they looked when the archive was made.
            var pdf: String? = nil
        }
        struct Book: Codable, Equatable {
            var id: UUID
            var title: String
            var author: String? = nil
            /// The SHA-256 of the file the book was first imported from.
            var sha256: String? = nil
            /// The EPUB or PDF. Nil when Grimoire doesn't have it.
            var original: String? = nil
            var highlights = 0
            /// The highlights and notes to read, as Markdown.
            var markdown: String? = nil
            /// The same as W3C Web Annotations.
            var annotations: String? = nil
        }
        struct Table: Codable, Equatable {
            var id: UUID
            var name: String
            var file: String
        }
        struct Asset: Codable, Equatable {
            var id: UUID
            var name: String
            /// A picture of it, for the kinds other apps can open.
            var file: String? = nil
        }

        var format = "GrimoireArchive1"
        var made: Date
        var notebooks: [Notebook] = []
        var books: [Book] = []
        var correspondences: [Table] = []
        var assets: [Asset] = []
        /// What could not be read, so is missing or only partly here.
        var leftOut: [String] = []

        var booksWithoutFile: [String] { books.filter { $0.original == nil }.map(\.title) }
    }

    static let manifestName = "Manifest.json"
    static let readMeName = "Read me.txt"

    /// "Grimoire archive 2026-12-22", for the folder and the ZIP.
    static func name(for date: Date, calendar: Calendar = .current) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let c = gregorian.dateComponents([.year, .month, .day], from: date)
        return "Grimoire archive " + String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// File names from titles, never two alike in one folder, on disks that ignore case too.
    private struct FileNames {
        private var taken: Set<String> = []
        mutating func name(for title: String) -> String {
            var base = ExportNaming.clean(title)
            // Disks limit a name's bytes, not its letters.
            while base.count > 80 || base.utf8.count > 180 { base.removeLast() }
            base = base.trimmingCharacters(in: .whitespaces)
            var name = base, number = 2
            while !taken.insert(name.lowercased()).inserted {
                name = "\(base) (\(number))"
                number += 1
            }
            return name
        }
    }

    private static let fm = FileManager.default

    // MARK: Gathering

    /// Puts the library's files into `folder`, which must not exist yet. A notebook or book that
    /// can't be read is named in `leftOut`. `between` runs before each one, and can stop the work
    /// by throwing. The app may then add PDFs, and calls `finish` last.
    static func write(to folder: URL, notebooks root: URL, now: Date = Date(), between: () throws -> Void = {}) throws -> Manifest {
        guard !fm.fileExists(atPath: folder.path) else { throw DomainError.invalid }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        var manifest = Manifest(made: now)
        try addNotebooks(from: root, to: folder, manifest: &manifest, between: between)
        try addBooks(from: root, to: folder, manifest: &manifest, between: between)
        try between()
        try addAssets(from: root, to: folder, manifest: &manifest)
        try addTables(from: root, to: folder, manifest: &manifest)
        // Templates, sigils and tables as Grimoire keeps them.
        let library = folder.appendingPathComponent("Library", isDirectory: true)
        try fm.createDirectory(at: library, withIntermediateDirectories: true)
        try PortableBackup.copyLibraryFiles(from: root, to: library)
        if (try? fm.contentsOfDirectory(atPath: library.path))?.isEmpty == true { try fm.removeItem(at: library) }
        return manifest
    }

    /// Writes the list of what is here and the note that explains it. Without them the archive isn't finished.
    static func finish(_ manifest: Manifest, in folder: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(manifest).write(to: folder.appendingPathComponent(manifestName), options: .atomic)
        try Data(readMe(manifest).utf8).write(to: folder.appendingPathComponent(readMeName), options: .atomic)
    }

    static func read(_ data: Data) throws -> Manifest {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Manifest.self, from: data)
    }

    /// Whether every file gathered is in the ZIP, whole.
    static func holds(_ zip: ZipIndex, everythingIn folder: URL) -> Bool {
        guard !zip.recovered, let paths = try? fm.subpathsOfDirectory(atPath: folder.path) else { return false }
        for path in paths {
            let url = folder.appendingPathComponent(path)
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]) else { return false }
            if values.isRegularFile == true, zip.entries[folder.lastPathComponent + "/" + path]?.size != values.fileSize { return false }
        }
        return true
    }

    private static func place(_ name: String, in folder: URL) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        return url
    }

    private static func addNotebooks(from root: URL, to folder: URL, manifest: inout Manifest, between: () throws -> Void) throws {
        var names = FileNames()
        let packages = ((try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "grimoire" && UUID(uuidString: $0.deletingPathExtension().lastPathComponent) != nil }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        for url in packages {
            try between()
            try PortableBackup.pool {
                let package = DomainPackage(root: url)
                // Another window can save while this reads, so a failure is tried once more.
                guard let document = (try? package.load(caching: false)) ?? (try? package.load(caching: false)) else {
                    if fm.fileExists(atPath: url.path) { manifest.leftOut.append((try? package.summary().title) ?? "A notebook") }
                    return
                }
                let file = "Notebooks/" + names.name(for: document.title) + ".json"
                try JSONEncoder().encode(document).write(to: place(file, in: folder), options: .atomic)
                manifest.notebooks.append(.init(id: document.id, title: document.title, pages: document.pages.count,
                                                space: document.space, book: document.bookID, file: file))
            }
        }
        manifest.notebooks.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private static func addBooks(from root: URL, to folder: URL, manifest: inout Manifest, between: () throws -> Void) throws {
        var names = FileNames()
        let library = BookLibrary(notebooks: root)
        for id in library.ids() {
            try between()
            try PortableBackup.pool {
                let book = library.load(id), identity = library.identity(id), original = library.original(id)
                let title = book?.title ?? identity?.title ?? "A book"
                if book == nil { manifest.leftOut.append(title) }
                guard book != nil || original != nil else { return }
                var entry = Manifest.Book(id: id, title: title, author: book?.author ?? identity?.author, sha256: identity?.sha256)
                let name = names.name(for: title)
                if let original {
                    let file = "Books/\(name).\(original.pathExtension)"
                    try fm.copyItem(at: original, to: place(file, in: folder))
                    entry.original = file
                }
                let state = library.state(id), orphans = state.orphans ?? []
                if let book, !(state.annotations.isEmpty && orphans.isEmpty) {
                    func save(_ format: BookHighlightsExport.Format, in kind: String) throws -> String {
                        let file = "\(kind)/\(name).\(format.fileExtension)"
                        try BookHighlightsExport.data(format, book: book, marks: state.annotations, orphans: orphans,
                                                      exported: manifest.made, sha256: identity?.sha256)
                            .write(to: place(file, in: folder), options: .atomic)
                        return file
                    }
                    entry.highlights = state.annotations.count + orphans.count
                    entry.markdown = try save(.markdown, in: "Highlights")
                    entry.annotations = try save(.json, in: "Annotations")
                }
                manifest.books.append(entry)
            }
        }
        manifest.books.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    /// Saved assets: all of them as Grimoire keeps them, and photos and ink as files other apps open.
    private static func addAssets(from root: URL, to folder: URL, manifest: inout Manifest) throws {
        let assets: [ReusableAsset]
        do { assets = try AssetLibrary(notebooks: root).load() } catch {
            manifest.leftOut.append("The asset library")
            return
        }
        guard !assets.isEmpty else { return }
        try JSONEncoder().encode(assets).write(to: place("Library/Assets.json", in: folder), options: .atomic)
        var names = FileNames()
        for asset in assets {
            var entry = Manifest.Asset(id: asset.id, name: asset.name)
            if let picture = picture(of: asset) {
                let file = "Assets/" + names.name(for: asset.name) + "." + picture.type
                try picture.data.write(to: place(file, in: folder), options: .atomic)
                entry.file = file
            }
            manifest.assets.append(entry)
        }
    }

    private static func picture(of asset: ReusableAsset) -> (data: Data, type: String)? {
        guard let data = asset.layer.payload, asset.paperPreset == nil else { return nil }
        if asset.layer.kind == .vectorInk {
            var page = DomainPage()
            page.layers = [asset.layer]
            return (try? VectorInkSVG.data(page)).map { ($0, "svg") }
        }
        return pictureType(data).map { (data, $0) }
    }

    /// The file extension for a picture's bytes, by how they begin.
    static func pictureType(_ data: Data) -> String? {
        let start = [UInt8](data.prefix(12))
        if start.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "png" }
        if start.starts(with: [0xFF, 0xD8, 0xFF]) { return "jpg" }
        if start.count == 12, String(decoding: start[4..<12], as: UTF8.self) == "ftypheic" { return "heic" }
        return nil
    }

    private static func addTables(from root: URL, to folder: URL, manifest: inout Manifest) throws {
        let library = CorrespondenceLibrary(notebooks: root)
        guard fm.fileExists(atPath: library.file.path) else { return }
        var names = FileNames()
        for table in library.load() {
            let file = "Correspondences/" + names.name(for: table.name) + ".csv"
            try Data(csv(table).utf8).write(to: place(file, in: folder), options: .atomic)
            manifest.correspondences.append(.init(id: table.id, name: table.name, file: file))
        }
    }

    /// A correspondence table for a spreadsheet: a row for each entry, and links to its pages last.
    static func csv(_ table: CorrespondenceTable) -> String {
        var rows: [[String]] = [["Name"] + table.columns + ["Pages"]]
        for entry in table.entries {
            var row = [entry.name]
            for column in table.columns { row.append(entry.value(column) ?? "") }
            let links = entry.pages.map { AppRoute.page(notebook: $0.notebookID, page: $0.pageID).url.absoluteString }
            row.append(links.joined(separator: " "))
            rows.append(row)
        }
        return rows.map { $0.map(BookHighlightsExport.cell).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    // MARK: What it says

    /// What the screen says once the archive is saved, a line for each thing to know.
    static func report(_ manifest: Manifest, bytes: Int64) -> [String] {
        func count(_ n: Int, _ one: String) -> String { n == 1 ? "1 \(one)" : "\(n) \(one)s" }
        var lines = ["Saved \(count(manifest.notebooks.count, "notebook")) and \(count(manifest.books.count, "book")), \(StorageGuard.size(bytes))."]
        if !manifest.booksWithoutFile.isEmpty {
            lines.append("Without the original file of \(listed(manifest.booksWithoutFile)), which Grimoire doesn't have. To add an EPUB, open the book and choose More › Refresh from the original file.")
        }
        if !manifest.leftOut.isEmpty { lines.append("Can't be read, so missing or only partly there: \(listed(manifest.leftOut)).") }
        return lines
    }

    /// "A, B, C and 2 more".
    static func listed(_ titles: [String]) -> String {
        guard titles.count > 1 else { return titles.first ?? "" }
        guard titles.count > 4 else { return titles.dropLast().joined(separator: ", ") + " and " + titles[titles.count - 1] }
        return titles.prefix(3).joined(separator: ", ") + " and \(titles.count - 3) more"
    }

    static func readMe(_ manifest: Manifest) -> String {
        func has(_ folder: String, _ files: [String?]) -> Bool { files.contains { $0?.hasPrefix(folder + "/") == true } }
        var lines = ["Grimoire archive", ISO8601DateFormatter().string(from: manifest.made), "", "What is here"]
        lines.append("- \(manifestName): a list of everything, with the id of each notebook and book. Links use these ids.")
        if !manifest.notebooks.isEmpty {
            lines.append("- Notebooks: each notebook as a file Grimoire can import (.json)"
                + (has("Notebooks", manifest.notebooks.map(\.pdf)) ? ", and as a PDF to read anywhere." : "."))
        }
        if has("Books", manifest.books.map(\.original)) { lines.append("- Books: the EPUB and PDF files you added.") }
        if has("Highlights", manifest.books.map(\.markdown)) {
            lines.append("- Highlights: your highlights and notes for each book, as Markdown text.")
            lines.append("- Annotations: the same highlights as W3C Web Annotation JSON, which Grimoire and other apps can read.")
        }
        if has("Assets", manifest.assets.map(\.file)) { lines.append("- Assets: pictures and ink you saved to use again.") }
        if !manifest.correspondences.isEmpty { lines.append("- Correspondences: your tables, for a spreadsheet (.csv).") }
        lines.append("- Library: templates, sigils, tables and assets as Grimoire keeps them, if you have any.")
        lines += ["", "To put a whole library back on an iPad, use a Grimoire backup. An archive has no brushes, fonts, desks or settings,",
                  "and a notebook imported from it becomes a new one, so links to it from other notebooks no longer lead there."]
        if !manifest.booksWithoutFile.isEmpty {
            lines += ["", "Books without their file", "Grimoire did not keep EPUB files before version 1.1. To add one, open the book, choose",
                      "More > Refresh from the original file, and make a new archive."]
            lines += manifest.booksWithoutFile.map { "- " + $0 }
        }
        if !manifest.leftOut.isEmpty {
            lines += ["", "Could not be read, so missing or only partly here"]
            lines += manifest.leftOut.map { "- " + $0 }
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
