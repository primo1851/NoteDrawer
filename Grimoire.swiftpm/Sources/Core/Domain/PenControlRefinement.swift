import Foundation

/// Reserve useful slider travel for handwriting widths as well as broad marks.
struct PenWidthScale {
    let lower = 0.5
    let upper: Double

    init(current: Double) {
        upper = current.isFinite ? min(960, max(120, current)) : 120
    }
    func width(at fraction: Double) -> Double {
        let safe = fraction.isFinite ? min(1, max(0, fraction)) : 0
        return lower * pow(upper / lower, safe)
    }
    func fraction(for width: Double) -> Double {
        guard width.isFinite else { return 0 }
        return log(min(upper, max(lower, width)) / lower) / log(upper / lower)
    }
    func nudged(_ width: Double, by delta: Double) -> Double {
        guard width.isFinite, delta.isFinite else { return lower }
        return min(upper, max(lower, width + delta))
    }
}

/// Pick the paper with better contrast against the actual ink, including its opacity.
enum InkPreviewContrast {
    static func darkPaper(red: Double, green: Double, blue: Double, opacity: Double) -> Bool {
        func luminance(_ values: [Double]) -> Double {
            let linear = values.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
            return linear[0] * 0.2126 + linear[1] * 0.7152 + linear[2] * 0.0722
        }
        let ink = [red, green, blue].map { $0.isFinite ? min(1, max(0, $0)) : 0 }
        let alpha = opacity.isFinite ? min(1, max(0, opacity)) : 1
        func contrast(on paper: [Double]) -> Double {
            let result = zip(ink, paper).map { $0 * alpha + $1 * (1 - alpha) }
            let a = luminance(result), b = luminance(paper)
            return (max(a, b) + 0.05) / (min(a, b) + 0.05)
        }
        return contrast(on: [0.14, 0.14, 0.15]) > contrast(on: [1, 1, 1])
    }
}
