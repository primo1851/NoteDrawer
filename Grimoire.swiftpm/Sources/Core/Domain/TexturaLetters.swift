import Foundation

/// Textura quadrata for a broad pen held at 40°: x-height five nib widths, ascenders two more.
/// Drawn for the Lightbox from the hand's general forms, not copied from one manuscript.
enum TexturaLetters {
    /// After z: the long s, ß and the joined vowels.
    static let small = "abcdefghijklmnopqrstuvwxyzſßæœ"
    static let capitals = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    static let numerals = "0123456789.,;:!?-'\"()&/«»+=*·•"
    static let accented = "áàâãäçéèêëíìîïñóòôõöúùûüÿÁÀÂÃÄÇÉÈÊËÍÌÎÏÑÓÒÔÕÖÚÙÛÜŸ"

    /// The letter for a character, however its accent was typed. Nil when it was never drawn.
    static func letter(_ character: Character) -> BroadLetter? { all[key(character)] }

    /// The strokes the letters are made of, to practice on their own.
    static let drills: [BroadLetter] = [
        BroadLetter(name: "Diamond", strokes: [NibPath(-0.32, 2.9).line(0.32, 2.14).stroke], advance: 2.2),
        BroadLetter(name: "Hairline", strokes: [NibPath(-0.6, 2.0).line(0.6, 3.0).stroke], advance: 2.2),
        BroadLetter(name: "Downstroke", strokes: [NibPath(0, 4.6).line(0, 0.4).stroke], advance: 1.7),
        BroadLetter(name: "Minim", strokes: [minim(0)], advance: 1.9),
        BroadLetter(name: "Ascender", strokes: [minim(0, top: 7)], advance: 2),
        BroadLetter(name: "Descender", strokes: [NibPath.head(0, top: 5).line(0, -1.6).stroke], advance: 2),
        BroadLetter(name: "Left side of o", strokes: [leftBowl()], advance: 2.4),
        BroadLetter(name: "Right side of o", strokes: [rightBowl()], advance: 2.4),
        BroadLetter(name: "Crossbar", strokes: [NibPath(-0.5, 4.6).line(0.9, 4.6).stroke], advance: 2.6),
    ]

    private static func key(_ character: Character) -> String {
        switch character {
        case "’", "‘": return "'"
        case "“", "”": return "\""
        case "–", "—": return "-"
        default: return String(character).precomposedStringWithCanonicalMapping
        }
    }

    private static let all: [String: BroadLetter] = {
        var result: [String: BroadLetter] = [:]
        func add(_ name: String, _ advance: Double, _ strokes: [NibStroke]) {
            result[name] = BroadLetter(name: name, strokes: strokes, advance: advance)
        }
        for (name, advance, strokes) in smallLetters + capitalLetters + figures { add(name, advance, strokes) }
        for character in accented { result[String(character)] = marked(character, in: result) }
        return result
    }()

    // MARK: Parts

    /// Between the stems of one letter, and from a letter's last stem to the next letter.
    private static let stem = 1.5, next = 1.85

    private static func minim(_ x: Double, top: Double = 5) -> NibStroke {
        NibPath.head(x, top: top).foot(x).stroke
    }
    /// The left side of o, from the top point round to the bottom one.
    private static func leftBowl(_ x: Double = 0) -> NibStroke {
        NibPath(x + 0.75, 4.6).line(x, 3.97).line(x, 1.29).line(x + 0.75, 0.4).stroke
    }
    /// The right side of o, whose stem is at `x`.
    private static func rightBowl(_ x: Double = stem) -> NibStroke {
        NibPath(x - 0.75, 4.6).line(x, 3.71).line(x, 1.03).line(x - 0.75, 0.4).stroke
    }
    /// The small diamond that ends r, c and x at the x-height.
    private static func flag(_ x: Double, _ y: Double = 4.6) -> NibStroke {
        NibPath(x, y).line(x + 0.52, y - 0.62).stroke
    }
    /// The dot of i and j: a diamond, so í can't be taken for i.
    private static func dot(_ x: Double) -> NibStroke {
        NibPath(x - 0.16, 6.35).line(x + 0.16, 5.97).stroke
    }

    // MARK: Small letters

    private static let smallLetters: [(String, Double, [NibStroke])] = [
        ("a", stem + next, [
            NibPath(0.1, 4.05).line(0.75, 4.6).line(stem, 3.71).foot(stem).stroke,
            NibPath(stem, 3.05).line(0.65, 2.75).line(0, 2.2).line(0, 1.29).line(0.75, 0.4).line(1.2, 0.78).stroke,
        ]),
        ("b", stem + next, [
            NibPath.head(0, top: 7).line(0, 1.29).line(0.75, 0.4).stroke,
            NibPath(0.2, 4.14).line(0.75, 4.6).line(stem, 3.71).line(stem, 1.03).line(0.75, 0.4).stroke,
        ]),
        ("c", 0.95 + next, [leftBowl(), flag(0.75)]),
        ("d", stem + next, [
            leftBowl(),
            NibPath(-0.05, 6.35).line(stem, 4.5).line(stem, 1.03).line(0.75, 0.4).stroke,
        ]),
        ("e", 1.1 + next, [
            leftBowl(),
            NibPath(0.75, 4.6).line(1.35, 3.88).line(1.35, 3.55).line(0.1, 2.5).stroke,
        ]),
        ("f", 0.75 + next, [
            NibPath(0.7, 6.6).line(0, 6.01).foot(0).stroke,
            flag(0.7, 6.6),
            NibPath(-0.5, 4.6).line(0.9, 4.6).stroke,
        ]),
        ("g", stem + next, [
            NibPath(0.75, 4.6).line(0, 3.97).line(0, 2.1).line(0.75, 1.21).line(stem, 1.84).stroke,
            NibPath(0.75, 4.6).line(stem, 3.71).line(stem, -0.6).line(0.55, -1.4).stroke,
            NibPath(-0.15, -0.55).line(0.55, -1.4).stroke,
        ]),
        ("h", stem + next, [
            minim(0, top: 7),
            NibPath(0.35, 3.99).line(1.08, 4.6).line(stem, 4.05).line(stem, 0.6).curve(stem, 0.1, 1.35, -0.25, 0.9, -0.6).stroke,
        ]),
        ("i", next, [minim(0), dot(0)]),
        ("j", next, [NibPath.head(0, top: 5).line(0, -0.6).line(-0.85, -1.31).stroke, dot(0)]),
        ("k", stem + next, [
            minim(0, top: 7),
            NibPath(0.2, 3.35).line(1.0, 4.35).line(1.45, 3.81).stroke,
            NibPath(0.35, 2.95).line(stem, 1.75).foot(stem).stroke,
        ]),
        ("l", next, [minim(0, top: 7)]),
        ("m", 2 * stem + next, [
            minim(0),
            NibPath(0.35, 3.9).line(stem - 0.32, 4.6).line(stem + 0.32, 3.84).line(stem, 3.57).foot(stem).stroke,
            NibPath(stem + 0.35, 3.9).line(2 * stem - 0.32, 4.6).line(2 * stem + 0.32, 3.84).line(2 * stem, 3.57).foot(2 * stem).stroke,
        ]),
        ("n", stem + next, [
            minim(0),
            NibPath(0.35, 3.9).line(stem - 0.32, 4.6).line(stem + 0.32, 3.84).line(stem, 3.57).foot(stem).stroke,
        ]),
        ("o", stem + next, [leftBowl(), rightBowl()]),
        ("p", stem + next, [
            NibPath.head(0, top: 5).line(0, -1.6).stroke,
            NibPath(0.2, 4.14).line(0.75, 4.6).line(stem, 3.71).line(stem, 1.03).line(0.75, 0.4).stroke,
            NibPath(0.05, 1.23).line(0.75, 0.4).stroke,
        ]),
        ("q", stem + next, [
            NibPath(0.75, 4.6).line(0, 3.97).line(0, 1.29).line(0.75, 0.4).line(stem, 1.03).stroke,
            NibPath(0.75, 4.6).line(stem, 3.71).line(stem, -1.6).stroke,
        ]),
        ("r", 0.85 + next, [minim(0), flag(0.9)]),
        ("s", 1.4 + next, [
            NibPath(0.7, 4.6).line(0.05, 4.05).line(0.05, 3.5).line(1.35, 1.95).line(1.35, 0.98).line(0.65, 0.4).stroke,
            flag(0.7),
            NibPath(0.05, 1.12).line(0.65, 0.4).stroke,
        ]),
        ("t", 0.8 + next, [
            NibPath(0, 5.4).line(0, 1.29).line(0.75, 0.4).stroke,
            NibPath(-0.5, 4.6).line(0.9, 4.6).stroke,
        ]),
        ("u", stem + next, [
            NibPath.head(0, top: 5).foot(0).line(1.15, 1.1).stroke,
            minim(stem),
        ]),
        ("v", stem + next, [
            NibPath.head(0, top: 5).line(0, 1.29).line(0.75, 0.4).stroke,
            NibPath(0.98, 4.6).line(stem, 3.98).line(stem, 1.03).line(0.75, 0.4).stroke,
        ]),
        ("w", 2 * stem + next, [
            NibPath.head(0, top: 5).line(0, 1.29).line(0.75, 0.4).line(stem, 1.03).stroke,
            NibPath.head(stem, top: 5).line(stem, 1.29).line(stem + 0.75, 0.4).stroke,
            NibPath(stem + 0.98, 4.6).line(2 * stem, 3.98).line(2 * stem, 1.03).line(stem + 0.75, 0.4).stroke,
        ]),
        ("x", 0.9 + next, [
            minim(0), flag(0.9),
            NibPath(-0.6, 2.5).line(0.8, 2.5).stroke,
            NibPath(-0.1, 0.95).line(-0.8, 0.36).stroke,
        ]),
        ("y", stem + next, [
            NibPath.head(0, top: 5).line(0, 1.29).line(0.75, 0.4).stroke,
            NibPath(0.98, 4.6).line(stem, 3.98).line(stem, 0.9).curve(stem, 0, 1.0, -0.8, 0.1, -1.45).stroke,
        ]),
        ("z", 1.3 + next, [
            NibPath(-0.05, 4.3).line(0.2, 4.6).line(1.4, 4.6).line(0, 0.4).line(1.45, 0.4).stroke,
        ]),
        // The long s is f without its crossbar, only a spur on the left.
        ("ſ", 0.75 + next, [
            NibPath(0.7, 6.6).line(0, 6.01).foot(0).stroke,
            flag(0.7, 6.6),
            NibPath(-0.55, 4.5).line(-0.2, 4.1).stroke,
        ]),
        ("ß", 1.6 + next, [
            NibPath(0.75, 6.6).line(0, 5.97).foot(0).stroke,
            NibPath(0.75, 6.6).line(1.5, 5.71).line(1.5, 5.0).line(0.8, 4.3).stroke,
            NibPath(0.8, 4.3).line(1.6, 3.35).line(1.6, 1.07).line(0.8, 0.4).stroke,
        ]),
        ("æ", stem + 1.1 + next, [
            NibPath(0.1, 4.05).line(0.75, 4.6).line(stem, 3.71).line(stem, 1.29).line(stem + 0.75, 0.4).stroke,
            NibPath(stem, 3.05).line(0.65, 2.75).line(0, 2.2).line(0, 1.29).line(0.75, 0.4).line(1.4, 0.95).stroke,
            NibPath(stem + 0.75, 4.6).line(stem + 1.35, 3.88).line(stem + 1.35, 3.55).line(stem + 0.1, 2.5).stroke,
        ]),
        ("œ", stem + 1.1 + next, [
            NibPath(0.75, 4.6).line(0, 3.97).line(0, 1.29).line(0.75, 0.4).line(stem, 1.03).stroke,
            NibPath(0.75, 4.6).line(stem, 3.71).line(stem, 1.29).line(stem + 0.75, 0.4).stroke,
            NibPath(stem + 0.75, 4.6).line(stem + 1.35, 3.88).line(stem + 1.35, 3.55).line(stem + 0.1, 2.5).stroke,
        ]),
    ]

    // MARK: Capitals

    /// The big left curve of C, E, G, O, Q and T.
    private static let sweep = NibPath(2.0, 6.2).curve(0.5, 5.5, 0, 4.6, 0, 3.3).curve(0, 1.9, 0.6, 0.9, 1.7, 0.4)
    /// The fine upright line inside the round capitals.
    private static func rule(_ x: Double, _ top: Double, _ bottom: Double) -> NibStroke {
        NibPath(x, top).line(x, bottom).hairline
    }
    /// The left stem of B, P, R and others, ending in a thin turn to the left.
    private static func pillar(_ x: Double) -> NibStroke {
        NibPath(x - 0.75, 5.35).line(x, 6.0).line(x, 1.1).line(x - 0.8, 0.43).stroke
    }

    private static let capitalLetters: [(String, Double, [NibStroke])] = [
        ("A", 2.7 + next, [
            NibPath(0.2, 5.7).line(1.1, 6.45).line(2.7, 4.55).foot(2.7).stroke,
            NibPath(1.35, 5.8).curve(1.1, 4.2, 1.0, 2.4, 0.1, 1.2).line(0.7, 0.45).stroke,
            NibPath(0.35, 2.7).line(2.6, 2.7).stroke,
        ]),
        ("B", 3.0 + next, [
            pillar(0.75),
            NibPath(0.95, 5.3).line(1.9, 6.1).line(2.8, 5.03).line(2.8, 4.5).line(1.7, 3.58).stroke,
            NibPath(1.7, 3.58).line(3.0, 2.4).line(3.0, 1.3).line(1.95, 0.42).stroke,
            NibPath(0.35, 1.3).curve(0.8, 0.6, 1.2, 0.42, 1.95, 0.42).stroke,
        ]),
        ("C", 2.6 + next, [
            sweep.line(2.8, 1.32).stroke,
            NibPath(2.0, 6.2).line(2.75, 5.3).stroke,
            rule(1.5, 5.5, 1.1),
        ]),
        ("D", 3.1 + next, [
            NibPath(-0.2, 5.5).curve(0.8, 6.9, 1.6, 6.1, 2.2, 5.8).curve(2.9, 5.4, 3.1, 4.6, 3.1, 3.5).line(3.1, 1.6).line(1.7, 0.42).stroke,
            NibPath(0.7, 5.2).line(0.7, 1.1).stroke,
            NibPath(-0.1, 1.25).curve(0.4, 0.5, 1.0, 0.42, 1.7, 0.42).stroke,
        ]),
        ("E", 2.6 + next, [
            sweep.line(2.8, 1.32).stroke,
            NibPath(2.0, 6.2).line(2.75, 5.3).stroke,
            NibPath(0.2, 3.3).line(1.7, 3.3).line(2.05, 2.9).stroke,
        ]),
        ("F", 2.4 + next, [
            NibPath(0.95, 5.7).line(0.95, 1.1).line(0.15, 0.43).stroke,
            NibPath(-0.3, 5.4).curve(0.6, 6.9, 1.6, 5.2, 2.8, 6.35).stroke,
            NibPath(0.3, 3.5).line(1.9, 3.5).line(2.25, 3.1).stroke,
        ]),
        ("G", 2.9 + next, [
            sweep.line(2.9, 1.4).stroke,
            NibPath(2.0, 6.2).line(2.75, 5.3).stroke,
            NibPath(1.8, 3.2).line(2.2, 3.55).line(2.9, 2.72).line(2.9, 1.4).stroke,
        ]),
        ("H", 2.8 + next, [
            NibPath(-0.1, 5.75).line(0.75, 6.45).line(0.75, 1.43).foot(0.75).stroke,
            NibPath(1.0, 3.45).line(2.0, 4.3).line(2.8, 3.35).line(2.8, 1.0).curve(2.8, 0.3, 2.5, -0.3, 1.8, -0.9).stroke,
            NibPath(0.75, 6.45).line(1.5, 5.55).stroke,
            rule(0, 5.5, 1.7),
        ]),
        ("I", 1.5 + next, [
            NibPath(-0.1, 5.5).curve(0.6, 6.6, 1.0, 6.1, 1.9, 6.1).stroke,
            NibPath(1.0, 5.9).line(1.0, 1.1).line(0.35, 0.55).stroke,
            NibPath(-0.3, 1.3).line(0.35, 0.55).stroke,
        ]),
        ("J", 1.5 + next, [
            NibPath(-0.1, 5.5).curve(0.6, 6.6, 1.0, 6.1, 1.9, 6.1).stroke,
            NibPath(1.0, 5.9).line(1.0, 0.2).curve(1.0, -0.6, 0.6, -1.0, 0, -1.5).stroke,
        ]),
        ("K", 2.7 + next, [
            NibPath(-0.1, 5.75).line(0.75, 6.45).line(0.75, 1.43).foot(0.75).stroke,
            NibPath(1.0, 3.6).line(2.1, 4.95).line(2.75, 4.17).stroke,
            NibPath(1.35, 3.3).line(2.7, 1.7).foot(2.7).stroke,
            rule(0, 5.5, 1.7),
        ]),
        ("L", 2.4 + next, [
            NibPath(-0.1, 5.75).line(0.75, 6.45).line(0.75, 1.2).line(0.05, 0.62).stroke,
            NibPath(0.05, 0.62).curve(0.8, 1.1, 1.4, 0.2, 2.8, 0.95).stroke,
            NibPath(0.75, 6.45).line(1.5, 5.55).stroke,
        ]),
        ("M", 3.9 + next, [
            NibPath(-0.1, 5.2).line(1.0, 6.12).line(2.0, 4.93).line(2.0, 1.43).foot(2.0).stroke,
            NibPath(0.75, 5.5).curve(0.75, 3.6, 0.75, 2.2, 0.1, 1.2).line(0.7, 0.45).stroke,
            NibPath(2.2, 5.3).line(3.1, 6.05).line(3.9, 5.1).foot(3.9).stroke,
        ]),
        ("N", 2.9 + next, [
            NibPath(-0.1, 5.2).line(1.0, 6.12).line(1.6, 5.4).stroke,
            NibPath(0.85, 5.6).curve(0.85, 3.6, 0.8, 2.2, 0.1, 1.2).line(0.7, 0.45).stroke,
            NibPath(1.1, 5.1).line(2.1, 5.95).line(2.9, 5.0).line(2.9, 1.0).curve(2.9, 0.3, 2.6, -0.3, 1.9, -0.9).stroke,
        ]),
        ("O", 3.1 + next, [
            sweep.stroke,
            NibPath(1.2, 5.55).line(2.0, 6.2).curve(2.8, 5.5, 3.1, 4.6, 3.1, 3.3).line(3.1, 1.6).line(1.7, 0.4).stroke,
            rule(1.55, 5.2, 1.3),
        ]),
        ("P", 2.9 + next, [
            NibPath(0, 5.35).line(0.75, 6.0).line(0.75, -1.4).stroke,
            NibPath(0.95, 5.3).line(1.9, 6.1).line(2.9, 4.9).line(2.9, 3.2).line(1.8, 2.28).stroke,
            NibPath(0.35, 3.0).line(1.3, 2.75).line(1.8, 2.28).stroke,
        ]),
        ("Q", 3.1 + next, [
            sweep.stroke,
            NibPath(1.2, 5.55).line(2.0, 6.2).curve(2.8, 5.5, 3.1, 4.6, 3.1, 3.3).line(3.1, 1.6).line(1.7, 0.4).stroke,
            NibPath(1.6, 1.4).line(2.9, -0.15).line(3.5, 0.35).stroke,
        ]),
        ("R", 2.8 + next, [
            pillar(0.75),
            NibPath(0.95, 5.3).line(1.9, 6.1).line(2.8, 5.03).line(2.8, 4.4).line(1.6, 3.4).stroke,
            NibPath(1.6, 3.4).line(2.8, 1.97).foot(2.8).stroke,
        ]),
        ("S", 2.6 + next, [
            NibPath(1.7, 6.2).curve(0.9, 5.8, 0.4, 5.4, 0.4, 4.8).curve(0.4, 3.9, 2.6, 3.4, 2.6, 2.0).curve(2.6, 1.2, 2.0, 0.8, 1.5, 0.4).stroke,
            NibPath(1.7, 6.2).line(2.5, 5.25).stroke,
            NibPath(0.1, 1.5).line(1.0, 0.43).line(1.5, 0.4).stroke,
        ]),
        ("T", 2.6 + next, [
            NibPath(1.4, 5.6).curve(0.4, 4.8, 0, 4.0, 0, 3.0).curve(0, 1.8, 0.6, 0.9, 1.7, 0.4).line(2.8, 1.32).stroke,
            NibPath(-0.1, 5.4).curve(0.8, 6.9, 1.8, 5.2, 3.0, 6.35).stroke,
            NibPath(1.75, 5.6).line(1.75, 1.6).stroke,
        ]),
        ("U", 2.8 + next, [
            NibPath(-0.1, 5.35).line(0.75, 6.05).line(0.75, 1.55).line(1.7, 0.42).line(2.8, 1.34).stroke,
            NibPath(2.05, 6.0).line(2.8, 5.1).foot(2.8).stroke,
        ]),
        ("V", 2.9 + next, [
            NibPath(-0.1, 5.35).line(0.75, 6.05).line(0.75, 1.55).line(1.7, 0.42).stroke,
            NibPath(1.9, 6.2).line(2.9, 5.0).line(2.9, 1.43).line(1.7, 0.42).stroke,
        ]),
        ("W", 4.3 + next, [
            NibPath(-0.1, 5.35).line(0.75, 6.05).line(0.75, 1.4).line(1.55, 0.45).line(2.5, 1.25).stroke,
            NibPath(1.65, 5.35).line(2.5, 6.05).line(2.5, 1.4).line(3.3, 0.45).stroke,
            NibPath(3.45, 6.2).line(4.3, 5.2).line(4.3, 1.3).line(3.3, 0.45).stroke,
        ]),
        ("X", 2.8 + next, [
            NibPath(-0.1, 5.35).line(0.75, 6.05).line(2.7, 1.2).line(3.3, 1.5).stroke,
            NibPath(2.9, 6.2).curve(1.9, 5.0, 1.4, 2.0, 0.1, 0.5).stroke,
            NibPath(0.5, 3.3).line(2.7, 3.3).stroke,
        ]),
        ("Y", 2.8 + next, [
            NibPath(-0.1, 5.35).line(0.75, 6.05).line(0.75, 3.0).line(1.6, 2.0).line(2.8, 3.0).stroke,
            NibPath(2.05, 6.2).line(2.8, 5.3).line(2.8, 1.4).curve(2.8, 0.2, 1.9, -0.6, 0.7, -1.4).stroke,
        ]),
        ("Z", 2.5 + next, [
            NibPath(-0.1, 5.2).line(0.3, 5.9).line(2.5, 5.9).line(0.2, 0.5).stroke,
            NibPath(0.2, 0.5).curve(1.0, 1.0, 1.6, 0.1, 2.8, 0.85).stroke,
            NibPath(0.5, 3.2).line(2.1, 3.2).stroke,
        ]),
    ]

    // MARK: Numbers and marks

    private static let figures: [(String, Double, [NibStroke])] = [
        ("0", stem + next, [leftBowl(), rightBowl()]),
        ("1", 0.3 + next, [NibPath(-0.55, 4.0).line(0.15, 4.6).line(0.15, 0.4).stroke]),
        ("2", 1.4 + next, [
            NibPath(0, 3.9).line(0.75, 4.55).line(1.4, 3.75).line(1.4, 3.2).curve(1.3, 2.2, 0.6, 1.5, 0.05, 0.5).stroke,
            NibPath(0.05, 0.5).line(1.55, 0.5).stroke,
        ]),
        ("3", 1.45 + next, [
            NibPath(0, 3.95).line(0.75, 4.6).line(1.4, 3.8).line(1.4, 3.4).line(0.65, 2.75).stroke,
            NibPath(0.65, 2.75).line(1.45, 1.8).line(1.45, 1.05).line(0.7, 0.42).stroke,
            NibPath(0, 1.22).line(0.7, 0.42).stroke,
        ]),
        ("4", 1.6 + next, [
            NibPath(1.0, 4.6).line(0, 1.75).line(1.8, 1.75).stroke,
            NibPath(1.2, 3.1).line(1.2, 0.4).stroke,
        ]),
        ("5", 1.45 + next, [
            NibPath(0.2, 4.5).line(0.2, 2.95).line(0.6, 3.05).line(1.45, 2.05).line(1.45, 1.05).line(0.7, 0.42).stroke,
            NibPath(0.2, 4.5).line(1.45, 4.5).stroke,
            NibPath(0, 1.22).line(0.7, 0.42).stroke,
        ]),
        ("6", stem + next, [
            NibPath(1.2, 4.6).line(0, 3.59).line(0, 1.29).line(0.75, 0.4).stroke,
            NibPath(0.15, 2.5).line(0.75, 3.0).line(stem, 2.1).line(stem, 1.03).line(0.75, 0.4).stroke,
        ]),
        ("7", 1.4 + next, [
            NibPath(-0.1, 4.2).line(0.2, 4.55).line(1.45, 4.55).curve(0.9, 3.2, 0.5, 2.2, 0.45, 0.4).stroke,
        ]),
        ("8", stem + next, [
            NibPath(0.75, 4.6).line(0.05, 4.01).line(0.05, 3.45).line(1.45, 1.8).line(1.45, 0.99).line(0.75, 0.4).stroke,
            NibPath(0.75, 4.6).line(1.4, 3.83).line(1.4, 3.35).line(0, 1.9).line(0, 1.29).line(0.75, 0.4).stroke,
        ]),
        ("9", stem + next, [
            NibPath(0.75, 4.6).line(0, 3.97).line(0, 2.9).line(0.75, 2.0).line(1.35, 2.5).stroke,
            NibPath(0.75, 4.6).line(stem, 3.71).line(stem, 1.41).line(0.3, 0.4).stroke,
        ]),
        (".", 0.3 + next, [NibPath(-0.2, 0.9).line(0.22, 0.4).stroke]),
        (",", 0.3 + next, [NibPath(-0.2, 0.9).line(0.22, 0.4).line(-0.2, -0.7).stroke]),
        (":", 0.3 + next, [NibPath(-0.2, 3.6).line(0.22, 3.1).stroke, NibPath(-0.2, 0.9).line(0.22, 0.4).stroke]),
        (";", 0.3 + next, [NibPath(-0.2, 3.6).line(0.22, 3.1).stroke, NibPath(-0.2, 0.9).line(0.22, 0.4).line(-0.2, -0.7).stroke]),
        ("!", 0.3 + next, [NibPath(0, 6.5).line(0, 2.2).stroke, NibPath(-0.2, 0.9).line(0.22, 0.4).stroke]),
        ("?", 1.4 + next, [
            NibPath(0, 5.4).line(0.75, 6.05).line(1.4, 5.25).line(1.4, 4.5).line(0.6, 3.7).line(0.6, 2.2).stroke,
            NibPath(0.4, 0.9).line(0.82, 0.4).stroke,
        ]),
        ("-", 1.2 + next, [NibPath(-0.1, 2.5).line(1.2, 2.5).stroke]),
        ("'", 0.2 + next, [NibPath(0.1, 6.5).line(-0.1, 5.3).stroke]),
        ("\"", 1.2 + next, [NibPath(0.1, 6.5).line(-0.1, 5.3).stroke, NibPath(1.1, 6.5).line(0.9, 5.3).stroke]),
        ("(", 0.8 + next, [NibPath(0.9, 6.4).curve(-0.3, 4.8, -0.3, 1.2, 0.9, -0.6).stroke]),
        (")", 0.8 + next, [NibPath(0, 6.4).curve(1.2, 4.8, 1.2, 1.2, 0, -0.6).stroke]),
        ("&", 2.9 + next, [
            NibPath(1.5, 6.1).line(0.75, 5.47).line(0.75, 4.8).line(2.9, 1.2).line(3.3, 0.7).stroke,
            NibPath(1.5, 6.1).line(2.1, 5.38).line(2.1, 4.8).line(0.1, 2.9).stroke,
            NibPath(0.3, 3.1).line(0.1, 2.9).line(0.1, 1.35).line(0.9, 0.4).line(3.0, 2.7).stroke,
        ]),
        ("/", 1.5 + next, [NibPath(1.5, 6.5).line(0, -0.3).stroke]),
        ("«", 2.4 + next, [
            NibPath(0.75, 3.9).line(0, 3.2).line(0.75, 1.9).stroke,
            NibPath(2.5, 3.9).line(1.75, 3.2).line(2.5, 1.9).stroke,
        ]),
        ("»", 2.4 + next, [
            NibPath(0, 3.9).line(0.75, 2.6).line(0, 1.9).stroke,
            NibPath(1.75, 3.9).line(2.5, 2.6).line(1.75, 1.9).stroke,
        ]),
        ("+", 1.9 + next, [NibPath(0, 2.5).line(1.9, 2.5).stroke, NibPath(0.95, 3.8).line(0.95, 1.2).stroke]),
        ("=", 1.7 + next, [NibPath(0, 3.3).line(1.7, 3.3).stroke, NibPath(0, 1.7).line(1.7, 1.7).stroke]),
        ("*", 1.6 + next, [
            NibPath(0.8, 6.5).line(0.8, 4.3).hairline,
            NibPath(-0.15, 5.95).line(1.75, 4.85).hairline,
            NibPath(1.75, 5.95).line(-0.15, 4.85).hairline,
        ]),
        ("·", 0.3 + next, [NibPath(-0.1, 2.62).line(0.12, 2.36).stroke]),
        ("•", 0.5 + next, [NibPath(0, 2.82).line(0.52, 2.2).stroke]),
    ]

    // MARK: Accents

    /// An accent's strokes around x 0, its lowest ink just above a small letter.
    private static let accents: [Unicode.Scalar: [NibStroke]] = [
        "\u{301}": [NibPath(0.4, 6.75).line(-0.15, 5.75).stroke],
        "\u{300}": [NibPath(-0.5, 6.65).line(0.25, 5.76).stroke],
        "\u{302}": [NibPath(-0.65, 5.75).line(0, 6.3).line(0.45, 5.75).stroke],
        "\u{303}": [NibPath(-0.95, 5.65).line(-0.45, 6.07).line(0.35, 5.7).line(0.95, 6.2).stroke],
        "\u{308}": [NibPath(-0.75, 6.3).line(-0.45, 5.94).stroke, NibPath(0.45, 6.3).line(0.75, 5.94).stroke],
    ]
    private static let cedilla = NibPath(0.05, 0.2).line(0.05, -0.35).line(0.4, -0.75).line(-0.25, -1.3).stroke

    /// A letter with its accent: the plain letter's strokes, then the accent's over its middle.
    private static func marked(_ character: Character, in letters: [String: BroadLetter]) -> BroadLetter? {
        let parts = Array(String(character).decomposedStringWithCanonicalMapping.unicodeScalars)
        guard parts.count == 2, var letter = letters[String(parts[0])] else { return nil }
        let isCapital = capitals.unicodeScalars.contains(parts[0])
        if parts[1] == "\u{327}" {
            letter.strokes.append(cedilla.moved(x: isCapital ? 1.6 : 0.75))
        } else if let accent = accents[parts[1]] {
            // í has no dot: the accent takes its place.
            if parts[0] == "i" { letter.strokes.removeLast() }
            let middle = parts[0] == "i" ? 0 : (letter.advance - next) / 2
            letter.strokes += accent.map { $0.moved(x: middle, y: isCapital ? 1.6 : 0) }
        } else { return nil }
        letter.name = String(character)
        return letter
    }
}
