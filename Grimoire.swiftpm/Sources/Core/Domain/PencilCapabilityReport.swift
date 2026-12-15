import Foundation

/// What a Pencil check session observed on this iPad (GRI-703). The UI feeds raw
/// samples in; this turns them into a checklist that reads the same on every device,
/// so hardware without a sensor is documented instead of reported as a failure.
struct PencilCapabilityReport: Equatable {
    enum Result: Equatable {
        case passed(String)
        case notSeen(String)
        case unsupported(String)

        var symbol: String {
            switch self {
            case .passed: "✓"
            case .notSeen: "–"
            case .unsupported: "n/a"
            }
        }
        var detail: String {
            switch self {
            case .passed(let text), .notSeen(let text), .unsupported(let text): text
            }
        }
    }

    struct Item: Equatable, Identifiable {
        var id: String { name }
        var name: String
        var result: Result
        var line: String { "\(result.symbol) \(name): \(result.detail)" }
    }

    // Pencil contact
    private(set) var pencilStrokes = 0
    private(set) var pencilSamples = 0
    private(set) var minimumPressure = 1.0
    private(set) var maximumPressure = 0.0
    private(set) var minimumAltitude = Double.pi / 2
    private(set) var maximumAltitude = 0.0
    private(set) var azimuths = Set<Int>()   // quadrants 0...3
    private(set) var minimumRoll: Double?
    private(set) var maximumRoll: Double?
    private(set) var predictedSamples = 0
    private(set) var largestPredictionGap = 0.0
    // Hover, gestures and touch arbitration
    private(set) var hoverSamples = 0
    private(set) var hoverHeights = Set<Int>() // tenths of the hover range
    private(set) var doubleTaps = 0
    private(set) var squeezes = 0
    private(set) var fingerTouches = 0
    private(set) var fingerInk = 0

    /// Set from the device: whether this iPad's OS offers roll and squeeze at all.
    var rollAvailable = true
    var squeezeAvailable = true

    mutating func beginPencilStroke() { pencilStrokes += 1 }

    /// `pressure` 0...1 (force / maximum possible force); angles in radians.
    mutating func pencilSample(pressure: Double, altitude: Double, azimuth: Double, roll: Double?) {
        guard pressure.isFinite, altitude.isFinite, azimuth.isFinite else { return }
        pencilSamples += 1
        let clamped = max(0, min(1, pressure))
        minimumPressure = min(minimumPressure, clamped)
        maximumPressure = max(maximumPressure, clamped)
        minimumAltitude = min(minimumAltitude, altitude)
        maximumAltitude = max(maximumAltitude, altitude)
        let turn = (azimuth.truncatingRemainder(dividingBy: 2 * .pi) + 2 * .pi).truncatingRemainder(dividingBy: 2 * .pi)
        azimuths.insert(min(3, Int(turn / (.pi / 2))))
        if let roll, roll.isFinite {
            minimumRoll = min(minimumRoll ?? roll, roll)
            maximumRoll = max(maximumRoll ?? roll, roll)
        }
    }

    /// Distance in points between a predicted point and the real point that followed it.
    mutating func prediction(gap: Double) {
        guard gap.isFinite else { return }
        predictedSamples += 1
        largestPredictionGap = max(largestPredictionGap, gap)
    }

    /// `height` 0...1 of the hover range (zOffset).
    mutating func hover(height: Double) {
        guard height.isFinite else { return }
        hoverSamples += 1
        hoverHeights.insert(min(9, max(0, Int(height * 10))))
    }

    mutating func doubleTap() { doubleTaps += 1 }
    mutating func squeeze() { squeezes += 1 }
    mutating func fingerTouch(leftInk: Bool) {
        fingerTouches += 1
        if leftInk { fingerInk += 1 }
    }

    // Thresholds: enough variation that the sensor clearly responds, not just noise.
    static let pressureSpread = 0.4
    static let tiltSpread = 0.35 // about 20°
    static let rollSpread = 0.5  // about 30°

    var items: [Item] {
        [contactItem, pressureItem, tiltItem, rollItem, predictionItem, hoverItem, doubleTapItem, squeezeItem, fingerItem]
    }

    private var contactItem: Item {
        if pencilSamples > 0 {
            return Item(name: "Pencil contact", result: .passed("\(pencilStrokes) strokes, \(pencilSamples) samples"))
        }
        return Item(name: "Pencil contact", result: .notSeen("draw on the pad with the Pencil"))
    }

    private var pressureItem: Item {
        let name = "Pressure"
        if pencilSamples == 0 { return Item(name: name, result: .notSeen("no Pencil strokes yet")) }
        let range = Self.percent(minimumPressure) + "–" + Self.percent(maximumPressure)
        if maximumPressure - minimumPressure >= Self.pressureSpread {
            return Item(name: name, result: .passed(range + " of full force"))
        }
        return Item(name: name, result: .notSeen("only " + range + "; press lightly, then firmly"))
    }

    private var tiltItem: Item {
        let name = "Tilt"
        if pencilSamples == 0 { return Item(name: name, result: .notSeen("no Pencil strokes yet")) }
        let range = Self.degrees(minimumAltitude) + "–" + Self.degrees(maximumAltitude)
        if maximumAltitude - minimumAltitude >= Self.tiltSpread {
            return Item(name: name, result: .passed(range + " from the screen, \(azimuths.count) of 4 directions"))
        }
        return Item(name: name, result: .notSeen("only " + range + "; draw with the Pencil upright, then on its side"))
    }

    private var rollItem: Item {
        let name = "Barrel roll"
        if !rollAvailable { return Item(name: name, result: .unsupported("needs iPadOS 17.5 and Apple Pencil Pro")) }
        guard let low = minimumRoll, let high = maximumRoll else {
            return Item(name: name, result: .notSeen("no roll reported; only Apple Pencil Pro reports it"))
        }
        if high - low >= Self.rollSpread {
            return Item(name: name, result: .passed(Self.degrees(high - low) + " of rotation"))
        }
        return Item(name: name, result: .notSeen("turn the Pencil in your fingers while drawing"))
    }

    private var predictionItem: Item {
        let name = "Predicted ink"
        if predictedSamples == 0 { return Item(name: name, result: .notSeen("draw a quick stroke")) }
        let detail = "\(predictedSamples) predictions, largest gap " + Self.points(largestPredictionGap)
        return Item(name: name, result: .passed(detail))
    }

    private var hoverItem: Item {
        let name = "Hover"
        if hoverSamples == 0 {
            return Item(name: name, result: .notSeen("hold the tip just above the screen; needs Apple Pencil Pro or 2nd generation on an M2 or later iPad"))
        }
        if hoverHeights.count >= 3 {
            return Item(name: name, result: .passed("\(hoverSamples) samples across \(hoverHeights.count) heights"))
        }
        return Item(name: name, result: .notSeen("raise and lower the tip slowly above the screen"))
    }

    private var doubleTapItem: Item {
        if doubleTaps > 0 { return Item(name: "Double-tap", result: .passed("\(doubleTaps) taps")) }
        return Item(name: "Double-tap", result: .notSeen("double-tap the side of the Pencil; 2nd generation and Pro only"))
    }

    private var squeezeItem: Item {
        let name = "Squeeze"
        if !squeezeAvailable { return Item(name: name, result: .unsupported("needs iPadOS 17.5 and Apple Pencil Pro")) }
        if squeezes > 0 { return Item(name: name, result: .passed("\(squeezes) squeezes")) }
        return Item(name: name, result: .notSeen("squeeze the Pencil; Apple Pencil Pro only"))
    }

    private var fingerItem: Item {
        let name = "Finger leaves no ink"
        if fingerTouches == 0 { return Item(name: name, result: .notSeen("touch the pad with a finger")) }
        if fingerInk == 0 { return Item(name: name, result: .passed("\(fingerTouches) finger touches, no ink")) }
        return Item(name: name, result: .notSeen("\(fingerInk) of \(fingerTouches) finger touches left ink"))
    }

    var text: String { items.map(\.line).joined(separator: "\n") }

    private static let posix = Locale(identifier: "en_US_POSIX")
    static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }
    static func degrees(_ radians: Double) -> String { "\(Int((radians * 180 / .pi).rounded()))°" }
    static func points(_ value: Double) -> String { String(format: "%.1f pt", locale: posix, value) }
}
