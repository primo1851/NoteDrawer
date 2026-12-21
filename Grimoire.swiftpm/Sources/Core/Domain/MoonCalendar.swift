import Foundation

// The moon and sabbat calendar (E11): each day's moon, the eight sabbats for either hemisphere,
// and the pages made that day.

enum Hemisphere: String, CaseIterable, Identifiable, Codable {
    case northern = "Northern", southern = "Southern"
    var id: String { rawValue }
}

/// The mean lunar cycle, for a journal heading and as a fallback; moved here from the templates
/// so the moon widget can be built from this file alone (E14).
enum MoonPhase {
    static let names = ["New moon", "Waxing crescent", "First quarter", "Waxing gibbous",
                        "Full moon", "Waning gibbous", "Last quarter", "Waning crescent"]
    static let synodicDays = 29.530588853
    /// A new moon on 6 January 2000 at 18:14 UTC.
    static let reference = Date(timeIntervalSince1970: 947_182_440)

    /// How far through the lunar cycle a moment is, 0 at new moon and 0.5 at full moon.
    /// A mean cycle, so it can be off by up to about a day; fine for a journal heading.
    static func fraction(at date: Date) -> Double {
        let days = date.timeIntervalSince(reference) / 86_400
        let cycles = days / synodicDays
        let f = cycles - floor(cycles)
        return f.isFinite ? f : 0
    }
    static func name(at date: Date) -> String { names[Int((fraction(at: date) * 8).rounded()) % 8] }
    static func illumination(at date: Date) -> Double { (1 - cos(2 * Double.pi * fraction(at: date))) / 2 }
}

/// The four principal phases, timed with the main terms of Meeus, Astronomical Algorithms,
/// chapter 49: within a few minutes for centuries either side of 2000.
enum LunarPhase: Int, CaseIterable {
    case new = 0, firstQuarter, full, lastQuarter

    var name: String { ["New moon", "First quarter", "Full moon", "Last quarter"][rawValue] }

    /// Julian Ephemeris Day of this phase in lunation `cycle`, 0 being the new moon of 6 January 2000.
    static func julianDay(_ phase: LunarPhase, cycle: Int) -> Double {
        let k = Double(cycle) + Double(phase.rawValue) / 4
        let t = k / 1236.85
        var jde = 2451550.09766 + 29.530588861 * k + 0.00015437 * t * t - 0.000000150 * t * t * t + 0.00000000073 * t * t * t * t
        let e = 1 - 0.002516 * t - 0.0000074 * t * t
        func rad(_ d: Double) -> Double { d.truncatingRemainder(dividingBy: 360) * .pi / 180 }
        let m = rad(2.5534 + 29.10535670 * k - 0.0000014 * t * t - 0.00000011 * t * t * t)
        let mp = rad(201.5643 + 385.81693528 * k + 0.0107582 * t * t + 0.00001238 * t * t * t - 0.000000058 * t * t * t * t)
        let f = rad(160.7108 + 390.67050284 * k - 0.0016118 * t * t - 0.00000227 * t * t * t + 0.000000011 * t * t * t * t)
        let o = rad(124.7746 - 1.56375588 * k + 0.0020672 * t * t + 0.00000215 * t * t * t)
        switch phase {
        case .new, .full:
            let new = phase == .new
            jde += (new ? -0.40720 : -0.40614) * sin(mp) + (new ? 0.17241 : 0.17302) * e * sin(m)
                + (new ? 0.01608 : 0.01614) * sin(2 * mp) + (new ? 0.01039 : 0.01043) * sin(2 * f)
                + (new ? 0.00739 : 0.00734) * e * sin(mp - m) - (new ? 0.00514 : 0.00515) * e * sin(mp + m)
                + (new ? 0.00208 : 0.00209) * e * e * sin(2 * m) - 0.00111 * sin(mp - 2 * f) - 0.00057 * sin(mp + 2 * f)
                + 0.00056 * e * sin(2 * mp + m) - 0.00042 * sin(3 * mp) + 0.00042 * e * sin(m + 2 * f)
                + 0.00038 * e * sin(m - 2 * f) - 0.00024 * e * sin(2 * mp - m) - 0.00017 * sin(o)
        case .firstQuarter, .lastQuarter:
            jde += -0.62801 * sin(mp) + 0.17172 * e * sin(m) - 0.01183 * e * sin(mp + m) + 0.00862 * sin(2 * mp)
                + 0.00804 * sin(2 * f) + 0.00454 * e * sin(mp - m) + 0.00204 * e * e * sin(2 * m)
                - 0.00180 * sin(mp - 2 * f) - 0.00070 * sin(mp + 2 * f) - 0.00040 * sin(3 * mp)
                - 0.00034 * e * sin(2 * mp - m) + 0.00032 * e * sin(m + 2 * f) + 0.00032 * e * sin(m - 2 * f)
                - 0.00028 * e * e * sin(mp + 2 * m) + 0.00027 * e * sin(2 * mp + m) - 0.00017 * sin(o)
            let w = 0.00306 - 0.00038 * e * cos(m) + 0.00026 * cos(mp) - 0.00002 * cos(mp - m)
                + 0.00002 * cos(mp + m) + 0.00002 * cos(2 * f)
            jde += phase == .firstQuarter ? w : -w
        }
        return jde
    }

    static func date(julianDay jd: Double) -> Date { Date(timeIntervalSince1970: (jd - 2440587.5) * 86_400) }

    static func date(_ phase: LunarPhase, cycle: Int) -> Date { date(julianDay: julianDay(phase, cycle: cycle)) }

    /// The lunation a moment falls near, counted from January 2000.
    static func cycle(near date: Date) -> Int {
        Int((date.timeIntervalSince(MoonPhase.reference) / 86_400 / MoonPhase.synodicDays).rounded(.down))
    }

    /// Every principal phase from `start` up to `end`, in order.
    static func phases(from start: Date, to end: Date) -> [(phase: LunarPhase, date: Date)] {
        guard start < end else { return [] }
        var out: [(phase: LunarPhase, date: Date)] = []
        for k in (cycle(near: start) - 1)...(cycle(near: end) + 1) {
            for phase in LunarPhase.allCases {
                let when = date(phase, cycle: k)
                if when >= start && when < end { out.append((phase, when)) }
            }
        }
        return out.sorted { $0.date < $1.date }
    }

    /// The stretch a moment is in, named from the last principal phase before it (E17): the
    /// true quarters do not fall at exactly a quarter of the lunation, so a share of the cycle
    /// called the day before first quarter "waxing gibbous".
    static func stretchName(at moment: Date) -> (name: String, waxing: Bool) {
        let last = phases(from: moment.addingTimeInterval(-10 * 86_400), to: moment).last?.phase
        switch last {
        case .new?: return ("Waxing crescent", true)
        case .firstQuarter?: return ("Waxing gibbous", true)
        case .full?: return ("Waning gibbous", false)
        case .lastQuarter?: return ("Waning crescent", false)
        case nil:
            let f = fraction(at: moment)
            return (MoonPhase.names[Int((f * 8).rounded()) % 8], f < 0.5)
        }
    }

    /// How far through the true lunation a moment is: 0 at new moon, 0.5 near full.
    static func fraction(at moment: Date) -> Double {
        let k = cycle(near: moment)
        for c in (k - 1)...(k + 1) {
            let a = date(.new, cycle: c), b = date(.new, cycle: c + 1)
            if moment >= a && moment < b { return moment.timeIntervalSince(a) / b.timeIntervalSince(a) }
        }
        return MoonPhase.fraction(at: moment)
    }
}

enum Sabbat: String, CaseIterable, Identifiable {
    case imbolc, ostara, beltane, litha, lammas, mabon, samhain, yule
    var id: String { rawValue }
    var name: String {
        switch self {
        case .imbolc: return "Imbolc"
        case .ostara: return "Ostara"
        case .beltane: return "Beltane"
        case .litha: return "Litha"
        case .lammas: return "Lammas"
        case .mabon: return "Mabon"
        case .samhain: return "Samhain"
        case .yule: return "Yule"
        }
    }
    var meaning: String {
        switch self {
        case .imbolc: return "First stirrings of spring; candles, brigid's crosses, cleansing."
        case .ostara: return "Spring equinox; balance, seeds and new beginnings."
        case .beltane: return "Height of spring; fire, fertility and flowers."
        case .litha: return "Midsummer solstice; the sun at its strongest."
        case .lammas: return "First harvest; bread, gratitude and the grain."
        case .mabon: return "Autumn equinox; second harvest and balance."
        case .samhain: return "End of the harvest; ancestors and the thinning veil."
        case .yule: return "Midwinter solstice; the return of the light."
        }
    }
}

enum SabbatCalendar {
    /// March equinox, June solstice, September equinox and December solstice of a year, from
    /// the mean values of Meeus, chapter 27: within a few minutes for years 1000 to 3000.
    static func season(_ index: Int, year: Int) -> Date {
        let y = Double(year - 2000) / 1000
        let terms: [[Double]] = [
            [2451623.80984, 365242.37404, 0.05169, -0.00411, -0.00057],
            [2451716.56767, 365241.62603, 0.00325, 0.00888, -0.00030],
            [2451810.21715, 365242.01767, -0.11575, 0.00337, 0.00078],
            [2451900.05952, 365242.74049, -0.06223, -0.00823, 0.00032],
        ]
        let c = terms[max(0, min(3, index))]
        return LunarPhase.date(julianDay: c[0] + c[1] * y + c[2] * y * y + c[3] * y * y * y + c[4] * y * y * y * y)
    }

    /// The day of each sabbat in a year, in the calendar's time zone, earliest first. In the
    /// southern hemisphere the wheel turns half a year: Samhain falls at the end of April.
    static func days(year: Int, hemisphere: Hemisphere, calendar: Calendar) -> [(sabbat: Sabbat, day: Date)] {
        func fixed(_ month: Int, _ day: Int) -> Date? {
            calendar.date(from: DateComponents(year: year, month: month, day: day))
        }
        func solar(_ index: Int) -> Date { calendar.startOfDay(for: season(index, year: year)) }
        let list: [(Sabbat, Date?)]
        switch hemisphere {
        case .northern:
            list = [(.imbolc, fixed(2, 1)), (.ostara, solar(0)), (.beltane, fixed(5, 1)), (.litha, solar(1)),
                    (.lammas, fixed(8, 1)), (.mabon, solar(2)), (.samhain, fixed(10, 31)), (.yule, solar(3))]
        case .southern:
            list = [(.lammas, fixed(2, 1)), (.mabon, solar(0)), (.samhain, fixed(4, 30)), (.yule, solar(1)),
                    (.imbolc, fixed(8, 1)), (.ostara, solar(2)), (.beltane, fixed(10, 31)), (.litha, solar(3))]
        }
        return list.compactMap { item -> (sabbat: Sabbat, day: Date)? in
            guard let day = item.1 else { return nil }
            return (sabbat: item.0, day: day)
        }.sorted { $0.day < $1.day }
    }
}

/// A page and the day it was made, read without its artwork.
struct DatedPage: Equatable, Identifiable {
    var address: PageAddress
    var notebookTitle: String
    var name: String
    /// Its place in the notebook, from 1.
    var number: Int
    var created: Date
    var id: String { address.id }
    /// The page's name, or its number when it was never named.
    var title: String { name.isEmpty || name == "Page" ? "Page \(number)" : name }

    /// The dated pages of a notebook, in page order. Pages from before dates were kept have none.
    static func all(in document: DomainDocument) -> [DatedPage] {
        document.pages.enumerated().compactMap { index, page in
            page.created.map {
                DatedPage(address: PageAddress(notebookID: document.id, pageID: page.id), notebookTitle: document.title,
                          name: page.name, number: index + 1, created: $0)
            }
        }
    }
}

/// One notebook's pages for a day of the calendar.
struct CalendarNotebook: Equatable, Identifiable {
    var id: UUID
    var title: String
    var pages: [DatedPage]
}

/// One day of the calendar.
struct MoonCalendarDay: Equatable, Identifiable {
    var day: Date
    /// The phase the day is under: a principal phase on its own day, otherwise the stretch between.
    var phaseName: String
    var illumination: Double
    /// Waxing from new to full.
    var waxing: Bool
    var principal: LunarPhase?
    var sabbat: Sabbat?
    var pages: [DatedPage]
    var id: Date { day }
}

enum MoonCalendar {
    /// The days of the month holding `date`, each with its moon, sabbat and the pages made that day.
    static func month(containing date: Date, hemisphere: Hemisphere, calendar: Calendar,
                      pages: [DatedPage]) -> [MoonCalendarDay] {
        guard let interval = calendar.dateInterval(of: .month, for: date) else { return [] }
        let principal = LunarPhase.phases(from: interval.start, to: interval.end)
        let year = calendar.component(.year, from: interval.start)
        let sabbats = SabbatCalendar.days(year: year, hemisphere: hemisphere, calendar: calendar)
        var out: [MoonCalendarDay] = []
        var day = interval.start
        while day < interval.end {
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            let main = principal.first { $0.date >= day && $0.date < next }?.phase
            let noon = day.addingTimeInterval(next.timeIntervalSince(day) / 2)
            let fraction = LunarPhase.fraction(at: noon)
            let stretch = LunarPhase.stretchName(at: noon)
            let name = main?.name ?? stretch.name
            let made = pages.filter { $0.created >= day && $0.created < next }
            out.append(MoonCalendarDay(day: day, phaseName: name, illumination: (1 - cos(2 * .pi * fraction)) / 2,
                                       waxing: stretch.waxing, principal: main,
                                       sabbat: sabbats.first { calendar.isDate($0.day, inSameDayAs: day) }?.sabbat,
                                       pages: made))
            day = next
        }
        return out
    }

    /// A day's pages by notebook: the open one first, then the rest by title, each in the order made.
    static func notebooks(_ pages: [DatedPage], open: UUID) -> [CalendarNotebook] {
        Dictionary(grouping: pages, by: \.address.notebookID).map { id, pages in
            CalendarNotebook(id: id, title: pages[0].notebookTitle,
                             pages: pages.sorted { ($0.created, $0.number) < ($1.created, $1.number) })
        }.sorted { a, b in
            if a.id == open || b.id == open { return a.id == open && b.id != open }
            let order = a.title.localizedStandardCompare(b.title)
            return order == .orderedSame ? a.id.uuidString < b.id.uuidString : order == .orderedAscending
        }
    }

    /// The SF Symbol for a phase name.
    static func symbol(_ name: String) -> String {
        switch name {
        case "New moon": return "moonphase.new.moon"
        case "Waxing crescent": return "moonphase.waxing.crescent"
        case "First quarter": return "moonphase.first.quarter"
        case "Waxing gibbous": return "moonphase.waxing.gibbous"
        case "Full moon": return "moonphase.full.moon"
        case "Waning gibbous": return "moonphase.waning.gibbous"
        case "Last quarter": return "moonphase.last.quarter"
        default: return "moonphase.waning.crescent"
        }
    }
}
