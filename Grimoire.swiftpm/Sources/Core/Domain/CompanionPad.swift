import Foundation

// E20 · The companion pad: a small floating pad for the hand without the Pencil, like a
// hardware controller beside the tablet. Hold a button and the Pencil does something else until
// it is let go; tap a button for a one-off action; turn the dial to step a value.

/// While held, the Pencil does this instead; letting go puts it back.
enum PadHold: String, Codable, CaseIterable, Identifiable {
    case erase = "Erase", lasso = "Lasso", eyedropper = "Pick a color", highlighter = "Highlight"
    case secondInk = "Second ink", straightLine = "Straight lines", movePage = "Move the page"
    case thinner = "Thinner", thicker = "Thicker", newLayer = "On a new layer"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .erase: return "eraser"
        case .lasso: return "lasso"
        case .eyedropper: return "eyedropper"
        case .highlighter: return "highlighter"
        case .secondInk: return "circle.lefthalf.filled"
        case .straightLine: return "line.diagonal"
        case .movePage: return "hand.draw"
        case .thinner: return "minus.circle"
        case .thicker: return "plus.circle"
        case .newLayer: return "square.3.layers.3d.top.filled"
        }
    }
    /// Lasso keeps its selection when let go, so it can be moved; a new layer keeps what was
    /// written on it. The others go back.
    var keepsAfterRelease: Bool { self == .lasso || self == .newLayer }
    /// How much Thinner and Thicker change the nib while held.
    var sizeFactor: Double {
        switch self {
        case .thinner: return 0.5
        case .thicker: return 2
        default: return 1
        }
    }
}

/// One tap, one action.
enum PadTap: String, Codable, CaseIterable, Identifiable {
    case undo = "Undo", redo = "Redo", swapInks = "Swap inks", nextPage = "Next page"
    case previousPage = "Previous page", capture = "Capture", now = "Now", timer = "Focus timer"
    case toggleIsland = "Show or hide tools", lastTool = "Last tool"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        case .swapInks: return "arrow.left.arrow.right.circle"
        case .nextPage: return "chevron.right"
        case .previousPage: return "chevron.left"
        case .capture: return "square.and.pencil"
        case .now: return "checklist"
        case .timer: return "timer"
        case .toggleIsland: return "rectangle.on.rectangle"
        case .lastTool: return "arrow.uturn.left.circle"
        }
    }
}

/// What turning the dial steps.
enum PadDial: String, Codable, CaseIterable, Identifiable {
    case size = "Size", opacity = "Opacity", undoHistory = "Undo history", pages = "Pages"
    case parallelAngle = "Nib angle", zoom = "Zoom"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .size: return "circle.circle"
        case .opacity: return "circle.lefthalf.striped.horizontal"
        case .undoHistory: return "clock.arrow.circlepath"
        case .pages: return "book.pages"
        case .parallelAngle: return "angle"
        case .zoom: return "plus.magnifyingglass"
        }
    }
    /// Degrees of turn for one step, with a detent felt at each.
    static let degreesPerStep = 15.0
}

/// One button on the pad.
enum PadButton: Codable, Equatable, Hashable, Identifiable {
    case hold(PadHold)
    case tap(PadTap)
    case empty

    var id: String {
        switch self {
        case .hold(let h): return "hold." + h.rawValue
        case .tap(let t): return "tap." + t.rawValue
        case .empty: return "empty"
        }
    }
    var title: String {
        switch self {
        case .hold(let h): return h.rawValue
        case .tap(let t): return t.rawValue
        case .empty: return "Empty"
        }
    }
    var symbol: String {
        switch self {
        case .hold(let h): return h.symbol
        case .tap(let t): return t.symbol
        case .empty: return "circle.dotted"
        }
    }
    var isHold: Bool { if case .hold = self { return true } else { return false } }

    static var choices: [PadButton] {
        PadHold.allCases.map { .hold($0) } + PadTap.allCases.map { .tap($0) } + [.empty]
    }
}

/// Where the pad is used: the same three contexts as the squeeze menu.
enum PadContext: String, Codable, CaseIterable, Identifiable {
    case write = "Writing", draw = "Drawing", read = "Reading"
    var id: String { rawValue }
}

/// The pad's buttons and dial for one context.
struct PadSet: Codable, Equatable {
    static let slots = 6
    var buttons: [PadButton]
    var dial: PadDial
    /// A hold button acts as tap-on, tap-off, for anyone who cannot keep a finger down.
    var latch: Bool = false

    init(buttons: [PadButton], dial: PadDial, latch: Bool = false) {
        var filled = Array(buttons.prefix(Self.slots))
        while filled.count < Self.slots { filled.append(.empty) }
        self.buttons = filled
        self.dial = dial
        self.latch = latch
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let buttons = (try? values.decode([PadButton].self, forKey: .buttons)) ?? []
        let dial = (try? values.decode(PadDial.self, forKey: .dial)) ?? .size
        let latch = (try? values.decode(Bool.self, forKey: .latch)) ?? false
        self.init(buttons: buttons, dial: dial, latch: latch)
    }

    static func standard(_ context: PadContext) -> PadSet {
        switch context {
        case .write:
            return PadSet(buttons: [.hold(.erase), .hold(.lasso), .hold(.highlighter), .tap(.undo), .tap(.redo), .tap(.capture)],
                          dial: .size)
        case .draw:
            return PadSet(buttons: [.hold(.erase), .hold(.eyedropper), .hold(.secondInk), .tap(.undo), .tap(.redo), .tap(.swapInks)],
                          dial: .size)
        case .read:
            // Beside a book the pad works on the notes that slide in over it.
            return PadSet(buttons: [.hold(.erase), .hold(.highlighter), .tap(.undo), .tap(.redo), .tap(.capture), .tap(.now)],
                          dial: .size)
        }
    }

    static func decode(_ raw: String, context: PadContext) -> PadSet {
        guard !raw.isEmpty, let set = try? JSONDecoder().decode(PadSet.self, from: Data(raw.utf8)) else { return standard(context) }
        return set
    }

    func encoded() -> String {
        guard let data = try? JSONEncoder().encode(self) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    func replacing(slot: Int, with button: PadButton) -> PadSet {
        guard buttons.indices.contains(slot) else { return self }
        var next = self
        next.buttons[slot] = button
        return next
    }
}

/// Turns finger angles on the dial into whole steps, keeping the part of a step not yet used.
struct DialStepper {
    private(set) var carried = 0.0

    /// Degrees turned since the last call (clockwise positive); the whole steps they complete.
    mutating func steps(turning degrees: Double) -> Int {
        var delta = degrees.truncatingRemainder(dividingBy: 360)
        if delta > 180 { delta -= 360 } else if delta < -180 { delta += 360 }
        carried += delta
        let whole = Int(carried / PadDial.degreesPerStep)
        carried -= Double(whole) * PadDial.degreesPerStep
        return whole
    }

    mutating func reset() { carried = 0 }
}
