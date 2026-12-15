import Foundation

/// How readily the Pencil's gestures are recognised (E10), one setting each, from the Pencil
/// practice screen. 0 asks for a clear gesture, 1 takes a slight one; 0.5 is as tuned in tests.
struct PencilSensitivity: Codable, Equatable {
    static let storageKey = "grimoire.pencil.sensitivity"
    /// Squeeze, hold and roll: degrees of roll for one tick of the dial.
    var dial = 0.5
    /// Squeeze, hold and sweep sideways: how far the sweep goes.
    var sweep = 0.5
    /// A quick sideways sweep held high over the page.
    var airSweep = 0.5
    /// A small loop drawn in the air.
    var airLoop = 0.5
    /// Shortcut strokes and sigils drawn in command mode.
    var shapes = 0.5

    /// What the gestures read; the app sets it at launch and when the settings change.
    static var current = PencilSensitivity()

    private static func clamped(_ s: Double) -> Double { s.isFinite ? min(1, max(0, s)) : 0.5 }
    /// Twice the tested amount at 0, half of it at 1.
    private static func scale(_ s: Double) -> Double { pow(2, (0.5 - clamped(s)) * 2) }

    var dialStep: Double { Double.pi / 12 * Self.scale(dial) }
    var sweepDistance: Double { 90 * Self.scale(sweep) }
    var airSweepDistance: Double { 120 * Self.scale(airSweep) }
    /// How much of a full turn an air loop must make.
    var loopTurn: Double { (1.7 + (0.5 - Self.clamped(airLoop)) * 0.5) * .pi }
    /// The lowest match score that counts as a shape: 0.88 at 0, 0.68 at 1.
    var shapeThreshold: Double { 0.78 + (0.5 - Self.clamped(shapes)) * 0.2 }

    var encoded: String {
        (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    static func decode(_ stored: String) -> PencilSensitivity {
        (try? JSONDecoder().decode(PencilSensitivity.self, from: Data(stored.utf8))) ?? PencilSensitivity()
    }
}
