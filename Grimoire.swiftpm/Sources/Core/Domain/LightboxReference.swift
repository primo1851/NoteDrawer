import Foundation

// The Lightbox beside the paper instead of under it: a few letters, each finished and then built
// up one stroke at a time, as large as the screen allows.

extension LightboxSettings {
    /// The letters to look up, each once, in the order they first appear. Empty for guide lines.
    var referenceLetters: [BroadLetter] {
        let text: String
        switch content {
        case .guides: return []
        case .drills: return TexturaLetters.drills
        case .letter: text = String(letter.prefix(1))
        case .alphabet: text = set.characters
        case .words: text = Self.plain(words).replacingOccurrences(of: "…", with: ".")
        }
        var seen: Set<String> = []
        return text.compactMap(TexturaLetters.letter).filter { seen.insert($0.name).inserted }
    }
}

/// Letters measured once, then laid out in pages for any screen.
struct LightboxReference: Equatable {
    /// One letter and its steps, on lines of its own.
    struct Cell: Equatable {
        var letter: BroadLetter
        /// Where the cell stands on the page, in points.
        var left: Double, top: Double, width: Double, height: Double
        /// From here on, inside the cell.
        var baseline: Double
        /// The finished letter, then one figure for each stroke.
        var figures: [LightboxSheet.Placed]
        /// Where each step's number goes, in nib widths from the letter's origin, y up.
        var numbers: [LassoPoint]
        /// Between the finished letter and its steps.
        var divider: Double
    }

    struct Page: Equatable {
        /// The pen's width in points.
        var nib: Double
        var cells: [Cell] = []
    }

    /// In points. The smallest still reads at arm's length: small letters 17 mm tall.
    static let smallestNib = 18.0, largestNib = 72.0
    private static let gutter = 24.0, mostColumns = 4

    /// A letter's room in nib widths, with the numbers beside its strokes.
    private struct Measure: Equatable {
        var letter: BroadLetter
        /// The finished letter's ink, then what any one step can take.
        var ink: LetterBounds, step: LetterBounds
        var numbers: [LassoPoint]
        /// Around the cell, on each side of the divider, and between steps.
        static let edge = 0.4, aside = 0.9, between = 0.8

        init(_ letter: BroadLetter) {
            self.letter = letter
            ink = letter.bounds
            numbers = letter.clearNumberSpots
            step = ink
            let half = BroadLetter.numberSize / 2
            for spot in numbers {
                step.minX = min(step.minX, spot.x - half); step.maxX = max(step.maxX, spot.x + half)
                step.minY = min(step.minY, spot.y - half); step.maxY = max(step.maxY, spot.y + half)
            }
        }

        var divider: Double { Self.edge + ink.maxX - ink.minX + Self.aside }
        var stepPitch: Double { step.maxX - step.minX + Self.between }
        var width: Double { divider + Self.aside + Double(letter.strokes.count) * stepPitch - Self.between + Self.edge }

        /// Where each figure's origin goes, from the cell's left edge.
        var origins: [Double] {
            [Self.edge - ink.minX] + letter.strokes.indices.map { divider + Self.aside + Double($0) * stepPitch - step.minX }
        }
    }

    private let measures: [Measure]
    /// The highest and lowest any letter reaches, so every row is the same.
    private let high: Double, low: Double

    init(_ letters: [BroadLetter]) {
        measures = letters.map(Measure.init)
        high = (measures.map(\.step.maxY).max() ?? 0) + 0.5
        low = (measures.map(\.step.minY).min() ?? 0) - 0.5
    }

    /// At least one page, even when there is nothing to show or no room for it. `captionHeight` is
    /// the room over each letter for its name, in points.
    func pages(width: Double, height: Double, captionHeight: Double = 0) -> [Page] {
        func rowHeight(_ nib: Double) -> Double { captionHeight + (high - low) * nib }
        func page(_ rows: [[Int]], of room: Int, nib: Double, columns: Int, centered: Bool) -> Page {
            self.page(rows, of: room, nib: nib, columns: columns, width: width, height: height, captionHeight: captionHeight, centered: centered)
        }
        let width = width.isFinite ? max(0, width) : 0, height = height.isFinite ? max(0, height) : 0
        guard let widest = measures.map(\.width).max() else { return [Page(nib: 0)] }
        // As large as lets every letter fit on one page.
        for nib in stride(from: Self.largestNib, through: Self.smallestNib, by: -1) {
            for columns in 1...Self.mostColumns {
                if let rows = rows(nib: nib, columns: columns, width: width), Double(rows.count) * rowHeight(nib) <= height {
                    return [page(rows, of: rows.count, nib: nib, columns: columns, centered: true)]
                }
            }
        }
        // Too many for one: the smallest size, or what the window has room for.
        let nib = min(Self.smallestNib, width / widest, (height - captionHeight) / (high - low))
        guard nib > 0 else { return [Page(nib: 0)] }
        let held = max(1, Int(height / rowHeight(nib) + 1e-9))
        var best: (columns: Int, rows: [[Int]])?
        for columns in 1...Self.mostColumns {
            guard let rows = rows(nib: nib, columns: columns, width: width) else { continue }
            func pages(_ count: Int) -> Int { (count + held - 1) / held }
            if best.map({ pages(rows.count) < pages($0.rows.count) }) ?? true { best = (columns, rows) }
        }
        guard let best else { return [Page(nib: 0)] }
        return stride(from: 0, to: best.rows.count, by: held).map { start in
            page(Array(best.rows[start..<min(start + held, best.rows.count)]), of: held, nib: nib, columns: best.columns, centered: false)
        }
    }

    private func columnWidth(_ columns: Int, in width: Double) -> Double {
        (width - Double(columns - 1) * Self.gutter) / Double(columns)
    }

    /// How many columns a letter takes.
    private func span(_ measure: Measure, nib: Double, column: Double) -> Int {
        max(1, Int(((measure.width * nib + Self.gutter) / (column + Self.gutter) - 1e-9).rounded(.up)))
    }

    /// The letters, by number, in rows of equal columns; nil when one is wider than the page.
    private func rows(nib: Double, columns: Int, width: Double) -> [[Int]]? {
        let column = columnWidth(columns, in: width)
        guard column > 0 else { return nil }
        var rows: [[Int]] = [], taken = columns
        for (i, measure) in measures.enumerated() {
            let span = span(measure, nib: nib, column: column)
            guard span <= columns else { return nil }
            if taken + span > columns { rows.append([]); taken = 0 }
            rows[rows.count - 1].append(i)
            taken += span
        }
        return rows
    }

    /// `room` is how many rows share the height.
    private func page(_ rows: [[Int]], of room: Int, nib: Double, columns: Int, width: Double, height: Double,
                      captionHeight: Double, centered: Bool) -> Page {
        let tall = captionHeight + (high - low) * nib, column = columnWidth(columns, in: width)
        let pitch = max(tall, min(height / Double(room), tall * 1.3))
        let first = centered ? (height - Double(rows.count) * pitch) / 2 : 0
        var page = Page(nib: nib)
        for (r, row) in rows.enumerated() {
            var taken = 0
            for i in row {
                let measure = measures[i], letter = measure.letter, span = span(measure, nib: nib, column: column)
                let baseline = captionHeight + high * nib
                let figures = zip(measure.origins, [letter.strokes.count] + Array(1...max(1, letter.strokes.count))).enumerated().map { n, figure in
                    LightboxSheet.Placed(letter: letter, x: figure.0 * nib, baseline: baseline, strokes: figure.1, isStep: n > 0)
                }
                page.cells.append(Cell(letter: letter, left: Double(taken) * (column + Self.gutter),
                                       top: first + Double(r) * pitch + (pitch - tall) / 2,
                                       width: Double(span) * (column + Self.gutter) - Self.gutter, height: tall,
                                       baseline: baseline, figures: figures, numbers: measure.numbers, divider: measure.divider * nib))
                taken += span
            }
        }
        return page
    }
}
