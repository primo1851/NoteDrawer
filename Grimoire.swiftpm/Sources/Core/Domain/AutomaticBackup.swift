import Foundation

/// Copies of the whole library, made in a folder the owner chose when the app is open and one is
/// due (KAN-59). This is the plan and the copies it has made; the app keeps it on this iPad only,
/// because the folder's bookmark means nothing on another one.
struct AutomaticBackup: Codable, Equatable {
    enum Rate: String, Codable, CaseIterable {
        case daily, weekly
        var days: Int { self == .daily ? 1 : 7 }
        var name: String { self == .daily ? "Every day" : "Every week" }
    }

    /// One copy in the folder.
    struct Copy: Codable, Equatable {
        var name: String
        var made: Date
        /// False when something could not be read and was left out.
        var complete = true
        var bytes: Int64 = 0
    }

    struct Sources {
        var notebooks: URL
        var archives: URL
        var brushes: URL
        var preferences: UserDefaults? = nil
    }

    struct Outcome {
        var copy: Copy
        var leftOut: [String] = []
        var removed: [String] = []
    }

    enum Failure: Error, Equatable { case folderMissing, insideApp, noRoom }

    static let storageKey = "grimoire.backup.automatic"
    static let keptChoices = [2, 5, 10]
    static let namePrefix = "Grimoire Backup "
    /// After a copy that failed or was cut off, wait this long. If making a copy ever stops the
    /// app, opening it again does not run straight into the same thing.
    static let retryAfter: TimeInterval = 6 * 3600

    /// Changes with the folder, so a copy that finishes after the folder changed is not counted.
    var id = UUID()
    var on = true
    /// Security-scoped bookmark of the folder.
    var bookmark: Data
    var folder: String
    var rate = Rate.daily
    var kept = 2
    /// The copies this iPad made in the folder and has not removed, oldest first.
    var copies: [Copy] = []
    var attempted: Date?
    var problem: String?
    var leftOut: [String] = []

    init(bookmark: Data, folder: String) {
        self.bookmark = bookmark
        self.folder = folder
    }

    // MARK: Storing

    static func load(from defaults: UserDefaults = .standard) -> AutomaticBackup? {
        defaults.data(forKey: storageKey).flatMap { try? JSONDecoder().decode(AutomaticBackup.self, from: $0) }
    }

    func save(in defaults: UserDefaults = .standard) throws {
        defaults.set(try JSONEncoder().encode(self), forKey: Self.storageKey)
    }

    /// The same plan in another folder. Copies already in that folder, as when the owner chooses
    /// the same one again, stay part of it; copies elsewhere are left where they are.
    func moved(to bookmark: Data, folder: String, holds: (String) -> Bool) -> AutomaticBackup {
        var next = self
        next.id = UUID()
        next.on = true
        next.bookmark = bookmark
        next.folder = folder
        next.copies = copies.filter { holds($0.name) }
        next.attempted = nil
        next.problem = nil
        next.leftOut = []
        return next
    }

    // MARK: When

    func isDue(now: Date, calendar: Calendar = .current) -> Bool {
        guard on else { return false }
        if problem != nil, let attempted, (0 ..< Self.retryAfter).contains(now.timeIntervalSince(attempted)) { return false }
        guard let last = copies.last?.made else { return true }
        let from = calendar.startOfDay(for: last), to = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: from, to: to).day ?? 0
        return days < 0 || days >= rate.days
    }

    /// Notes the attempt before it starts, so one the app did not live to finish is not forgotten.
    mutating func begin(now: Date) {
        attempted = now
        problem = "The last copy didn't finish."
    }

    mutating func finish(_ outcome: Outcome) {
        copies.removeAll { outcome.removed.contains($0.name) }
        copies.append(outcome.copy)
        leftOut = outcome.leftOut
        problem = nil
    }

    func statusText(now: Date, calendar: Calendar = .current) -> String {
        guard let last = copies.last?.made else { return "No copy made yet" }
        switch BackupReminder.days(since: last, now: now, calendar: calendar) {
        case 0: return "Last copy made today"
        case 1: return "Last copy made yesterday"
        case let days: return "Last copy made \(days) days ago"
        }
    }

    /// What stopped a copy, in plain words.
    static func message(for error: Error, folder: String) -> String {
        switch error as? Failure {
        case .folderMissing: return "The folder \"\(folder)\" can't be reached. If it is on a drive or in another app, connect or open that, or choose the folder again."
        case .insideApp: return "Choose a folder outside Grimoire. A copy kept inside it would go if the app were deleted."
        case .noRoom: return "There isn't enough free space for a copy."
        case nil: return StorageGuard.isOutOfSpace(error) ? "There isn't enough free space for a copy." : error.localizedDescription
        }
    }

    // MARK: Making a copy

    static func name(for date: Date, calendar: Calendar = .current) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let c = gregorian.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return namePrefix + String(format: "%04d-%02d-%02d at %02d.%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0)
    }

    private static func isOwn(_ name: String) -> Bool { name.hasPrefix(namePrefix) && !name.contains("/") }

    /// Copies no longer kept once `newest` is in place: all but the newest few. The last complete
    /// one stays while every newer copy lacks something, as it may hold the only good version.
    private func outdated(after newest: Copy) -> [Copy] {
        let all = copies + [newest]
        let recent = all.suffix(max(1, kept)), older = all.dropLast(recent.count)
        let spared = recent.contains(where: \.complete) ? nil : older.last(where: \.complete)
        return older.filter { $0 != spared }
    }

    /// Makes one copy in `folder`. It is built at `stage` on this iPad, moved in under a hidden name
    /// and then given its own, so an unfinished one never looks like a backup. Only then are the
    /// plan's older copies removed, and never anything the plan did not make.
    /// `coordinate` gives the app a chance to wrap the changes to the folder in file coordination.
    func makeCopy(in folder: URL, stage: URL, from sources: Sources, now: Date, calendar: Calendar = .current,
                  coordinate: (URL, (URL) throws -> Void) throws -> Void = { try $1($0) }) throws -> Outcome {
        let fm = FileManager.default
        var isFolder: ObjCBool = false
        guard fm.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else { throw Failure.folderMissing }
        try? fm.removeItem(at: stage)
        defer { try? fm.removeItem(at: stage) }
        let contents = try PortableBackup.make(at: stage, notebooks: sources.notebooks, archives: sources.archives,
                                               brushes: sources.brushes, preferences: sources.preferences, leavingOutUnreadable: true)
        var outcome = Outcome(copy: Copy(name: Self.name(for: now, calendar: calendar), made: now, complete: contents.leftOut.isEmpty,
                                         bytes: DiagnosticSummary.bytes(under: stage)), leftOut: contents.leftOut)
        try coordinate(folder) { folder in
            func place(_ name: String) -> URL { folder.appendingPathComponent(name, isDirectory: true) }
            let arriving = place(".grimoire-\(id.uuidString)")
            try? fm.removeItem(at: arriving)
            do {
                try fm.moveItem(at: stage, to: arriving)
                let name = outcome.copy.name
                var number = 2
                while fm.fileExists(atPath: place(outcome.copy.name).path) {
                    outcome.copy.name = "\(name) (\(number))"
                    number += 1
                }
                try fm.moveItem(at: arriving, to: place(outcome.copy.name))
            } catch {
                try? fm.removeItem(at: arriving)
                throw error
            }
            for old in outdated(after: outcome.copy) where Self.isOwn(old.name) {
                // One that can't be removed now stays in the list and is tried again next time.
                guard !fm.fileExists(atPath: place(old.name).path) || (try? fm.removeItem(at: place(old.name))) != nil else { continue }
                outcome.removed.append(old.name)
            }
        }
        return outcome
    }
}
