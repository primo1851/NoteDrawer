import Foundation

/// One action the command palette (⌘P) can run. The action itself lives in the view.
struct CommandEntry: Equatable, Identifiable {
    var id: String
    var title: String
    var section: String
    var keywords: [String] = []
}

/// Ranking for the command palette, in the spirit of a note app's command palette:
/// fuzzy title matches first, other words for the same action next, recent commands on ties.
enum CommandRanking {
    static func rank(_ query: String, _ entries: [CommandEntry], recent: [String], limit: Int = 60) -> [CommandEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let recentRank = Dictionary(recent.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: { a, _ in a })
        if trimmed.isEmpty {
            let used = entries.filter { recentRank[$0.id] != nil }
                .sorted { (recentRank[$0.id] ?? 0) < (recentRank[$1.id] ?? 0) }
            let rest = entries.filter { recentRank[$0.id] == nil }
            return Array((used + rest).prefix(limit))
        }
        var scored: [(entry: CommandEntry, score: Int, order: Int)] = []
        for (order, entry) in entries.enumerated() {
            var best = QuickSwitch.score(trimmed, entry.title)
            for word in entry.keywords {
                if let s = QuickSwitch.score(trimmed, word) {
                    let lowered = s - 5
                    best = max(best ?? lowered, lowered)
                }
            }
            if let sectioned = QuickSwitch.score(trimmed, entry.section + " " + entry.title) {
                best = max(best ?? (sectioned - 8), sectioned - 8)
            }
            guard var score = best else { continue }
            if let r = recentRank[entry.id] { score += max(0, 4 - r) }
            scored.append((entry, score, order))
        }
        scored.sort { a, b in a.score == b.score ? a.order < b.order : a.score > b.score }
        return scored.prefix(limit).map { $0.entry }
    }

    /// Most recent first, without repeats.
    static func remember(_ id: String, in recent: [String], limit: Int = 6) -> [String] {
        Array(([id] + recent.filter { $0 != id }).prefix(limit))
    }
}

/// Today's page in a journal notebook (daily note).
enum DailyNote {
    static let notebookTitle = "Journal"

    static func title(for date: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = locale
        // Other calendars count years by era (Japanese, Buddhist): name it, or the year reads "8".
        formatter.setLocalizedDateFormatFromTemplate(calendar.identifier == .gregorian ? "EEEEdMMMMyyyy" : "GEEEEdMMMMy")
        return formatter.string(from: date)
    }

    /// The remembered journal if it still exists, else the first notebook titled "Journal".
    /// Titles are only read when needed, since reading one can mean opening a notebook.
    static func notebook(ids: [UUID], remembered: UUID?, title: (UUID) -> String) -> UUID? {
        if let remembered, ids.contains(remembered) { return remembered }
        return ids.first { title($0).trimmingCharacters(in: .whitespacesAndNewlines)
            .caseInsensitiveCompare(notebookTitle) == .orderedSame }
    }

    static func page(in document: DomainDocument, titled title: String) -> UUID? {
        document.pages.first { $0.name == title }?.id
    }
}
