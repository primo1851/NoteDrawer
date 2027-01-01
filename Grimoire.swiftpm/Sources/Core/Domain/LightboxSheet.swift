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
    }

    init(stored: String) {
        self = (try? JSONDecoder().decode(LightboxSettings.self, from: Data(stored.utf8))) ?? LightboxSettings()
    }

    var stored: String { (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? "" }

    var writtenHand: PracticeHand { content == .guides ? hand : .textura }
}

extension LightboxSettings {
    /// The most characters the Paste button takes: about 14 sheets on an upright 11-inch iPad.
    static let pasteLimit = 4000

    /// Text as the letters need it: without the unseen characters that copied text brings, such as
    /// soft hyphens, and with the joined letters and hyphens of a PDF as plain ones.
    static func plain(_ text: String) -> String {
        var result = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\u{FB00}"..."\u{FB06}": result.append(contentsOf: joined[Int(scalar.value - 0xFB00)].unicodeScalars)
            case "\u{2010}", "\u{2011}", "\u{2212}": result.append("-")
            default:
                let kind = scalar.properties.generalCategory
                if kind != .format, kind != .control || scalar.properties.isWhitespace { result.append(scalar) }
            }
        }
        return String(result)
    }

    private static let joined = ["ff", "fi", "fl", "ffi", "ffl", "ſt", "st"]

    /// What the Paste button puts in My words, and whether the text was longer than it takes. Nil
    /// when there is nothing to write, so the words already there stay.
    static func pasted(_ strings: [String]) -> (words: String, cut: Bool)? {
        let text = plain(strings.joined(separator: "\n")).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return (String(text.prefix(pasteLimit)), text.count > pasteLimit)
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

    private typealias Item = (letter: BroadLetter, strokes: Int, isStep: Bool)
    private typealias Row = [(item: Item, x: Double)]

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
        var rows: [Row] = []
        switch settings.content {
        case .guides:
            break
        case .drills:
            rows = TexturaLetters.drills.compactMap { filled($0, gap: 0.8) }
        case .letter:
            if let item = letters(settings.letter.prefix(1)).first {
                let steps = (1...item.strokes).map { [(item.letter, $0, true)] }
                if item.strokes > 1 { rows = Array(wrap(steps, space: 1.6).prefix(1)) }
                if let row = filled(item.letter, gap: 1) {
                    rows += Array(repeating: row, count: max(0, written.count - rows.count))
                }
            }
        case .alphabet:
            rows = wrap(letters(settings.set.characters).map { [$0] }, space: 1.2)
        case .words:
            for line in LightboxSettings.plain(settings.words).replacingOccurrences(of: "…", with: "...").split(whereSeparator: \.isNewline) {
                rows += wrap(line.split(whereSeparator: \.isWhitespace).map { letters($0) }, space: 1.4)
            }
        }
        self.missing = missing

        sheets = [blank]
        guard !written.isEmpty, !rows.isEmpty else { return }
        sheets = stride(from: 0, to: rows.count, by: written.count).map { start in
            var sheet = blank
            for (row, baseline) in zip(rows[start...], written) {
                var left = blank.textLeft
                if settings.centered, settings.content == .words, let last = row.last {
                    left += (room - last.x - box(last.item.letter).maxX) / 2 * nib
                }
                sheet.letters += row.map {
                    LightboxSheet.Placed(letter: $0.item.letter, x: left + $0.x * nib, baseline: baseline,
                                         strokes: $0.item.strokes, isStep: $0.item.isStep)
                }
            }
            return sheet
        }
    }
}
