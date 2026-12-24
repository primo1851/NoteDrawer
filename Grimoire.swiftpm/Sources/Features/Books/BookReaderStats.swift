import SwiftUI

// Reading time and pages for Reading stats (KAN-55), split from BookReader.swift.
extension BookReaderView {
    /// Whether the book is in front of the reader, not under the Library, its notes or another app.
    private var beingRead: Bool { onScreen && scenePhase == .active }

    /// The reader, with its reading counted while it is in front.
    func countingReading(_ content: some View) -> some View {
        content
            .onChange(of: beingRead) { _, reading in
                if reading { recorder?.resume(at: Date()) } else { pauseReading() }
            }
            .onDisappear { endReading() }
    }

    func startReading(at p: BookPosition) {
        guard let book, let progressIndex else { return }
        let now = Date()
        var started = ReadingRecorder(book: bookID, title: book.title, at: progressIndex.characters(at: p, in: book), time: now,
                                      charactersPerMinute: state.pace ?? ReadingPace.typical)
        if !beingRead { started.pause(at: now) }
        recorder = started
    }

    /// Follows the reader's place: `turned` when a page was turned or the text scrolled, not a jump.
    func followReading(to p: BookPosition, turned: Bool) {
        guard let book, let progressIndex else { return }
        guard recorder != nil else { return startReading(at: p) }
        let characters = progressIndex.characters(at: p, in: book)
        if turned { recorder?.moved(to: characters, at: Date()) } else { recorder?.jumped(to: characters, at: Date()) }
    }

    /// Keeps what was read and stops the clock. Reading soon after goes on with the same session.
    private func pauseReading() {
        recorder?.pause(at: Date())
        guard let book, var session = recorder?.session(at: Date()), session.counts else { return }
        session.printedPages = ReadingRuler(book)?.pages(in: session.ranges)
        // The place and marks are saved on their own; a session lost to a full iPad is not worth an alert.
        try? ReadingLog(notebooks: library.folder.deletingLastPathComponent()).save(session)
    }

    /// Before the book closes, or its text changes and characters mean another place.
    func endReading() {
        pauseReading()
        recorder = nil
    }
}
