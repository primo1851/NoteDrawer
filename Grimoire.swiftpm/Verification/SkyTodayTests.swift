import Foundation

/// Today's sky on Home (KAN-130): the moon's longitude against Meeus example 47.a and the
/// computed syzygies, zodiac signs, the next sign's ingress, day rulers and the date heading.
func skyTodayTest() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }
    func separation(_ a: Double, _ b: Double) -> Double {
        let d = abs((a - b).truncatingRemainder(dividingBy: 360))
        return min(d, 360 - d)
    }

    // Meeus, Astronomical Algorithms, example 47.a: 1992 April 12, 0h TD → λ = 133.162655°.
    let meeus = MoonPosition.longitude(at: at(1992, 4, 12))
    precondition(abs(meeus - 133.162655) < 0.5, "Meeus 47.a: \(meeus)")
    precondition(ZodiacSign.at(longitude: 133.16) == .leo)

    // At full moon the moon is opposite the Sun; at new moon, beside it.
    for cycle in 0...24 {
        let full = LunarPhase.date(.full, cycle: cycle)
        let fullGap = separation(MoonPosition.longitude(at: full), SunPosition.longitude(at: full))
        precondition(abs(fullGap - 180) < 1.5, "full moon \(cycle): \(fullGap)")
        let new = LunarPhase.date(.new, cycle: cycle)
        let newGap = separation(MoonPosition.longitude(at: new), SunPosition.longitude(at: new))
        precondition(newGap < 1.5, "new moon \(cycle): \(newGap)")
    }

    precondition(ZodiacSign.at(longitude: 0) == .aries)
    precondition(ZodiacSign.at(longitude: 29.99) == .aries)
    precondition(ZodiacSign.at(longitude: 30) == .taurus)
    precondition(ZodiacSign.at(longitude: 359.9) == .pisces)
    precondition(ZodiacSign.at(longitude: -0.1) == .pisces)
    precondition(ZodiacSign.at(longitude: 720.5) == .aries)
    precondition(ZodiacSign.allCases.count == 12 && ZodiacSign.cancer.name == "Cancer")

    precondition(DayRuler.of(at(2026, 12, 21, 12), calendar: calendar) == .moon)
    precondition(DayRuler.of(at(2026, 12, 26, 12), calendar: calendar) == .saturn)
    precondition(DayRuler.of(at(2026, 12, 20, 12), calendar: calendar) == .sun)
    precondition(DayRuler.moon.dayTitle == "Day of the Moon")
    precondition(DayRuler.saturn.dayTitle == "Day of Saturn")

    let now = at(2026, 12, 21, 12)
    let sky = SkyToday.make(at: now, hemisphere: .northern, calendar: calendar)
    precondition(sky.ingress > now && sky.ingress < now.addingTimeInterval(3 * 86_400))
    precondition(ZodiacSign.at(longitude: MoonPosition.longitude(at: sky.ingress.addingTimeInterval(120))) == sky.nextSign)
    precondition(ZodiacSign.at(longitude: MoonPosition.longitude(at: sky.ingress.addingTimeInterval(-120))) == sky.sign)
    precondition(sky.nextSign.rawValue == (sky.sign.rawValue + 1) % 12)
    precondition(sky.ruler == .moon)
    precondition(sky.signLine == "Moon in \(sky.sign.name)")

    let ingressDay = calendar.startOfDay(for: sky.ingress).addingTimeInterval(60)
    let today = sky.ingressLine(now: ingressDay, calendar: calendar)
    precondition(today.hasPrefix("enters \(sky.nextSign.name) today, "), today)
    precondition(today.hasSuffix(" am") || today.hasSuffix(" pm"), today)
    let tomorrow = sky.ingressLine(now: ingressDay.addingTimeInterval(-86_400), calendar: calendar)
    precondition(tomorrow.hasPrefix("enters \(sky.nextSign.name) tomorrow, "), tomorrow)
    let later = sky.ingressLine(now: ingressDay.addingTimeInterval(-2 * 86_400), calendar: calendar)
    precondition(later.hasPrefix("enters \(sky.nextSign.name) on "), later)
    // A fixed time: 1:05 pm in UTC, 8:05 am in New York.
    let fixed = SkyToday(moon: sky.moon, sign: .gemini, nextSign: .cancer, ingress: at(2026, 12, 22, 13, 5), ruler: .moon)
    precondition(fixed.ingressLine(now: at(2026, 12, 21, 9), calendar: calendar) == "enters Cancer tomorrow, 1:05 pm")
    var newYork = calendar
    newYork.timeZone = TimeZone(identifier: "America/New_York")!
    precondition(fixed.ingressLine(now: at(2026, 12, 21, 9), calendar: newYork) == "enters Cancer tomorrow, 8:05 am")
    // Across a month end: 31 December → 1 January is "tomorrow".
    let newYear = SkyToday(moon: sky.moon, sign: .leo, nextSign: .virgo, ingress: at(2027, 1, 1, 0, 30), ruler: .moon)
    precondition(newYear.ingressLine(now: at(2026, 12, 31, 23), calendar: calendar) == "enters Virgo tomorrow, 12:30 am")

    precondition(sky.phaseLine(calendar: calendar).hasPrefix(sky.moon.litText))
    if let sabbat = sky.sabbatLine(calendar: calendar) { precondition(sabbat.hasPrefix("Yule")) }
    precondition(sky.accessibilityText(now: now, calendar: calendar).hasPrefix("\(sky.moon.phaseName), "))
    precondition(sky.accessibilityText(now: now, calendar: calendar).contains("percent lit"))

    // Home redraws the card at the ingress or every ten minutes, whichever comes first.
    precondition(fixed.refreshDate(after: at(2026, 12, 22, 12)) == at(2026, 12, 22, 12, 10))
    precondition(fixed.refreshDate(after: at(2026, 12, 22, 13)) == at(2026, 12, 22, 13, 5))
    precondition(fixed.refreshDate(after: at(2026, 12, 22, 14)) == at(2026, 12, 22, 14, 10))
    precondition(SkyToday.heading(at(2026, 12, 21, 12), calendar: calendar) == "Monday, the 21st of December")
    precondition(SkyToday.heading(at(2026, 12, 2, 12), calendar: calendar) == "Wednesday, the 2nd of December")
    precondition(SkyToday.heading(at(2026, 12, 3, 12), calendar: calendar) == "Thursday, the 3rd of December")
    for day in [11, 12, 13] {
        precondition(SkyToday.heading(at(2026, 12, day, 12), calendar: calendar).contains("the \(day)th of"))
    }
    precondition(SkyToday.heading(at(2026, 12, 22, 12), calendar: calendar).contains("the 22nd of"))
    precondition(SkyToday.heading(at(2026, 12, 23, 12), calendar: calendar).contains("the 23rd of"))
    precondition(SkyToday.heading(at(2026, 12, 4, 12), calendar: calendar).contains("the 4th of"))
    print("PASS: sky today: moon longitude (Meeus 47.a), syzygies, signs, ingress, day rulers and the date heading")
}
