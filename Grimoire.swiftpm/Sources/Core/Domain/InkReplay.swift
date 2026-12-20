import Foundation

/// A page's vector ink played back stroke by stroke, in the order and at the pace it was
/// written (KAN-51). Each stroke keeps its own duration; pauses between strokes are kept when
/// short and shortened when long, so a page written over an evening replays in moments.
/// Other layers, and hidden ink, stay exactly as saved.
struct InkReplay: Equatable {
    struct Entry: Equatable {
        var layer: UUID
        var stroke: UUID
        /// Seconds from the start of the replay.
        var start: Double
        var duration: Double
        var end: Double { start + duration }
    }

    /// The longest pause between strokes, in seconds.
    static let longestPause = 0.6
    /// The pause used when the real one is unknown.
    static let usualPause = 0.15
    static let shortestStroke = 0.08
    static let longestStroke = 4.0
    /// Points per second for strokes saved without times.
    static let steadySpeed = 300.0

    let page: DomainPage
    let entries: [Entry]
    var duration: Double { entries.last?.end ?? 0 }

    init(page: DomainPage) {
        self.page = page
        var layers: [(id: UUID, strokes: [VectorInkStroke])] = []
        func collect(_ list: [DomainLayer]) {
            for l in list where l.visible {
                if l.kind == .vectorInk, let art = try? VectorInkArtwork.decode(l.payload), !art.strokes.isEmpty {
                    layers.append((l.id, art.strokes))
                }
                collect(l.children)
            }
        }
        collect(page.layers)

        // Merge the layers by when each stroke began, keeping every layer's own order.
        var heads = Array(repeating: 0, count: layers.count)
        var lastKey = Array(repeating: -Double.infinity, count: layers.count)
        var order: [(layer: UUID, stroke: VectorInkStroke)] = []
        while true {
            var best: (index: Int, key: Double)?
            for (i, l) in layers.enumerated() where heads[i] < l.strokes.count {
                let s = l.strokes[heads[i]]
                let key = Self.timed(s) ? s.samples[0].time : lastKey[i]
                if best == nil || key < best!.key { best = (i, key) }
            }
            guard let pick = best else { break }
            let s = layers[pick.index].strokes[heads[pick.index]]
            lastKey[pick.index] = pick.key
            heads[pick.index] += 1
            order.append((layers[pick.index].id, s))
        }

        var entries: [Entry] = []
        var previous: VectorInkStroke?
        for (layer, s) in order {
            var start = 0.0
            if let last = entries.last, let p = previous {
                var pause = Self.usualPause
                if Self.timed(p), Self.timed(s) {
                    let real = s.samples[0].time - p.samples[p.samples.count - 1].time
                    if real >= 0 { pause = min(real, Self.longestPause) }
                }
                start = last.end + pause
            }
            entries.append(Entry(layer: layer, stroke: s.id, start: start, duration: Self.duration(s)))
            previous = s
        }
        self.entries = entries
    }

    /// The page as it looked `time` seconds into the replay.
    func page(at time: Double) -> DomainPage {
        guard time < duration else { return page }
        var shown: [UUID: Double] = [:]
        for e in entries where time > e.start {
            shown[e.stroke] = time >= e.end ? 1 : (time - e.start) / e.duration
        }
        var copy = page
        for id in Set(entries.map(\.layer)) {
            LayerTree.edit(&copy.layers, id) { layer in
                guard let art = try? VectorInkArtwork.decode(layer.payload) else { return }
                let strokes = art.strokes.compactMap { s -> VectorInkStroke? in
                    guard let progress = shown[s.id] else { return nil }
                    return progress >= 1 ? s : Self.prefix(s, progress)
                }
                layer.payload = try? JSONEncoder().encode(VectorInkArtwork(strokes: strokes))
            }
        }
        return copy
    }

    static func timed(_ s: VectorInkStroke) -> Bool {
        guard let first = s.samples.first?.time, let last = s.samples.last?.time else { return false }
        return first > 0 && last > first && first.isFinite && last.isFinite
    }

    static func length(_ s: VectorInkStroke) -> Double {
        zip(s.samples, s.samples.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) }
    }

    static func duration(_ s: VectorInkStroke) -> Double {
        let raw = timed(s) ? s.samples[s.samples.count - 1].time - s.samples[0].time : length(s) / steadySpeed
        return min(longestStroke, max(shortestStroke, raw))
    }

    /// The stroke as far as the nib had gone, `progress` (0 to 1) of the way through it.
    static func prefix(_ s: VectorInkStroke, _ progress: Double) -> VectorInkStroke {
        let p = max(0, min(1, progress))
        guard s.samples.count > 1 else { return s }
        let rotating = s.brushProfile?.nib?.sweepVersion == 2
        // Position along the stroke for each sample: its time, or its distance travelled.
        var marks: [Double] = []
        if timed(s) {
            marks = s.samples.map(\.time)
        } else {
            var travelled = 0.0
            marks = [0]
            for (a, b) in zip(s.samples, s.samples.dropFirst()) {
                travelled += hypot(b.x - a.x, b.y - a.y)
                marks.append(travelled)
            }
        }
        let cutoff = marks[0] + p * (marks[marks.count - 1] - marks[0])
        var kept: [VectorInkSample] = [s.samples[0]]
        for i in 1..<s.samples.count {
            if marks[i] <= cutoff {
                kept.append(s.samples[i])
            } else {
                let span = marks[i] - marks[i - 1]
                let t = span > 0 ? (cutoff - marks[i - 1]) / span : 0
                if t > 0 { kept.append(s.samples[i - 1].interpolated(to: s.samples[i], t, rotating: rotating)) }
                break
            }
        }
        var copy = s
        copy.samples = kept
        copy.handles = nil
        return copy
    }
}
