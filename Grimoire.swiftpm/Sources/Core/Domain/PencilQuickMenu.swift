import Foundation

enum PencilShortcut: String, CaseIterable, Identifiable {
    case brush = "Brush tool", brushes = "Brush library", eraser = "Eraser", smudge = "Smudge"
    case colors = "Colors", eyedropper = "Eyedropper", layers = "Layers", pages = "Pages"
    case undo = "Undo", redo = "Redo", fit = "Fit page", focus = "Focus mode"
    case newLayer = "New drawing layer", none = "Empty"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .brush: return "paintbrush.pointed"
        case .brushes: return "paintbrush"
        case .eraser: return "eraser"
        case .smudge: return "hand.draw"
        case .colors: return "paintpalette"
        case .eyedropper: return "eyedropper"
        case .layers: return "square.on.square"
        case .pages: return "rectangle.stack"
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        case .fit: return "arrow.up.left.and.arrow.down.right"
        case .focus: return "viewfinder"
        case .newLayer: return "plus.square.on.square"
        case .none: return "minus"
        }
    }
}

enum PencilQuickMenu {
    static let defaults: [PencilShortcut] = [.brushes,.eraser,.smudge,.colors,.undo,.layers]
    static func decode(_ raw: String) -> [PencilShortcut] {
        let parts = raw.split(separator: "|", omittingEmptySubsequences: false)
        return defaults.enumerated().map { i, fallback in
            guard parts.indices.contains(i) else { return fallback }
            return PencilShortcut(rawValue: String(parts[i])) ?? fallback
        }
    }
    static func encode(_ slots: [PencilShortcut]) -> String {
        slots.prefix(defaults.count).map(\.rawValue).joined(separator: "|")
    }
    static func replacing(_ raw: String, slot: Int, with shortcut: PencilShortcut) -> String {
        var values = decode(raw)
        guard values.indices.contains(slot) else { return encode(values) }
        values[slot] = shortcut
        return encode(values)
    }
    // Coordinates are display-space points, not document or zoomed paper coordinates.
    static func center(anchor: CGPoint?, available: CGSize, panel: CGSize, margin: CGFloat = 8) -> CGPoint {
        func axis(_ point: CGFloat?, _ length: CGFloat, _ extent: CGFloat) -> CGFloat {
            guard length.isFinite, length > 0 else { return 0 }
            let inset = min(length/2, max(0, extent/2 + margin))
            let target = point.flatMap { $0.isFinite ? $0 : nil } ?? length/2
            return min(length-inset,max(inset,target))
        }
        return CGPoint(x:axis(anchor?.x,available.width,panel.width),y:axis(anchor?.y,available.height,panel.height))
    }
}

// Keep a squeeze-origin placement through the transition to a browsing panel.
// A missing hover location still represents a contextual menu (center fallback),
// rather than the ordinary toolbar placement.
enum PencilPanelPlacement: Equatable {
    case toolbar // right-hand tools
    case toolbarLeft
    case hover(CGPoint?)

    var isContextual: Bool {
        if case .hover = self { return true }
        return false
    }

    func afterSelecting(_ shortcut: PencilShortcut) -> Self {
        switch shortcut {
        case .brushes, .colors, .layers, .pages: return self
        default: return .toolbar
        }
    }

    func center(available: CGSize, panel: CGSize, margin: CGFloat = 8) -> CGPoint {
        switch self {
        case .hover(let anchor):
            return PencilQuickMenu.center(anchor: anchor, available: available, panel: panel, margin: margin)
        case .toolbarLeft:
            return PencilQuickMenu.center(anchor: .zero, available: available, panel: panel, margin: margin)
        case .toolbar:
            return PencilQuickMenu.center(anchor: CGPoint(x: available.width, y: 0), available: available, panel: panel, margin: margin)
        }
    }
}
