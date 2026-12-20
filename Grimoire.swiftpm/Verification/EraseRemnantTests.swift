import Foundation

/// Erasing never leaves a sliver: a piece of a stroke too short to read as writing is removed
/// with the rest, instead of drawing as a lone nib print (a thin dash for the Parallel pen).
func eraseRemnantTest() {
    let pen = PenFeel.profile(.parallel, width: 6, angle: 40)
    func line(_ from: Double, _ to: Double) -> VectorInkStroke {
        let samples = stride(from: from, through: to, by: 1).map { VectorInkSample(x: $0, y: 0, radius: 3) }
        return VectorInkStroke(samples: samples, rgba: [0, 0, 0, 1], brushProfile: pen)
    }

    // The eraser reaches all but the first sample and a bit: the 1.3 pt left over goes too.
    var short = VectorInkArtwork()
    short.strokes = [line(0, 10)]
    let hit = short.erase(path: [LassoPoint(x: 6.5, y: 0)], radius: 2)
    precondition(hit.count == 1, "the stroke was hit")
    precondition(short.strokes.isEmpty, "no sliver left behind: \(short.strokes.map { $0.samples.count })")

    // A real piece of writing outside the eraser stays, split where the eraser crossed.
    var long = VectorInkArtwork()
    long.strokes = [line(0, 60)]
    _ = long.erase(path: [LassoPoint(x: 30, y: -10), LassoPoint(x: 30, y: 10)], radius: 2)
    precondition(long.strokes.count == 2, "two pieces remain")
    for piece in long.strokes {
        let xs = piece.samples.map(\.x)
        precondition((xs.max()! - xs.min()!) > 20, "each piece keeps its length")
    }

    // A dot written as one sample is still a dot when nothing touches it.
    var dot = VectorInkArtwork()
    dot.strokes = [VectorInkStroke(samples: [VectorInkSample(x: 100, y: 100, radius: 2)], rgba: [0, 0, 0, 1])]
    _ = dot.erase(path: [LassoPoint(x: 0, y: 0)], radius: 2)
    precondition(dot.strokes.count == 1)
    print("PASS: erasing leaves no slivers and keeps real pieces")
}
