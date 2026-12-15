import Foundation

// Today's moon in a few words (E14), for the moon widget and the "Today's moon" Shortcut. Built
// from MoonCalendar.swift alone, so the widget extension compiles just these two files.

struct MoonToday: Equatable {
    var day: Date
    var phaseName: String
    var illumination: Double
    var waxing: Bool
    var nextFull: Date?
    var nextNew: Date?
    var nextSabbat: Sabbat?
    var nextSabbatDay: Date?

    /// The SF Symbol for the phase.
    var symbol: String { MoonCalendar.symbol(phaseName) }

    /// "78% lit".
    var litText: String { "\(Int((illumination * 100).rounded()))% lit" }

    static func make(at moment: Date, hemisphere: Hemisphere, calendar: Calendar) -> MoonToday {
        let day = calendar.startOfDay(for: moment)
        let month = MoonCalendar.month(containing: moment, hemisphere: hemisphere, calendar: calendar, pages: [])
        let today = month.first { calendar.isDate($0.day, inSameDayAs: moment) }
        let fraction = LunarPhase.fraction(at: moment)
        let ahead = LunarPhase.phases(from: day, to: day.addingTimeInterval(40 * 86_400))
        // A phase earlier today still counts as today's.
        let nextFull = ahead.first { $0.phase == .full }?.date
        let nextNew = ahead.first { $0.phase == .new }?.date
        let year = calendar.component(.year, from: day)
        let sabbats = (SabbatCalendar.days(year: year, hemisphere: hemisphere, calendar: calendar)
                       + SabbatCalendar.days(year: year + 1, hemisphere: hemisphere, calendar: calendar))
            .first { $0.day >= day }
        return MoonToday(day: day,
                         phaseName: today?.phaseName ?? MoonPhase.name(at: moment),
                         illumination: today?.illumination ?? (1 - cos(2 * .pi * fraction)) / 2,
                         waxing: today?.waxing ?? (fraction < 0.5),
                         nextFull: nextFull, nextNew: nextNew,
                         nextSabbat: sabbats?.sabbat, nextSabbatDay: sabbats?.day)
    }

    /// "today", "tomorrow", "in 5 days".
    static func when(_ date: Date, from day: Date, calendar: Calendar) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: day), to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case ..<1: return "today"
        case 1: return "tomorrow"
        default: return "in \(days) days"
        }
    }

    /// The next full or new moon, whichever comes first, as "Full moon in 3 days".
    func nextPhaseText(calendar: Calendar) -> String? {
        let options = [(LunarPhase.full, nextFull), (LunarPhase.new, nextNew)].compactMap { item -> (LunarPhase, Date)? in
            guard let date = item.1 else { return nil }
            return (item.0, date)
        }
        guard let next = options.min(by: { $0.1 < $1.1 }) else { return nil }
        // Today's own phase is already the name; say the one after.
        if next.0.name == phaseName, let other = options.first(where: { $0.0 != next.0 }) {
            return "\(other.0.name) \(Self.when(other.1, from: day, calendar: calendar))"
        }
        return "\(next.0.name) \(Self.when(next.1, from: day, calendar: calendar))"
    }

    func sabbatText(calendar: Calendar) -> String? {
        guard let sabbat = nextSabbat, let when = nextSabbatDay else { return nil }
        return "\(sabbat.name) \(Self.when(when, from: day, calendar: calendar))"
    }

    /// One sentence for Siri and Shortcuts: "Waxing gibbous, 78% lit. Full moon in 3 days. Yule in 6 days."
    func sentence(calendar: Calendar) -> String {
        var parts = ["\(phaseName), \(litText)."]
        if let next = nextPhaseText(calendar: calendar) { parts.append(next + ".") }
        if let sabbat = sabbatText(calendar: calendar) { parts.append(sabbat + ".") }
        return parts.joined(separator: " ")
    }
}
