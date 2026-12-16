import SwiftUI
import UIKit
import UserNotifications

/// E19's shared state for every window: task details, routines, where-I-stopped notes, the Inbox,
/// the focus timer and the way back from a quick capture. Saved beside the notebooks.
@MainActor final class Organiser: ObservableObject {
    static let shared = Organiser()

    @Published private(set) var state = OrganisingState()
    private var store: OrganisingStore?

    /// Where a quick capture came from, to go back with one tap.
    @Published var captureReturn: PageAddress?
    @Published var captureReturnTitle = ""

    // The focus timer survives leaving the app: its end is stored, not counted.
    @Published var timerEnd: Date? = nil {
        didSet { UserDefaults.standard.set(timerEnd?.timeIntervalSince1970 ?? 0, forKey: Self.timerEndKey) }
    }
    @Published var timerLength: TimeInterval {
        didSet { UserDefaults.standard.set(timerLength, forKey: Self.timerLengthKey) }
    }
    @Published var timerShown = false

    static let timerEndKey = "grimoire.focus.end"
    static let timerLengthKey = "grimoire.focus.length"
    static let timerNotification = "grimoire.focus.timer"

    private init() {
        let stored = UserDefaults.standard.double(forKey: Self.timerLengthKey)
        timerLength = stored > 0 ? stored : 25 * 60
        let end = UserDefaults.standard.double(forKey: Self.timerEndKey)
        if end > 0, Date(timeIntervalSince1970: end) > Date() {
            timerEnd = Date(timeIntervalSince1970: end)
            timerShown = true
        }
    }

    /// Reads the file for this library once.
    func attach(notebooks: URL) {
        guard store?.notebooks != notebooks else { return }
        let next = OrganisingStore(notebooks: notebooks)
        store = next
        state = next.load()
    }

    func change(_ body: (inout OrganisingState) -> Void) {
        var next = state
        body(&next)
        guard next != state else { return }
        state = next
        try? store?.save(next)
    }

    // MARK: Reminders

    func setReminder(_ item: ActionItem, at date: Date?) {
        change { $0.update(item) { $0.remindAt = date } }
        if let date { Reminders.schedule(item, at: date) } else { Reminders.cancel(item.id) }
    }

    /// Puts back every stored reminder still to come, so a restored library rings again.
    func rescheduleReminders(items: [ActionItem]) {
        var changed = state
        if changed.rekey(against: items) {
            state = changed
            try? store?.save(changed)
        }
        let now = Date()
        for item in items where !item.done {
            if let date = state.details[item.id]?.remindAt, date > now { Reminders.schedule(item, at: date) }
        }
    }

    // MARK: Focus timer

    func startTimer(minutes: Int) {
        timerLength = TimeInterval(max(1, minutes) * 60)
        let end = Date().addingTimeInterval(timerLength)
        timerEnd = end
        Reminders.scheduleTimerEnd(at: end)
    }

    func stopTimer() {
        timerEnd = nil
        Reminders.cancel(Self.timerNotification)
    }
}

/// Local notifications for task reminders and the focus timer. Permission is asked the first
/// time a reminder or timer is set, never at launch.
enum Reminders {
    static func requestPermission(_ then: @escaping (Bool) -> Void = { _ in }) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, _ in
            DispatchQueue.main.async { then(granted) }
        }
    }

    static func schedule(_ item: ActionItem, at date: Date) {
        let content = UNMutableNotificationContent()
        content.title = item.text
        content.body = item.notebookTitle + " · " + item.pageName
        content.sound = .default
        content.userInfo = ["url": AppRoute.page(notebook: item.notebookID, page: item.pageID).url.absoluteString]
        add(id: item.id, content: content, at: date)
    }

    static func scheduleTimerEnd(at date: Date) {
        let content = UNMutableNotificationContent()
        content.title = "Focus time is up"
        content.body = "Take a breath before the next thing."
        content.sound = .default
        add(id: Organiser.timerNotification, content: content, at: date)
    }

    static func cancel(_ id: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }

    private static func add(id: String, content: UNMutableNotificationContent, at date: Date) {
        requestPermission { granted in
            guard granted else { return }
            let interval = max(1, date.timeIntervalSinceNow)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }
}

/// Opens the page a reminder's notification names, and shows notifications while the app is open.
final class ReminderNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = ReminderNotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let link = response.notification.request.content.userInfo["url"] as? String
        let route = link.flatMap(URL.init(string:)).flatMap(AppRoute.init(url:))
        Task { @MainActor in
            if let route { AppRouter.shared.pending = route }
        }
        completionHandler()
    }
}
