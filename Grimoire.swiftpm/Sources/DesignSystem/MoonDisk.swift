import SwiftUI

/// The drawn moon: a disk with its lit part on the side the Sun lights it from (the right while
/// waxing, seen from the north). The widgets compile this file too, so it takes its colors from
/// its caller and uses nothing else from the app.
struct MoonDisk: View {
    let illumination: Double
    let waxing: Bool
    let dark: Color
    let lit: Color
    let edge: Color

    var body: some View {
        Canvas { context, size in
            // Half the outline's width stays inside, so the edge is not cut off.
            let radius = max(0, min(size.width, size.height) / 2 - 0.5)
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let disk = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            context.fill(disk, with: .color(dark))
            // The terminator is a half ellipse whose width runs from +r (new) through 0 (quarter) to -r (full).
            let share = min(max(illumination, 0), 1)
            let terminator = radius * (1 - 2 * share)
            let side: CGFloat = waxing ? 1 : -1
            var path = Path()
            path.move(to: CGPoint(x: center.x, y: center.y - radius))
            path.addArc(center: center, radius: radius, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: !waxing)
            let steps = 32
            for i in 0...steps {
                let angle = Double.pi / 2 - Double.pi * Double(i) / Double(steps)
                path.addLine(to: CGPoint(x: center.x + side * terminator * CGFloat(cos(angle)),
                                         y: center.y + radius * CGFloat(sin(angle))))
            }
            path.closeSubpath()
            context.fill(path, with: .color(lit))
            context.stroke(disk, with: .color(edge), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}
