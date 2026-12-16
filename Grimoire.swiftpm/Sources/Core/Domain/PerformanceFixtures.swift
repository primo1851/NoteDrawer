import Foundation

// Speed (E15): a repeatable book for timing the reader, and frame-time statistics for the
// smoothness check, which records how evenly the screen updates while you write and read.

enum BookBenchmarkFixture {
    static let chapters = 30
    static let blocksPerChapter = 240
    static let searchWord = "lantern"
    private static let words = ["moon", "salt", "candle", "ink", "thread", "river", "stone", "ash", "bell", "seed",
                                "night", "page", "circle", "silver", "root", "smoke", "wheel", "door", "hand", "star"]

    /// A book like a long novel with notes: about 30 chapters of 240 blocks, with headings,
    /// lists, a table, quotes, note numbers and links, from a fixed seed.
    static func book(seed: UInt64 = 1501, chapters count: Int = BookBenchmarkFixture.chapters, blocks perChapter: Int = BookBenchmarkFixture.blocksPerChapter) -> ReflowBook {
        var random = SeededRandom(seed: seed)
        func pick() -> String { words[Int(random.next() % UInt64(words.count))] }
        func sentence(_ count: Int) -> String {
            var text = (0..<count).map { _ in pick() }.joined(separator: " ")
            text = text.prefix(1).uppercased() + String(text.dropFirst())
            return text + "."
        }
        var made: [BookChapter] = []
        for c in 0..<max(1, count) {
            var blocks = [BookBlock(kind: .heading, level: 1, runs: [BookRun(text: "Chapter \(c + 1)")])]
            for b in 1..<max(2, perChapter) {
                switch b % 40 {
                case 10:
                    blocks.append(BookBlock(kind: .heading, level: 2, runs: [BookRun(text: "Section \(b / 40 + 1)")]))
                case 15, 16, 17:
                    blocks.append(BookBlock(kind: .listItem, level: 1, marker: "•", runs: [BookRun(text: sentence(8))]))
                case 25:
                    blocks.append(BookBlock(kind: .tableRow, header: true, runs: [BookRun(text: "Herb\tPlanet\tUse")]))
                case 26, 27:
                    blocks.append(BookBlock(kind: .tableRow, runs: [BookRun(text: "\(pick())\t\(pick())\t\(sentence(4))")]))
                case 33:
                    blocks.append(BookBlock(kind: .quote, runs: [BookRun(text: sentence(30), italic: true)]))
                default:
                    // A paragraph of 60 to 140 words; one in eight has a note number and one a link.
                    let count = 60 + Int(random.next() % 80)
                    var runs = [BookRun(text: sentence(count / 2) + " "), BookRun(text: "bright", italic: true),
                                BookRun(text: " " + sentence(count / 2))]
                    if b % 8 == 3 {
                        runs.append(BookRun(text: "\(b)", superscript: true, target: BookPosition(chapter: c, block: max(1, b - 1), offset: 0), noteRef: true))
                    }
                    if b % 8 == 5 {
                        runs.append(BookRun(text: " see the " + searchWord, target: BookPosition(chapter: max(0, c - 1), block: 1, offset: 0)))
                    }
                    blocks.append(BookBlock(kind: .paragraph, runs: runs))
                }
            }
            made.append(BookChapter(title: "Chapter \(c + 1)", blocks: blocks))
        }
        return ReflowBook(title: "Benchmark book", author: "Grimoire", source: .epub, chapters: made)
    }
}

/// How evenly frames came, from the time between screen updates.
struct FrameStats: Equatable {
    /// Milliseconds between consecutive frames.
    var intervals: [Double]
    /// The frame budget the screen asked for: 16.7 ms at 60 Hz, 8.3 ms at 120 Hz.
    var budget: Double

    var frames: Int { intervals.count }
    var seconds: Double { intervals.reduce(0, +) / 1_000 }
    var median: Double { BenchmarkMeasure.percentile(intervals, 0.5) }
    var p95: Double { BenchmarkMeasure.percentile(intervals, 0.95) }
    var p99: Double { BenchmarkMeasure.percentile(intervals, 0.99) }
    var worst: Double { intervals.max() ?? 0 }

    /// A frame that took longer than one and a half budgets showed the last picture again.
    var hitches: Int { intervals.filter { $0 > budget * 1.5 }.count }

    /// Time spent late, in milliseconds a second: under 5 feels smooth, over 10 is noticeable.
    var hitchRatio: Double {
        guard seconds > 0 else { return 0 }
        return intervals.reduce(0) { $0 + max(0, $1 - budget) } / seconds
    }

    /// Frames that should have shown but did not, counted in whole budgets.
    var dropped: Int {
        guard budget > 0 else { return 0 }
        return intervals.reduce(0) { $0 + max(0, Int(($1 / budget).rounded()) - 1) }
    }

    var report: [String] {
        guard !intervals.isEmpty else { return ["No frames were recorded."] }
        let f = BenchmarkMeasure.format
        let rate = budget > 0 ? Int((1_000 / budget).rounded()) : 0
        return [
            "\(frames) frames in \(String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), seconds)) s at \(rate) Hz (budget \(f(budget)))",
            "Frame time: median \(f(median)) · p95 \(f(p95)) · p99 \(f(p99)) · worst \(f(worst))",
            "Hitches: \(hitches) · dropped frames \(dropped) · late \(String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), hitchRatio)) ms a second",
        ]
    }
}
