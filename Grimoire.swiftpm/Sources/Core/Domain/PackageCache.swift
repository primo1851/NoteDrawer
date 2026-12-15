import Foundation

/// Process-wide memory of recently read notebook packages, so the Library, links and
/// saves do not decode the same revision from disk again. An entry is used only while
/// the package's manifest still names the same revision and has the same modification
/// stamp, so any write, restore or replacement on disk makes it stale.
final class PackageCache {
    static let shared = PackageCache()
    static let documentLimit = 4

    struct Stamp: Equatable { var revision: Int; var modified: Double; var size: Int }
    private struct DocumentEntry { var stamp: Stamp; var document: DomainDocument; var used: Int }
    private let lock = NSLock()
    private var documents: [String: DocumentEntry] = [:]
    private var summaries: [String: (Stamp, NotebookSummary)] = [:]
    private var clock = 0

    static func stamp(manifest: URL, revision: Int) -> Stamp? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: manifest.path),
              let date = attributes[.modificationDate] as? Date else { return nil }
        let size = (attributes[.size] as? NSNumber)?.intValue ?? -1
        return Stamp(revision: revision, modified: date.timeIntervalSince1970, size: size)
    }

    func document(_ root: URL, stamp: Stamp) -> DomainDocument? {
        lock.lock(); defer { lock.unlock() }
        guard var entry = documents[root.standardizedFileURL.path], entry.stamp == stamp else { return nil }
        clock += 1; entry.used = clock; documents[root.standardizedFileURL.path] = entry
        return entry.document
    }

    func store(_ document: DomainDocument, root: URL, stamp: Stamp) {
        lock.lock(); defer { lock.unlock() }
        clock += 1
        documents[root.standardizedFileURL.path] = DocumentEntry(stamp: stamp, document: document, used: clock)
        while documents.count > Self.documentLimit,
              let oldest = documents.min(by: { $0.value.used < $1.value.used })?.key {
            documents[oldest] = nil
        }
    }

    func summary(_ root: URL, stamp: Stamp) -> NotebookSummary? {
        lock.lock(); defer { lock.unlock() }
        guard let entry = summaries[root.standardizedFileURL.path], entry.0 == stamp else { return nil }
        return entry.1
    }

    func store(_ summary: NotebookSummary, root: URL, stamp: Stamp) {
        lock.lock(); defer { lock.unlock() }
        summaries[root.standardizedFileURL.path] = (stamp, summary)
    }

    func forget(_ root: URL) {
        lock.lock(); defer { lock.unlock() }
        documents[root.standardizedFileURL.path] = nil
        summaries[root.standardizedFileURL.path] = nil
    }

    var cachedDocumentCount: Int { lock.lock(); defer { lock.unlock() }; return documents.count }
}

/// What the Library needs about a notebook, read without decoding every page's artwork.
struct NotebookSummary: Equatable {
    var id: UUID
    var revision: Int
    var title: String
    var pageCount: Int
    var tags: [String]
    var hasCustomCover: Bool

    init(id: UUID, revision: Int, title: String, pageCount: Int, tags: [String], hasCustomCover: Bool) {
        self.id = id; self.revision = revision; self.title = title; self.pageCount = pageCount
        self.tags = Array(Set(tags)).sorted(); self.hasCustomCover = hasCustomCover
    }

    init(_ document: DomainDocument) {
        self.init(id: document.id, revision: document.revision, title: document.title,
                  pageCount: document.pages.count, tags: document.pages.flatMap { $0.tags ?? [] },
                  hasCustomCover: document.coverImage != nil)
    }
}
