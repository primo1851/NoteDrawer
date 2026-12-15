import Foundation

/// Something asked of the app from outside it: a widget, a Shortcut or Siri (E14).
/// Widgets open the app with a grimoire:// link; Shortcuts hand the route over directly.
enum AppRoute: Equatable {
    case openNotebook(UUID)
    case continueWriting
    case newPage(template: UUID, notebook: UUID?)
    case moonCalendar

    static let scheme = "grimoire"

    /// grimoire://continue, grimoire://moon, grimoire://notebook/<id>,
    /// grimoire://new?template=<id>&notebook=<id>
    var url: URL {
        var parts = URLComponents()
        parts.scheme = Self.scheme
        switch self {
        case .openNotebook(let id):
            parts.host = "notebook"
            parts.path = "/" + id.uuidString
        case .continueWriting:
            parts.host = "continue"
        case .newPage(let template, let notebook):
            parts.host = "new"
            parts.queryItems = [URLQueryItem(name: "template", value: template.uuidString)]
                + (notebook.map { [URLQueryItem(name: "notebook", value: $0.uuidString)] } ?? [])
        case .moonCalendar:
            parts.host = "moon"
        }
        return parts.url ?? URL(string: "grimoire://continue")!
    }

    init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme,
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false), let host = parts.host?.lowercased() else { return nil }
        func query(_ name: String) -> UUID? {
            parts.queryItems?.first { $0.name == name }?.value.flatMap(UUID.init(uuidString:))
        }
        switch host {
        case "continue": self = .continueWriting
        case "moon": self = .moonCalendar
        case "notebook":
            guard let id = parts.path.split(separator: "/").first.flatMap({ UUID(uuidString: String($0)) }) else { return nil }
            self = .openNotebook(id)
        case "new":
            guard let template = query("template") else { return nil }
            self = .newPage(template: template, notebook: query("notebook"))
        default:
            return nil
        }
    }
}
