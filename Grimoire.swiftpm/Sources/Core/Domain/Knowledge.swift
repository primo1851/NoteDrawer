import Foundation
struct GeometryItem: Codable, Equatable {
    var shape: String = "Circle"
    var x: Double = 384, y: Double = 512, width: Double = 200, height: Double = 200
}
struct SearchHit: Identifiable, Equatable {
    var id: UUID; var pageID: UUID; var title: String; var detail: String
}
extension DomainDocument {
    func search(_ query: String) -> [SearchHit] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return [] }
        var hits: [SearchHit] = []
        for page in pages {
            if page.name.localizedCaseInsensitiveContains(q) || title.localizedCaseInsensitiveContains(q) { hits.append(SearchHit(id:page.id,pageID:page.id,title:page.name,detail:title)) }
            func visit(_ layers: [DomainLayer]) {
                for l in layers {
                    let content = l.kind == .text ? (l.payload.flatMap { String(data:$0,encoding:.utf8) } ?? "") : ""
                    if l.name.localizedCaseInsensitiveContains(q) || content.localizedCaseInsensitiveContains(q) { hits.append(SearchHit(id:l.id,pageID:page.id,title:l.name,detail:content.isEmpty ? page.name : content)) }
                    visit(l.children)
                }
            }
            visit(page.layers)
        }
        return hits
    }
}
