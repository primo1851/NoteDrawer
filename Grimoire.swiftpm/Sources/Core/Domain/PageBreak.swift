import Foundation

/// Writing across page breaks in continuous scrolling (KAN-21). A stroke written past the foot
/// of a page carries on to the next page: it is cut where it leaves the page and where it
/// reaches the next one, and each part is kept on its own page, so export and erasing stay per
/// page. The part over the gap between pages is not ink on either.
enum PageBreak {
    struct Split: Equatable {
        /// What stays on this page: the stroke up to the foot, and any later return to it.
        var here: [VectorInkStroke]
        /// What lands on the next page, in its coordinates.
        var next: [VectorInkStroke]
    }

    /// Screen points between one page and the next in continuous scrolling: the page name
    /// under each page and the spacing around it. The layout uses these exact values.
    static let nameHeight = 16.0
    static let nameSpacing = 4.0
    static let pageSpacing = 16.0
    static var screenGap: Double { nameSpacing + nameHeight + pageSpacing }

    /// Cuts `stroke` at the foot of a page `height` points tall. `gap` is the space before the
    /// next page in this page's points; `scale` is the next page's points per point of this one
    /// (pages of another width are drawn at the same on-screen width). Nil when no part of the
    /// stroke reaches the next page: a stroke that only overshoots into the gap is left as it was.
    static func split(_ stroke: VectorInkStroke, height: Double, gap: Double, scale: Double = 1) -> Split? {
        let top = height + gap
        guard height > 0, gap >= 0, scale > 0, scale.isFinite,
              stroke.samples.contains(where: { $0.y > top }) else { return nil }
        func region(_ y: Double) -> Int { y <= height ? 0 : (y < top ? 1 : 2) }
        var runs: [(region: Int, samples: [VectorInkSample])] = []
        func add(_ sample: VectorInkSample, _ r: Int) {
            if runs.last?.region == r { runs[runs.count - 1].samples.append(sample) } else { runs.append((r, [sample])) }
        }
        let rotating = stroke.brushProfile?.nib?.followsRoll == true
        for (i, sample) in stroke.samples.enumerated() {
            let r = region(sample.y)
            if i > 0 {
                let previous = stroke.samples[i - 1]
                let from = region(previous.y)
                if from != r {
                    // Cut exactly on each edge the segment crosses, in the order it crosses them.
                    let edges = (from < r ? [height, top] : [top, height]).filter { edge in
                        min(previous.y, sample.y) <= edge && edge <= max(previous.y, sample.y)
                    }
                    for edge in edges where sample.y != previous.y {
                        let t = (edge - previous.y) / (sample.y - previous.y)
                        guard t > 0, t < 1 else { continue }
                        var cut = previous.interpolated(to: sample, t, rotating: rotating)
                        cut.y = edge
                        // The cut point closes the run it leaves and opens the one it enters.
                        let leaving = runs.last?.region ?? from
                        let entering = edge == height ? (from < r ? 1 : 0) : (from < r ? 2 : 1)
                        add(cut, leaving)
                        add(cut, entering)
                    }
                }
            }
            add(sample, r)
        }
        func piece(_ samples: [VectorInkSample], first: Bool) -> VectorInkStroke {
            var s = stroke
            if !first { s.id = UUID() }
            s.samples = samples
            s.handles = nil
            s.spreadStrokeID = nil
            return s
        }
        var here: [VectorInkStroke] = [], next: [VectorInkStroke] = []
        for run in runs {
            switch run.region {
            case 0: here.append(piece(run.samples, first: here.isEmpty))
            case 2:
                let moved = run.samples.map { sample -> VectorInkSample in
                    var s = sample
                    s.x *= scale; s.y = (s.y - top) * scale; s.radius = max(0.05, s.radius * scale)
                    return s
                }
                next.append(piece(moved, first: false))
            default: break
            }
        }
        return Split(here: here, next: next)
    }
}

extension PageBreak {
    /// `page` with `strokes` added to its top visible pen layer, or to `newLayer` on top when it
    /// has none that can take them (none at all, moved or scaled, linked or unreadable).
    static func receive(_ strokes: [VectorInkStroke], on page: DomainPage, newLayer: DomainLayer = .vectorInk()) -> DomainPage {
        guard !strokes.isEmpty else { return page }
        var page = page
        if let id = LayerTree.topVisible(page.layers, kind: .vectorInk),
           let layer = LayerTree.find(page.layers, id), layer.assetID == nil,
           (layer.transform ?? LayerTransform()) == LayerTransform(),
           var artwork = try? VectorInkArtwork.decode(layer.payload) {
            let taken = Set(artwork.strokes.map(\.id))
            artwork.strokes += strokes.filter { !taken.contains($0.id) }
            if let data = try? JSONEncoder().encode(artwork) {
                LayerTree.edit(&page.layers, id) { $0.payload = data }
                return page
            }
        }
        var layer = newLayer
        layer.kind = .vectorInk
        layer.payload = try? JSONEncoder().encode(VectorInkArtwork(strokes: strokes))
        page.layers.append(layer)
        return page
    }
}
