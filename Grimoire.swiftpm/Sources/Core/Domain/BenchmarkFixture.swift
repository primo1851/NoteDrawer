import Foundation

/// Repeatable notebooks for the on-device benchmark baseline (GRI-1101).
/// The same size and seed always produce the same strokes, so runs on
/// different iPads and builds measure identical work.
enum BenchmarkFixture {
    /// Every tenth page is dense: many long strokes with wide pressure ramps.
    static let denseInterval = 10

    struct PageShape: Equatable {
        var rows: Int
        var samples: Int
    }
    static let typical = PageShape(rows: 12, samples: 120)
    static let dense = PageShape(rows: 36, samples: 380)

    static func shape(page index: Int) -> PageShape {
        index % denseInterval == denseInterval - 1 ? dense : typical
    }

    static func notebook(pages count: Int, seed: UInt64 = 1101) throws -> DomainDocument {
        precondition(count > 0)
        var random = SeededRandom(seed: seed)
        var document = DomainDocument()
        document.title = "Benchmark \(count) pages"
        document.pages = try (0..<count).map { index in
            var page = DomainPage()
            page.name = "Page \(index + 1)"
            page.layers = [try linework(shape(page: index), page: page, random: &random)]
            return page
        }
        document.selectedPageID = document.pages[0].id
        try document.validate()
        return document
    }

    /// Changes one stroke point on one page, as a small edit before an incremental save.
    static func edit(_ document: inout DomainDocument, page index: Int, run: Int) throws {
        var page = document.pages[index]
        var artwork = try VectorInkArtwork.decode(page.layers[0].payload)
        artwork.strokes[0].samples[0].x = 40 + Double(run % 20)
        page.layers[0].payload = try JSONEncoder().encode(artwork)
        document.pages[index] = page
        document.revision += 1
    }

    /// Strokes and samples in a fixture, from its shapes rather than by decoding.
    static func size(pages count: Int) -> (strokes: Int, samples: Int) {
        (0..<count).reduce((0, 0)) { total, index in
            let shape = shape(page: index)
            return (total.0 + shape.rows, total.1 + shape.rows * shape.samples)
        }
    }

    private static func linework(_ shape: PageShape, page: DomainPage,
                                 random: inout SeededRandom) throws -> DomainLayer {
        var ink = VectorInkArtwork()
        for row in 0..<shape.rows {
            let phase = random.unit() * 2 * .pi
            let amplitude = 4 + random.unit() * 8
            var samples: [VectorInkSample] = []
            samples.reserveCapacity(shape.samples)
            for index in 0..<shape.samples {
                let position = Double(index) / Double(shape.samples - 1)
                let x = (0.08 + position * 0.84) * page.width
                let wave = sin(position * 4 * .pi + phase) * amplitude
                let y = Double(row + 1) * page.height / Double(shape.rows + 1) + wave
                let pressure = 0.2 + 0.8 * position
                samples.append(VectorInkSample(x: x, y: y, radius: 0.35 + pressure * 3.5, pressure: pressure))
            }
            let color = row.isMultiple(of: 2) ? [0.12, 0.09, 0.18, 1] : [0.5, 0.18, 0.62, 0.72]
            ink.strokes.append(VectorInkStroke(samples: samples, rgba: color))
        }
        var layer = DomainLayer.vectorInk()
        layer.name = "Benchmark ink"
        layer.payload = try JSONEncoder().encode(ink)
        return layer
    }
}

/// SplitMix64: small, fast and identical on every platform.
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// A value in 0..<1.
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
}

/// Summary of repeated timings, in milliseconds.
struct BenchmarkMeasure: Equatable {
    var name: String
    var milliseconds: [Double]

    var median: Double { Self.percentile(milliseconds, 0.5) }
    var p95: Double { Self.percentile(milliseconds, 0.95) }
    var best: Double { milliseconds.min() ?? 0 }
    var worst: Double { milliseconds.max() ?? 0 }

    /// Nearest-rank percentile; 0 for no samples.
    static func percentile(_ values: [Double], _ fraction: Double) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        if fraction == 0.5 && sorted.count.isMultiple(of: 2) {
            return (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
        }
        let rank = Int((fraction * Double(sorted.count)).rounded(.up))
        return sorted[min(sorted.count, max(1, rank)) - 1]
    }

    var line: String {
        "\(name): median \(Self.format(median)) · p95 \(Self.format(p95)) · best \(Self.format(best)) · worst \(Self.format(worst)) · runs \(milliseconds.count)"
    }

    static func format(_ value: Double) -> String {
        if value >= 1_000 { return String(format: "%.2f s", locale: Locale(identifier: "en_US_POSIX"), value / 1_000) }
        return String(format: "%.1f ms", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}
