import Foundation

func verifyLocalConnections() {
    let book = UUID()
    let start = BookPosition(chapter: 1, block: 2, offset: 3)
    let source = BookLink(bookID: book, start: start, end: BookPosition(chapter: 1, block: 2, offset: 9))
    let quote = DomainLayer(name: "Quote", kind: .text, payload: Data("Excerpt".utf8), bookLink: source)
    let drawing = DomainLayer(name: "Sketch", kind: .ink, payload: Data([1]))
    var page = DomainPage(name: "Home", tags: ["Lúa"], layers: [DomainLayer(name: "Group", kind: .group, children: [quote, drawing])])
    let host = PageAddress(notebookID: UUID(), pageID: page.id)
    let missing = PageAddress(notebookID: UUID(), pageID: UUID())
    let link = NotebookObjectLink(page: host, objectID: drawing.id, title: drawing.name)
    var nodes = (0..<1000).map { index in
        KnowledgePage(address: PageAddress(notebookID: UUID(), pageID: UUID()), notebook: "Notes",
                      title: "Note \(index)", tags: [], links: [host])
    }
    nodes[0].objectLinks = [link]
    nodes[1].links = []
    nodes[1].tags = ["lua"]
    page.links = [nodes[2].address, host, missing, missing]
    let graph = KnowledgeGraph(pages: nodes)
    let map = LocalConnections(graph: graph, address: host, page: page)
    precondition(map.rows.count == 1003 && Set(map.rows.map(\.id)).count == map.rows.count)
    precondition(map.preview.count == 4 && map.preview == map.rows.prefix(4))
    precondition(map.rows[1].target == .missing(missing) && map.rows.last?.target == .page(nodes[1].address))
    let passage = LocalConnections(graph: graph, address: host, page: page, focus: quote.id)
    precondition(passage.rows.map(\.target) == [.source(source), .page(host)])
    let sketch = LocalConnections(graph: graph, address: host, page: page, focus: drawing.id)
    precondition(sketch.center.target == .object(link))
    precondition(sketch.rows.map(\.target) == [.page(host), .page(nodes[0].address)])
    precondition(LocalConnections(graph: graph, address: host, page: page, focus: UUID()).rows == map.rows)
    print("PASS: local connections, four neighbors, complete list, missing page, passage and drawing focus")
}
