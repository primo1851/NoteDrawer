import Foundation

/// The twelve signs of the tropical zodiac, 30° each from the March equinox.
enum ZodiacSign: Int, CaseIterable {
    case aries, taurus, gemini, cancer, leo, virgo, libra, scorpio, sagittarius, capricorn, aquarius, pisces

    var name: String {
        ["Aries", "Taurus", "Gemini", "Cancer", "Leo", "Virgo", "Libra", "Scorpio",
         "Sagittarius", "Capricorn", "Aquarius", "Pisces"][rawValue]
    }

    /// The sign's glyph, with the text presentation selector so it never draws as an emoji.
    var glyph: String {
        ["♈︎", "♉︎", "♊︎", "♋︎", "♌︎", "♍︎", "♎︎", "♏︎", "♐︎", "♑︎", "♒︎", "♓︎"][rawValue]
    }

    static func at(longitude: Double) -> ZodiacSign {
        ZodiacSign(rawValue: Int(MoonPosition.normalized(longitude) / 30) % 12) ?? .aries
    }
}

/// The planet that rules each day of the week, Sunday first.
enum DayRuler: Int, CaseIterable {
    case sun, moon, mars, mercury, jupiter, venus, saturn

    var name: String { ["Sun", "Moon", "Mars", "Mercury", "Jupiter", "Venus", "Saturn"][rawValue] }

    /// "Day of the Moon", "Day of Saturn".
    var dayTitle: String { self == .sun || self == .moon ? "Day of the \(name)" : "Day of \(name)" }

    var glyph: String { ["☉", "☽", "♂", "☿", "♃", "♀", "♄"][rawValue] }

    static func of(_ date: Date, calendar: Calendar) -> DayRuler {
        DayRuler(rawValue: (calendar.component(.weekday, from: date) - 1) % 7) ?? .sun
    }
}

/// Today's sky on Home (KAN-130): the moon, its sign and the next one, the day's ruler.
struct SkyToday: Equatable {
    let moon: MoonToday
    let sign: ZodiacSign
    let nextSign: ZodiacSign
    /// When the Moon enters `nextSign`, to the minute.
    let ingress: Date
    let ruler: DayRuler

    static func make(at moment: Date, hemisphere: Hemisphere, calendar: Calendar) -> SkyToday {
        let sign = ZodiacSign.at(longitude: MoonPosition.longitude(at: moment))
        // Step forward two hours at a time to the first moment in another sign, then halve.
        var low = moment, high = moment
        let limit = moment.addingTimeInterval(3 * 86_400)
        while high < limit {
            high = high.addingTimeInterval(2 * 3600)
            if ZodiacSign.at(longitude: MoonPosition.longitude(at: high)) != sign { break }
            low = high
        }
        while high.timeIntervalSince(low) > 30 {
            let middle = low.addingTimeInterval(high.timeIntervalSince(low) / 2)
            if ZodiacSign.at(longitude: MoonPosition.longitude(at: middle)) == sign { low = middle } else { high = middle }
        }
        return SkyToday(moon: MoonToday.make(at: moment, hemisphere: hemisphere, calendar: calendar),
                        sign: sign,
                        nextSign: ZodiacSign.at(longitude: MoonPosition.longitude(at: high)),
                        ingress: high,
                        ruler: DayRuler.of(moment, calendar: calendar))
    }

    /// When an open card should work the sky out again: at the ingress, or ten minutes on so the
    /// light and the countdowns stay current, whichever comes first.
    func refreshDate(after now: Date) -> Date {
        let soon = now.addingTimeInterval(600)
        return ingress > now && ingress < soon ? ingress : soon
    }

    /// "Moon in Gemini".
    var signLine: String { "Moon in \(sign.name)" }

    /// "enters Cancer today, 4:12 pm", "tomorrow, 4:12 pm" or "on Wednesday, 4:12 pm".
    func ingressLine(now: Date, calendar: Calendar) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                           to: calendar.startOfDay(for: ingress)).day ?? 0
        let time = Self.formatter("h:mm a", calendar: calendar).string(from: ingress)
        let day: String
        switch days {
        case ..<1: day = "today"
        case 1: day = "tomorrow"
        default: day = "on " + Self.formatter("EEEE", calendar: calendar).string(from: ingress)
        }
        return "enters \(nextSign.name) \(day), \(time)"
    }

    /// "86% lit · full moon in 3 days".
    func phaseLine(calendar: Calendar) -> String {
        guard let next = moon.nextPhaseText(calendar: calendar) else { return moon.litText }
        return "\(moon.litText) · \(next.prefix(1).lowercased())\(next.dropFirst())"
    }

    /// "Yule in 3 days", or nil when no sabbat is known.
    func sabbatLine(calendar: Calendar) -> String? { moon.sabbatText(calendar: calendar) }

    /// The whole card as one sentence for VoiceOver.
    func accessibilityText(now: Date, calendar: Calendar) -> String {
        var parts = ["\(moon.phaseName), \(Int((moon.illumination * 100).rounded())) percent lit"
                     + (moon.nextPhaseText(calendar: calendar).map { ", \($0.lowercased())" } ?? "") + "."]
        parts.append("\(signLine), \(ingressLine(now: now, calendar: calendar)).")
        parts.append(ruler.dayTitle + ".")
        if let sabbat = sabbatLine(calendar: calendar) { parts.append(sabbat + ".") }
        return parts.joined(separator: " ")
    }

    /// "Monday, the 21st of December", in fixed English wording.
    static func heading(_ date: Date, calendar: Calendar) -> String {
        let day = calendar.component(.day, from: date)
        let suffix: String
        switch (day % 100, day % 10) {
        case (11...13, _): suffix = "th"
        case (_, 1): suffix = "st"
        case (_, 2): suffix = "nd"
        case (_, 3): suffix = "rd"
        default: suffix = "th"
        }
        let weekday = formatter("EEEE", calendar: calendar).string(from: date)
        let month = formatter("MMMM", calendar: calendar).string(from: date)
        return "\(weekday), the \(day)\(suffix) of \(month)"
    }

    private static func formatter(_ format: String, calendar: Calendar) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.amSymbol = "am"
        formatter.pmSymbol = "pm"
        formatter.dateFormat = format
        return formatter
    }
}
