import Foundation

// Versioned snapshot package. Manifest is published last; previous revisions remain readable.
struct DomainPackage {
    let root: URL
    private var manifest: URL { root.appendingPathComponent("manifest.json") }
    private var revisions: URL { root.appendingPathComponent("revisions", isDirectory: true) }
    private var assets: URL { root.appendingPathComponent("pdf-assets", isDirectory: true) }
    private func asset(_ id:UUID) -> URL { assets.appendingPathComponent(id.uuidString+".pdf") }
    private var covers: URL { root.appendingPathComponent("cover-assets", isDirectory: true) }
    private func cover(_ id: UUID) -> URL { covers.appendingPathComponent(id.uuidString + ".jpg") }
    private var papers: URL { root.appendingPathComponent("paper-assets", isDirectory: true) }
    private func paper(_ name: String) -> URL { papers.appendingPathComponent(name + ".img") }
    // PDF pages are immutable; use their page identity for reuse, and never overwrite a different asset.
    // Pages in `reused` keep the page file they have, so their pictures are neither read nor written.
    private func externalize(_ document:DomainDocument, except reused: Set<UUID>) throws -> DomainDocument {
        var stored=document
        let fm=FileManager.default
        for i in stored.pages.indices where !reused.contains(stored.pages[i].id) {
            guard let data=stored.pages[i].pdfBackground else {continue}
            try fm.createDirectory(at:assets,withIntermediateDirectories:true)
            var id=stored.pages[i].id
            if fm.fileExists(atPath:asset(id).path), try Data(contentsOf:asset(id),options:.mappedIfSafe) != data {id=UUID()}
            if !fm.fileExists(atPath:asset(id).path) {try data.write(to:asset(id),options:.atomic)}
            stored.pages[i].pdfAssetID=id;stored.pages[i].pdfBackground=nil
        }
        // Custom paper is stored once by content, however many pages use it.
        var written: [Data: String] = [:]
        for i in stored.pages.indices where !reused.contains(stored.pages[i].id) {
            guard let data = stored.pages[i].paperBackground else { continue }
            let name: String
            if let known = written[data] {
                name = known
            } else {
                try fm.createDirectory(at: papers, withIntermediateDirectories: true)
                var candidate = NotebookPaper.assetName(data), variant = 0
                while fm.fileExists(atPath: paper(candidate).path),
                      try Data(contentsOf: paper(candidate), options: .mappedIfSafe) != data {
                    variant += 1
                    candidate = NotebookPaper.assetName(data, variant: variant)
                }
                if !fm.fileExists(atPath: paper(candidate).path) { try data.write(to: paper(candidate), options: .atomic) }
                written[data] = candidate
                name = candidate
            }
            stored.pages[i].paperAsset = name
            stored.pages[i].paperBackground = nil
        }
        return stored
    }
    private func hydrate(_ stored:DomainDocument) throws -> DomainDocument {
        var result=stored
        if let id = result.coverAssetID {
            guard result.coverImage == nil else { throw DomainError.invalid }
            result.coverImage = try Data(contentsOf: cover(id), options: .mappedIfSafe)
            result.coverAssetID = nil
        }
        for i in result.pages.indices {
            guard let id=result.pages[i].pdfAssetID else {continue}
            guard result.pages[i].pdfBackground == nil else {throw DomainError.invalid}
            result.pages[i].pdfBackground=try Data(contentsOf:asset(id),options:.mappedIfSafe)
            result.pages[i].pdfAssetID=nil
        }
        var papersRead: [String: Data] = [:]
        for i in result.pages.indices {
            guard let name = result.pages[i].paperAsset else { continue }
            result.pages[i].paperBackground = try sharedPaper(name, into: &papersRead, page: result.pages[i])
            result.pages[i].paperAsset = nil
        }
        return result
    }
    /// Reads a stored paper once, so every page using it shares the same bytes in memory.
    private func sharedPaper(_ name: String, into cache: inout [String: Data], page: DomainPage) throws -> Data {
        guard page.paperBackground == nil, NotebookPaper.validName(name) else { throw DomainError.invalid }
        if let known = cache[name] { return known }
        let data = try Data(contentsOf: paper(name), options: .mappedIfSafe)
        cache[name] = data
        return data
    }
    // Immutable page files; a small revision index points to their exact versions.
    struct PageReference: Codable { var id:UUID; var file:UUID }
    struct IncrementalRevision: Codable {
        var metadata: DomainDocument
        var pageReferences: [PageReference]
        var parentRevision: Int? = nil
    }
    private var pageFiles:URL {root.appendingPathComponent("page-files",isDirectory:true)}
    private func pageURL(_ file:UUID)->URL {pageFiles.appendingPathComponent(file.uuidString+".json")}
    private func index(_ revision:Int)->IncrementalRevision? {
        try? JSONDecoder().decode(IncrementalRevision.self,from:Data(contentsOf:revisions.appendingPathComponent("\(revision).json")))
    }
    struct Pointer: Codable { var schemaVersion = 2; var id: UUID; var revision: Int }
    func save(_ document: DomainDocument) throws {
        try document.validate()
        let fm = FileManager.default
        try fm.createDirectory(at: revisions, withIntermediateDirectories: true)
        var previous:DomainDocument?
        if fm.fileExists(atPath: manifest.path) {
            let old = try load(); previous=old
            guard old.id == document.id, document.revision >= old.revision else { throw DomainError.stale }
            if old.revision == document.revision { guard old == document else { throw DomainError.stale }; return }
        }
        try fm.createDirectory(at:pageFiles,withIntermediateDirectories:true)
        let previousIndex=previous.flatMap{index($0.revision)}
        let previousPages=Dictionary(keepingFirst:(previous?.pages ?? []).map{($0.id,$0)})
        let references=Dictionary(keepingFirst:(previousIndex?.pageReferences ?? []).map{($0.id,$0)})
        // A page whose picture or paper file has gone missing is written again while its bytes are still in memory.
        let paperSizes = Set(((try? fm.contentsOfDirectory(atPath: papers.path)) ?? []).compactMap {
            NotebookPaper.byteCount(ofAsset: ($0 as NSString).deletingPathExtension)
        })
        let reused = Set(document.pages.filter { page in
            references[page.id] != nil && previousPages[page.id]?.matches(page) == true
                && (page.pdfBackground == nil || fm.fileExists(atPath: asset(page.id).path))
                && (page.paperBackground.map { paperSizes.contains($0.count) } ?? true)
        }.map(\.id))
        var stored=try externalize(document, except: reused)
        if let image = document.coverImage {
            if previous?.coverImage == image, let oldCover = previousIndex?.metadata.coverAssetID {
                stored.coverAssetID = oldCover
            } else {
                let id = UUID()
                try fm.createDirectory(at: covers, withIntermediateDirectories: true)
                try image.write(to: cover(id), options: .atomic)
                stored.coverAssetID = id
            }
            stored.coverImage = nil
        }
        var refs:[PageReference]=[]
        var fresh=Set<UUID>()
        for (i,page) in stored.pages.enumerated() {
            if reused.contains(page.id),let ref=references[page.id] {refs.append(ref);continue}
            let file=UUID();try JSONEncoder().encode(page).write(to:pageURL(file),options:.atomic);refs.append(PageReference(id:page.id,file:file));fresh.insert(file)
        }
        var metadata=stored;metadata.pages=[]
        let data = try JSONEncoder().encode(IncrementalRevision(metadata: metadata, pageReferences: refs,
                                                               parentRevision: previous?.revision))
        let destination = revisions.appendingPathComponent("\(document.revision).json")
        try data.write(to: destination, options: .atomic)
        // Read back what this save wrote: the revision index and every new page file. Pages
        // reused from the previous revision were checked when they were written, so only
        // their files' presence is confirmed; a large notebook no longer re-reads every page.
        let written = try JSONDecoder().decode(IncrementalRevision.self, from: Data(contentsOf: destination))
        guard written.metadata == metadata, written.parentRevision == previous?.revision,
              written.pageReferences.map(\.id) == refs.map(\.id),
              written.pageReferences.map(\.file) == refs.map(\.file) else { throw DomainError.invalid }
        for (i, ref) in refs.enumerated() {
            if fresh.contains(ref.file) {
                let page = try JSONDecoder().decode(DomainPage.self, from: Data(contentsOf: pageURL(ref.file)))
                guard page == stored.pages[i] else { throw DomainError.invalid }
            } else {
                guard fm.fileExists(atPath: pageURL(ref.file).path) else { throw DomainError.invalid }
            }
        }
        if let id = stored.coverAssetID { guard fm.fileExists(atPath: cover(id).path) else { throw DomainError.invalid } }
        for page in stored.pages { if let id = page.pdfAssetID { guard fm.fileExists(atPath: asset(id).path) else { throw DomainError.invalid } } }
        for page in stored.pages { if let name = page.paperAsset { guard fm.fileExists(atPath: paper(name).path) else { throw DomainError.invalid } } }
        try JSONEncoder().encode(Pointer(id: document.id, revision: document.revision)).write(to: manifest, options: .atomic)
        if let stamp = PackageCache.stamp(manifest: manifest, revision: document.revision) {
            PackageCache.shared.store(document, root: root, stamp: stamp)
        }
    }
    func readRevision(_ revision: Int) throws -> DomainDocument {
        let bytes=try Data(contentsOf:revisions.appendingPathComponent("\(revision).json"))
        var stored:DomainDocument
        if let entry=try? JSONDecoder().decode(IncrementalRevision.self,from:bytes) {
            guard entry.metadata.pages.isEmpty,Set(entry.pageReferences.map(\.id)).count==entry.pageReferences.count else{throw DomainError.invalid}
            stored=entry.metadata
            stored.pages=try entry.pageReferences.map {ref in
                let p=try JSONDecoder().decode(DomainPage.self,from:Data(contentsOf:pageURL(ref.file)))
                guard p.id==ref.id else{throw DomainError.invalid};return p
            }
        }else{stored=try JSONDecoder().decode(DomainDocument.self,from:bytes)}
        let doc=try hydrate(stored)
        try doc.validate(); guard doc.revision == revision else { throw DomainError.invalid }; return doc
    }
    /// Without `caching`, a notebook read from disk is not kept in memory, so going through the
    /// whole library leaves the open notebooks there.
    func load(caching: Bool = true) throws -> DomainDocument {
        let pointer = try currentPointer()
        let stamp = PackageCache.stamp(manifest: manifest, revision: pointer.revision)
        if let stamp, let cached = PackageCache.shared.document(root, stamp: stamp), cached.id == pointer.id { return cached }
        let doc = try readRevision(pointer.revision)
        guard doc.id == pointer.id else { throw DomainError.invalid }
        if caching, let stamp { PackageCache.shared.store(doc, root: root, stamp: stamp) }
        return doc
    }
    private func currentPointer() throws -> Pointer {
        let pointer = try JSONDecoder().decode(Pointer.self, from: Data(contentsOf: manifest))
        guard pointer.schemaVersion == 2 else { throw DomainError.invalid }
        return pointer
    }
    private struct PageFacts: Decodable { var tags: [String]?; var name: String?; var created: Date? }

    /// Title, page count, tags, dates and cover state, reading page files without their artwork.
    func summary() throws -> NotebookSummary {
        let pointer = try currentPointer()
        let stamp = PackageCache.stamp(manifest: manifest, revision: pointer.revision)
        if let stamp {
            if let cached = PackageCache.shared.summary(root, stamp: stamp), cached.id == pointer.id { return cached }
            if let document = PackageCache.shared.document(root, stamp: stamp), document.id == pointer.id {
                let summary = NotebookSummary(document)
                PackageCache.shared.store(summary, root: root, stamp: stamp)
                return summary
            }
        }
        let summary: NotebookSummary
        if let entry = index(pointer.revision) {
            guard entry.metadata.id == pointer.id, entry.metadata.revision == pointer.revision else { throw DomainError.invalid }
            let pages = try entry.pageReferences.map { ref in
                try JSONDecoder().decode(PageFacts.self, from: Data(contentsOf: pageURL(ref.file)))
            }
            let dated = zip(entry.pageReferences, pages).enumerated().compactMap { index, item in
                item.1.created.map {
                    DatedPage(address: PageAddress(notebookID: pointer.id, pageID: item.0.id), notebookTitle: entry.metadata.title,
                              name: item.1.name ?? "Page", number: index + 1, created: $0)
                }
            }
            summary = NotebookSummary(id: pointer.id, revision: pointer.revision, title: entry.metadata.title,
                                      pageCount: entry.pageReferences.count, tags: pages.flatMap { $0.tags ?? [] },
                                      hasCustomCover: entry.metadata.coverAssetID != nil || entry.metadata.coverImage != nil,
                                      space: entry.metadata.space, bookID: entry.metadata.bookID,
                                      selectedPageNumber: entry.pageReferences.firstIndex(where: { $0.id == entry.metadata.selectedPageID }).map { $0 + 1 },
                                      dated: dated)
        } else {
            summary = NotebookSummary(try load())
        }
        if let stamp { PackageCache.shared.store(summary, root: root, stamp: stamp) }
        return summary
    }

    /// The first page alone, with its PDF background, for covers and previews.
    func firstPage() throws -> DomainPage? { try previewPage(nil) }

    /// Read just one pinned page. Never substitute an unrelated page for a broken reference.
    func previewPage(_ pageID: UUID?) throws -> DomainPage? {
        let pointer = try currentPointer()
        if let stamp = PackageCache.stamp(manifest: manifest, revision: pointer.revision),
           let document = PackageCache.shared.document(root, stamp: stamp), document.id == pointer.id {
            return document.pages.first { pageID == nil || $0.id == pageID }
        }
        guard let entry = index(pointer.revision) else { return try load().pages.first { pageID == nil || $0.id == pageID } }
        guard let ref = entry.pageReferences.first(where: { pageID == nil || $0.id == pageID }) else { return nil }
        var page = try JSONDecoder().decode(DomainPage.self, from: Data(contentsOf: pageURL(ref.file)))
        guard page.id == ref.id else { throw DomainError.invalid }
        if let id = page.pdfAssetID {
            page.pdfBackground = try Data(contentsOf: asset(id), options: .mappedIfSafe)
            page.pdfAssetID = nil
        }
        if let name = page.paperAsset {
            var cache: [String: Data] = [:]
            page.paperAsset = nil
            page.paperBackground = try sharedPaper(name, into: &cache, page: page)
        }
        return page
    }

    private struct PageOutline: Decodable {
        var id: UUID; var name: String?; var tags: [String]?
        var links: [PageAddress]?; var objectLinks: [NotebookObjectLink]?
    }
    /// Titles, tags and links of every page for search and the graph, without artwork.
    func knowledgePages() throws -> [KnowledgePage] {
        let pointer = try currentPointer()
        if let stamp = PackageCache.stamp(manifest: manifest, revision: pointer.revision),
           let document = PackageCache.shared.document(root, stamp: stamp), document.id == pointer.id {
            return KnowledgeGraph([document]).pages
        }
        guard let entry = index(pointer.revision) else { return KnowledgeGraph([try load()]).pages }
        guard entry.metadata.id == pointer.id else { throw DomainError.invalid }
        return try entry.pageReferences.map { ref in
            let page = try JSONDecoder().decode(PageOutline.self, from: Data(contentsOf: pageURL(ref.file)))
            guard page.id == ref.id else { throw DomainError.invalid }
            return KnowledgePage(address: PageAddress(notebookID: pointer.id, pageID: page.id), notebook: entry.metadata.title,
                                 title: page.name ?? "Page", tags: page.tags ?? [], links: page.links ?? [],
                                 objectLinks: page.objectLinks ?? [])
        }
    }

    /// The chosen cover image, if any, without reading the pages.
    func coverImage() throws -> Data? {
        let pointer = try currentPointer()
        guard let entry = index(pointer.revision) else { return try load().coverImage }
        if let data = entry.metadata.coverImage { return data }
        return try entry.metadata.coverAssetID.map { try Data(contentsOf: cover($0), options: .mappedIfSafe) }
    }
    // Explicit recovery only: an unpublished snapshot must never silently become committed.
    func recover(id: UUID) throws -> DomainDocument {
        let files = try FileManager.default.contentsOfDirectory(at: revisions, includingPropertiesForKeys: nil)
        for revision in files.compactMap({ Int($0.deletingPathExtension().lastPathComponent) }).sorted(by: >) {
            if let doc = try? readRevision(revision), doc.id == id { return doc }
        }
        throw DomainError.missing
    }
}
extension DomainPackage {
    func availableRevisions()->[Int] {
        ((try? FileManager.default.contentsOfDirectory(at:root.appendingPathComponent("revisions"),includingPropertiesForKeys:nil)) ?? []).compactMap{Int($0.deletingPathExtension().lastPathComponent)}.sorted(by:>)
    }
}

extension DomainPackage {
    // A crash between writing a complete revision and publishing its manifest
    // can leave a newer valid snapshot. Only promote a validated matching ID.
    // A damaged manifest still requires explicit recovery to a separate copy.
    func resumeAfterInterruption() throws -> (document:DomainDocument, recovered:Bool) {
        let committed=try load()
        var recovered = committed
        for revision in availableRevisions().reversed() where revision > committed.revision {
            if let parent = index(revision)?.parentRevision,
               parent != committed.revision && parent != recovered.revision { continue }
            guard let candidate = try? readRevision(revision), candidate.id == committed.id else { continue }
            recovered = candidate
        }
        guard recovered.revision != committed.revision else { return (committed, false) }
        try JSONEncoder().encode(Pointer(id: recovered.id, revision: recovered.revision)).write(to: manifest, options: .atomic)
        return (recovered, true)
    }
    // Explicit maintenance only. Never remove referenced page files or history.
    // If any revision cannot be read, abort without deleting anything.
    func removeOrphanPageFiles() throws -> Int {
        _=try load()
        let fm=FileManager.default
        var referenced=Set<UUID>()
        for revision in availableRevisions() {
            _=try readRevision(revision)
            if let entry=index(revision){referenced.formUnion(entry.pageReferences.map(\.file))}
        }
        guard fm.fileExists(atPath:pageFiles.path) else{return 0}
        var removed=0
        for url in try fm.contentsOfDirectory(at:pageFiles,includingPropertiesForKeys:[.isRegularFileKey,.isSymbolicLinkKey]) {
            let values=try url.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])
            guard url.pathExtension=="json",values.isRegularFile==true,values.isSymbolicLink != true,let id=UUID(uuidString:url.deletingPathExtension().lastPathComponent),!referenced.contains(id) else{continue}
            try fm.removeItem(at:url);removed+=1
        }
        return removed
    }
}

// KAN-27: what a notebook's current version takes, what its history takes, and clearing history.
extension DomainPackage {
    struct Usage: Equatable { var current: Int64 = 0; var history: Int64 = 0 }

    private static func size(_ url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
    }

    private struct PageAssets: Decodable { var pdfAssetID: UUID?; var paperAsset: String? }
    /// The PDF and paper files that a revision's pages use, reading the page files without their
    /// artwork. Nil when that can't be known for certain: something is unreadable, or the revision
    /// is in the older format that keeps the whole document in one file.
    private func assetFiles(_ revision: Int) -> Set<URL>? {
        guard let entry = index(revision) else { return nil }
        var files = Set<URL>()
        for ref in entry.pageReferences {
            guard let data = try? Data(contentsOf: pageURL(ref.file)),
                  let page = try? JSONDecoder().decode(PageAssets.self, from: data) else { return nil }
            if let id = page.pdfAssetID { files.insert(asset(id)) }
            if let name = page.paperAsset { files.insert(paper(name)) }
        }
        return files
    }

    /// Files the current revision needs: the manifest, its revision file, its page files, its cover
    /// and the pictures its pages use.
    private func currentFiles() throws -> Set<URL> {
        let pointer = try currentPointer()
        var files: Set<URL> = [manifest, revisions.appendingPathComponent("\(pointer.revision).json")]
        if let entry = index(pointer.revision) {
            files.formUnion(entry.pageReferences.map { pageURL($0.file) })
            if let id = entry.metadata.coverAssetID { files.insert(cover(id)) }
            files.formUnion(assetFiles(pointer.revision) ?? [])
        }
        return Set(files.map(\.standardizedFileURL))
    }

    /// Splits the package's size into the current version and everything kept for history.
    func usage() -> Usage {
        let current = (try? currentFiles()) ?? []
        var usage = Usage()
        guard let items = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) else { return usage }
        for case let url as URL in items where (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true {
            if current.contains(url.standardizedFileURL) { usage.current += Self.size(url) } else { usage.history += Self.size(url) }
        }
        return usage
    }

    /// Removes every revision older than the current one, then page files, covers and page pictures
    /// no remaining revision uses. Files written in the last `grace` seconds stay, in case a save in another
    /// window has not referenced them yet. Stops before deleting anything if the current
    /// revision cannot be read, and checks it opens afterwards. Returns the bytes freed.
    @discardableResult func removeOldRevisions(now: Date = Date(), grace: TimeInterval = 300) throws -> Int64 {
        let current = try load()
        let fm = FileManager.default
        var freed: Int64 = 0
        func remove(_ url: URL) throws {
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey])
            guard values.isRegularFile == true, values.isSymbolicLink != true,
                  now.timeIntervalSince(values.contentModificationDate ?? now) >= grace else { return }
            freed += Int64(values.fileSize ?? 0)
            try fm.removeItem(at: url)
        }
        for revision in availableRevisions() where revision < current.revision {
            try remove(revisions.appendingPathComponent("\(revision).json"))
        }
        // Whatever revisions remain (the current one and any newer, unpublished ones) keep their files.
        var pages = Set<UUID>(), covers = Set<UUID>()
        for revision in availableRevisions() {
            guard let entry = index(revision) else { continue }
            pages.formUnion(entry.pageReferences.map(\.file))
            if let id = entry.metadata.coverAssetID { covers.insert(id) }
        }
        for (folder, kept, ext) in [(pageFiles, pages, "json"), (self.covers, covers, "jpg")] where fm.fileExists(atPath: folder.path) {
            for url in try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
                guard url.pathExtension == ext, let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
                      !kept.contains(id) else { continue }
                try remove(url)
            }
        }
        // Pictures go only when every remaining revision says which it uses. File names are compared,
        // not whole paths, because the system can spell one folder in two ways.
        let used = availableRevisions().map(assetFiles)
        if !used.contains(where: { $0 == nil }) {
            let kept = Set(used.flatMap { $0 ?? [] }.map(\.lastPathComponent))
            for (folder, ext) in [(assets, "pdf"), (papers, "img")] where fm.fileExists(atPath: folder.path) {
                for url in try fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                where url.pathExtension == ext && !kept.contains(url.lastPathComponent) { try remove(url) }
            }
        }
        PackageCache.shared.forget(root)
        guard try load() == current else { throw DomainError.invalid }
        return freed
    }
}
