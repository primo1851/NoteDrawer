import Foundation

func drawingPaletteLayoutTest() {
    for vertical in [true, false] {
        for size in [CGSize(width: 1180, height: 820), CGSize(width: 820, height: 1180)] {
            let layout = DrawingPaletteLayout(size: size, preferVertical: vertical, adjustable: true,
                                              guidesPinned: true, calm: false)
            precondition(layout.vertical == vertical && layout.showsLayers && layout.showsSize)
            precondition(layout.showsGuides && layout.showsCapture && layout.recentCount == 2)
            // Model the full palette and a one-row header with divider. No system insets or optional panels.
            let frame = layout.footprint
            let covered = size.width * 45 + frame.width * frame.height
            precondition(covered / (size.width * size.height) <= 0.15)
        }
        for width in stride(from: 88, through: 640, by: 2) {
            let size = CGSize(width: width, height: 660 - width / 2)
            let layout = DrawingPaletteLayout(size: size, preferVertical: vertical, adjustable: true,
                                              guidesPinned: true, calm: false)
            precondition(layout.footprint.width <= size.width - 8 && layout.footprint.height <= size.height - 8)
            precondition(layout.slots < 5 || layout.showsSize)
            precondition(layout.slots < 6 || layout.showsLayers)
        }
    }
    let calm = DrawingPaletteLayout(size: CGSize(width: 820, height: 640), preferVertical: false,
                                    adjustable: true, guidesPinned: true, calm: true)
    precondition(!calm.showsSize && !calm.showsLayers && !calm.showsLasso && calm.showsCapture)
    print("PASS: compact palette, calm mode and modeled drawing area above 85% in both Air orientations")
}
