import Foundation

/// Plain words for when the library was last backed up, and whether it is time to back up again.
enum BackupReminder {
    static let dueAfterDays = 14
    static let storageKey = "grimoire.backup.last"

    static func days(since last: Date, now: Date, calendar: Calendar = .current) -> Int {
        let start = calendar.startOfDay(for: last)
        let end = calendar.startOfDay(for: now)
        return max(0, calendar.dateComponents([.day], from: start, to: end).day ?? 0)
    }

    static func text(last: Date?, now: Date, calendar: Calendar = .current) -> String {
        guard let last else { return "Not backed up yet" }
        let count = days(since: last, now: now, calendar: calendar)
        switch count {
        case 0: return "Backed up today"
        case 1: return "Backed up yesterday"
        default: return "Backed up \(count) days ago"
        }
    }

    static func isDue(last: Date?, now: Date, calendar: Calendar = .current) -> Bool {
        guard let last else { return true }
        return days(since: last, now: now, calendar: calendar) >= dueAfterDays
    }

    /// The line Home shows, or nil when a backup is not due. A library that was never backed up is
    /// not asked until it holds more than the page it started with.
    static func homeText(last: Date?, now: Date, notebooks: Int, pages: Int, calendar: Calendar = .current) -> String? {
        guard isDue(last: last, now: now, calendar: calendar) else { return nil }
        if last == nil && notebooks < 2 && pages < 2 { return nil }
        return text(last: last, now: now, calendar: calendar)
    }

    /// Stored as seconds since 1970; 0 means never.
    static func date(stored: Double) -> Date? { stored > 0 ? Date(timeIntervalSince1970: stored) : nil }
}
