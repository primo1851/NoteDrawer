import UIKit
import UniformTypeIdentifiers

/// Book text dragged onto the notes beside the book: the passage and where it sits in the book,
/// so the quote it becomes leads back to it. Other apps receive plain text.
struct BookQuoteDrag: Codable {
    var link: BookLink
    var text: String
    var title: String
    var chapter: String
    var sourcePage: Int?

    static let type = "com.primo.grimoire.bookquote"
    static let utType = UTType(exportedAs: type, conformingTo: .data)
    static let maxText = 4000

    func provider() -> NSItemProvider {
        let provider = NSItemProvider(object: text as NSString)
        let copy = self
        provider.registerDataRepresentation(forTypeIdentifier: Self.type, visibility: .ownProcess) { done in
            done(try? JSONEncoder().encode(copy), nil)
            return nil
        }
        return provider
    }
}

extension Notification.Name {
    /// Posted once a dragged passage has become a quote in the notes; userInfo["link"] is its BookLink.
    static let grimoireQuoteDropped = Notification.Name("grimoire.book.quoteDropped")
}

/// Lets selected book text be dragged out as a linked quote. Shared by the page-by-page and
/// the scrolling reader; without `quote` the text drags as it always did.
final class BookTextDragSource: NSObject, UITextDragDelegate {
    var quote: ((NSRange) -> BookQuoteDrag?)?

    func textDraggableView(_ textDraggableView: UIView & UITextDraggable, itemsForDrag dragRequest: UITextDragRequest) -> [UIDragItem] {
        let suggested = dragRequest.suggestedItems
        guard let view = textDraggableView as? UITextView, let quote else { return suggested }
        let range = dragRequest.dragRange
        let location = view.offset(from: view.beginningOfDocument, to: range.start)
        let length = view.offset(from: range.start, to: range.end)
        guard length > 0, let made = quote(NSRange(location: location, length: length)) else { return suggested }
        let item = UIDragItem(itemProvider: made.provider())
        // Keep the lifted-text preview the system made for the selection.
        if let first = suggested.first { item.previewProvider = first.previewProvider }
        return [item]
    }
}
