import Foundation

/// How long iron gall ink takes to darken (KAN-148). It goes on pale and turns nearly black as the
/// air reaches it; the real ink takes hours to days.
enum InkDryingPace: String, CaseIterable, Identifiable, Hashable {
    case minutes = "Minutes", hours = "Hours", days = "Days"
    var id: String { rawValue }

    static let key = "grimoire.ink.ironGall"
    /// Stored when the owner wants the ink dark at once.
    static let atOnce = "At once"

    /// Seconds from pale to dry.
    var duration: Double {
        switch self {
        case .minutes: return 10 * 60
        case .hours: return 12 * 3600
        case .days: return 5 * 24 * 3600
        }
    }
    /// Seconds between two shades the eye can hardly tell apart, so a page redraws no more often.
    var step: Double { duration / 60 }

    var detail: String {
        switch self {
        case .minutes: return "Nearly black after ten minutes."
        case .hours: return "Written in the morning, nearly black by evening."
        case .days: return "Nearly black after five days, as on paper."
        }
    }

    /// Unset means hours; "At once" and anything unknown mean ink that is dark from the start.
    static func chosen(in defaults: UserDefaults = .standard) -> InkDryingPace? {
        guard let saved = defaults.string(forKey: key) else { return .hours }
        return InkDryingPace(rawValue: saved)
    }
}

/// How saved ink is shown at this moment. It only ever changes the look of a page: the strokes
/// saved in the notebook stay as they were written.
struct InkLook: Hashable {
    /// Light and dark within strokes (KAN-147).
    var shades = true
    /// How fast iron gall ink darkens; nil shows it dry.
    var drying: InkDryingPace? = nil
    /// The moment the page is looked at, in seconds since the reference date. Without one, all ink
    /// is long dry.
    var moment = Double.infinity
    /// How many years older the page is made to look (KAN-149); 0 shows it as it is.
    var years = 0.0
    /// Whether ink takes part in that. Plain ink keeps its color, and only the paper ages.
    var ages = true

    /// The paper under the ink, and whether it changes the ink's edge (KAN-151).
    var paper = PaperFinish.smooth
    var creeps = true
    func on(_ paper: PaperFinish) -> InkLook {
        var copy = self
        copy.paper = creeps ? paper : .smooth
        return copy
    }

    /// One flat, full-strength color per stroke: for reading handwriting, and wherever ink must
    /// be as dark and easy to read as it can be.
    static let plain = InkLook(shades: false, ages: false, creeps: false)
    /// Whether nothing but the writing itself should show.
    var isPlain: Bool { !shades && !ages && !creeps }

    /// The switch for ink that behaves like ink, for the whole app.
    static let switchKey = "grimoire.ink.living"

    /// The look the settings ask for. Calm mode and Increase Contrast always show plain ink.
    static func chosen(calm: Bool, highContrast: Bool, now: Date = Date(), in defaults: UserDefaults = .standard) -> InkLook {
        guard !calm, !highContrast, defaults.object(forKey: switchKey) as? Bool ?? true else { return .plain }
        guard let pace = InkDryingPace.chosen(in: defaults) else { return InkLook() }
        // One moment per step, so that pages and their pictures are redrawn only when a shade changes.
        let seconds = now.timeIntervalSinceReferenceDate
        return InkLook(drying: pace, moment: (seconds / pace.step).rounded(.down) * pace.step)
    }

    /// The same settings at no particular moment, for ink that is dry and no longer changes.
    var settings: InkLook {
        var copy = self
        copy.moment = .infinity
        return copy
    }

    /// How far a stroke has dried, from 0 for wet to 1.
    func dryness(_ stroke: VectorInkStroke) -> Double {
        guard let drying, let written = stroke.written, moment.isFinite,
              ManuscriptInk.matching(stroke.rgba) == .ironGall, stroke.brushProfile?.pen != .pencil else { return 1 }
        let age = moment - written.timeIntervalSinceReferenceDate
        // Written after now means that the iPad's clock was changed. That says nothing about the ink,
        // so it counts as dry. A stroke is usually a little newer than the step it is drawn in.
        guard age.isFinite, age > -(drying.step + 60) else { return 1 }
        let t = min(1, max(0, age / drying.duration))
        // Quick at first, then slower, as less of the iron is left to turn.
        return 1 - (1 - t) * (1 - t)
    }
    /// Whether the stroke will look different later today.
    func isWet(_ stroke: VectorInkStroke) -> Bool { dryness(stroke) < 1 }

    /// The same look, this many years on.
    func aged(_ years: Double) -> InkLook {
        var copy = self
        copy.years = PageAge.valid(years)
        return copy
    }
    /// How much red, green and blue the paper gives back at this age, or nil for paper as it is.
    var paperWarmth: [Double]? {
        guard years > 0 else { return nil }
        let mix = PageAge.mix(years)
        return PageAge.blend(PageAge.paper[mix.stop], PageAge.paper[mix.stop + 1], mix.share)
    }

    /// The color and opacity a stroke is drawn with now.
    func ink(_ stroke: VectorInkStroke) -> [Double] {
        guard years > 0, ages, stroke.rgba.count == 4, stroke.brushProfile?.pen != .pencil,
              let colors = ManuscriptInk.matching(stroke.rgba).flatMap({ ManuscriptInk.agedColors[$0] }) else { return dried(stroke) }
        let mix = PageAge.mix(years)
        return PageAge.blend(mix.stop == 0 ? dried(stroke) : colors[mix.stop], colors[mix.stop + 1], mix.share) + [stroke.rgba[3]]
    }
    private func dried(_ stroke: VectorInkStroke) -> [Double] {
        let dry = dryness(stroke)
        guard dry < 1, stroke.rgba.count == 4 else { return stroke.rgba }
        return PageAge.blend(Self.freshIronGall, stroke.rgba, dry) + [stroke.rgba[3]]
    }

    /// Iron gall as it leaves the pen: a brownish gray, still dark enough to read with ease.
    static let freshIronGall = [0.36, 0.34, 0.35]
}

extension ManuscriptInk {
    private static let byColor = Dictionary(uniqueKeysWithValues: allCases.map { ($0.packed, $0) })
    private var packed: Int { Int(hex, radix: 16) ?? -1 }

    /// The historical ink of this exact color. Strokes keep only their color, so this knows ink on
    /// old pages, copied ink and recolored ink alike.
    static func matching(_ rgba: [Double]) -> ManuscriptInk? {
        guard rgba.count >= 3, rgba.prefix(3).allSatisfy({ $0.isFinite && (0...1).contains($0) }) else { return nil }
        let bytes = rgba.prefix(3).map { Int(($0 * 255).rounded()) }
        return byColor[bytes[0] << 16 | bytes[1] << 8 | bytes[2]]
    }
}
