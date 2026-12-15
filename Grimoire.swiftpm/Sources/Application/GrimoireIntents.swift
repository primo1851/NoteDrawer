import AppIntents
import Foundation
import SwiftUI

// Shortcuts and Siri (E14): today's moon, continue writing, open a notebook, a new page from a
// template and the moon calendar. Actions that open the app hand an AppRoute to the window.

/// Routes waiting for a window to act on them: from a Shortcut, Siri or a widget link.
@MainActor final class AppRouter: ObservableObject {
    static let shared = AppRouter()
    @Published var pending: AppRoute?
}

/// What Shortcuts can list without opening a notebook: read from the notebooks on disk.
enum GrimoireCatalog {
    static var root: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("GrimoireV2")
    }

    static func notebooks() -> [NotebookEntity] {
        let files = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { url -> NotebookEntity? in
            guard url.pathExtension == "grimoire", let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent) else { return nil }
            let title = (try? DomainPackage(root: url).summary().title) ?? "Notebook"
            return NotebookEntity(id: id, title: title)
        }
        .sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    static func templates() -> [TemplateEntity] {
        var seen = Set<UUID>()
        return (TemplateLibrary(notebooks: root).load() + StarterTemplates.all).compactMap { template -> TemplateEntity? in
            guard seen.insert(template.id).inserted else { return nil }
            return TemplateEntity(id: template.id, name: template.name, collection: template.collection)
        }
    }

    static var hemisphere: Hemisphere {
        Hemisphere(rawValue: UserDefaults.standard.string(forKey: "grimoire.calendar.hemisphere") ?? "") ?? .northern
    }
}

// MARK: - Entities

struct NotebookEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Notebook"
    static let defaultQuery = NotebookQuery()

    let id: UUID
    let title: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }
}

struct NotebookQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [NotebookEntity] {
        GrimoireCatalog.notebooks().filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [NotebookEntity] {
        GrimoireCatalog.notebooks().filter { $0.title.localizedCaseInsensitiveContains(string) }
    }

    func suggestedEntities() async throws -> [NotebookEntity] { GrimoireCatalog.notebooks() }
}

struct TemplateEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Template"
    static let defaultQuery = TemplateQuery()

    let id: UUID
    let name: String
    let collection: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(collection)")
    }
}

struct TemplateQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [TemplateEntity] {
        GrimoireCatalog.templates().filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [TemplateEntity] {
        GrimoireCatalog.templates().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }

    func suggestedEntities() async throws -> [TemplateEntity] { GrimoireCatalog.templates() }
}

// MARK: - Actions

struct TodaysMoonIntent: AppIntent {
    static let title: LocalizedStringResource = "Today's Moon"
    static let description = IntentDescription("Today's moon phase and how much is lit, the next full or new moon, and the next sabbat for your hemisphere.")

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let sentence = MoonToday.make(at: Date(), hemisphere: GrimoireCatalog.hemisphere, calendar: .current).sentence(calendar: .current)
        return .result(value: sentence, dialog: "\(sentence)")
    }
}

struct ContinueWritingIntent: AppIntent {
    static let title: LocalizedStringResource = "Continue Writing"
    static let description = IntentDescription("Opens Grimoire at the notebook and page you were last on.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        AppRouter.shared.pending = .continueWriting
        return .result()
    }
}

struct OpenNotebookIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Notebook"
    static let description = IntentDescription("Opens a notebook at the page you were last on in it.")
    static let openAppWhenRun = true

    @Parameter(title: "Notebook")
    var notebook: NotebookEntity

    static var parameterSummary: some ParameterSummary { Summary("Open \(\.$notebook)") }

    @MainActor func perform() async throws -> some IntentResult {
        AppRouter.shared.pending = .openNotebook(notebook.id)
        return .result()
    }
}

struct NewPageFromTemplateIntent: AppIntent {
    static let title: LocalizedStringResource = "New Page from Template"
    static let description = IntentDescription("Adds a page made from a template after the current page, in the notebook you choose or the one open. The template's date, weekday and moon are filled in; other fields are left to fill.")
    static let openAppWhenRun = true

    @Parameter(title: "Template")
    var template: TemplateEntity

    @Parameter(title: "Notebook", description: "Leave empty to use the notebook that is open.")
    var notebook: NotebookEntity?

    static var parameterSummary: some ParameterSummary { Summary("New \(\.$template) page in \(\.$notebook)") }

    @MainActor func perform() async throws -> some IntentResult {
        AppRouter.shared.pending = .newPage(template: template.id, notebook: notebook?.id)
        return .result()
    }
}

struct OpenMoonCalendarIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Moon Calendar"
    static let description = IntentDescription("Opens the moon and sabbat calendar.")
    static let openAppWhenRun = true

    @MainActor func perform() async throws -> some IntentResult {
        AppRouter.shared.pending = .moonCalendar
        return .result()
    }
}

struct GrimoireShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TodaysMoonIntent(),
                    phrases: ["What's the moon in \(.applicationName)", "Today's moon in \(.applicationName)"],
                    shortTitle: "Today's Moon", systemImageName: "moonphase.waxing.gibbous")
        AppShortcut(intent: ContinueWritingIntent(),
                    phrases: ["Continue writing in \(.applicationName)", "Open my last page in \(.applicationName)"],
                    shortTitle: "Continue Writing", systemImageName: "pencil.line")
        AppShortcut(intent: OpenNotebookIntent(),
                    phrases: ["Open \(\.$notebook) in \(.applicationName)", "Open a notebook in \(.applicationName)"],
                    shortTitle: "Open Notebook", systemImageName: "book.closed")
        AppShortcut(intent: NewPageFromTemplateIntent(),
                    phrases: ["New \(\.$template) page in \(.applicationName)", "New page from a template in \(.applicationName)"],
                    shortTitle: "New Page", systemImageName: "doc.badge.plus")
        AppShortcut(intent: OpenMoonCalendarIntent(),
                    phrases: ["Open the moon calendar in \(.applicationName)"],
                    shortTitle: "Moon Calendar", systemImageName: "calendar")
    }
}
