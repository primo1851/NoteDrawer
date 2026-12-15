import Foundation

// Hover previews and air gestures (E7): what the Pencil does above the page without touching it.

/// Hovering still over one spot for a moment asks for a preview of what is under the tip.
struct HoverDwell {
    /// Seconds the tip stays within `still` points before a preview.
    static let delay = 0.35
    static let still = 6.0
    /// Moving this far from where the preview was asked for dismisses it.
    static let leave = 18.0
    enum Change: Equatable { case none, show(x: Double, y: Double), hide }
    private var anchor: (x: Double, y: Double, time: Double)?
    private(set) var showing: (x: Double, y: Double)?

    mutating func update(x: Double, y: Double, time: Double) -> Change {
        guard x.isFinite, y.isFinite, time.isFinite else { return .none }
        if let shown = showing {
            guard hypot(x - shown.x, y - shown.y) > Self.leave else { return .none }
            showing = nil
            anchor = (x, y, time)
            return .hide
        }
        if let a = anchor, hypot(x - a.x, y - a.y) <= Self.still {
            if time - a.time >= Self.delay { showing = (a.x, a.y); return .show(x: a.x, y: a.y) }
            return .none
        }
        anchor = (x, y, time)
        return .none
    }

    /// Hover ended or the Pencil touched down.
    mutating func end() -> Change {
        anchor = nil
        guard showing != nil else { return .none }
        showing = nil
        return .hide
    }
}

enum AirGesture: Equatable {
    /// 1 for the next page (a sweep to the left), -1 for the previous.
    case flick(Int)
    /// A small loop drawn in the air, centred here.
    case circle(x: Double, y: Double)
}

/// Gestures made with the Pencil held high over the page: a quick sideways sweep turns the page,
/// a small loop opens quick actions. Low hover, where writing moves between words and lines, is ignored.
struct AirGestureDetector {
    /// Fraction of iPadOS's hover range; writing moves happen well below this.
    static let minHeight = 0.5
    static let flickWindow = 0.25
    static var flickDistance: Double { PencilSensitivity.current.airSweepDistance }
    static let circleWindow = 0.9
    static let cooldown = 0.6
    private struct Sample { let x, y, time: Double }
    private var samples: [Sample] = []
    private var quietUntil = -Double.infinity

    mutating func update(x: Double, y: Double, height: Double, time: Double) -> AirGesture? {
        guard x.isFinite, y.isFinite, height.isFinite, time.isFinite else { return nil }
        guard height >= Self.minHeight else { samples.removeAll(); return nil }
        guard time >= quietUntil else { return nil }
        samples.append(Sample(x: x, y: y, time: time))
        samples.removeAll { time - $0.time > Self.circleWindow }
        if let first = samples.first(where: { time - $0.time <= Self.flickWindow }) {
            let dx = x - first.x, dy = y - first.y
            if abs(dx) >= Self.flickDistance && abs(dy) < abs(dx) * 0.5 { return fired(.flick(dx < 0 ? 1 : -1), at: time) }
        }
        if let loop = circle() { return fired(loop, at: time) }
        return nil
    }

    mutating func reset() { samples.removeAll() }

    private mutating func fired(_ gesture: AirGesture, at time: Double) -> AirGesture {
        samples.removeAll()
        quietUntil = time + Self.cooldown
        return gesture
    }

    /// Nearly a full turn, small, round enough and closed.
    private func circle() -> AirGesture? {
        guard samples.count >= 12 else { return nil }
        var turn = 0.0
        var heading: Double?
        for (a, b) in zip(samples, samples.dropFirst()) where hypot(b.x - a.x, b.y - a.y) > 0.5 {
            let h = atan2(b.y - a.y, b.x - a.x)
            if let previous = heading {
                var d = h - previous
                if d > .pi { d -= 2 * .pi }
                if d < -.pi { d += 2 * .pi }
                turn += d
            }
            heading = h
        }
        guard abs(turn) >= PencilSensitivity.current.loopTurn else { return nil }
        let xs = samples.map(\.x), ys = samples.map(\.y)
        let w = xs.max()! - xs.min()!, h = ys.max()! - ys.min()!
        guard (20...160).contains(w), (20...160).contains(h), w / h > 0.5, w / h < 2 else { return nil }
        let start = samples[0], end = samples[samples.count - 1]
        guard hypot(end.x - start.x, end.y - start.y) <= 0.5 * max(w, h) else { return nil }
        return .circle(x: (xs.max()! + xs.min()!) / 2, y: (ys.max()! + ys.min()!) / 2)
    }
}

/// Which line of an index page's text a point falls on, counted among its page lines.
enum IndexHover {
    /// Line heights follow the text box markup: `#` headings are larger, `###` a little larger.
    static func lineHeight(_ line: String, size: Double) -> Double {
        let scale = line.hasPrefix("# ") ? 1.6 : (line.hasPrefix("### ") ? 1.25 : 1)
        return size * scale * 1.45
    }

    /// The position among the `- ` page lines of the line at `y`, measured from the top of the text box.
    static func row(in text: String, size: Double, y: Double) -> Int? {
        guard size > 0, y >= 0, y.isFinite else { return nil }
        var top = 0.0
        var bullet = -1
        for line in text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            let isRow = line.hasPrefix("- ")
            if isRow { bullet += 1 }
            let height = lineHeight(line, size: size)
            if y < top + height { return isRow ? bullet : nil }
            top += height
        }
        return nil
    }

    /// The position among the `- ` page lines of the text's line number `line` (E10), for
    /// when the line under the tip is found by laying the text out, wrapped lines and all.
    static func row(in text: String, line: Int) -> Int? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.indices.contains(line), lines[line].hasPrefix("- ") else { return nil }
        return lines[..<line].filter { $0.hasPrefix("- ") }.count
    }

    /// How tall the text is, for knowing whether the tip is over it.
    static func height(of text: String, size: Double) -> Double {
        text.split(separator: "\n", omittingEmptySubsequences: false).reduce(0) { $0 + lineHeight(String($1), size: size) }
    }
}
