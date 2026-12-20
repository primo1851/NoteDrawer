import Foundation

/// KAN-22: which strokes may become a selection, and when a press selects with one.
func circleSelectTest() {
    func circle(_ cx: Double, _ cy: Double, _ r: Double, turns: Double = 1, gap: Double = 0) -> [LassoPoint] {
        let n = 80
        return (0...n).map { i in
            let a = (Double(i) / Double(n)) * (turns * 2 * .pi - gap)
            return LassoPoint(x: cx + r * cos(a), y: cy + r * sin(a))
        }
    }
    let big = circle(300, 300, 60)
    precondition(CircleSelect.isLoop(big, pen: .fineliner), "a large closed loop")
    precondition(CircleSelect.isLoop(circle(300, 300, 60, turns: 1.1), pen: .fountain), "overshooting the start still closes")
    precondition(!CircleSelect.isLoop(circle(300, 300, 8), pen: .fineliner), "a written o")
    precondition(!CircleSelect.isLoop(circle(300, 300, 20), pen: .fineliner), "a large letter")
    precondition(!CircleSelect.isLoop(circle(300, 300, 60, gap: 1.2), pen: .fineliner), "an open arc")
    precondition(!CircleSelect.isLoop(big, pen: .parallel), "never with the broad nib")
    // A long thin loop, two lines tall but a whole line wide, still counts; a flat oval around one line does not.
    let wide = (0...80).map { i -> LassoPoint in let a = Double(i) / 80 * 2 * .pi; return LassoPoint(x: 300 + 200 * cos(a), y: 300 + 30 * sin(a)) }
    precondition(CircleSelect.isLoop(wide, pen: nil))
    let flat = wide.map { LassoPoint(x: $0.x, y: 300 + ($0.y - 300) * 0.5) }
    precondition(!CircleSelect.isLoop(flat, pen: nil))
    precondition(!CircleSelect.isLoop([LassoPoint(x: .nan, y: 0)] + big, pen: nil))

    guard let region = CircleSelect.region(big) else { preconditionFailure("no region") }
    precondition(region.points.count <= 512 && region.contains(LassoPoint(x: 300, y: 300)) && !region.contains(LassoPoint(x: 380, y: 300)))
    let candidate = CircleSelect.Candidate(strokeID: UUID(), region: region, lifted: 100)
    precondition(candidate.accepts(LassoPoint(x: 310, y: 290), at: 100.4), "a press inside, soon after")
    precondition(!candidate.accepts(LassoPoint(x: 310, y: 290), at: 101.6), "too long after lifting")
    precondition(!candidate.accepts(LassoPoint(x: 400, y: 290), at: 100.4), "outside the loop")
    precondition(!candidate.accepts(LassoPoint(x: 310, y: 290), at: 99), "before the loop")
    precondition(CircleSelect.resting(from: LassoPoint(x: 0, y: 0), to: LassoPoint(x: 3, y: 4)))
    precondition(!CircleSelect.resting(from: LassoPoint(x: 0, y: 0), to: LassoPoint(x: 6, y: 6)), "moving on is writing")
    // A long stroke thins out to the lasso's own limit.
    precondition((CircleSelect.region(circle(300, 300, 900, turns: 1)).map { $0.points.count } ?? 0) <= 512)
    print("circleSelectTest passed")
}
