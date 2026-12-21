import Foundation

/// Reserve space for the handle before choosing which controls stay on the page.
/// The rest remain available from the palette menu, even in a narrow split.
struct DrawingPaletteLayout {
    static let gap: CGFloat = 2
    static let padding: CGFloat = 4
    static let target: CGFloat = 44

    let vertical: Bool
    let slots: Int
    let showsSize: Bool
    let showsLayers: Bool
    let showsHighlighter: Bool
    let showsLasso: Bool
    let showsCapture: Bool
    let showsGuides: Bool
    let recentCount: Int

    init(size: CGSize, preferVertical: Bool, adjustable: Bool, guidesPinned: Bool, calm: Bool) {
        let preferred = preferVertical ? size.height : size.width
        let alternate = preferVertical ? size.width : size.height
        vertical = preferred < 200 && alternate > preferred ? !preferVertical : preferVertical
        let length = vertical ? size.height : size.width
        let stride = Self.target + Self.gap
        // Four points of clearance and four points of padding at each end.
        let available = (length - 2 * (4 + Self.padding) + Self.gap) / stride
        slots = available.isFinite ? Int(min(12, max(1, available))) : 1
        // Handle, pen, eraser, current ink. Give size and layers priority over recents.
        var remaining = max(0, slots - 4)
        func reserve(_ requested: Bool) -> Bool {
            guard requested, remaining > 0 else { return false }
            remaining -= 1
            return true
        }
        showsSize = reserve(adjustable && !calm)
        showsLayers = reserve(!calm)
        showsHighlighter = reserve(!calm)
        showsLasso = reserve(!calm)
        showsCapture = reserve(true)
        showsGuides = reserve(guidesPinned && !calm)
        recentCount = calm ? 0 : min(2, remaining)
    }

    /// Upper bound when the ink history is full. Excludes the shadow.
    var footprint: CGSize {
        let extras = [showsSize, showsLayers, showsHighlighter, showsLasso, showsCapture, showsGuides]
        let count = min(4, slots) + extras.filter { $0 }.count + recentCount
        let length = CGFloat(count) * (Self.target + Self.gap) - Self.gap + 2 * Self.padding
        let thickness = Self.target + 2 * Self.padding
        return vertical ? CGSize(width: thickness, height: length) : CGSize(width: length, height: thickness)
    }
}
