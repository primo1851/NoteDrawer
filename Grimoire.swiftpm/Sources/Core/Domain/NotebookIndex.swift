import Foundation

struct RecognitionRecord: Codable, Equatable {
    var fingerprint: String
    var text: String
    var language: String
    var updated = Date()
    /// The recognizer's other readings of each line (KAN-113), searched but ranked below `text`.
    /// Nil on records made before alternatives were kept, and after the text was corrected by hand.
    var alternatives: [String]? = nil
    /// Where each line was found on the page, so a search result opens at the line (KAN-112).
    var lines: [RecognizedLine]? = nil

    static let maxAlternatives = 2000
    /// The words the page's own text does not already hold, from every alternative reading.
    var alternativeText: String {
        guard let alternatives, !alternatives.isEmpty else { return "" }
        let known = Set(SearchFold.words(text))
        var seen = Set<String>()
        var out: [String] = []
        for line in alternatives {
            for word in SearchFold.words(line) where !known.contains(word) && seen.insert(word).inserted { out.append(word) }
        }
        return out.joined(separator: " ")
    }
}

/// One line of recognized handwriting: its first reading and its box in page points
/// (origin top left).
struct RecognizedLine: Codable, Equatable {
    var text: String
    var x: Double, y: Double, width: Double, height: Double

    /// The line holding the first word the query matches, if any.
    static func first(_ lines: [RecognizedLine], matching query: SearchQuery) -> RecognizedLine? {
        let wanted = query.markedWords
        guard !wanted.isEmpty else { return nil }
        return lines.first { line in
            SearchFold.words(line.text).contains { word in wanted.contains { SearchText.match($0, word) != .none } }
        }
    }
}

extension DomainPage {
    // Only the visible artwork which OCR actually renders. Avoid invalidating
    // on a rename, paper change, tool size change or page navigation.
    var recognitionArtwork: DomainPage {
        var p = self
        p.name = ""; p.paperStyle = nil; p.tags = nil; p.links = nil; p.pdfBackground = nil; p.pdfAssetID = nil; p.scan = nil; p.paperAsset = nil; p.paperBackground = nil; p.exportProfile = nil
        p.objectLinks = nil; p.properties = nil; p.templateID = nil; p.templateParts = nil; p.indexQuery = nil; p.swatches = nil
        func relevant(_ layers:[DomainLayer])->[DomainLayer]{layers.compactMap { layer in
            guard layer.visible,layer.opacity>0 else{return nil}
            var l=layer;l.name="";l.brushSize=nil;l.alphaLocked=nil;l.detachAsset()
            if layer.kind == .group {l.children=relevant(layer.children);return l.children.isEmpty ? nil:l}
            guard [.ink,.raster,.vectorInk].contains(layer.kind),!(layer.payload?.isEmpty ?? true) else{return nil}
            // What the scribe's knife scraped off is no longer writing (KAN-152).
            if layer.kind == .vectorInk, let payload=layer.payload {
                guard let left=VectorInkArtwork.readable(payload) else{return nil}
                l.payload=left
            }
            return l
        }}
        p.layers=relevant(layers)
        return p
    }
    /// Whether there is any visible ink or paint for the recognizer to read, without encoding it.
    var hasRecognizableArtwork: Bool {
        func readable(_ layers: [DomainLayer]) -> Bool {
            layers.contains { layer in
                guard layer.visible, layer.opacity > 0 else { return false }
                if layer.kind == .group { return readable(layer.children) }
                guard [.ink, .raster, .vectorInk].contains(layer.kind), var payload = layer.payload, !payload.isEmpty else { return false }
                if layer.kind == .vectorInk {
                    guard let left = VectorInkArtwork.readable(payload) else { return false }
                    payload = left
                }
                // A layer whose strokes were all erased still has a few bytes saying so.
                if layer.kind == .vectorInk, payload.count < 256, let ink = try? VectorInkArtwork.decode(payload) { return !ink.strokes.isEmpty }
                return true
            }
        }
        return readable(layers)
    }
    func recognitionBytes() throws -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(recognitionArtwork)
    }
}

/// Plain words for the handwriting search cannot see yet, and for reading it.
enum UnreadHandwriting {
    /// Pages written since they were last read count too. nil when search covers everything.
    static func text(_ count: Int) -> String? {
        guard count > 0 else { return nil }
        return count == 1 ? "1 page of handwriting hasn't been read yet, so search can't find its words."
            : "\(count) pages of handwriting haven't been read yet, so search can't find their words."
    }

    static func outcome(read: Int, failed: Int, stopped: Bool) -> String {
        func pages(_ n: Int) -> String { n == 1 ? "1 page" : "\(n) pages" }
        if stopped { return read == 0 ? "Stopped." : "Stopped after \(pages(read)). What was read is kept." }
        if failed > 0 { return read == 0 ? "\(pages(failed)) could not be read." : "Read \(pages(read)). \(failed) could not be read." }
        if read == 0 { return "Everything has been read." }
        return "Read \(pages(read)). Search now covers \(read == 1 ? "it" : "them")."
    }
}

struct RecognitionStore {
    let root: URL
    private func file(_ page: UUID) -> URL { root.appendingPathComponent(page.uuidString + ".json") }
    func load(_ page: UUID) -> RecognitionRecord? {
        guard let data = try? Data(contentsOf: file(page)) else { return nil }
        return try? JSONDecoder().decode(RecognitionRecord.self, from: data)
    }
    func load(_ page: UUID, fingerprint: String) -> RecognitionRecord? {
        guard let record = load(page), record.fingerprint == fingerprint else { return nil }
        return record
    }
    func save(_ record: RecognitionRecord, page: UUID) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try JSONEncoder().encode(record).write(to: file(page), options: .atomic)
    }
}

struct NotebookSearchEntry: Identifiable, Equatable {
    var notebookID: UUID
    var pageID: UUID
    var layerID: UUID? = nil
    var notebook: String
    var page: String
    var kind: String
    var title: String
    var content: String
    var id: String { "\(notebookID)/\(pageID)/\(layerID?.uuidString ?? "page")/\(kind)" }
    /// Keep a body match visible even when the page starts with several lines of unrelated text.
    func excerpt(for query: String) -> String {
        let match = query.split(whereSeparator: { $0.isWhitespace }).compactMap {
            content.range(of: String($0), options: [.caseInsensitive, .diacriticInsensitive])?.lowerBound
        }.min() ?? content.startIndex
        let start = content.index(match, offsetBy: -24, limitedBy: content.startIndex) ?? content.startIndex
        let end = content.index(start, offsetBy: 150, limitedBy: content.endIndex) ?? content.endIndex
        let body = content[start..<end].split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return (start == content.startIndex ? "" : "…") + body + (end == content.endIndex ? "" : "…")
    }

    func matches(_ query: String) -> Bool {
        let terms = query.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !terms.isEmpty else { return false }
        let haystack = [notebook, page, title, content].joined(separator: " ")
        return terms.allSatisfy { haystack.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}
extension DomainDocument {
    func indexEntries(recognized: [UUID: String] = [:]) -> [NotebookSearchEntry] {
        var entries: [NotebookSearchEntry] = []
        for p in pages {
            let linkTitles = (p.objectLinks ?? []).map(\.title)
            entries.append(NotebookSearchEntry(notebookID:id,pageID:p.id,notebook:title,page:p.name,kind:"Page",title:p.name,content:((p.tags ?? []) + linkTitles + (p.properties ?? [:]).sorted { $0.key < $1.key }.map { $0.key + ": " + $0.value }).joined(separator:" ")))
            if let text = recognized[p.id], !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                entries.append(NotebookSearchEntry(notebookID:id,pageID:p.id,notebook:title,page:p.name,kind:"Handwriting",title:"Recognized handwriting",content:text))
            }
            func visit(_ layers:[DomainLayer]) {
                for l in layers {
                    let content = l.kind == .text ? (l.payload.flatMap { String(data:$0,encoding:.utf8) } ?? "") : ""
                    entries.append(NotebookSearchEntry(notebookID:id,pageID:p.id,layerID:l.id,notebook:title,page:p.name,kind:l.kind == .text ? "Text" : "Layer",title:l.name,content:content))
                    visit(l.children)
                }
            }
            visit(p.layers)
        }
        return entries
    }
}

extension DomainPackage {
    var recognitionStore: RecognitionStore { RecognitionStore(root: root.appendingPathComponent("recognition-v1", isDirectory: true)) }
}

/// The library-wide search corpus (GRI-901). Derived data only: rebuilt from saved notebooks and
/// recognition records each time search opens, offline, so it cannot go stale or need repair.
/// Recognized handwriting is used only while its page's artwork still matches the record.
enum SearchCorpus {
    static func build(notebooks root: URL, current: DomainDocument, others: [UUID],
                      fingerprint: (DomainPage) -> String?) -> (entries: [NotebookSearchEntry], unreadable: Int) {
        var entries: [NotebookSearchEntry] = []
        var unreadable = 0
        func index(_ doc: DomainDocument) {
            let store = DomainPackage(root: root.appendingPathComponent(doc.id.uuidString + ".grimoire")).recognitionStore
            var recognized: [UUID: String] = [:]
            for page in doc.pages {
                if let record = store.load(page.id), let current = fingerprint(page), current == record.fingerprint {
                    recognized[page.id] = record.text
                }
            }
            entries += doc.indexEntries(recognized: recognized)
        }
        index(current)
        for id in others where id != current.id {
            do { index(try DomainPackage(root: root.appendingPathComponent(id.uuidString + ".grimoire")).load()) }
            catch { unreadable += 1 }
        }
        return (entries, unreadable)
    }
}
