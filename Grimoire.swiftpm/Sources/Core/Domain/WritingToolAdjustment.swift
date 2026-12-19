import Foundation

/// Editing a pen changes its next strokes. Existing samples and preset definitions stay intact.
enum WritingToolAdjustment {
    static func profile(_ original: VectorBrushProfile, width: Double, opacity: Double) -> VectorBrushProfile {
        var result = original
        if width.isFinite { result.size = min(960, max(0.5, width)) }
        if opacity.isFinite { result.opacity = min(1, max(0.01, opacity)) }
        return result
    }
}
