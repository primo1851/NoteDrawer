import Foundation

// Decode the validated v1 envelope payload without importing UIKit.
struct LegacyNotebookPayload: Decodable {
    struct LegacyPage: Decodable {
        var id: UUID; var name: String; var dabs: [JSONValue]; var ink: Data; var image: Data?
        var vector: JSONValue; var visible: [Bool]; var opacity: [Double]; var order: [Int]; var multiply: Bool; var size: Double
    }
    var version: Int; var id: UUID; var name: String; var pages: [LegacyPage]; var selected: Int; var revision: Int
    func migrate() throws -> DomainDocument {
        guard version == 1, pages.indices.contains(selected) else { throw DomainError.invalid }
        var doc = DomainDocument(id: id, title: name, pages: [], revision: revision)
        for p in pages {
            guard p.visible.count == 4, p.opacity.count == 4, p.order.sorted() == [0,1,2,3], p.size.isFinite, (2...80).contains(p.size) else { throw DomainError.invalid }
            let payloads: [Data?] = [try JSONEncoder().encode(p.dabs), try JSONEncoder().encode(p.vector), p.ink, p.image]
            let kinds: [DomainLayerKind] = [.raster,.vector,.ink,.image]
            let names = ["Paint","Vector","Handwriting","Image"]
            var page = DomainPage(id:p.id,name:p.name,width:768,height:1024,printDPI:nil,layers:[])
            for i in p.order {
                var layer = DomainLayer(name:names[i],kind:kinds[i],visible:p.visible[i],opacity:p.opacity[i],payload:payloads[i])
                if i == 0 { layer.brushSize = p.size }
                if i == 1 { layer.blendMode = p.multiply ? "multiply" : "normal" }; page.layers.append(layer)
            }
            doc.pages.append(page)
        }
        doc.selectedPageID = pages[selected].id
        try doc.validate(); return doc
    }
}
// Lossless JSON structure for legacy renderer-specific payloads.
indirect enum JSONValue: Codable {
    case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String:JSONValue])
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null } else if let v = try? c.decode(Bool.self) { self = .bool(v) } else if let v = try? c.decode(Double.self) { self = .number(v) } else if let v = try? c.decode(String.self) { self = .string(v) } else if let v = try? c.decode([JSONValue].self) { self = .array(v) } else { self = .object(try c.decode([String:JSONValue].self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self { case .null: try c.encodeNil(); case .bool(let v): try c.encode(v); case .number(let v): try c.encode(v); case .string(let v): try c.encode(v); case .array(let v): try c.encode(v); case .object(let v): try c.encode(v) }
    }
}
