import Foundation

/// A Parallel nib's hairline is drawn at least a little over a screen point wide at the zoom it is
/// written at, so it reads as ink rather than a faint grey anti-aliased line.
func visibleHairlineTest() {
    let diameter = 2.4 * PenFeel.pointsPerMillimetre
    let pen = PenFeel.profile(.parallel, width: diameter, angle: 40)
    func hairline(_ profile: VectorBrushProfile?) -> Double { (profile?.nib?.thickness ?? 0) * diameter }

    // At the usual writing zoom the 0.19 mm hairline is under a screen point and a half: floored.
    let usual = PenFeel.visibleHairline(pen, diameter: diameter, zoom: 1.4)
    precondition(abs(hairline(usual) * 1.4 - PenFeel.minimumHairline) < 0.000001, "hairline floored on screen")
    precondition(usual?.nib?.angle == pen.nib?.angle && usual?.nib?.valid == true)

    // Zoomed in, the nib's own hairline is already wide enough and keeps its contrast.
    let close = PenFeel.visibleHairline(pen, diameter: diameter, zoom: 4)
    precondition(close == pen, "zoomed-in hairline unchanged")

    // Zoomed far out the floor stops at the nib's full width.
    let far = PenFeel.visibleHairline(pen, diameter: 1, zoom: 0.05)
    precondition(far?.nib?.thickness == 1)

    // Only Parallel pens change, fixed or tilting; bad zooms change nothing.
    let fountain = PenFeel.profile(.fountain, width: diameter)
    precondition(PenFeel.visibleHairline(fountain, diameter: diameter, zoom: 1.4) == fountain)
    precondition(PenFeel.visibleHairline(nil, diameter: diameter, zoom: 1.4) == nil)
    for zoom in [0, -1, Double.nan, Double.infinity] {
        precondition(PenFeel.visibleHairline(pen, diameter: diameter, zoom: zoom) == pen)
    }
    var tilted = pen
    tilted.nib?.followsAzimuth = true
    precondition(PenFeel.visibleHairline(tilted, diameter: diameter, zoom: 1.4)?.nib?.thickness == usual?.nib?.thickness)

    // The continuous mode's 0.5 mm floor still wins when it is wider.
    let continuous = PenFeel.continuousParallel(pen, diameter: diameter)
    precondition(PenFeel.visibleHairline(continuous, diameter: diameter, zoom: 1.4) == continuous)
    print("PASS: Parallel hairlines stay visible at the writing zoom")
}
