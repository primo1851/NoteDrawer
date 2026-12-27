import Foundation

enum PencilShortcut: String, CaseIterable, Identifiable {
    case brush = "Brush tool", brushes = "Brush library", eraser = "Eraser", knife = "Scribe's knife", smudge = "Smudge"
    case colors = "Colors", eyedropper = "Eyedropper", layers = "Layers", pages = "Pages"
    case undo = "Undo", redo = "Redo", fit = "Fit page", focus = "Focus mode"
    case newLayer = "New drawing layer", none = "Empty"
    case templatePage = "Page from template", pageCard = "Page card", book = "Read the book"
    case command = "Draw a command"
    case capture = "Capture", now = "Now", timer = "Focus timer"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .brush: return "paintbrush.pointed"
        case .brushes: return "paintbrush"
        case .eraser: return "eraser"
        case .knife: return "eraser.line.dashed"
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
        case .templatePage: return "doc.badge.plus"
        case .pageCard: return "sidebar.right"
        case .book: return "book"
        case .command: return "scribble.variable"
        case .capture: return "square.and.pencil"
        case .now: return "checklist"
        case .timer: return "timer"
        }
    }
}

enum PencilQuickMenu {
    static let defaults: [PencilShortcut] = [.brushes,.eraser,.smudge,.colors,.undo,.layers]
    static func decode(_ raw: String) -> [PencilShortcut] { decode(raw, defaults: defaults) }
    static func decode(_ raw: String, defaults: [PencilShortcut]) -> [PencilShortcut] {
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
        replacing(raw, slot: slot, with: shortcut, defaults: defaults)
    }
    static func replacing(_ raw: String, slot: Int, with shortcut: PencilShortcut, defaults: [PencilShortcut]) -> String {
        var values = decode(raw, defaults: defaults)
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


/// Squeeze opens a different set of quick actions for writing, drawing and reading a book (E7).
enum PencilContext: String, CaseIterable, Identifiable {
    case write = "Writing", draw = "Drawing", read = "Reading"
    var id: String { rawValue }
    var defaults: [PencilShortcut] {
        switch self {
        case .write: return [.eraser, .templatePage, .colors, .undo, .pageCard, .command]
        case .draw: return PencilQuickMenu.defaults
        case .read: return [.book, .templatePage, .pageCard, .eraser, .undo, .command]
        }
    }
}

/// Squeeze and hold, then roll the Pencil: each step of the turn is one tick of a dial (E7).
struct PencilDial {
    /// One tick for every 15 degrees of roll, or as set on the Pencil practice screen.
    static var step: Double { PencilSensitivity.current.dialStep }
    private(set) var last: Double?
    /// Roll since the squeeze began, unwrapped so a turn past ±180 degrees keeps counting.
    private(set) var turned = 0.0
    private(set) var emitted = 0
    var engaged: Bool { emitted != 0 }

    /// The shortest signed turn from one angle to another.
    static func delta(from a: Double, to b: Double) -> Double {
        var d = (b - a).truncatingRemainder(dividingBy: 2 * .pi)
        if d > .pi { d -= 2 * .pi }
        if d < -.pi { d += 2 * .pi }
        return d
    }

    /// Feeds the latest roll; returns the ticks to apply since the last call.
    mutating func update(roll: Double) -> Int {
        guard roll.isFinite else { return 0 }
        if let last { turned += Self.delta(from: last, to: roll) }
        last = roll
        let total = Int((turned / Self.step).rounded(.towardZero))
        let ticks = total - emitted
        emitted = total
        return ticks
    }
}

/// Squeeze and hold, then sweep the Pencil sideways above the page to turn it, like riffling (E7).
enum PencilFlick {
    static var distance: Double { PencilSensitivity.current.sweepDistance }
    static let window = 0.4
    /// 1 for the next page (a sweep to the left), -1 for the previous, 0 for neither.
    static func direction(dx: Double, dy: Double, elapsed: Double) -> Int {
        guard dx.isFinite, dy.isFinite, elapsed.isFinite, elapsed >= 0, elapsed <= window,
              abs(dx) >= distance, abs(dy) < abs(dx) * 0.6 else { return 0 }
        return dx < 0 ? 1 : -1
    }
}
