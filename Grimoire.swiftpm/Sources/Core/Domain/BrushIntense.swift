import Foundation

/// Procreate's intense rendering (`renderingMaxTransfer`) for imported brushes (KAN-84).
/// Within a stroke, coverage takes the largest dab rather than glazing dab over dab, ink
/// reaches the paint opacity regardless of flow, and the grain is stretched so its densest
/// part lays full color; the rest of the grain shows only as texture.
/// This mirrors the GPU math in `AdvancedRenderer.inkValue`; it is not a claim about
/// Procreate's internal algorithm.
enum BrushIntense {
    /// Whether an archive's settings ask for intense rendering.
    static func requested(_ properties: [String: String]) -> Bool {
        ["true", "1", "yes"].contains(properties["renderingMaxTransfer"]?.lowercased() ?? "")
    }

    /// The working range of a grain, after inversion: the 2nd and 98th percentile of its
    /// luminance, so a few stray pixels do not set the range.
    static func levels(luminance: [Float], inverted: Bool) -> (low: Float, high: Float)? {
        let values = luminance.filter(\.isFinite).map { min(1, max(0, inverted ? 1 - $0 : $0)) }.sorted()
        guard values.count >= 2 else { return nil }
        func percentile(_ p: Float) -> Float { values[min(values.count - 1, max(0, Int(Float(values.count - 1) * p)))] }
        let low = percentile(0.02), high = percentile(0.98)
        guard high - low > 0.02 else { return nil }
        return (low, high)
    }

    /// The renderer's grain curve is `g' = (g - 0.5) × contrast + 0.5 + offset`.
    /// These values map `low` to 0 and `high` to 1, within the renderer's limits.
    static func contrastAndOffset(low: Float, high: Float) -> (contrast: Float, offset: Float) {
        let contrast = min(4, max(0.25, 1 / max(0.001, high - low)))
        let offset = min(4, max(-4, contrast * (0.5 - low) - 0.5))
        return (contrast, offset)
    }

    static func grain(_ g: Float, contrast: Float, offset: Float) -> Float {
        min(1, max(0, (g - 0.5) * contrast + 0.5 + offset))
    }

    /// One dab's coverage of one pixel: the tip mask, thinned by the grain at `depth`.
    static func dabCoverage(mask: Float, grain g: Float, depth: Float, contrast: Float = 1, offset: Float = 0) -> Float {
        let shaped = grain(g, contrast: contrast, offset: offset)
        let d = min(1, max(0, depth))
        return min(1, max(0, mask * (1 + (shaped - 1) * d)))
    }

    /// A stroke's coverage of one pixel after several dabs. Intense keeps the largest;
    /// glaze lets each dab add a little more.
    static func strokeCoverage(_ dabs: [Float], intense: Bool) -> Float {
        if intense { return dabs.max() ?? 0 }
        return 1 - dabs.reduce(1) { $0 * (1 - min(1, max(0, $1))) }
    }
}
