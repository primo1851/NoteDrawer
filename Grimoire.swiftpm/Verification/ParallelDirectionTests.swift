import Foundation

/// Parallel's Tilt mode: the nib's edge stays square to the direction Apple Pencil leans, as
/// the HH Parallel brushes do, so it turns with the hand instead of holding one angle.
func parallelDirectionTest() {
    let width = 2.4 * PenFeel.pointsPerMillimetre
    let pen = PenFeel.profile(.parallel, width: width, angle: 40, followsRoll: true, followsAzimuth: true)
    let nib = pen.nib!
    precondition(nib.followsAzimuth && nib.valid, "follows the Pencil's direction")
    precondition(nib.followsRoll == nil && nib.relativeRoll == nil, "tilt replaces barrel roll")
    precondition(!pen.pressureEnabled, "still steady under pressure")
    // A right hand leans the Pencil down and to the right: the edge rises to the right at 45°.
    precondition(abs(nib.direction(azimuth: .pi / 4) - -.pi / 4) < 1e-9)

    // Width follows the angle between travel and lean: across the edge thick, along it thin.
    func height(azimuth: Double) -> Double {
        let samples = (0...20).map { VectorInkSample(x: Double($0), y: 0, radius: width / 2, azimuth: azimuth) }
        var ys: [Double] = []
        nib.polygons(samples) { ys += $0.map(\.y) }
        return ys.max()! - ys.min()!
    }
    precondition(abs(height(azimuth: 0) - width) < 1e-6, "edge square to travel: full width")
    precondition(height(azimuth: .pi / 2) < width * 0.2, "edge along travel: a hairline")
    let diagonal = height(azimuth: .pi / 4)
    precondition(diagonal > width * 0.6 && diagonal < width * 0.8, "in between at 45°")

    // Other pens and the default modes are unchanged.
    precondition(PenFeel.profile(.fountain, width: width, followsAzimuth: true).nib == nil)
    precondition(PenFeel.profile(.parallel, width: width, angle: 40).nib?.followsAzimuth == false)

    // The picker reads the mode back from a saved pen.
    let read = ParallelSettings().forPen(pen)
    precondition(read.direction && !read.followsRoll && !read.relative)
    precondition(!ParallelSettings().forPen(PenFeel.profile(.parallel, width: width)).direction)

    // Tilt hairlines get the same on-screen floor as fixed ones.
    let floored = PenFeel.visibleHairline(pen, diameter: width, zoom: 1.4)
    precondition(abs((floored?.nib?.thickness ?? 0) * width * 1.4 - PenFeel.minimumHairline) < 1e-9)
    print("PASS: Parallel Tilt mode turns the nib with the Pencil's lean")
}
