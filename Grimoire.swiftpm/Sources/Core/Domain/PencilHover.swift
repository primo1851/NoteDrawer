import Foundation

// Hover height and snap feel for Apple Pencil (E7).

/// Holding the Pencil flat over the page shows the writing guides for as long as it stays flat,
/// without changing the page. Altitude is the Pencil's angle above the screen, in radians.
struct FlatPencilGuides {
    /// About 24 degrees: flatter than anyone writes.
    static let flat = 0.42
    /// About 34 degrees: back to a writing angle. The gap keeps the guides from flickering.
    static let upright = 0.6
    /// Seconds the Pencil stays flat before the guides appear.
    static let hold = 0.25
    private(set) var shown = false
    private var flatSince: Double?

    /// Feeds a hover sample; returns whether the guides should show.
    mutating func update(altitude: Double, time: Double) -> Bool {
        guard altitude.isFinite, time.isFinite else { return shown }
        if shown {
            if altitude > Self.upright { shown = false; flatSince = nil }
        } else if altitude < Self.flat {
            if let since = flatSince { if time - since >= Self.hold { shown = true } } else { flatSince = time }
        } else {
            flatSince = nil
        }
        return shown
    }

    /// Hover ended or the Pencil touched the page.
    mutating func end() { shown = false; flatSince = nil }
}

/// The hover cursor sharpens as the Pencil comes down. Height is iPadOS's 0 (touching) to 1 (edge of hover).
enum HoverDepth {
    static func opacity(height: Double) -> Double {
        guard height.isFinite else { return 1 }
        return 1 - 0.6 * min(1, max(0, height))
    }
}

/// Decides when a guided stroke has moved onto a new snap position, for a haptic tick.
struct SnapTicker {
    private var last: [Int]?

    /// Snapped length (the end point, to the nearest half point) and direction (to the nearest degree).
    static func key(_ path: [LassoPoint], length: Bool, direction: Bool) -> [Int]? {
        guard length || direction, let first = path.first, let end = path.last, path.count >= 2,
              first.finite, end.finite else { return nil }
        var key: [Int] = []
        if length { key += [Int((end.x * 2).rounded()), Int((end.y * 2).rounded())] }
        if direction {
            let degrees = atan2(end.y - first.y, end.x - first.x) * 180 / .pi
            guard hypot(end.x - first.x, end.y - first.y) > 4 else { return nil }
            key.append(Int(degrees.rounded()))
        }
        return key
    }

    /// True when the key differs from the one before; the first key of a stroke does not tick.
    mutating func moved(to key: [Int]?) -> Bool {
        guard let key else { return false }
        defer { last = key }
        return last != nil && last != key
    }

    mutating func reset() { last = nil }
}
