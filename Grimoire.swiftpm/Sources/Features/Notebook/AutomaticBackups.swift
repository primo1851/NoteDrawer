import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Runs the automatic backup (KAN-59): one for the whole app, however many windows are open.
@MainActor final class AutomaticBackups: ObservableObject {
    static let shared = AutomaticBackups()
    /// How long after Grimoire opens a copy that is due starts, so it does not slow the opening.
    private static let settle: Duration = .seconds(10)

    @Published private(set) var plan = AutomaticBackup.load()
    @Published private(set) var running = false
    private var waiting: Task<Void, Never>?
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid

    private init() {}

    private struct Finished {
        var outcome: AutomaticBackup.Outcome
        /// A new bookmark, when the folder was moved or renamed.
        var bookmark: Data?
    }

    // MARK: The plan

    func choose(_ url: URL) throws {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard !Self.isInsideApp(url) else { throw AutomaticBackup.Failure.insideApp }
        let bookmark = try url.bookmarkData()
        let name = (try? url.resourceValues(forKeys: [.localizedNameKey]).localizedName) ?? url.lastPathComponent
        let next = plan?.moved(to: bookmark, folder: name) {
            FileManager.default.fileExists(atPath: url.appendingPathComponent($0, isDirectory: true).path)
        }
        store(next ?? AutomaticBackup(bookmark: bookmark, folder: name))
    }

    func change(_ edit: (inout AutomaticBackup) -> Void) {
        guard var next = plan else { return }
        edit(&next)
        store(next)
    }

    private func store(_ next: AutomaticBackup) {
        plan = next
        try? next.save()
    }

    private static func isInsideApp(_ url: URL) -> Bool {
        let home = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true).resolvingSymlinksInPath().path
        let path = url.resolvingSymlinksInPath().path
        return path == home || path.hasPrefix(home + "/")
    }

    // MARK: Copies

    /// Makes the copy that is due, a little after Grimoire opens. `report` hears only of trouble.
    func runWhenDue(report: @escaping (String) -> Void) {
        guard waiting == nil, !running, plan?.isDue(now: Date()) == true else { return }
        waiting = Task { [weak self] in
            try? await Task.sleep(for: Self.settle)
            guard let self else { return }
            self.waiting = nil
            guard UIApplication.shared.applicationState == .active, self.plan?.isDue(now: Date()) == true else { return }
            let before = self.plan?.leftOut ?? []
            await self.run()
            guard let after = self.plan else { return }
            if after.problem != nil {
                report("The automatic backup wasn't made. See Settings › Storage › Automatic backups.")
            } else if !after.leftOut.isEmpty && after.leftOut != before {
                report("Backed up without \(after.leftOut.joined(separator: ", ")), which can't be read.")
            }
        }
    }

    /// Makes a copy now. The plan then says how it went.
    func run() async {
        guard !running, var starting = plan else { return }
        let now = Date()
        running = true
        starting.begin(now: now)
        store(starting)
        // A copy that is nearly done can finish after the owner leaves the app.
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Automatic backup") { [weak self] in
            MainActor.assumeIsolated { self?.endBackgroundTask() }
        }
        let attempt = starting
        let sources = AutomaticBackup.Sources(notebooks: Self.library, archives: BrushArchiveStore.standard.folder,
                                              brushes: NativeBrush.folder, preferences: .standard)
        let result = await Task.detached(priority: .utility) {
            Result { try Self.copy(attempt, from: sources, now: now) }
        }.value
        endBackgroundTask()
        running = false
        // The settings may have changed meanwhile, so the result goes into the plan as it is now.
        change { current in
            guard current.id == attempt.id else { return }
            switch result {
            case .success(let finished):
                current.finish(finished.outcome)
                if let bookmark = finished.bookmark { current.bookmark = bookmark }
                UserDefaults.standard.set(now.timeIntervalSince1970, forKey: BackupReminder.storageKey)
            case .failure(let error):
                current.problem = AutomaticBackup.message(for: error, folder: current.folder)
            }
        }
    }

    private static var library: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("GrimoireV2")
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    private nonisolated static func copy(_ plan: AutomaticBackup, from sources: AutomaticBackup.Sources, now: Date) throws -> Finished {
        var stale = false
        guard let folder = try? URL(resolvingBookmarkData: plan.bookmark, bookmarkDataIsStale: &stale) else {
            throw AutomaticBackup.Failure.folderMissing
        }
        let accessed = folder.startAccessingSecurityScopedResource()
        defer { if accessed { folder.stopAccessingSecurityScopedResource() } }
        let size = StorageGuard.Operation.backup(bytes: DiagnosticSummary.bytes(under: sources.notebooks))
        guard !StorageGuard.blocks(available: WorkspaceModel.availableCapacity(at: sources.notebooks), for: size) else {
            throw AutomaticBackup.Failure.noRoom
        }
        let stage = FileManager.default.temporaryDirectory.appendingPathComponent("Grimoire-Automatic-Backup", isDirectory: true)
        let outcome = try plan.makeCopy(in: folder, stage: stage, from: sources, now: now) { folder, change in
            var refused: NSError?
            var failure: Error?
            NSFileCoordinator().coordinate(writingItemAt: folder, options: [], error: &refused) { url in
                do { try change(url) } catch { failure = error }
            }
            if let failure { throw failure }
            if let refused { throw refused }
        }
        return Finished(outcome: outcome, bookmark: stale ? try? folder.bookmarkData() : nil)
    }
}

/// Settings › Storage: opens the automatic backup screen and says whether it is on.
struct AutomaticBackupLink: View {
    let save: () -> Bool
    @ObservedObject private var backups = AutomaticBackups.shared

    var body: some View {
        NavigationLink {
            AutomaticBackupView(save: save)
        } label: {
            LabeledContent {
                Text(summary)
            } label: {
                Label("Automatic backups", systemImage: "externaldrive.badge.checkmark")
            }
        }
    }

    private var summary: String {
        guard let plan = backups.plan, plan.on else { return "Off" }
        return plan.problem == nil || backups.running ? plan.rate.name : "Needs attention"
    }
}

/// Settings › Storage › Automatic backups: the folder, how often and how many (KAN-59).
struct AutomaticBackupView: View {
    /// Saves the open notebook first, so a copy asked for by hand has the last stroke.
    let save: () -> Bool
    @ObservedObject private var backups = AutomaticBackups.shared
    @State private var choosing = false
    @State private var message: String?

    var body: some View {
        List {
            ManuscriptSection("Automatic backups", footer: "Copies the whole library to a folder you choose: notebooks, books and highlights, templates, brushes and settings. A copy that is due is made shortly after you open Grimoire. None is made while the app is closed.") {
                Toggle("Back up automatically", isOn: isOn).disabled(backups.running)
                if let message { warning(message) }
            }
            if let plan = backups.plan, plan.on {
                folderSection(plan)
                copiesSection(plan)
            }
        }
        .manuscriptList()
        .navigationTitle("Automatic backups")
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in chosen(result) }
    }

    private func folderSection(_ plan: AutomaticBackup) -> some View {
        ManuscriptSection("Folder", footer: "Choose a folder in iCloud Drive or on another drive. One on this iPad is lost along with the iPad. Once a new copy is in place, Grimoire removes its own older copies beyond the number kept. It never touches anything else in the folder.") {
            LabeledContent("Folder", value: plan.folder)
            Button("Choose another folder…", systemImage: "folder") { choosing = true }
            Picker("Make a copy", selection: rate) {
                ForEach(AutomaticBackup.Rate.allCases, id: \.self) { Text($0.name).tag($0) }
            }
            Picker("Copies kept", selection: kept) {
                ForEach(AutomaticBackup.keptChoices, id: \.self) { Text("\($0)").tag($0) }
            }
        }
        .disabled(backups.running)
    }

    private func copiesSection(_ plan: AutomaticBackup) -> some View {
        ManuscriptSection("Copies", footer: "To bring a copy back, go to Library › + New › Import… › Portable backup and choose the copy's own folder. Notebooks you already have are never overwritten.") {
            if backups.running {
                HStack(spacing: ReleaseAppearance.Spacing.panel) {
                    ProgressView()
                    Text("Making a copy…")
                }
                .accessibilityElement(children: .combine)
            } else {
                LabeledContent(plan.statusText(now: Date()), value: plan.copies.last.map { StorageGuard.size($0.bytes) } ?? "")
                if let problem = plan.problem { warning(problem) }
                if !plan.leftOut.isEmpty {
                    warning("Not in the last copy, because it can't be read: \(plan.leftOut.joined(separator: ", ")). The last complete copy is kept.")
                }
            }
            Button("Back up now", systemImage: "externaldrive.badge.plus") { backUp() }
                .disabled(backups.running)
        }
    }

    private func warning(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle").foregroundStyle(ReleaseAppearance.accent)
    }

    private var isOn: Binding<Bool> {
        Binding(get: { backups.plan?.on ?? false }, set: { on in
            message = nil
            if backups.plan == nil { choosing = on } else { backups.change { $0.on = on } }
        })
    }

    private var rate: Binding<AutomaticBackup.Rate> {
        Binding(get: { backups.plan?.rate ?? .daily }, set: { rate in backups.change { $0.rate = rate } })
    }

    private var kept: Binding<Int> {
        Binding(get: { backups.plan?.kept ?? AutomaticBackup.keptChoices[0] }, set: { kept in backups.change { $0.kept = kept } })
    }

    private func chosen(_ result: Result<URL, Error>) {
        message = nil
        do {
            try backups.choose(result.get())
            backUp()
        } catch {
            message = AutomaticBackup.message(for: error, folder: "")
        }
    }

    private func backUp() {
        message = save() ? nil : "The open notebook couldn't be saved, so the copy may not have its last changes."
        Task { await backups.run() }
    }
}
