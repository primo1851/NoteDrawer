import Foundation

// E19 · Staying organised, by Pencil. Everything here is plain data and pure functions; the
// interface lives in Features/Notebook/Organiser*.swift.
//
// Tasks are the checkboxes the Actions list already gathers (`ActionItem`). What a task needs
// beyond its line (a reminder, Later, small steps) is kept beside the notebooks in one file,
// keyed by the task's `ActionItem.id`, so notebooks themselves do not change shape.

/// One small step of a bigger task.
struct TaskStep: Codable, Equatable, Identifiable {
    var id = UUID()
    var text: String
    var done = false
}

/// What a task carries beyond its line on the page.
struct TaskDetail: Codable, Equatable {
    /// The task's words when the detail was saved, to find the task again if its line moves.
    var text: String
    var remindAt: Date? = nil
    /// Moved off Now without a date.
    var later: Bool? = nil
    var steps: [TaskStep]? = nil

    var isEmpty: Bool { remindAt == nil && later != true && (steps ?? []).isEmpty }
    var nextStep: TaskStep? { steps?.first { !$0.done } }
}

/// Part of the day a routine belongs to, shown in that order on Now.
enum RoutineTime: String, Codable, CaseIterable, Identifiable {
    case morning = "Morning", afternoon = "Afternoon", evening = "Evening", anytime = "Any time"
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .morning: return "sunrise"
        case .afternoon: return "sun.max"
        case .evening: return "moon"
        case .anytime: return "circle.dashed"
        }
    }
    var order: Int { Self.allCases.firstIndex(of: self) ?? 0 }
}

struct RoutineItem: Codable, Equatable, Identifiable {
    var id = UUID()
    var text: String
}

/// A checklist that starts fresh each day it is due, such as a morning or closing-down routine.
struct Routine: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var items: [RoutineItem]
    /// Calendar weekdays it is due on, 1 (Sunday) to 7 (Saturday); empty means every day.
    var days: Set<Int> = []
    var time: RoutineTime = .anytime

    func isDue(on date: Date, calendar: Calendar = .current) -> Bool {
        days.isEmpty || days.contains(calendar.component(.weekday, from: date))
    }

    static let starters: [Routine] = [
        Routine(name: "Morning", items: ["Water", "Look at Now", "Pick the one thing for today"].map { RoutineItem(text: $0) },
                time: .morning),
        Routine(name: "Closing down", items: ["Tick what is done", "Write where I stopped", "Put the Pencil to charge"].map { RoutineItem(text: $0) },
                time: .evening),
    ]
}

/// One line about where the writer stopped in a notebook, shown when they come back.
struct StopNote: Codable, Equatable {
    var text: String
    var date: Date
    var pageID: UUID?
}

/// Everything E19 keeps, in one small file beside the notebooks.
struct OrganisingState: Codable, Equatable {
    var version = 1
    /// Keyed by `ActionItem.id`.
    var details: [String: TaskDetail] = [:]
    var routines: [Routine] = []
    /// Ticked routine items, keyed by day ("2026-12-16").
    var ticks: [String: [UUID]] = [:]
    /// Keyed by notebook ID.
    var stopNotes: [String: StopNote] = [:]
    /// The notebook quick captures go into.
    var inboxID: UUID? = nil

    static let keptDays = 14

    static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    func isTicked(_ item: UUID, on date: Date, calendar: Calendar = .current) -> Bool {
        ticks[Self.dayKey(date, calendar: calendar)]?.contains(item) == true
    }

    mutating func toggleTick(_ item: UUID, on date: Date, calendar: Calendar = .current) {
        let key = Self.dayKey(date, calendar: calendar)
        var list = ticks[key] ?? []
        if let i = list.firstIndex(of: item) { list.remove(at: i) } else { list.append(item) }
        ticks[key] = list.isEmpty ? nil : list
        prune(before: date, calendar: calendar)
    }

    /// Forgets ticks older than two weeks; a routine only ever shows today's.
    mutating func prune(before date: Date, calendar: Calendar = .current) {
        guard let oldest = calendar.date(byAdding: .day, value: -Self.keptDays, to: date) else { return }
        let cut = Self.dayKey(oldest, calendar: calendar)
        ticks = ticks.filter { $0.key >= cut }
    }

    /// Adds what a backup holds without changing anything already here: tasks' details, routines,
    /// ticks and stop notes this library lacks. The Inbox is kept unless there is none.
    mutating func merge(_ incoming: OrganisingState) -> Int {
        var added = 0
        for (key, value) in incoming.details where details[key] == nil { details[key] = value; added += 1 }
        let known = Set(routines.map(\.id))
        for routine in incoming.routines where !known.contains(routine.id) { routines.append(routine); added += 1 }
        for (day, list) in incoming.ticks {
            let current = ticks[day] ?? []
            let more = list.filter { !current.contains($0) }
            if !more.isEmpty { ticks[day] = current + more }
        }
        for (key, value) in incoming.stopNotes where stopNotes[key] == nil { stopNotes[key] = value; added += 1 }
        if inboxID == nil { inboxID = incoming.inboxID }
        return added
    }

    func detail(for item: ActionItem) -> TaskDetail? { details[item.id] }

    mutating func update(_ item: ActionItem, _ change: (inout TaskDetail) -> Void) {
        var detail = details[item.id] ?? TaskDetail(text: item.text)
        detail.text = item.text
        change(&detail)
        details[item.id] = detail.isEmpty ? nil : detail
    }

    /// Details whose task moved to another line of the same text box are found again by their
    /// words; details whose task is gone are dropped. Returns whether anything changed.
    @discardableResult mutating func rekey(against items: [ActionItem]) -> Bool {
        let known = Set(items.map(\.id))
        var changed = false
        for (key, detail) in details where !known.contains(key) {
            let prefix = key.split(separator: "/").prefix(3).joined(separator: "/") + "/"
            if let moved = items.first(where: { $0.id.hasPrefix(prefix) && $0.text == detail.text && details[$0.id] == nil }) {
                details[moved.id] = detail
            }
            details[key] = nil
            changed = true
        }
        return changed
    }
}

/// When a reminder chip rings.
enum ReminderChoice: String, CaseIterable, Identifiable {
    case inAnHour = "In an hour", thisAfternoon = "This afternoon", thisEvening = "This evening"
    case tomorrowMorning = "Tomorrow morning"
    var id: String { rawValue }

    static let afternoonHour = 14, eveningHour = 19, morningHour = 9

    /// The time it means from `now`; nil when it has already passed today (this afternoon at 6 pm).
    func date(from now: Date, calendar: Calendar = .current) -> Date? {
        func today(at hour: Int) -> Date? {
            calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now).flatMap { $0 > now ? $0 : nil }
        }
        switch self {
        case .inAnHour: return now.addingTimeInterval(3600)
        case .thisAfternoon: return today(at: Self.afternoonHour)
        case .thisEvening: return today(at: Self.eveningHour)
        case .tomorrowMorning:
            guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) else { return nil }
            return calendar.date(bySettingHour: Self.morningHour, minute: 0, second: 0, of: tomorrow)
        }
    }

    /// A chosen day's reminder, at 9 in the morning.
    static func morning(of day: Date, calendar: Calendar = .current) -> Date? {
        calendar.date(bySettingHour: morningHour, minute: 0, second: 0, of: day)
    }
}

/// What Now shows: today's routines, today's tasks, and the rest kept quietly out of the way.
struct NowSummary: Equatable {
    var routines: [Routine] = []
    /// Reminded for today or earlier, or written on a page made today.
    var today: [ActionItem] = []
    /// Open, without a date for today: shown folded as "Still open".
    var open: [ActionItem] = []
    /// Moved to Later.
    var later: [ActionItem] = []
    var isEmpty: Bool { routines.isEmpty && today.isEmpty && open.isEmpty && later.isEmpty }
}

enum NowList {
    static func build(items: [ActionItem], state: OrganisingState, now: Date,
                      calendar: Calendar = .current) -> NowSummary {
        var summary = NowSummary()
        summary.routines = state.routines
            .filter { $0.isDue(on: now, calendar: calendar) && !$0.items.isEmpty }
            .sorted { ($0.time.order, $0.name) < ($1.time.order, $1.name) }
        guard let endOfToday = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) else { return summary }
        for item in items where !item.done {
            let detail = state.details[item.id]
            if detail?.later == true {
                summary.later.append(item)
            } else if let remind = detail?.remindAt, remind < endOfToday {
                summary.today.append(item)
            } else if let made = item.pageCreated, calendar.isDate(made, inSameDayAs: now) {
                summary.today.append(item)
            } else {
                summary.open.append(item)
            }
        }
        // Reminded tasks first, by time; then the day's page order.
        summary.today.sort { a, b in
            let ra = state.details[a.id]?.remindAt ?? .distantFuture
            let rb = state.details[b.id]?.remindAt ?? .distantFuture
            return ra < rb
        }
        // The newest pages first, so what was written lately is near the top.
        summary.open.sort { ($0.pageCreated ?? .distantPast) > ($1.pageCreated ?? .distantPast) }
        return summary
    }
}

/// The focus timer's arithmetic: minutes from a drag around its ring, and what is left.
enum FocusTimer {
    static let maximumMinutes = 60

    /// Minutes for an angle measured clockwise from twelve o'clock, in radians; whole minutes,
    /// at least one; just short of a full turn is the hour.
    static func minutes(forAngle angle: Double) -> Int {
        let turn = 2 * Double.pi
        var a = angle.truncatingRemainder(dividingBy: turn)
        if a < 0 { a += turn }
        let value = Int((a / turn * Double(maximumMinutes)).rounded())
        return min(maximumMinutes, max(1, value))
    }

    /// The fraction of the ring still coloured.
    static func remainingFraction(end: Date, length: TimeInterval, now: Date) -> Double {
        guard length > 0 else { return 0 }
        return min(1, max(0, end.timeIntervalSince(now) / length))
    }

    /// "12:05" or "0:42", rounded up so the last second still reads 0:01.
    static func label(end: Date, now: Date) -> String {
        let seconds = max(0, Int(end.timeIntervalSince(now).rounded(.up)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

/// The library file the organiser state lives in.
struct OrganisingStore {
    let notebooks: URL
    var url: URL { notebooks.appendingPathComponent("Organising.json") }

    func load() -> OrganisingState {
        guard let data = try? Data(contentsOf: url),
              let state = try? JSONDecoder().decode(OrganisingState.self, from: data) else { return OrganisingState() }
        return state
    }

    func save(_ state: OrganisingState) throws {
        try FileManager.default.createDirectory(at: notebooks, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(state).write(to: url, options: .atomic)
    }
}
