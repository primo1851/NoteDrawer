import Foundation

/// Keep the names independent of user input so the relative image reference travels
/// with the Markdown document even after renaming the containing folder.
enum NotebookMarkdown {
    static let documentName = "Page.md"
    static let assetName = "assets/page.png"

    static func text(page: DomainPage, notebook: UUID) -> String {
        let source = AppRoute.page(notebook: notebook, page: page.id).url
        var blocks = [
            "# " + literal(page.name).replacingOccurrences(of: "\n", with: " "),
            "[Open page in Grimoire](\(source.absoluteString))",
            "![Page artwork](\(assetName))"
        ]

        // Never transcribe hidden or masked material that the rendered proof omits.
        func appendText(_ layers: [DomainLayer]) {
            for layer in layers where layer.visible && layer.opacity > 0 &&
                layer.maskPNG == nil && layer.vectorMask == nil && layer.clippedToBelow != true {
                if layer.kind == .group { appendText(layer.children) }
                guard layer.kind == .text, let payload = layer.payload,
                      let value = String(data: payload, encoding: .utf8), !value.isEmpty else { continue }
                let body = literal(value)
                if let link = layer.bookLink {
                    let url = BookLocator.url(book: link.bookID, start: link.start, end: link.end, annotation: link.annotation)
                    blocks.append("> " + body.replacingOccurrences(of: "\n", with: "\n> "))
                    blocks.append("[Open passage in Grimoire](\(url.absoluteString))")
                } else {
                    blocks.append(body.replacingOccurrences(of: "\n", with: "  \n"))
                }
            }
        }
        appendText(page.layers)
        for note in page.attachments ?? [] where note.kind == .note && note.folded != true {
            if let value = note.text, !value.isEmpty { blocks.append(literal(value)) }
        }
        for (index, link) in (page.links ?? []).enumerated() {
            let url = AppRoute.page(notebook: link.notebookID, page: link.pageID).url
            blocks.append("[Related page \(index + 1)](\(url.absoluteString))")
        }
        return blocks.joined(separator: "\n\n") + "\n"
    }

    // Treat pasted text as text, including HTML, image syntax and link destinations.
    private static func literal(_ value: String) -> String {
        let normalized = value.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        var result = ""
        for scalar in normalized.unicodeScalars {
            if #"\`*_{}[]<>()#+-.!|~&"#.unicodeScalars.contains(scalar) { result.append("\\") }
            result.unicodeScalars.append(scalar)
        }
        return result
    }
}
