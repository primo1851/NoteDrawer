import SwiftUI

/// A scribe's penknife: a curved blade on a plain handle. Drawn, as no system symbol looks like it,
/// and unlike the eraser at a glance (KAN-152).
struct ScribesKnifeIcon: View {
    var body: some View {
        ZStack {
            Blade().fill()
            Handle().stroke(style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
        }
        .frame(width: 21, height: 21)
        .accessibilityHidden(true)
    }

    /// Both parts are drawn on a 21 by 21 grid, from the handle at the lower left to the tip.
    private static func at(_ x: CGFloat, _ y: CGFloat, _ rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + x / 21 * rect.width, y: rect.minY + y / 21 * rect.height)
    }
    private struct Blade: Shape {
        func path(in rect: CGRect) -> Path {
            Path { p in
                p.move(to: at(9.2, 9.6, rect))
                p.addLine(to: at(19.6, 1.2, rect))
                p.addQuadCurve(to: at(11.6, 12, rect), control: at(18.8, 9, rect))
                p.closeSubpath()
            }
        }
    }
    private struct Handle: Shape {
        func path(in rect: CGRect) -> Path {
            Path { p in
                p.move(to: at(7.8, 10.8, rect))
                p.addLine(to: at(10.4, 13.4, rect))
                p.addLine(to: at(4.2, 19.6, rect))
                p.addQuadCurve(to: at(1.6, 17, rect), control: at(1.4, 19.8, rect))
                p.closeSubpath()
            }
        }
    }
}
