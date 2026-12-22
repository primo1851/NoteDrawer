import Foundation

/// The divider consumes space inside the notebook panel. Expansion is temporary
/// and must not replace the preferred proportions saved for this book and notebook.
struct ReadingGeometry {
    enum Axis { case horizontal, vertical, overlay }
    static let divider: CGFloat = 20
    let axis: Axis
    let panelExtent: Double
    let contentExtent: Double
    let panelShare: Double

    /// `height` is what a keyboard leaves. It takes room from the panes without turning them.
    init(width: Double, height: Double, split: ReadingSplit, keyboard: Double = 0) {
        guard width.isFinite, height.isFinite, width > 0, height > 0 else {
            axis = .overlay
            panelExtent = 0
            contentExtent = 0
            panelShare = 0
            return
        }
        let whole = height + max(0, keyboard)
        if split.below && whole > width && whole > 600 {
            axis = .vertical
            let fraction = min(ReadingSplit.heights.upperBound, max(ReadingSplit.heights.lowerBound, split.height))
            panelExtent = max(min(260, height), min(height - 240, max(260, height * fraction)))
        } else if width >= 640 {
            axis = .horizontal
            let fraction = min(ReadingSplit.widths.upperBound, max(ReadingSplit.widths.lowerBound, split.width))
            panelExtent = min(width - 320, max(320, width * fraction))
        } else {
            axis = .overlay
            panelExtent = width
        }
        contentExtent = panelExtent - (axis == .overlay ? 0 : Double(Self.divider))
        panelShare = panelExtent / (axis == .vertical ? height : width)
    }
}

/// A transient choice of corner. Never save an automatic move as a user preference.
struct StudyControlsPlacement {
    enum Style { case full, compact, docked }
    let style: Style
    let frame: CGRect

    init(in size: CGSize, preferLeft: Bool, obstacles: [CGRect]) {
        let margin: CGFloat = 8
        let height: CGFloat = 52
        for candidate in [Style.full, .compact] {
            let width: CGFloat = candidate == .full ? 316 : 228
            guard size.width >= width + 2 * margin, size.height >= height + 2 * margin else { continue }
            for y in [margin, size.height - height - margin] {
                for left in [preferLeft, !preferLeft] {
                    let x = left ? margin : size.width - margin - width
                    let box = CGRect(x: x, y: y, width: width, height: height)
                    if !obstacles.contains(where: { !$0.isEmpty && $0.insetBy(dx: -4, dy: -4).intersects(box) }) {
                        style = candidate
                        frame = box
                        return
                    }
                }
            }
        }
        style = .docked
        frame = CGRect(x: 0, y: 0, width: size.width, height: height)
    }
}
