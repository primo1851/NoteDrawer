import Foundation

/// Where a reference goes when a page is being edited.
enum WorkspaceArrangement: Equatable {
    /// Next to each other, for a wide screen.
    case beside
    /// The reference above the page.
    case stacked
    /// One at a time, with a button that goes back to the other.
    case single
}

/// The arrangement for a window of `size` that has the workspace's control row at the top.
/// `keyboard` is in the window's own points.
func arrangement(for size: CGSize, keyboard: CGRect, largeText: Bool) -> WorkspaceArrangement {
    WorkspaceFit(area: CGSize(width: size.width, height: size.height - WorkspaceFit.controlRow),
                 keyboard: keyboard.offsetBy(dx: 0, dy: -WorkspaceFit.controlRow), largeText: largeText).arrangement
}

/// The places of a reference and the page being edited in the area under the control row.
struct WorkspaceFit: Equatable {
    static let controlRow: CGFloat = 56
    static let margin: CGFloat = 16
    static let gutter: CGFloat = 12
    static let smallestEditor = CGSize(width: 360, height: 320)
    static let besideWidth: CGFloat = 840
    /// The reference's part of the width beside the page, and of the height above it.
    static let besideShare: CGFloat = 0.36
    static let stackedShare: CGFloat = 0.32

    let arrangement: WorkspaceArrangement
    /// The row that switches between the two when there is room for one. Empty otherwise.
    let strip: CGRect
    /// The same place as the editor when there is room for one.
    let reference: CGRect
    let editor: CGRect

    /// `holding` keeps an arrangement whose turn to change has not come, in the space there is now.
    init(area: CGSize, keyboard: CGRect = .zero, largeText: Bool = false, holding held: WorkspaceArrangement? = nil) {
        guard area.width.isFinite, area.height.isFinite, area.width > 0, area.height > 0 else {
            arrangement = held ?? .single
            strip = .zero
            reference = .zero
            editor = .zero
            return
        }
        // A docked keyboard spans the area and reaches its lower edge. Any other can be moved away.
        let docked = !keyboard.isEmpty && keyboard.minX <= 1 && keyboard.maxX >= area.width - 1
            && keyboard.maxY >= area.height - 1
        let height = docked ? min(area.height, max(0, keyboard.minY)) : area.height
        let margin = min(Self.margin, area.width / 8, height / 8)
        let content = CGRect(x: margin, y: margin, width: area.width - 2 * margin, height: height - 2 * margin)

        let besideWidth = (content.width - Self.gutter) * Self.besideShare
        let editorWidth = content.width - Self.gutter - besideWidth
        let gutter = min(Self.gutter, content.height / 4)
        let stackedHeight = min(height * Self.stackedShare, (content.height - gutter) / 2)
        let editorHeight = content.height - gutter - stackedHeight

        let least = largeText ? CGSize(width: 360, height: 240) : CGSize(width: 240, height: 160)
        if let held {
            arrangement = held
        } else if area.width >= Self.besideWidth, area.width > area.height,
                  besideWidth >= least.width, editorWidth >= Self.smallestEditor.width {
            // The keyboard takes the same height from both, so its height is not a reason to hide one.
            arrangement = .beside
        } else if content.width >= Self.smallestEditor.width, stackedHeight >= least.height,
                  editorHeight >= Self.smallestEditor.height {
            arrangement = .stacked
        } else {
            arrangement = .single
        }

        switch arrangement {
        case .beside:
            strip = .zero
            reference = CGRect(x: content.minX, y: content.minY, width: besideWidth, height: content.height)
            editor = CGRect(x: reference.maxX + Self.gutter, y: content.minY, width: editorWidth, height: content.height)
        case .stacked:
            strip = .zero
            reference = CGRect(x: content.minX, y: content.minY, width: content.width, height: stackedHeight)
            editor = CGRect(x: content.minX, y: reference.maxY + gutter, width: content.width, height: editorHeight)
        case .single:
            strip = CGRect(x: 0, y: 0, width: area.width, height: min(height, largeText ? 72 : Self.controlRow))
            editor = CGRect(x: 0, y: strip.maxY, width: area.width, height: height - strip.height)
            reference = editor
        }
    }

    /// The docked keyboard, from the area as it is without one and what is left of it. Empty while
    /// the two disagree, as they can for a moment when the screen turns.
    static func keyboard(over area: CGSize, leaving visible: CGSize) -> CGRect {
        guard abs(area.width - visible.width) <= 1, area.height - visible.height > 1 else { return .zero }
        return CGRect(x: 0, y: visible.height, width: area.width, height: area.height - visible.height)
    }

    /// The part of `canvas` that nothing covers. Covers that overlap count once.
    static func clearShare(of canvas: CGRect, under covers: [CGRect]) -> Double {
        let total = canvas.width * canvas.height
        guard total > 0 else { return 0 }
        let covers = covers.map { $0.intersection(canvas) }.filter { !$0.isNull && !$0.isEmpty }
        let xs = Set(covers.flatMap { [$0.minX, $0.maxX] }).sorted()
        var covered: CGFloat = 0
        for (left, right) in zip(xs, xs.dropFirst()) {
            var reached = canvas.minY
            for cover in covers.filter({ $0.minX <= left && $0.maxX >= right }).sorted(by: { $0.minY < $1.minY }) {
                covered += (right - left) * max(0, cover.maxY - max(reached, cover.minY))
                reached = max(reached, cover.maxY)
            }
        }
        return Double((total - covered) / total)
    }
}

/// Holds one arrangement until there is a reason for another. A change of size under the Pencil
/// waits for it to lift, and a fraction of a point around a limit is not a change.
struct WorkspaceFitter {
    private struct Room {
        let area: CGSize
        let keyboard: CGRect
        let largeText: Bool

        func matches(_ other: Room) -> Bool {
            largeText == other.largeText && abs(area.width - other.area.width) <= 1
                && abs(area.height - other.area.height) <= 1 && abs(keyboard.height - other.keyboard.height) <= 1
        }
    }

    private(set) var arrangement: WorkspaceArrangement?
    private var fitted: Room?
    private var waiting: Room?
    private var writing = false

    mutating func offer(_ area: CGSize, keyboard: CGRect = .zero, largeText: Bool = false) {
        let room = Room(area: area, keyboard: keyboard, largeText: largeText)
        waiting = nil
        if let fitted, fitted.matches(room) { return }
        if writing, arrangement != nil { waiting = room } else { fit(room) }
    }

    mutating func contact(_ down: Bool) {
        writing = down
        guard !down, let room = waiting else { return }
        waiting = nil
        fit(room)
    }

    private mutating func fit(_ room: Room) {
        fitted = room
        arrangement = WorkspaceFit(area: room.area, keyboard: room.keyboard, largeText: room.largeText).arrangement
    }
}
