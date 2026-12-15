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

/// The three uses a notebook can be labelled with in the Library (E7). A label is presentation
/// metadata kept beside the notebooks, like folders, so notebook files are unchanged.
enum LibrarySpace: String, CaseIterable, Codable, Identifiable {
    case work = "Work", reading = "Reading", grimoire = "Grimoire"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .work: return "briefcase"
        case .reading: return "book"
        case .grimoire: return "moon.stars"
        }
    }
    /// The starter template collection that suits the space.
    var templateCollection: String {
        switch self {
        case .work: return "Work"
        case .reading: return "Books"
        case .grimoire: return "Grimoire"
        }
    }

    /// Notebook id → space, as stored. Unknown names and ids are dropped.
    static func decode(_ stored: String) -> [UUID: LibrarySpace] {
        let raw = (try? JSONDecoder().decode([String: String].self, from: Data(stored.utf8))) ?? [:]
        var out: [UUID: LibrarySpace] = [:]
        for (key, value) in raw { if let id = UUID(uuidString: key), let space = LibrarySpace(rawValue: value) { out[id] = space } }
        return out
    }
    static func encode(_ spaces: [UUID: LibrarySpace]) -> String {
        let raw = Dictionary(uniqueKeysWithValues: spaces.map { ($0.key.uuidString, $0.value.rawValue) })
        guard let data = try? JSONEncoder().encode(raw) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
    /// The stored labels with one notebook moved to a space, or taken out of any with nil.
    static func assigning(_ stored: String, id: UUID, to space: LibrarySpace?) -> String {
        var spaces = decode(stored)
        spaces[id] = space
        return encode(spaces)
    }
    /// The stored labels with spaces kept inside notebooks added for notebooks that have none
    /// here yet, such as ones restored from a backup or imported (E10).
    static func adopting(_ stored: String, from notebooks: [UUID: String]) -> String {
        var spaces = decode(stored)
        var changed = false
        for (id, name) in notebooks where spaces[id] == nil {
            if let space = LibrarySpace(rawValue: name) { spaces[id] = space; changed = true }
        }
        return changed ? encode(spaces) : stored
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
