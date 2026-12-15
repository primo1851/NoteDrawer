import Foundation

/// A marker that never covers handwriting: it draws on its own translucent, multiplied layer
/// placed directly below the ink layer, so ink always stays on top (GoodNotes-style highlighter).
enum Highlighter {
    static let name = "Highlighter"
    static let size = 18.0
    static let opacity = 0.45
    static let blend = "multiply"
    /// Yellow, green, blue, pink and orange highlight colours as sRGB hex.
    static let colors = ["FFD43B", "8CE99A", "74C0FC", "F783AC", "FFA94D"]
    static let colorNames = ["Yellow", "Green", "Blue", "Pink", "Orange"]

    static func isHighlighter(_ layer: DomainLayer) -> Bool {
        layer.kind == .vectorInk && layer.name == name && layer.blendMode == blend
    }

    static func layer() -> DomainLayer {
        var layer = DomainLayer.vectorInk()
        layer.name = name
        layer.opacity = opacity
        layer.blendMode = blend
        layer.brushSize = size
        layer.vectorBrushProfile = VectorBrushProfile(name: name, size: size, opacity: 1, pressureGamma: 1,
                                                      response: 0, pressureEnabled: false)
        return layer
    }

    /// The page's highlighter layer, added below `ink` (or below the first ink layer) when missing.
    /// An existing hidden highlighter layer is shown again.
    @discardableResult
    static func ensure(on page: inout DomainPage, below ink: UUID?) -> UUID {
        if let index = page.layers.firstIndex(where: isHighlighter) {
            page.layers[index].visible = true
            return page.layers[index].id
        }
        let layer = layer()
        let inkKinds: [DomainLayerKind] = [.vectorInk, .ink]
        if let ink, let index = page.layers.firstIndex(where: { $0.id == ink }) {
            page.layers.insert(layer, at: index)
        } else if let index = page.layers.firstIndex(where: { inkKinds.contains($0.kind) }) {
            page.layers.insert(layer, at: index)
        } else {
            page.layers.append(layer)
        }
        return layer.id
    }
}
