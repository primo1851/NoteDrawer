import Foundation

/// Ink scraped off with the scribe's knife (KAN-152). The stretch stays as a stroke of its own, too
/// faint to be writing. It can be written over, and the eraser removes it like any other ink.
extension VectorInkStroke {
    /// How much of its strength scraped ink keeps.
    static let traceStrength = 0.16
    var isTrace: Bool { scraped == true }

    /// These points of the stroke, as the knife leaves them.
    func trace(_ points: [VectorInkSample]) -> VectorInkStroke {
        guard !isTrace else { return self }
        var copy = self
        copy.samples = points
        copy.curveFit = false
        copy.handles = nil
        // A trace is flat: what made the ink darker in places is gone.
        copy.shade = nil
        for i in copy.samples.indices { copy.samples[i].flow = nil }
        if copy.rgba.count == 4 { copy.rgba[3] *= Self.traceStrength }
        copy.scraped = true
        return copy
    }

    /// The stroke after the knife: what is left of its ink and the traces between, in order.
    /// A piece too short to be writing is scraped with its neighbors, as the eraser removes it.
    func pieces(kept: [[VectorInkSample]], scraped: [(before: Int, points: [VectorInkSample])],
                isWriting: ([VectorInkSample]) -> Bool) -> [VectorInkStroke] {
        var parts: [(trace: Bool, points: [VectorInkSample])] = []
        func add(_ trace: Bool, _ points: [VectorInkSample]) {
            guard trace, let last = parts.last, last.trace else { parts.append((trace, points)); return }
            parts[parts.count - 1].points += points.dropFirst()
        }
        var next = 0
        for index in 0...kept.count {
            while next < scraped.count, scraped[next].before == index { add(true, scraped[next].points); next += 1 }
            if index < kept.count { add(!isWriting(kept[index]), kept[index]) }
        }
        // The first piece of ink keeps the stroke's name, for whatever links to it.
        let first = parts.firstIndex { !$0.trace } ?? 0
        return parts.enumerated().map { index, part in
            var piece = part.trace ? trace(part.points) : self
            if index != first { piece.id = UUID() }
            guard !part.trace else { return piece }
            piece.curveFit = false
            piece.handles = nil
            piece.samples = part.points
            return piece
        }
    }
}

extension VectorInkArtwork {
    /// Scrapes the ink under `path`, and returns the strokes that changed. Unlike the eraser it
    /// leaves the ink's trace. Traces already there stay as they are.
    mutating func scrape(path: [LassoPoint], radius: Double, whole: Bool = false) -> Set<UUID> {
        var changed = erase(path: path, radius: radius, whole: whole, leavingTraces: true)
        guard !changed.isEmpty else { return [] }
        // A stroke is scraped a little at a time as the Pencil moves. Its pieces are joined again,
        // or each seam would show as a darker dot.
        var joined: [VectorInkStroke] = []
        joined.reserveCapacity(strokes.count)
        for stroke in strokes {
            guard let last = joined.last, last.isTrace, stroke.isTrace, last.brushProfile == stroke.brushProfile,
                  last.rgba == stroke.rgba, last.written == stroke.written,
                  let end = last.samples.last, let start = stroke.samples.first,
                  hypot(end.x - start.x, end.y - start.y) < 0.01, last.samples.count + stroke.samples.count < 200_000 else {
                joined.append(stroke)
                continue
            }
            changed.insert(last.id)
            changed.insert(stroke.id)
            joined[joined.count - 1].samples += stroke.samples.dropFirst()
        }
        strokes = joined
        return changed
    }

    /// A layer's ink without what was scraped off, for reading handwriting. Nil when nothing is left.
    static func readable(_ payload: Data) -> Data? {
        // Most pages were never scraped, and this is asked of every page: look before decoding.
        guard payload.range(of: Data("\"scraped\":true".utf8)) != nil,
              var ink = try? VectorInkArtwork.decode(payload) else { return payload }
        ink.strokes.removeAll(where: \.isTrace)
        return ink.strokes.isEmpty ? nil : (try? JSONEncoder().encode(ink)) ?? payload
    }
}
