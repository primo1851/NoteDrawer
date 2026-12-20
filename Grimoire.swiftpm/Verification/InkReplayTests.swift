import Foundation

/// KAN-51: a page's vector ink replays stroke by stroke, in the order and at the pace it was
/// written, with long pauses shortened. Other layers stay as they are.
func inkReplayTest() {
    func stroke(_ y: Double, start: Double, duration: Double, count: Int = 11) -> VectorInkStroke {
        let samples = (0..<count).map { i -> VectorInkSample in
            let f = Double(i) / Double(count - 1)
            return VectorInkSample(x: 10 + 100 * f, y: y, radius: 1, time: start + duration * f)
        }
        return VectorInkStroke(samples: samples, rgba: [0, 0, 0, 1])
    }
    func layer(_ strokes: [VectorInkStroke]) -> DomainLayer {
        var l = DomainLayer.vectorInk()
        l.payload = try! JSONEncoder().encode(VectorInkArtwork(strokes: strokes))
        return l
    }
    func ink(_ page: DomainPage) -> [[VectorInkStroke]] {
        page.layers.filter { $0.kind == .vectorInk }.map { try! VectorInkArtwork.decode($0.payload).strokes }
    }

    // Two layers written interleaved: A1, B1, A2. The second pause (30 s) is shortened.
    let a1 = stroke(10, start: 100, duration: 0.5), b1 = stroke(20, start: 100.7, duration: 0.3)
    let a2 = stroke(30, start: 131, duration: 0.4)
    var page = DomainPage()
    var text = DomainLayer(name: "Note", kind: .text); text.payload = Data("hello".utf8)
    page.layers = [layer([a1, a2]), text, layer([b1])]
    let replay = InkReplay(page: page)
    precondition(replay.entries.map(\.stroke) == [a1.id, b1.id, a2.id], "writing order across layers")
    precondition(abs(replay.entries[0].duration - 0.5) < 1e-9 && abs(replay.entries[1].start - 0.7) < 1e-9,
                 "real pace and real short pauses")
    precondition(abs(replay.entries[2].start - (1.0 + InkReplay.longestPause)) < 1e-9, "long pause shortened")
    precondition(abs(replay.duration - (1.4 + InkReplay.longestPause)) < 1e-9)

    // Before anything: no ink, other layers untouched.
    let empty = replay.page(at: 0)
    precondition(ink(empty).allSatisfy { $0.isEmpty } && empty.layers[1] == text)
    // Half way through the first stroke: a stroke that ends half way across.
    let half = ink(replay.page(at: 0.25))[0]
    precondition(half.count == 1 && half[0].id == a1.id)
    precondition(abs(half[0].samples.last!.x - 60) < 1e-6 && half[0].valid, "cut at the right point")
    // Between strokes: A1 whole, B1 not started.
    let pause = replay.page(at: 0.6)
    precondition(ink(pause)[0] == [a1] && ink(pause)[1].isEmpty)
    // The end: the page exactly as saved.
    precondition(replay.page(at: replay.duration) == page && replay.page(at: 999) == page, "ends as saved")

    // Strokes without times (imported or very old) replay in order at a steady pace.
    var untimed = a1; untimed.samples = untimed.samples.map { var s = $0; s.time = 0; return s }
    var plain = DomainPage(); plain.layers = [layer([untimed, untimed.withID(UUID())])]
    let steady = InkReplay(page: plain)
    precondition(steady.entries.count == 2 && steady.entries.allSatisfy { $0.duration >= InkReplay.shortestStroke })
    precondition(steady.entries[1].start > steady.entries[0].start + steady.entries[0].duration)
    let mid = try! VectorInkArtwork.decode(steady.page(at: steady.entries[0].duration / 2).layers[0].payload)
    precondition(mid.strokes.count == 1 && abs(mid.strokes[0].samples.last!.x - 60) < 1e-6)

    // A page without vector ink has nothing to replay.
    precondition(InkReplay(page: DomainPage()).entries.isEmpty)
    // Hidden layers are not replayed and stay as saved.
    var hidden = page; hidden.layers[2].visible = false
    precondition(InkReplay(page: hidden).entries.count == 2)
    print("PASS: ink replays in writing order and pace, cuts strokes cleanly and ends as saved")
}

private extension VectorInkStroke {
    func withID(_ id: UUID) -> Self { var copy = self; copy.id = id; return copy }
}
