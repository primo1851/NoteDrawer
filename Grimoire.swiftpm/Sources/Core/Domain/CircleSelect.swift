import Foundation

/// Circle and hold to select (KAN-22): with the pen, draw a closed loop, lift, then press and
/// hold the Pencil inside it. The loop becomes a lasso selection; lifting without the hold
/// leaves it as ink. The rules here keep a written letter from ever being taken for a loop.
enum CircleSelect {
    /// The loop's ends must meet within this many page points.
    static let closeDistance = 12.0
    /// About two lines of handwriting: a smaller loop is a letter, an "o" or a "0".
    static let minimumSize = 56.0
    /// How long the Pencil rests inside the loop before it selects.
    static let hold = 0.5
    /// How far the resting Pencil may drift and still count as holding.
    static let holdRadius = 6.0
    /// How long after lifting the loop a press can still turn it into a selection.
    static let window = 1.5
    /// UserDefaults key for Settings › Pencil › Circle and hold to select.
    static let settingKey = "grimoire.ink.circleSelect"

    static var enabled: Bool { UserDefaults.standard.object(forKey: settingKey) as? Bool ?? true }

    /// Whether a finished stroke can become a selection: drawn with a pen other than the
    /// broad nib, closed, and larger than two lines of writing both ways.
    static func isLoop(_ points: [LassoPoint], pen: PenKind?) -> Bool {
        guard pen != .parallel, points.count >= 8, let first = points.first, let last = points.last,
              points.allSatisfy(\.finite), let bounds = VectorBounds(points) else { return false }
        guard bounds.maxX - bounds.minX >= minimumSize, bounds.maxY - bounds.minY >= minimumSize else { return false }
        if hypot(first.x - last.x, first.y - last.y) <= closeDistance { return true }
        // Overshooting the start a little still closes the loop: the last stretch passes near it.
        return points.suffix(max(2, points.count / 6)).contains { hypot($0.x - first.x, $0.y - first.y) <= closeDistance }
    }

    /// The selection a loop makes, its ends joined.
    static func region(_ points: [LassoPoint]) -> LassoRegion? {
        var sparse: [LassoPoint] = []
        for p in points where sparse.last.map({ hypot(p.x - $0.x, p.y - $0.y) > 2 }) ?? true { sparse.append(p) }
        if sparse.count > 512 { let step = sparse.count / 512 + 1; sparse = sparse.enumerated().compactMap { $0.offset % step == 0 ? $0.element : nil } }
        return LassoRegion(sparse)
    }

    /// A loop waiting for the press that selects with it.
    struct Candidate: Equatable {
        let strokeID: UUID
        let region: LassoRegion
        let lifted: TimeInterval

        /// Whether a press at this place and time can select with the loop.
        func accepts(_ p: LassoPoint, at time: TimeInterval) -> Bool {
            time >= lifted && time - lifted <= CircleSelect.window && region.contains(p)
        }
    }

    /// Whether the Pencil has stayed put since it pressed: still within the resting circle.
    static func resting(from start: LassoPoint, to now: LassoPoint) -> Bool {
        hypot(now.x - start.x, now.y - start.y) <= holdRadius
    }
}
