import Foundation

/// KAN-77: what Grimoire writes about a day reads the same on an iPad in any language or
/// calendar. Foundation on Linux ignores LANG, so the locales and calendars are passed in here.
func localeIndependenceTest() {
    let date = Date(timeIntervalSince1970: 1_797_638_400)   // 18 December 2026
    let zone = TimeZone(identifier: "America/Sao_Paulo")!
    var reviews: [String] = []
    for id in [Calendar.Identifier.gregorian, .japanese, .buddhist] {
        var calendar = Calendar(identifier: id)
        calendar.timeZone = zone
        let week = calendar.dateInterval(of: .weekOfYear, for: date)!
        let text = WeeklyReviewBuilder.text(WeeklyReviewBuilder.review(week: week, documents: [], hemisphere: .northern, calendar: calendar), calendar: calendar)
        precondition(text.contains("2026") && !text.contains("0008") && !text.contains("2569"), "\(id): review year")
        reviews.append(text)
        for locale in ["en_US", "de_DE", "pt_BR", "ja_JP"] {
            let title = DailyNote.title(for: date, calendar: calendar, locale: Locale(identifier: locale))
            precondition(!title.contains("0008"), "\(id) \(locale): \(title)")
            if id == .japanese && locale == "ja_JP" { precondition(title.contains("令和"), title) }
            if id == .gregorian { precondition(title.contains("2026"), title) }
        }
    }
    // The week starts on a different weekday in some calendars' regions, but the dates printed
    // are Gregorian and English in every case.
    precondition(reviews.allSatisfy { $0.contains("December") })
    print("PASS: locales and calendars: reviews keep Gregorian English dates, journal titles name the era")
}
