import Foundation

/// Process-wide memory of recently read notebook packages, so the Library, links and
/// saves do not decode the same revision from disk again. An entry is used only while
/// the package's manifest still names the same revision and has the same modification
/// stamp, so any write, restore or replacement on disk makes it stale.
final class PackageCache {
    static let shared = PackageCache()
    static let documentLimit = 4
    /// Whole notebooks kept in memory may add up to this many bytes of artwork.
    static let byteLimit = 160 * 1024 * 1024

    struct Stamp: Equatable { var revision: Int; var modified: Double; var size: Int }
    private struct DocumentEntry { var stamp: Stamp; var document: DomainDocument; var used: Int; var bytes: Int }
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
        let bytes = document.approximateBytes
        let key = root.standardizedFileURL.path
        // A notebook too large to keep is simply read from disk next time.
        guard bytes <= Self.byteLimit else { documents[key] = nil; return }
        documents[key] = DocumentEntry(stamp: stamp, document: document, used: clock, bytes: bytes)
        while documents.count > Self.documentLimit || documents.values.reduce(0, { $0 + $1.bytes }) > Self.byteLimit,
              let oldest = documents.filter({ $0.key != key }).min(by: { $0.value.used < $1.value.used })?.key {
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
    /// The Library space stored in the notebook (E10).
    var space: String? = nil
    /// The book a reading notebook is kept beside (E10).
    var bookID: UUID? = nil
    var selectedPageNumber: Int? = nil
    /// The pages with the day each was made, for the calendar.
    var dated: [DatedPage] = []

    init(id: UUID, revision: Int, title: String, pageCount: Int, tags: [String], hasCustomCover: Bool,
         space: String? = nil, bookID: UUID? = nil, selectedPageNumber: Int? = nil, dated: [DatedPage] = []) {
        self.id = id; self.revision = revision; self.title = title; self.pageCount = pageCount
        self.tags = Array(Set(tags)).sorted(); self.hasCustomCover = hasCustomCover; self.space = space
        self.bookID = bookID
        self.selectedPageNumber = selectedPageNumber
        self.dated = dated
    }

    init(_ document: DomainDocument) {
        self.init(id: document.id, revision: document.revision, title: document.title,
                  pageCount: document.pages.count, tags: document.pages.flatMap { $0.tags ?? [] },
                  hasCustomCover: document.coverImage != nil, space: document.space, bookID: document.bookID,
                  selectedPageNumber: document.pages.firstIndex(where: { $0.id == document.selectedPageID }).map { $0 + 1 },
                  dated: DatedPage.all(in: document))
    }
}

extension DomainDocument {
    /// Bytes of artwork and attachments, to bound what is kept in memory.
    var approximateBytes: Int {
        func layerBytes(_ layers: [DomainLayer]) -> Int {
            var total = 0
            for layer in layers {
                total += layer.payload?.count ?? 0
                total += layer.maskPNG?.count ?? 0
                total += layer.brushDefinition?.count ?? 0
                total += layerBytes(layer.children)
            }
            return total
        }
        // Pages of one notebook share a single paper image; count it once.
        var papers = Set<Data>()
        for page in pages { if let paper = page.paperBackground { papers.insert(paper) } }
        var total = coverImage?.count ?? 0
        for paper in papers { total += paper.count }
        for page in pages {
            total += layerBytes(page.layers)
            total += page.pdfBackground?.count ?? 0
            total += page.referenceImage?.count ?? 0
            for attachment in page.attachments ?? [] { total += attachment.image?.count ?? 0 }
        }
        return total
    }
}
