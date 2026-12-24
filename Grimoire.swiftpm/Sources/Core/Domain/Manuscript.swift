import Foundation

struct NotebookSection: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
}

struct ManuscriptSetup: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    let paperStyle: String?
    let spacing: Double?
    let background: Data?
    let ruling: CalligraphyRuling?
    private var nib: DomainLayer

    init(name: String, page: DomainPage, pen: DomainLayer?, color: [Float]?) {
        self.name = name
        paperStyle = page.paperStyle
        spacing = page.paperSpacing
        background = page.paperBackground
        ruling = page.ruling
        let pen = pen.flatMap { WorkspaceToolMode.acceptsWriting($0) ? $0 : nil } ?? .vectorInk()
        nib = DomainLayer(name: pen.name, kind: pen.kind)
        nib.fromManuscriptSetup = true
        nib.brushSize = pen.brushSize
        nib.brushDefinition = pen.brushDefinition
        nib.writingBrushLayer = pen.writingBrushLayer
        nib.vectorBrushProfile = pen.vectorBrushProfile
        nib.inkRGBA = color ?? pen.inkRGBA
    }

    var valid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        WorkspaceToolMode.acceptsWriting(nib) && nib.children.isEmpty && nib.payload == nil &&
        ruling?.valid != false
    }

    @discardableResult func apply(to page: inout DomainPage) -> UUID {
        // A scan already has its paper and lines, so it gets only the pen.
        if page.scan == nil {
            page.paperStyle = paperStyle
            page.paperSpacing = spacing
            page.paperBackground = background
            page.ruling = ruling
        }
        var layer = nib
        layer.id = UUID()
        page.layers.append(layer)
        return layer.id
    }
}

extension DomainDocument {
    var defaultSetup: ManuscriptSetup? { setups?.first { $0.id == defaultSetupID } }

    mutating func removeSection(_ id: UUID) {
        sections?.removeAll { $0.id == id }
        for i in pages.indices where pages[i].sectionID == id { pages[i].sectionID = nil }
    }
}
