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
