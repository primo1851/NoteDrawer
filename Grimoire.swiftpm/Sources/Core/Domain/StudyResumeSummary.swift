import Foundation

/// Display-only metadata for the featured session. The reader owns the saved position.
struct StudyResumeSummary: Equatable {
    let title: String
    let chapter: String?

    init(book: ReflowBook, state: BookState) {
        title = book.title
        if let position = state.position, book.chapters.indices.contains(position.chapter),
           book.clamped(position) == position {
            let text = book.chapters[position.chapter].title
            chapter = text.isEmpty ? nil : text
        } else {
            chapter = nil
        }
    }
}
