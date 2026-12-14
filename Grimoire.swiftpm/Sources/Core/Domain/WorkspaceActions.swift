import Foundation

enum WorkspaceToolMode: String, CaseIterable {
    case write = "Write"
    case draw = "Draw"

    enum WritingTool { case pen, brush }

    static func restored(_ value: String?, writingZoom: Bool) -> Self {
        if writingZoom { return .write }
        return value.flatMap(Self.init(rawValue:)) ?? .draw
    }

    static func acceptsWriting(_ layer: DomainLayer) -> Bool {
        layer.assetID == nil && (acceptsPen(layer) || layer.isWritingBrushLayer)
    }

    private static func acceptsPen(_ layer: DomainLayer) -> Bool {
        layer.kind == .ink || layer.kind == .vectorInk
    }

    static func writingLayer(in layers: [DomainLayer], preferred: UUID?, tool: WritingTool? = nil) -> UUID? {
        func eligible(_ layer: DomainLayer) -> Bool {
            guard acceptsWriting(layer), LayerTree.isVisible(layers, layer.id) else { return false }
            switch tool {
            case .pen: return acceptsPen(layer)
            case .brush: return layer.isWritingBrushLayer
            case nil: return true
            }
        }
        if let layer = LayerTree.find(layers, preferred), eligible(layer) {
            return layer.id
        }
        return LayerTree.rows(layers).first { eligible($0.layer) }?.id
    }
}

extension DomainLayer {
    var isWritingBrushLayer: Bool {
        kind == .raster && brushDefinition != nil && writingBrushLayer == true
    }
}

extension DomainPage {
    mutating func applyWritingBrush(_ definition: Data, size: Double, color: [Float]?, preferred: UUID?) -> UUID {
        if let id = WorkspaceToolMode.writingLayer(in: layers, preferred: preferred, tool: .brush) {
            LayerTree.edit(&layers, id) {
                $0.brushDefinition = definition
                $0.brushSize = size
            }
            return id
        }
        var layer = DomainLayer(name: "Brush handwriting", kind: .raster)
        layer.writingBrushLayer = true
        layer.brushDefinition = definition
        layer.brushSize = size
        layer.inkRGBA = color
        layers.append(layer)
        return layer.id
    }
}

// The left toolbar exposes the same groups in both regular and compact windows.
enum WorkspaceActionsSection: String, CaseIterable, Identifiable {
    case notebook = "Notebook", view = "View", knowledge = "Knowledge"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .notebook: return "wrench.adjustable"
        case .view: return "sidebar.left"
        case .knowledge: return "point.3.connected.trianglepath.dotted"
        }
    }
}
