import Foundation

// Presentation metadata only; notebook and stroke payload schemas remain unchanged.
enum InterfaceLibrary {
    static func folderPath(_ raw:String)->String {
        raw.split(separator:"/").map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}.filter{!$0.isEmpty}.joined(separator:"/")
    }
    static func folderTree(_ paths:[String])->[String] {
        var all=Set<String>()
        for raw in paths { let components=folderPath(raw).split(separator:"/"); for i in components.indices {all.insert(components.prefix(i+1).joined(separator:"/"))} }
        return all.sorted{ $0.localizedStandardCompare($1) == .orderedAscending }
    }
    static func contains(folder:String,path:String)->Bool {
        let f=folderPath(folder), p=folderPath(path)
        return !f.isEmpty && (p==f || p.hasPrefix(f+"/"))
    }
    static func recent(_ ids:[String],opened:String)->[String] { Array(([opened]+ids.filter{$0 != opened}).prefix(80)) }
    static func move<T:Identifiable>(_ items:[T],from:T.ID,to:T.ID)->[T] {
        guard from != to,let source=items.firstIndex(where:{$0.id==from}),let target=items.firstIndex(where:{$0.id==to}) else{return items}
        var result=items;let item=result.remove(at:source);result.insert(item,at:target);return result
    }
}
struct NotebookPalette:Codable,Identifiable,Equatable {
    var id=UUID(); var name:String; var colors:[String]=[]
    mutating func add(_ raw:String){let hex=raw.uppercased();guard hex.count==6,hex.utf8.allSatisfy({(48...57).contains($0) || (65...70).contains($0)}),!colors.contains(hex),colors.count<48 else{return};colors.append(hex)}
}

/// A space a notebook can be labelled with in the Library (E7). A label is presentation metadata
/// kept beside the notebooks, like folders, and inside them so it travels. Only the key is
/// stored; the SpaceList says what the space is called and how it looks (KAN-122).
struct LibrarySpace: Hashable, Identifiable {
    let key: String
    var id: String { key }

    static let work = LibrarySpace(key: "Work")
    static let reading = LibrarySpace(key: "Reading")
    static let grimoire = LibrarySpace(key: "Grimoire")
    /// The spaces every library has. They can be renamed but not removed: each owns sidebar rows
    /// or a one-tap start.
    static let original: [LibrarySpace] = [.work, .reading, .grimoire]

    /// The starter template collection that suits the space.
    var templateCollection: String { self == .reading ? "Books" : key }

    /// Notebook id → space, as stored. Labels for spaces this iPad doesn't have are left out.
    static func decode(_ stored: String, in list: SpaceList) -> [UUID: LibrarySpace] {
        var out: [UUID: LibrarySpace] = [:]
        for (key, value) in labels(stored) {
            if let id = UUID(uuidString: key), let space = list.space(value) { out[id] = space }
        }
        return out
    }
    static func encode(_ spaces: [UUID: LibrarySpace]) -> String {
        encode(labels: Dictionary(keepingFirst: spaces.map { ($0.key.uuidString, $0.value.key) }))
    }
    /// The stored labels with one notebook moved to a space, or taken out of any with nil. Labels
    /// for spaces this iPad doesn't have are kept as they are.
    static func assigning(_ stored: String, id: UUID, to space: LibrarySpace?) -> String {
        var raw = labels(stored)
        raw[id.uuidString] = space?.key
        return encode(labels: raw)
    }
    /// The stored labels with several notebooks filed at once.
    static func assigning(_ stored: String, to spaces: [UUID: LibrarySpace]) -> String {
        guard !spaces.isEmpty else { return stored }
        var raw = labels(stored)
        for (id, space) in spaces { raw[id.uuidString] = space.key }
        return encode(labels: raw)
    }
    /// The stored labels with spaces kept inside notebooks added for notebooks that have none
    /// here yet, such as ones restored from a backup or imported (E10).
    static func adopting(_ stored: String, from notebooks: [UUID: String], in list: SpaceList) -> String {
        var raw = labels(stored)
        var changed = false
        for (id, name) in notebooks where raw[id.uuidString].flatMap(list.space) == nil {
            if let space = list.space(name) { raw[id.uuidString] = space.key; changed = true }
        }
        return changed ? encode(labels: raw) : stored
    }
    private static func labels(_ stored: String) -> [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: Data(stored.utf8))) ?? [:]
    }
    private static func encode(labels: [String: String]) -> String {
        guard let data = try? JSONEncoder().encode(labels) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
    /// The notebooks to offer under Continue: most recently opened first, in the space when one is chosen.
    static func continuing(recent: [String], available: [UUID], spaces: [UUID: LibrarySpace],
                           in space: LibrarySpace?, limit: Int = 3) -> [UUID] {
        let known = Set(available)
        var out: [UUID] = []
        for raw in recent {
            guard let id = UUID(uuidString: raw), known.contains(id), !out.contains(id) else { continue }
            if let space, spaces[id] != space { continue }
            out.append(id)
            if out.count == limit { break }
        }
        return out
    }
}
