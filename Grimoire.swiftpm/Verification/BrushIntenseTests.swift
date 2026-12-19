import Foundation

func brushIntenseTest() {
    // HH Parallel Real Tilt (KAN-84): an inverted grain whose pixels run 149...255, depth 0.61,
    // flow 0.9 and renderingMaxTransfer.
    precondition(BrushIntense.requested(["renderingMaxTransfer": "true"]))
    precondition(!BrushIntense.requested(["renderingModulatedTransfer": "true"]) && !BrushIntense.requested([:]))
    let pixels = (149...255).map { Float($0) / 255 }
    let depth: Float = 0.61
    guard let range = BrushIntense.levels(luminance: pixels, inverted: true) else { preconditionFailure("grain has a range") }
    precondition(range.low < 0.02 && abs(range.high - 0.41) < 0.02)
    let stretch = BrushIntense.contrastAndOffset(low: range.low, high: range.high)
    let inverted = pixels.map { 1 - $0 }
    let densest = inverted.max()!

    // Before: every dab is thinned by the grain, so the stroke sits near half strength.
    let before = inverted.map { BrushIntense.dabCoverage(mask: 1, grain: $0, depth: depth) }
    let beforeMean = before.reduce(0, +) / Float(before.count)
    precondition(beforeMean < 0.6, "the old grain math thins the stroke (\(beforeMean))")

    // Intense: where the grain is densest, one pass reaches the chosen opacity.
    let dense = BrushIntense.dabCoverage(mask: 1, grain: densest, depth: depth, contrast: stretch.contrast, offset: stretch.offset)
    precondition(dense >= 0.95, "dense grain reaches full color (\(dense))")
    let after = inverted.map { BrushIntense.dabCoverage(mask: 1, grain: $0, depth: depth, contrast: stretch.contrast, offset: stretch.offset) }
    let afterMean = after.reduce(0, +) / Float(after.count)
    precondition(afterMean > beforeMean + 0.1, "the stroke is stronger overall (\(beforeMean) → \(afterMean))")
    // The grain still shows as texture: the lightest spots stay below full color.
    precondition(after.min()! < 0.5)

    // Within a stroke, intense keeps the strongest dab instead of glazing.
    precondition(BrushIntense.strokeCoverage([0.4, 0.4, 0.4], intense: true) == 0.4)
    precondition(abs(BrushIntense.strokeCoverage([0.4, 0.4], intense: false) - 0.64) < 1e-6)
    precondition(BrushAccumulation.intense.usesStrokeMask && BrushAccumulation.intense.keepsStrongest)
    precondition(BrushQuality.strokeCoverage(0.3, 0.6, mode: .intense) == 0.6)
    // Older modes are unchanged.
    precondition(BrushQuality.strokeCoverage(0.3, 0.6, mode: .uniformStroke) == 0.6)
    precondition(abs(BrushQuality.strokeCoverage(0.5, 0.5, mode: .glazeStroke) - 0.75) < 1e-6)
    precondition(!BrushAccumulation.glazeStroke.keepsStrongest && !BrushAccumulation.spacingCompensated.usesStrokeMask)
    // No offset and contrast 1 leave the grain as it was.
    precondition(BrushIntense.grain(0.3, contrast: 1, offset: 0) == 0.3)
    // A flat grain has no range to stretch.
    precondition(BrushIntense.levels(luminance: [0.5, 0.5, 0.5], inverted: false) == nil)
    print("PASS: intense brushes lay full color where the grain is densest and keep the grain as texture")
}
