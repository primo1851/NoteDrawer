import SwiftUI
import UIKit
import PDFKit
import UniformTypeIdentifiers

// Refreshing a book from a newer file, split from BookReader.swift.
extension BookReaderView {
    /// Reads the EPUB again with the newer reader (lists, tables, links and notes), keeping the
    /// book's marks, bookmarks and place by finding their words in the new text (E13).
    func refresh(_ result: Result<URL, Error>) {
        guard let old = book, case .success(let url) = result else { return }
        let accessed = url.startAccessingSecurityScopedResource()
        let data = try? Data(contentsOf: url)
        if accessed { url.stopAccessingSecurityScopedResource() }
        guard let data else { message = "That file could not be read."; return }
        working = true
        let fallback = old.title
        Task {
            do {
                let made: (book: ReflowBook, images: [String: Data]) = try await Task.detached(priority: .userInitiated) {
                    let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("epub")
                    try data.write(to: temporary)
                    defer { try? FileManager.default.removeItem(at: temporary) }
                    return try BookImport.epub(temporary, fallback: fallback)
                }.value
                applyRefresh(made.book, images: made.images, replacing: old, original: data)
            } catch {
                message = "That file could not be read as an EPUB book. \(error.localizedDescription)"
            }
            working = false
        }
    }

    /// Makes a PDF book again from the PDF kept with it, with the newer reader's pictures and
    /// symbols, keeping its marks and place like an EPUB refresh (E16).
    func rereadPDF() {
        guard let old = book, old.source == .pdf else { return }
        guard let data = try? Data(contentsOf: library.originalURL(bookID)) else {
            message = "The PDF kept with this book could not be read."
            return
        }
        working = true
        let title = old.title
        Task {
            do {
                let made: (book: ReflowBook, images: [String: Data]) = try await Task.detached(priority: .userInitiated) {
                    try BookImport.pdf(data, title: title)
                }.value
                var fresh = made.book
                fresh.title = old.title
                fresh.author = old.author
                applyRefresh(fresh, images: made.images, replacing: old)
            } catch {
                message = "The PDF could not be read again, so the earlier book is kept. \(error.localizedDescription)"
            }
            working = false
        }
    }

    /// `original` is the file the fresh text came from, when it isn't the one already kept with the book.
    func applyRefresh(_ fresh: ReflowBook, images newImages: [String: Data], replacing old: ReflowBook, original: Data? = nil) {
        var updated = fresh
        updated.id = old.id
        let before = state
        // The book as it was, kept beside it like the earlier marks.
        let bookFile = library.directory(bookID).appendingPathComponent("book.json")
        let keptBook = library.directory(bookID).appendingPathComponent("book-before-refresh.json")
        try? FileManager.default.removeItem(at: keptBook)
        try? FileManager.default.copyItem(at: bookFile, to: keptBook)
        do {
            try library.save(updated, images: newImages, original: original)
        } catch {
            message = "The refreshed book could not be saved, so the earlier one is kept."
            return
        }
        // The marks as they were, kept beside the book in case any cannot be found again.
        if let data = try? JSONEncoder().encode(before) {
            try? data.write(to: library.directory(bookID).appendingPathComponent("state-before-refresh.json"), options: .atomic)
        }
        let moved = BookAnchoring.reanchor(state.annotations + (state.orphans ?? []), from: old, in: updated)
        state.annotations = Array(moved.kept.prefix(BookState.maxAnnotations))
        state.orphans = moved.orphans.isEmpty ? nil : moved.orphans
        if let marks = state.bookmarks { state.bookmarks = BookReanchor.bookmarks(marks, in: updated) }
        if let p = state.position { state.position = BookReanchor.place(p, from: old, to: updated) }
        if let p = state.furthest { state.furthest = BookReanchor.place(p, from: old, to: updated) }
        book = updated
        images = BookImageCache()
        // Page numbers counted for the earlier text would be wrong now.
        counting?.cancel()
        countingKey = nil
        pageMap = nil
        try? FileManager.default.removeItem(at: library.directory(bookID).appendingPathComponent("pages.json"))
        progressIndex = BookProgress(updated)
        contents = BookContents.entries(updated)
        trail.clear()
        paceMark = nil
        let start = state.position ?? BookPosition(chapter: 0, block: 0, offset: 0)
        chapter = start.chapter
        persist()
        rebuild()
        if let location = layout?.location(of: start) { target = (location, 0, UUID()) }
        let lost = moved.orphans.count
        var told = lost == 0
            ? "The book was read again from the file. Your marks and place were kept."
            : "The book was read again from the file. \(lost) of your marks could not be found in the new text. They are kept under Unanchored in Highlights, not attached to other words."
        if moved.fuzzy > 0 { told += " \(moved.fuzzy) were found with small changes to their words." }
        message = told
    }
}
