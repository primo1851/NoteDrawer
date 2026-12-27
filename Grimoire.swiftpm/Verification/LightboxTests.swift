import Foundation

/// The Lightbox's letters: every character has strokes a Parallel pen can write, inside the ruling.
func lightboxLetterTest() {
    let all = TexturaLetters.small + TexturaLetters.capitals + TexturaLetters.numerals + TexturaLetters.accented
    for c in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.,;:!?-'\"()áàâãçéêíóôõúüÁÀÂÃÇÉÊÍÓÔÕÚÜ" {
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
    for c in "bdfhkl" { precondition(TexturaLetters.letter(c)!.bounds.maxY > 6, "\(c) needs an ascender") }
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
    precondition(TexturaLetters.letter("€") == nil && TexturaLetters.letter("🌙") == nil && TexturaLetters.letter(" ") == nil)
    // An accent adds strokes and keeps the letter and its spacing.
    let plain = TexturaLetters.letter("a")!, accented = TexturaLetters.letter("ã")!
    precondition(Array(accented.strokes.prefix(plain.strokes.count)) == plain.strokes && accented.advance == plain.advance)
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
    settings.repeats = false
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
    settings.repeats = false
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

/// Repeat and Fade: whole copies, lighter one by one down to guide lines alone.
func lightboxPracticeTest() {
    let scale = ScreenScale.pointsPerMillimetre(model: "iPad14,8", nativeScale: 2)
    func layout(_ settings: LightboxSettings, _ width: Double = 820, _ height: Double = 1180) -> LightboxLayout {
        LightboxLayout(settings, width: width, height: height, pointsPerMillimetre: scale)
    }
    /// The letters on each ruled line of the first sheet; 820 × 1180 has 11 lines.
    func lines(_ layout: LightboxLayout) -> [[LightboxSheet.Placed]] {
        let sheet = layout.sheets[0]
        return sheet.ruling.baselines(height: sheet.height).map { y in sheet.letters.filter { $0.baseline == y } }
    }
    func text(_ line: [LightboxSheet.Placed]) -> String { line.map(\.letter.name).joined() }
    func words(_ words: String, fades: Bool = false) -> LightboxSettings {
        var settings = LightboxSettings()
        settings.words = words
        settings.fades = fades
        return settings
    }

    precondition(LightboxLayout.fades(copies: 1) == [0] && LightboxLayout.fades(copies: 2) == [0, nil])
    precondition(LightboxLayout.fades(copies: 3) == [0, 1, nil] && LightboxLayout.fades(copies: 6) == [0, 0.25, 0.5, 0.75, 1, nil])
    for look in LightboxSettings.Look.allCases { precondition(abs(SheetInk.white(look, fade: 1) - 0.85) < 1e-9) }
    precondition(SheetInk.white(.dark, fade: 0) == 0.07 && SheetInk.white(.outline, fade: 0) == 0.07 && SheetInk.white(.light, fade: 0) == 0.72)
    precondition(abs(SheetInk.white(.dark, fade: 0.5) - 0.46) < 1e-9)

    // A line repeats to the end of the sheet, every copy in the same place, also with room for numbers.
    for order in [false, true] {
        var settings = words("lua")
        settings.strokeOrder = order
        let full = layout(settings)
        precondition(full.copies == 11 && !full.cannotRepeat && lines(full).allSatisfy { text($0) == "lua" && $0.map(\.x) == lines(full)[0].map(\.x) })
        precondition(full.sheets.count == 1 && full.sheets[0].letters.allSatisfy { $0.fade == 0 })
    }
    // Only whole copies: two lines go five times into 11, and the last line stays empty.
    var alphabet = LightboxSettings()
    alphabet.content = .alphabet
    let small = layout(alphabet)
    precondition(small.copies == 5 && lines(small).map(text).joined() == String(repeating: TexturaLetters.small, count: 5) && lines(small)[10].isEmpty)
    // Up to half the sheet repeats; more than that appears once, whole, and says so.
    func tall(_ count: Int) -> LightboxLayout { layout(words(Array(repeating: "lua", count: count).joined(separator: "\n"), fades: true)) }
    precondition(tall(5).copies == 2 && !tall(5).cannotRepeat)
    for (count, sheets) in [(6, 1), (11, 1), (12, 2)] {
        let once = tall(count)
        precondition(once.copies == 1 && once.cannotRepeat && once.sheets.count == sheets)
        precondition(once.sheets.flatMap(\.letters).count == 3 * count && once.sheets.flatMap(\.letters).allSatisfy { $0.fade == 0 })
    }
    // Nothing to repeat is not a lack of room, and a missing character is named once.
    precondition(layout(words("  ", fades: true)).sheets[0].letters.isEmpty && !layout(words("  ")).cannotRepeat)
    precondition(layout(words("🌙 🌙")).missing == ["🌙"] && !layout(words("🌙 🌙")).cannotRepeat && layout(words("lua 🌙")).missing == ["🌙"])

    // Fading goes by copy, in even steps, and the last copy is guide lines alone.
    let faded = lines(layout(words("lua", fades: true)))
    for (i, line) in faded.dropLast().enumerated() {
        precondition(text(line) == "lua" && line.allSatisfy { abs($0.fade - Double(i) / 9) < 1e-9 }, "copy \(i)")
    }
    precondition(faded[10].isEmpty)
    alphabet.fades = true
    let steps = lines(layout(alphabet)).map { Set($0.map(\.fade)) }
    precondition(steps[0] == [0] && steps[1] == [0] && steps[2] == steps[3] && steps[6] == [1] && steps[7] == [1])
    precondition(steps[8...].allSatisfy(\.isEmpty) && layout(alphabet).copies == 5)
    // Without Repeat there is one copy, and it doesn't fade.
    alphabet.repeats = false
    precondition(layout(alphabet).copies == 1 && !layout(alphabet).cannotRepeat && layout(alphabet).sheets[0].letters.allSatisfy { $0.fade == 0 })
    // Copies stand on the written lines when every other one is blank.
    var spaced = words("lua", fades: true)
    spaced.blankLines = true
    precondition(layout(spaced).copies == 6 && lines(layout(spaced)).map { text($0) } == ["lua", "", "lua", "", "lua", "", "lua", "", "lua", "", ""])

    // One letter: the line that builds it up stays, and the ones below it fade.
    var one = LightboxSettings()
    one.content = .letter
    one.letter = "g"
    one.fades = true
    let built = lines(layout(one))
    precondition(layout(one).copies == 10 && built[0].map(\.strokes) == [1, 2, 3] && built[0].allSatisfy { $0.isStep && $0.fade == 0 })
    precondition(built[1].allSatisfy { $0.fade == 0 } && built[9].allSatisfy { $0.fade == 1 } && !built[9].isEmpty && built[10].isEmpty)
    // One line, or two with the first building the letter: what was asked for never disappears.
    precondition(lines(layout(one, 820, 240))[1].allSatisfy { $0.fade == 0 } && !lines(layout(one, 820, 240))[1].isEmpty)
    one.letter = "l"
    for settings in [one, words("lua", fades: true)] {
        precondition(layout(settings, 820, 150).copies == 1 && !layout(settings, 820, 150).sheets[0].letters.isEmpty)
    }

    // Basic strokes and guide lines ignore both.
    for content in [LightboxSettings.Content.drills, .guides] {
        var on = words("", fades: true), off = on
        on.content = content
        off.content = content
        off.repeats = false
        off.fades = false
        precondition(layout(on) == layout(off))
    }
    for content in LightboxSettings.Content.allCases {
        var settings = words("minim", fades: true)
        settings.content = content
        for (width, height) in [(0.0, 0.0), (100, 100), (320, 480), (1366, 1024), (.nan, 600)] {
            precondition(layout(settings, width, height).copies >= 1 && layout(settings, width, height).sheets.count >= 1)
        }
    }

    // Settings saved before these switches keep their values.
    let old = LightboxSettings(stored: #"{"words":"Lua","look":"Outline"}"#)
    precondition(old.words == "Lua" && old.look == .outline && old.repeats && !old.fades)
    var changed = old
    changed.repeats = false
    changed.fades = true
    precondition(LightboxSettings(stored: changed.stored) == changed)

    // Turning sheets stops at the first and the last.
    let three = tall(30)
    precondition(three.sheets.count == 3 && three.sheet(0, turnedBy: 1) == 1 && three.sheet(1, turnedBy: -1) == 0)
    precondition(three.sheet(2, turnedBy: 1) == nil && three.sheet(0, turnedBy: -1) == nil)
    precondition(three.sheet(9, turnedBy: -1) == 1, "a sheet that is gone counts as the last one")
    precondition(tall(1).sheet(0, turnedBy: 1) == nil && tall(1).sheet(0, turnedBy: -1) == nil)
    print("PASS: lightbox: whole copies, fading to guide lines, texts too long to repeat, blank lines, small windows and older settings")
}
