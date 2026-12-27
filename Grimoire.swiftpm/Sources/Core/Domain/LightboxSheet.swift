import Foundation

// The Lightbox: calligraphy models under a sheet of paper laid on the iPad. The rest of the app
// measures printed pages, 72 points to the inch; here a millimetre is a millimetre of glass.

enum ScreenScale {
    /// The iPad mini packs 326 pixels into an inch; every other iPad that runs iOS 17 has 264.
    private static let minis: Set<String> = ["iPad11,1", "iPad11,2", "iPad14,1", "iPad14,2", "iPad16,1", "iPad16,2"]
    /// How far the owner's check with a card may move the size.
    static let corrections = 0.8...1.25

    /// Screen points in a millimetre. `nativeScale` is the display's pixels per point, which More
    /// Space and Larger Text change.
    static func pointsPerMillimetre(model: String, nativeScale: Double) -> Double {
        let scale = nativeScale.isFinite && nativeScale > 0 ? nativeScale : 2
        return (minis.contains(model) ? 326 : 264) / scale / 25.4
    }

    /// The size after the owner's check; 0 is no check yet.
    static func corrected(_ pointsPerMillimetre: Double, by factor: Double) -> Double {
        guard factor.isFinite, factor > 0 else { return pointsPerMillimetre }
        return pointsPerMillimetre * min(corrections.upperBound, max(corrections.lowerBound, factor))
    }
}

extension PracticeHand: Codable {}

/// What the Lightbox shows and how, as the owner left it.
struct LightboxSettings: Codable, Equatable {
    enum Content: String, Codable, CaseIterable {
        case guides = "Guide lines", drills = "Basic strokes", letter = "One letter"
        case alphabet = "Alphabet", words = "My words"
    }
    enum LetterSet: String, Codable, CaseIterable {
        case small = "Small letters", capitals = "Capitals", numerals = "Numbers and marks", accented = "Accents"
        var characters: String {
            switch self {
            case .small: return TexturaLetters.small
            case .capitals: return TexturaLetters.capitals
            case .numerals: return TexturaLetters.numerals
            case .accented: return TexturaLetters.accented
            }
        }
    }
    enum Look: String, Codable, CaseIterable { case dark = "Dark", light = "Light", outline = "Outline" }

    static let storageKey = "grimoire.lightbox.settings"
    /// The factor from the card check, kept apart so that resetting one keeps the other.
    static let correctionKey = "grimoire.lightbox.screenCorrection"
    /// Whether iPadOS kept the screen from turning the last time the paper mode was open.
    static let heldStillKey = "grimoire.lightbox.heldStill"
    /// The one pen of this first version: Pilot Parallel, 1.5 mm.
    static let penMillimetres = 1.5

    var content = Content.words
    /// The hand whose lines are ruled when they are shown alone. Letters are drawn in Textura.
    var hand = PracticeHand.textura
    var letter = "a"
    var set = LetterSet.small
    var words = "Textura quadrata"
    var look = Look.dark
    /// Numbers and arrows on the letters.
    var strokeOrder = false
    /// An empty ruled line under each written one.
    var blankLines = false
    var centered = false
    /// The alphabet or the words again below themselves, as many times as they fit.
    var repeats = true
    /// Each copy lighter than the one above it, and the last one guide lines alone.
    var fades = false

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        // One value from another build, or damaged, does not cost the others.
        func read<T: Decodable>(_ key: CodingKeys, _ usual: T) -> T { (try? values.decode(T.self, forKey: key)) ?? usual }
        content = read(.content, content)
        hand = read(.hand, hand)
        letter = read(.letter, letter)
        set = read(.set, set)
        words = read(.words, words)
        look = read(.look, look)
        strokeOrder = read(.strokeOrder, strokeOrder)
        blankLines = read(.blankLines, blankLines)
        centered = read(.centered, centered)
        repeats = read(.repeats, repeats)
        fades = read(.fades, fades)
    }

    init(stored: String) {
        self = (try? JSONDecoder().decode(LightboxSettings.self, from: Data(stored.utf8))) ?? LightboxSettings()
    }

    var stored: String { (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? "" }

    var writtenHand: PracticeHand { content == .guides ? hand : .textura }
}

/// How light the model's ink is, from 0, black, to 1, white.
enum SheetInk {
    static let dark = 0.07, light = 0.72
    /// The faintest gray meant to show through paper.
    static let faintest = 0.85

    /// The ink of a copy: 0 is the look as chosen, 1 the faintest. An outline fades its line.
    static func white(_ look: LightboxSettings.Look, fade: Double) -> Double {
        let start = look == .light ? light : dark
        return start + (faintest - start) * fade
    }
}

/// One screenful: the ruling and the letters standing on it, in points from the top left.
struct LightboxSheet: Equatable {
    struct Placed: Equatable {
        var letter: BroadLetter
        /// Where the letter's origin goes.
        var x: Double
        var baseline: Double
        /// How many of its strokes are drawn.
        var strokes: Int
        /// Part of a letter being built up: its last stroke stands out from the ones before it.
        var isStep = false
        /// How far its copy has faded, for `SheetInk`.
        var fade = 0.0
    }

    var width: Double
    var height: Double
    var ruling: CalligraphyRuling
    var letters: [Placed] = []

    /// The pen's width in points.
    var nib: Double { ruling.nibWidth }
    /// Where writing starts, clear of the ladder of nib widths beside each line.
    var textLeft: Double { ruling.margin + 3 * nib }
}

/// Settings turned into sheets, as many as the text needs.
struct LightboxLayout: Equatable {
    /// At least one, even when there is nothing to write on it.
    private(set) var sheets: [LightboxSheet]
    /// Characters that have no letter, in the order they were typed, each once.
    private(set) var missing: [Character] = []
    /// How many times the letter or the text is on the sheet, counting a last copy faded to nothing.
    private(set) var copies = 1
    /// Repeat is on and the text fits only once.
    private(set) var cannotRepeat = false

    /// How far each copy fades, in even steps. Nil is guide lines alone; a copy on its own stays as
    /// it is, or there would be nothing to trace.
    static func fades(copies: Int) -> [Double?] {
        guard copies > 1 else { return [0] }
        let lettered = (0..<(copies - 1)).map { Double($0) / Double(max(1, copies - 2)) }
        return lettered + [nil]
    }

    /// The sheet `step` further on from the one shown, or nil past the first or the last. A sheet that
    /// a shorter text or another window left behind counts as the last.
    func sheet(_ shown: Int, turnedBy step: Int) -> Int? {
        let next = min(max(0, shown), sheets.count - 1) + step
        return sheets.indices.contains(next) ? next : nil
    }

    private typealias Item = (letter: BroadLetter, strokes: Int, isStep: Bool)
    private typealias Row = [(item: Item, x: Double)]
    private typealias Line = (row: Row, fade: Double)

    init(_ settings: LightboxSettings, width: Double, height: Double, pointsPerMillimetre: Double) {
        let width = width.isFinite ? max(0, width) : 0, height = height.isFinite ? max(0, height) : 0
        var ruling = settings.writtenHand.applying(to: CalligraphyRuling())
        ruling.nibWidth = LightboxSettings.penMillimetres * pointsPerMillimetre
        ruling.margin = min(72, 10 * pointsPerMillimetre, width / 8, height / 8)
        ruling.ladder = true
        let blank = LightboxSheet(width: width, height: height, ruling: ruling)
        let nib = ruling.nibWidth, room = (width - ruling.margin - blank.textLeft) / nib

        var bounds: [String: LetterBounds] = [:]
        func box(_ letter: BroadLetter) -> LetterBounds {
            if let known = bounds[letter.name] { return known }
            let found = letter.bounds
            bounds[letter.name] = found
            return found
        }
        var missing: [Character] = []
        func letters(_ text: some StringProtocol) -> [Item] {
            text.compactMap { character in
                if let letter = TexturaLetters.letter(character) { return (letter, letter.strokes.count, false) }
                if !character.isWhitespace, !missing.contains(character) { missing.append(character) }
                return nil
            }
        }
        // Stroke numbers stand beside the letters, so they need a little more room between them.
        let loose = settings.strokeOrder ? 0.9 : 0

        /// Sets words on lines no wider than the sheet. A word that is wider is broken.
        func wrap(_ words: [[Item]], space: Double) -> [Row] {
            var rows: [Row] = [], row: Row = []
            func place(_ word: [Item], after row: Row, gap: Double) -> Row? {
                var next = row
                for (i, item) in word.enumerated() {
                    let x: Double
                    if let last = next.last { x = last.x + last.item.letter.advance + loose + (i == 0 ? gap : 0) }
                    else { x = -box(item.letter).minX }
                    guard x + box(item.letter).maxX <= room else { return nil }
                    next.append((item, x))
                }
                return next
            }
            for word in words where !word.isEmpty {
                if let next = place(word, after: row, gap: space) { row = next; continue }
                if !row.isEmpty { rows.append(row); row = [] }
                if let next = place(word, after: [], gap: 0) { row = next; continue }
                for item in word {
                    if let next = place([item], after: row, gap: 0) { row = next; continue }
                    if !row.isEmpty { rows.append(row) }
                    // On a sheet too narrow for a single letter there is nothing to draw.
                    row = place([item], after: [], gap: 0) ?? []
                }
            }
            if !row.isEmpty { rows.append(row) }
            return rows
        }
        /// One letter repeated to the end of a line.
        func filled(_ letter: BroadLetter, gap: Double) -> Row? {
            guard room.isFinite, room > 0 else { return nil }
            let most = Int(room / max(0.5, letter.advance)) + 1
            return wrap(Array(repeating: [(letter, letter.strokes.count, false)], count: most), space: gap).first
        }

        let baselines = ruling.baselines(height: height)
        let written = settings.blankLines && baselines.count > 1 ? baselines.enumerated().filter { $0.offset % 2 == 0 }.map(\.element) : baselines
        /// The rows again and again, each copy as light as it should be.
        func copied(_ rows: [Row], times: Int) -> [Line] {
            let fades = settings.fades ? Self.fades(copies: times) : Array(repeating: 0, count: times)
            return fades.compactMap { $0 }.flatMap { fade in rows.map { ($0, fade) } }
        }
        var lines: [Line] = [], copies = 1, cannotRepeat = false
        /// Whole copies of a text, as many as fit when it repeats.
        func write(_ rows: [Row]) {
            if settings.repeats, !rows.isEmpty {
                copies = max(1, written.count / rows.count)
                cannotRepeat = copies == 1
            }
            lines = copied(rows, times: copies)
        }
        switch settings.content {
        case .guides:
            break
        case .drills:
            lines = TexturaLetters.drills.compactMap { filled($0, gap: 0.8) }.map { ($0, 0) }
        case .letter:
            if let item = letters(settings.letter.prefix(1)).first {
                let steps = (1...item.strokes).map { [(item.letter, $0, true)] }
                if item.strokes > 1 { lines = wrap(steps, space: 1.6).prefix(1).map { ($0, 0) } }
                let left = written.count - lines.count
                if left > 0, let row = filled(item.letter, gap: 1) {
                    copies = left
                    lines += copied([row], times: copies)
                }
            }
        case .alphabet:
            write(wrap(letters(settings.set.characters).map { [$0] }, space: 1.2))
        case .words:
            write(settings.words.replacingOccurrences(of: "…", with: "...").split(whereSeparator: \.isNewline).flatMap { line in
                wrap(line.split(whereSeparator: \.isWhitespace).map { letters($0) }, space: 1.4)
            })
        }
        self.missing = missing
        self.copies = copies
        self.cannotRepeat = cannotRepeat

        sheets = [blank]
        guard !written.isEmpty, !lines.isEmpty else { return }
        sheets = stride(from: 0, to: lines.count, by: written.count).map { start in
            var sheet = blank
            for ((row, fade), baseline) in zip(lines[start...], written) {
                var left = blank.textLeft
                if settings.centered, settings.content == .words, let last = row.last {
                    left += (room - last.x - box(last.item.letter).maxX) / 2 * nib
                }
                sheet.letters += row.map {
                    LightboxSheet.Placed(letter: $0.item.letter, x: left + $0.x * nib, baseline: baseline,
                                         strokes: $0.item.strokes, isStep: $0.item.isStep, fade: fade)
                }
            }
            return sheet
        }
    }
}
