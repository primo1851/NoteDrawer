import Foundation

/// The Lightbox's letters: every character has strokes a Parallel pen can write, inside the ruling.
func lightboxLetterTest() {
    let all = TexturaLetters.small + TexturaLetters.capitals + TexturaLetters.numerals + TexturaLetters.accented
    for c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.,;:!?-'\"()áàâãçéêíóôõúüÁÀÂÃÇÉÊÍÓÔÕÚÜ&/«»+=*·•ſßæœäèëìîïñòöùûÿÄÈËÌÎÏÑÒÖÙÛŸ" {
        precondition(all.contains(c), "\(c) is not in a set")
    }
    precondition(Set(all).count == all.count, "a character is listed twice")
    for c in all {
        guard let letter = TexturaLetters.letter(c) else { fatalError("no letter for \(c)") }
        precondition(!letter.strokes.isEmpty && letter.advance > 0, "\(c)")
        for stroke in letter.strokes {
            precondition(stroke.points.count >= 2 && stroke.points.allSatisfy { $0.x.isFinite && $0.y.isFinite }, "\(c)")
        }
        // Every stroke has a number that can be told from the others.
        let spots = letter.numberSpots
        precondition(spots.count == letter.strokes.count, "\(c)")
        for (i, a) in spots.enumerated() {
            for b in spots[..<i] { precondition(hypot(a.x - b.x, a.y - b.y) >= 0.99, "\(c): stroke numbers overlap") }
        }
        let box = letter.bounds
        precondition(box.minY >= -2.35 && box.maxY <= 8.8, "\(c) leaves the ruling: \(box.minY)...\(box.maxY)")
        precondition(box.maxX - box.minX <= 7, "\(c) is too wide")
    }
    // Letters without an ascender or descender fill the space between the baseline and x-height.
    for c in "aceimnorsuvwxz" where c != "i" {
        let box = TexturaLetters.letter(c)!.bounds
        precondition(abs(box.minY) <= 0.35 && abs(box.maxY - 5) <= 0.35, "\(c): \(box.minY)...\(box.maxY)")
    }
    for c in "æœ" {
        let box = TexturaLetters.letter(c)!.bounds
        precondition(abs(box.minY) <= 0.35 && abs(box.maxY - 5) <= 0.35, "\(c): \(box.minY)...\(box.maxY)")
    }
    for c in "bdfhklſß" { precondition(TexturaLetters.letter(c)!.bounds.maxY > 6, "\(c) needs an ascender") }
    for c in "gjpqy" { precondition(TexturaLetters.letter(c)!.bounds.minY < -1, "\(c) needs a descender") }
    // The model is as wide as the pen: a downstroke at 40° covers cos 40° of the nib, plus the
    // thickness of its edge.
    var left = Double.infinity, right = -Double.infinity
    NibStroke(points: [LassoPoint(x: 0, y: 4), LassoPoint(x: 0, y: 1)]).polygons { polygon in
        for p in polygon { left = min(left, p.x); right = max(right, p.x) }
        var area = 0.0
        for (a, b) in zip(polygon, polygon.dropFirst() + [polygon[0]]) { area += a.x * b.y - b.x * a.y }
        precondition(area > 0, "polygons must all wind the same way, or their union has holes")
    }
    let edge = NibStroke.nibThickness * sin(40 * Double.pi / 180)
    precondition(abs((right - left) - (cos(40 * Double.pi / 180) + edge)) < 1e-9)
    // A line showing the way fits in the head, stem and foot of a minim, not in its hairlines.
    precondition(TexturaLetters.letter("m")!.strokes[0].wideRuns.count == 3)
    precondition(NibPath(0, 0).line(0.766, 0.643).stroke.wideRuns.isEmpty && NibPath(0, 4).line(0, 0).hairline.wideRuns.isEmpty)
    precondition(TexturaLetters.letter("l")!.strokes[0].arrow!.degrees < 0, "a downstroke's arrow points down")
    // The same letter however the accent was typed; nothing for what was never drawn.
    precondition(TexturaLetters.letter("\u{E9}") == TexturaLetters.letter("e\u{301}"))
    precondition(TexturaLetters.letter("€") == nil && TexturaLetters.letter("%") == nil && TexturaLetters.letter("🌙") == nil && TexturaLetters.letter(" ") == nil)
    // An accent adds strokes and keeps the letter and its spacing.
    let plain = TexturaLetters.letter("a")!, accented = TexturaLetters.letter("ã")!
    precondition(Array(accented.strokes.prefix(plain.strokes.count)) == plain.strokes && accented.advance == plain.advance)
    // The accent takes the place of the dot of i.
    for (c, strokes) in [("í", 2), ("ì", 2), ("î", 2), ("ï", 3)] {
        precondition(TexturaLetters.letter(Character(c))!.strokes.count == strokes, c)
    }
    precondition(TexturaLetters.drills.count >= 6 && Set(TexturaLetters.drills.map(\.name)).count == TexturaLetters.drills.count)
    print("PASS: lightbox: \(all.count) Textura letters inside the ruling, stroke width, accents and missing characters")
}

/// The Lightbox's sheets: real size on each iPad, lines the pen fits, and text that wraps.
func lightboxSheetTest() throws {
    // Real size: 264 points and pixels to the inch, 326 on the mini, at the display's own scale.
    func pen(_ model: String, _ scale: Double) -> Double { 1.5 * ScreenScale.pointsPerMillimetre(model: model, nativeScale: scale) }
    precondition(abs(pen("iPad14,8", 2) - 7.795) < 0.001 && abs(pen("iPad16,1", 2) - 9.626) < 0.001)
    precondition(pen("iPad14,8", 1.72) > pen("iPad14,8", 2), "More Space packs more points into a millimetre")
    precondition(pen("iPad14,8", 0) == pen("iPad14,8", 2) && pen("iPad14,8", .nan) == pen("iPad14,8", 2))
    precondition(ScreenScale.corrected(5, by: 1.1) == 5.5 && ScreenScale.corrected(5, by: 9) == 6.25 && ScreenScale.corrected(5, by: 0) == 5)

    let scale = ScreenScale.pointsPerMillimetre(model: "iPad14,8", nativeScale: 2)
    func layout(_ settings: LightboxSettings, _ width: Double = 820, _ height: Double = 1180) -> LightboxLayout {
        LightboxLayout(settings, width: width, height: height, pointsPerMillimetre: scale)
    }
    func text(_ layout: LightboxLayout) -> String { layout.sheets.flatMap(\.letters).map(\.letter.name).joined() }
    func check(_ layout: LightboxLayout, _ label: String) {
        for sheet in layout.sheets {
            let lines = sheet.ruling.baselines(height: sheet.height)
            for item in sheet.letters {
                let box = item.letter.bounds
                precondition(lines.contains(item.baseline), label + ": off the line")
                precondition(item.x + box.minX * sheet.nib >= sheet.ruling.margin - 0.01, label + ": left margin")
                precondition(item.x + box.maxX * sheet.nib <= sheet.width - sheet.ruling.margin + 0.01, label + ": right margin")
            }
        }
    }

    // Guide lines alone: the pen's lines for any hand, and nothing on them.
    var settings = LightboxSettings()
    settings.content = .guides
    for hand in PracticeHand.allCases {
        settings.hand = hand
        let sheets = layout(settings).sheets
        precondition(sheets.count == 1 && sheets[0].letters.isEmpty && sheets[0].ruling.valid, hand.rawValue)
        precondition(abs(sheets[0].ruling.nibWidth - 7.795) < 0.001)
        let reference = hand.applying(to: CalligraphyRuling())
        precondition(sheets[0].ruling.xHeight == reference.xHeight && sheets[0].ruling.ascender == reference.ascender)
        let drawn = sheets[0].ruling.segments(width: 820, height: 1180).filter { $0.kind == .baseline }.map(\.y0)
        precondition(drawn == sheets[0].ruling.baselines(height: 1180) && drawn.count > 5)
    }

    // Words wrap at spaces, keep every letter in order, and stand on the lines inside the margins.
    settings = LightboxSettings()
    settings.content = .words
    settings.words = "A noite é longa e a lua, alta.\nOutra linha"
    let words = layout(settings)
    precondition(text(words) == "Anoiteélongaealua,alta.Outralinha" && words.missing.isEmpty)
    check(words, "words")
    let lines = Set(words.sheets[0].letters.map(\.baseline))
    precondition(lines.count >= 2, "a new line starts a new line")
    // Centered lines have the same room on both sides.
    settings.words = "lua"
    settings.centered = true
    let centered = layout(settings).sheets[0]
    let ink = centered.letters.map { ($0.x + $0.letter.bounds.minX * centered.nib, $0.x + $0.letter.bounds.maxX * centered.nib) }
    let room = (ink.first!.0 - centered.textLeft, centered.width - centered.ruling.margin - ink.last!.1)
    precondition(abs(room.0 - room.1) < 0.01 && room.0 > 10)
    settings.centered = false
    // Blank lines leave every other line for the writer.
    settings.words = String(repeating: "lua cheia ", count: 12)
    settings.blankLines = true
    let spaced = layout(settings)
    let ruled = spaced.sheets[0].ruling.baselines(height: 1180)
    precondition(spaced.sheets[0].letters.allSatisfy { ruled.firstIndex(of: $0.baseline)! % 2 == 0 })
    precondition(Set(spaced.sheets[0].letters.map(\.baseline)).count > 1)
    // Long text goes on to more sheets, with nothing lost or repeated.
    settings.words = String(repeating: "sombra e luz ", count: 80)
    let long = layout(settings)
    precondition(long.sheets.count > 1 && text(long) == String(repeating: "sombraeluz", count: 80))
    check(long, "long")
    // A word longer than the line is broken, not drawn off the sheet.
    settings.words = String(repeating: "m", count: 90)
    let unbroken = layout(settings)
    precondition(text(unbroken).count == 90)
    check(unbroken, "one long word")
    // What has no letter is named once, and the rest is still set.
    settings.words = "lua 🌙 € 🌙 cheia"
    let odd = layout(settings)
    precondition(odd.missing == ["🌙", "€"] && text(odd) == "luacheia")
    settings.words = "e\u{301}"
    precondition(text(layout(settings)) == "é")
    settings.words = "“lua”…"
    precondition(text(layout(settings)) == "\"lua\"..." && layout(settings).missing.isEmpty, "curly quotes and an ellipsis")
    settings.words = "  \n "
    precondition(layout(settings).sheets.count == 1 && layout(settings).missing.isEmpty)
    // Numbers beside the strokes need room between the letters.
    settings.words = "lua"
    let close = layout(settings).sheets[0].letters
    settings.strokeOrder = true
    precondition(layout(settings).sheets[0].letters[2].x > close[2].x)

    // One letter: built up stroke by stroke on the first line, then repeated to the end of the sheet.
    settings = LightboxSettings()
    settings.content = .letter
    settings.letter = "g"
    let one = layout(settings)
    let first = one.sheets[0].letters[0].baseline
    let steps = one.sheets[0].letters.filter { $0.baseline == first }
    precondition(one.sheets.count == 1 && steps.map(\.strokes) == [1, 2, 3] && steps.allSatisfy(\.isStep))
    precondition(one.sheets[0].letters.filter { !$0.isStep }.allSatisfy { $0.strokes == 3 })
    precondition(Set(one.sheets[0].letters.map(\.baseline)).count == one.sheets[0].ruling.baselines(height: 1180).count)
    check(one, "one letter")
    settings.letter = ""
    precondition(layout(settings).sheets.count == 1 && layout(settings).sheets[0].letters.isEmpty)
    settings.letter = "€"
    precondition(layout(settings).missing == ["€"])

    // The alphabet and the basic strokes.
    settings.content = .alphabet
    for set in LightboxSettings.LetterSet.allCases {
        settings.set = set
        precondition(text(layout(settings)) == set.characters, set.rawValue)
        check(layout(settings), set.rawValue)
    }
    settings.content = .drills
    let drills = layout(settings)
    precondition(Set(drills.sheets.flatMap(\.letters).map(\.letter.name)) == Set(TexturaLetters.drills.map(\.name)))
    check(drills, "drills")

    // Any window: an empty sheet or a short one, never a crash.
    for content in LightboxSettings.Content.allCases {
        settings.content = content
        settings.letter = "m"
        settings.words = "minim"
        for (width, height) in [(0.0, 0.0), (100, 100), (320, 480), (1366, 1024), (.nan, 600)] {
            let small = layout(settings, width, height)
            precondition(small.sheets.count >= 1, "\(content) at \(width)")
            check(small, "\(content) at \(width)")
        }
    }

    // Settings come back as they were left; damaged or unknown values become the usual ones.
    settings = LightboxSettings()
    settings.words = "Lua \"cheia\""
    settings.look = .outline
    settings.hand = .rotunda
    precondition(LightboxSettings(stored: settings.stored) == settings)
    precondition(LightboxSettings(stored: "") == LightboxSettings() && LightboxSettings(stored: "{bad") == LightboxSettings())
    let partly = LightboxSettings(stored: #"{"words":"Lua","look":"Neon","hand":7}"#)
    precondition(partly.words == "Lua" && partly.look == LightboxSettings().look && partly.hand == .textura)
    print("PASS: lightbox: real size, guide lines alone, wrapping, sheets, missing characters, small windows and settings")
}

/// Text pasted into the Lightbox: what comes along unseen is dropped, and the rest is kept.
func lightboxPasteTest() {
    func layout(_ words: String) -> LightboxLayout {
        var settings = LightboxSettings()
        settings.words = words
        return LightboxLayout(settings, width: 820, height: 1180, pointsPerMillimetre: 5.2)
    }
    func text(_ layout: LightboxLayout) -> String { layout.sheets.flatMap(\.letters).map(\.letter.name).joined() }
    // Soft hyphens, zero-width spaces and a byte order mark, as web pages and PDFs leave them.
    for (words, expected) in [("co\u{AD}op\u{200B} \u{FEFF}lua", "cooplua"), ("\u{FB01}m \u{FB02}or o\u{FB03}cina", "fimflorofficina"),
                              ("a\u{2011}b\u{2010}c\u{2212}d", "a-b-c-d"), ("lua\u{A0}cheia\tnova", "luacheianova")] {
        let sheet = layout(words)
        precondition(text(sheet) == expected && sheet.missing.isEmpty, "\(text(sheet)), missing \(sheet.missing)")
    }
    // Nothing worth pasting leaves the words alone.
    precondition(LightboxSettings.pasted([]) == nil && LightboxSettings.pasted(["  \n "]) == nil && LightboxSettings.pasted(["\u{200B}"]) == nil)
    precondition(LightboxSettings.pasted([" um\r\ndois\n"])! == ("um\r\ndois", false), "line breaks inside are kept")
    precondition(LightboxSettings.pasted(["um", "dois"])! == ("um\ndois", false))
    // A very long text is cut, and says so.
    let most = String(repeating: "a", count: LightboxSettings.pasteLimit)
    precondition(LightboxSettings.pasteLimit == 4000)
    precondition(LightboxSettings.pasted([most])! == (most, false) && LightboxSettings.pasted([most + "b"])! == (most, true))
    print("PASS: lightbox: pasted text without its unseen characters, joined letters, and the limit")
}

/// The Lightbox as a reference: which letters it shows, and pages that hold them step by step.
func lightboxReferenceTest() {
    func shown(_ content: LightboxSettings.Content, _ change: (inout LightboxSettings) -> Void = { _ in }) -> [BroadLetter] {
        var settings = LightboxSettings()
        settings.content = content
        change(&settings)
        return settings.referenceLetters
    }
    func words(_ text: String) -> [BroadLetter] { shown(.words) { $0.words = text } }
    func names(_ letters: [BroadLetter]) -> String { letters.map(\.name).joined() }
    // Each different letter once, in the order it first appears.
    precondition(names(words("gothic hands")) == "gothicands")
    precondition(names(words("Aa é e\u{301} “”…")) == "Aaé\".", names(words("Aa é e\u{301} “”…")))
    precondition(words(" \n").isEmpty && words("€ 🌙").isEmpty && names(words("o\u{200B}o")) == "o")
    precondition(names(shown(.letter) { $0.letter = "g" }) == "g" && shown(.letter) { $0.letter = "" }.isEmpty)
    for set in LightboxSettings.LetterSet.allCases {
        precondition(names(shown(.alphabet) { $0.set = set }) == set.characters, set.rawValue)
    }
    precondition(shown(.drills) == TexturaLetters.drills && shown(.guides).isEmpty)

    var known: [String: [LassoPoint]] = [:]
    func spots(_ letter: BroadLetter) -> [LassoPoint] {
        if let found = known[letter.name] { return found }
        known[letter.name] = letter.clearNumberSpots
        return known[letter.name]!
    }
    // The numbers stand off the ink, where they can be read, and apart from each other.
    for letter in TexturaLetters.small.compactMap(TexturaLetters.letter) {
        let places = spots(letter)
        precondition(places.count == letter.strokes.count, letter.name)
        for (i, a) in places.enumerated() {
            precondition(places[..<i].allSatisfy { hypot(a.x - $0.x, a.y - $0.y) >= 0.99 }, letter.name + ": numbers overlap")
            // Inside m and w there is no room between the stems.
            if !"mw".contains(letter.name) { precondition(letter.inkDistance(to: a) >= 0.3, "\(letter.name): number \(i + 1) is on the ink") }
        }
    }
    /// A figure's ink, with its number when it is a step, in nib widths.
    func extent(_ figure: LightboxSheet.Placed) -> LetterBounds {
        var box = figure.letter.bounds
        guard figure.isStep else { return box }
        let spot = spots(figure.letter)[figure.strokes - 1], half = BroadLetter.numberSize / 2
        box.minX = min(box.minX, spot.x - half)
        box.maxX = max(box.maxX, spot.x + half)
        box.minY = min(box.minY, spot.y - half)
        box.maxY = max(box.maxY, spot.y + half)
        return box
    }
    func apart(_ a: LightboxReference.Cell, _ b: LightboxReference.Cell) -> Bool {
        let beside = a.left + a.width <= b.left + 0.01 || b.left + b.width <= a.left + 0.01
        return beside || a.top + a.height <= b.top + 0.01 || b.top + b.height <= a.top + 0.01
    }
    func check(_ reference: LightboxReference, _ letters: [BroadLetter], _ width: Double, _ height: Double, caption: Double = 0) -> [LightboxReference.Page] {
        let pages = reference.pages(width: width, height: height, captionHeight: caption)
        let label = "\(names(letters).prefix(12)) at \(width) by \(height)"
        precondition(!pages.isEmpty, label)
        let cells = pages.flatMap(\.cells)
        if width >= 100, height >= 100 { precondition(cells.map(\.letter) == letters, label + ": every letter once, in order") }
        for page in pages {
            let nib = page.nib
            precondition(nib.isFinite && nib >= 0 && nib <= LightboxReference.largestNib, label)
            for (i, cell) in page.cells.enumerated() {
                let name = label + ": " + cell.letter.name
                precondition(cell.left >= -0.01 && cell.left + cell.width <= width + 0.01, name + " leaves the page")
                precondition(cell.top >= -0.01 && cell.top + cell.height <= height + 0.01, name + " leaves the page")
                precondition(page.cells[..<i].allSatisfy { apart($0, cell) }, name + " overlaps another")
                // The finished letter, then its strokes one more at a time.
                let count = cell.letter.strokes.count
                precondition(cell.figures.map(\.strokes) == [count] + Array(1...count), name)
                precondition(cell.figures.map(\.isStep) == [false] + Array(repeating: true, count: count), name)
                precondition(cell.numbers == spots(cell.letter), name)
                var right = 0.0
                for figure in cell.figures {
                    let box = extent(figure)
                    precondition(figure.baseline == cell.baseline, name)
                    precondition(figure.x + box.minX * nib >= right - 0.01, name + ": figures overlap")
                    right = figure.x + box.maxX * nib
                    precondition(cell.baseline - box.maxY * nib >= caption - 0.01, name + " is taller than its row")
                    precondition(cell.baseline - box.minY * nib <= cell.height + 0.01, name + " is lower than its row")
                }
                precondition(right <= cell.width + 0.01, name + " is wider than its cell")
                precondition(cell.divider > cell.figures[0].x && cell.divider < cell.figures[1].x, name)
            }
        }
        return pages
    }
    let sets = LightboxSettings.LetterSet.allCases.map { set in shown(.alphabet) { $0.set = set } }
    let sizes = [(1194.0, 700.0), (834, 1060), (375, 600), (600, 120), (1, 1), (0, 0), (.nan, 600)]
    for letters in [words("g"), words("adeghs"), words("K"), words("W"), TexturaLetters.drills] + sets {
        let caption = letters == TexturaLetters.drills ? 24.0 : 0
        let reference = LightboxReference(letters)
        for (width, height) in sizes { _ = check(reference, letters, width, height, caption: caption) }
    }
    precondition(LightboxReference([]).pages(width: 800, height: 600) == [LightboxReference.Page(nib: 0)])
    // A few letters fill the screen, the fewer the larger; many go on to more pages.
    func pages(_ letters: [BroadLetter]) -> [LightboxReference.Page] { LightboxReference(letters).pages(width: 1194, height: 700) }
    let one = pages(words("g")), six = pages(words("adeghs")), small = pages(shown(.alphabet))
    precondition(one.count == 1 && six.count == 1 && one[0].nib > six[0].nib && six[0].nib >= LightboxReference.smallestNib)
    precondition(Set(six[0].cells.map(\.left)).count == 2, "two columns")
    precondition(small.count > 1 && small.allSatisfy { $0.nib == LightboxReference.smallestNib && $0.cells.count >= 2 })
    precondition(small.count <= 7, "about six letters a page, not \(small.map(\.cells.count))")
    print("PASS: lightbox: reference letters, steps, pages and small windows")
}
