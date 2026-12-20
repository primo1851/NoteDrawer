import Foundation

/// Something asked of the app from outside it: a widget, a Shortcut or Siri (E14).
/// Widgets open the app with a grimoire:// link; Shortcuts hand the route over directly.
enum AppRoute: Equatable {
    case openNotebook(UUID)
    case continueWriting
    case newPage(template: UUID, notebook: UUID?)
    case moonCalendar
    /// A page of a notebook, as a reminder's notification opens it (E19).
    case page(notebook: UUID, page: UUID)
    /// Quick capture: a fresh Inbox page, with a way back (E19).
    case capture
    /// Today's tasks and routines (E19).
    case now
    /// A passage of a book, from an exported highlight's link. `loc` is the passage as
    /// `BookLocator` writes it; it stays a string here so the widgets need no book types.
    /// `annotation` names the highlight; `sha256` is the book file's hash, so the link still
    /// finds the book after it is imported again under a new id (KAN-82). A link may give
    /// only the hash, in place of the id.
    case book(id: UUID?, loc: String?, annotation: UUID? = nil, sha256: String? = nil)

    static let scheme = "grimoire"

    /// A SHA-256 as 64 lowercase hex digits, or nil.
    static func validHash(_ text: String) -> String? {
        let hex = text.lowercased()
        return hex.count == 64 && hex.allSatisfy({ $0.isHexDigit }) ? hex : nil
    }

    /// grimoire://continue, grimoire://moon, grimoire://notebook/<id>,
    /// grimoire://new?template=<id>&notebook=<id>, grimoire://page/<notebook>/<page>,
    /// grimoire://capture, grimoire://now,
    /// grimoire://book/<id or sha256>?loc=<locator>&annotation=<id>&sha256=<hex>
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
        case .page(let notebook, let page):
            parts.host = "page"
            parts.path = "/" + notebook.uuidString + "/" + page.uuidString
        case .capture:
            parts.host = "capture"
        case .now:
            parts.host = "now"
        case .book(let id, let loc, let annotation, let sha256):
            parts.host = "book"
            let hash = sha256.flatMap(Self.validHash)
            parts.path = "/" + (id?.uuidString ?? hash ?? "")
            var items: [URLQueryItem] = []
            if let loc { items.append(URLQueryItem(name: "loc", value: loc)) }
            if let annotation { items.append(URLQueryItem(name: "annotation", value: annotation.uuidString)) }
            if let hash, id != nil { items.append(URLQueryItem(name: "sha256", value: hash)) }
            if !items.isEmpty { parts.queryItems = items }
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
        case "page":
            let ids = parts.path.split(separator: "/").compactMap { UUID(uuidString: String($0)) }
            guard ids.count == 2 else { return nil }
            self = .page(notebook: ids[0], page: ids[1])
        case "capture": self = .capture
        case "now": self = .now
        case "book":
            let first = parts.path.split(separator: "/").first.map(String.init) ?? ""
            let id = UUID(uuidString: first)
            let hash = (id == nil ? Self.validHash(first) : nil)
                ?? parts.queryItems?.first { $0.name == "sha256" }?.value.flatMap(Self.validHash)
            guard id != nil || hash != nil else { return nil }
            self = .book(id: id, loc: parts.queryItems?.first { $0.name == "loc" }?.value,
                         annotation: query("annotation"), sha256: hash)
        case "new":
            guard let template = query("template") else { return nil }
            self = .newPage(template: template, notebook: query("notebook"))
        default:
            return nil
        }
    }
}
