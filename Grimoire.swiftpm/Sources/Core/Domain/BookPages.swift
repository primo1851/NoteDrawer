import Foundation

/// The whole book as pages (E16): where each page starts, for one typography and page size.
/// Every chapter opens on a fresh page. The numbers hold until the type, the page size or the
/// book's text changes, which gives the map a different key.
struct BookPageMap: Codable, Equatable {
    static let version = 1
    static let maxPages = 200_000
    var version = Self.version
    /// What the pages were laid out for.
    var key: String
    /// The first place on each page, in reading order.
    var starts: [BookPosition]

    var count: Int { starts.count }

    var valid: Bool {
        version == Self.version && !key.isEmpty && key.count <= 2_000 && !starts.isEmpty && starts.count <= Self.maxPages
            && zip(starts, starts.dropFirst()).allSatisfy { $0 < $1 }
    }

    /// Joins each chapter's page starts, in chapter order; an empty chapter still takes a page.
    static func make(key: String, chapters: [[BookPosition]]) -> BookPageMap {
        var starts: [BookPosition] = []
        for (c, pages) in chapters.enumerated() {
            let own = pages.filter { $0.chapter == c }.sorted()
            var first = true
            for p in own.isEmpty ? [BookPosition(chapter: c, block: 0, offset: 0)] : own {
                // A chapter's first page starts at the chapter's start, whatever the layout said.
                let start = first ? BookPosition(chapter: c, block: 0, offset: 0) : p
                first = false
                if let last = starts.last, start <= last { continue }
                starts.append(start)
            }
        }
        return BookPageMap(key: key, starts: starts)
    }

    /// The page, from 1, that holds a place.
    func page(of p: BookPosition) -> Int {
        guard let first = starts.first, p >= first else { return 1 }
        var low = 0, high = starts.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if starts[mid] <= p { low = mid } else { high = mid - 1 }
        }
        return low + 1
    }

    /// Where a page, from 1, starts; numbers past either end give the first or last page.
    func start(ofPage n: Int) -> BookPosition? {
        guard !starts.isEmpty else { return nil }
        return starts[min(max(1, n), starts.count) - 1]
    }

    /// The first page of a chapter, from 1.
    func firstPage(ofChapter c: Int) -> Int? {
        let i = page(of: BookPosition(chapter: c, block: 0, offset: 0)) - 1
        guard starts.indices.contains(i), starts[i].chapter == c else { return nil }
        return i + 1
    }

    /// How many pages a chapter takes.
    func pages(inChapter c: Int) -> Int {
        guard let first = firstPage(ofChapter: c) else { return 0 }
        var n = first
        while n < starts.count && starts[n].chapter == c { n += 1 }
        return n - first + 1
    }

    /// What the pages depend on: the text, everything in the typography that moves words (not the
    /// colours), the width the text is set in and the page's size.
    static func key(book: ReflowBook, typography: BookTypography, textWidth: Double, pageWidth: Double, pageHeight: Double,
                    columns: Int, layoutVersion: Int = 1) -> String {
        var t = typography
        t.theme = .paper
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let type = (try? encoder.encode(t)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        let blocks = book.chapters.reduce(0) { $0 + $1.blocks.count }
        // UTF-8 lengths are stored with each string, so this stays quick for a long book.
        let characters = book.chapters.reduce(0) { $0 + $1.blocks.reduce(0) { $0 + $1.runs.reduce(0) { $0 + $1.text.utf8.count } } }
        func whole(_ v: Double) -> Int { v.isFinite ? Int(v.rounded()) : 0 }
        return "v\(layoutVersion)|\(book.id.uuidString)|\(book.chapters.count).\(blocks).\(characters)|\(whole(textWidth))|\(whole(pageWidth))x\(whole(pageHeight))x\(columns)|\(type)"
    }
}

extension BookLibrary {
    private func pagesURL(_ id: UUID) -> URL { directory(id).appendingPathComponent("pages.json") }

    /// The pages last counted for a book, kept so reopening shows page numbers at once.
    func pageMap(_ id: UUID) -> BookPageMap? {
        guard let data = try? Data(contentsOf: pagesURL(id)), data.count <= 20_000_000,
              let map = try? JSONDecoder().decode(BookPageMap.self, from: data), map.valid else { return nil }
        return map
    }

    func savePageMap(_ map: BookPageMap, for id: UUID) throws {
        guard map.valid else { throw DomainError.invalid }
        try FileManager.default.createDirectory(at: directory(id), withIntermediateDirectories: true)
        try JSONEncoder().encode(map).write(to: pagesURL(id), options: .atomic)
    }
}
