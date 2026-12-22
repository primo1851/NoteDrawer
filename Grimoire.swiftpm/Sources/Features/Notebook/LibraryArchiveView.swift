import SwiftUI
import UIKit

/// Makes an archive of the whole library (KAN-59): gathers the files away from the main thread,
/// draws each notebook as a PDF a page at a time, and zips the folder.
@MainActor final class LibraryArchiver: ObservableObject {
    enum Phase: Equatable {
        case idle, gathering, zipping
        case drawing(title: String, done: Int, count: Int)
    }

    struct Finished: Equatable {
        var url: URL
        var manifest: LibraryArchive.Manifest
        var bytes: Int64
    }

    private enum Failure: LocalizedError {
        case noRoom(String), incomplete
        var errorDescription: String? {
            switch self {
            case .noRoom(let warning): return warning
            case .incomplete: return "The ZIP came out incomplete, so it was not kept. Try again."
            }
        }
    }

    @Published private(set) var phase = Phase.idle
    /// An archive ready to be saved. It is in a temporary folder until then.
    @Published private(set) var finished: Finished?
    @Published private(set) var problem: String?
    private var work: Task<Void, Never>?

    var isWorking: Bool { phase != .idle }

    func make(from library: URL, withPDFs: Bool) {
        guard work == nil else { return }
        discard()
        problem = nil
        phase = .gathering
        work = Task {
            do {
                finished = try await archive(library, withPDFs: withPDFs)
            } catch is CancellationError {
                // Stopped by the owner, who needs no message about it.
            } catch {
                problem = StorageGuard.isOutOfSpace(error) ? "There isn't enough free space for the archive." : error.localizedDescription
            }
            phase = .idle
            work = nil
        }
    }

    func stop() { work?.cancel() }

    /// Removes the archive once it is saved elsewhere, or not wanted.
    func discard() {
        if let finished { try? FileManager.default.removeItem(at: finished.url.deletingLastPathComponent()) }
        finished = nil
    }

    private func archive(_ library: URL, withPDFs: Bool) async throws -> Finished {
        let now = Date()
        let place = Self.workplace.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let folder = place.appendingPathComponent(LibraryArchive.name(for: now), isDirectory: true)
        do {
            var manifest = try await Self.gather(library, to: folder, now: now)
            if withPDFs { try await draw(&manifest, in: folder) }
            phase = .zipping
            let made = try await Self.zip(folder, manifest: manifest)
            return Finished(url: made.url, manifest: manifest, bytes: made.bytes)
        } catch {
            try? FileManager.default.removeItem(at: place)
            throw error
        }
    }

    private func draw(_ manifest: inout LibraryArchive.Manifest, in folder: URL) async throws {
        for index in manifest.notebooks.indices {
            try Task.checkCancellation()
            let notebook = manifest.notebooks[index]
            phase = .drawing(title: notebook.title, done: index, count: manifest.notebooks.count)
            let document = try await Self.notebook(at: folder.appendingPathComponent(notebook.file))
            let file = (notebook.file as NSString).deletingPathExtension + ".pdf"
            let url = folder.appendingPathComponent(file)
            if try await ProofExport.writePDF(document, to: url) {
                manifest.notebooks[index].pdf = file
            } else {
                try? FileManager.default.removeItem(at: url)
                manifest.leftOut.append("the PDF of \(notebook.title)")
            }
        }
    }

    // MARK: Away from the main thread

    private nonisolated static var workplace: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Grimoire-Archive", isDirectory: true)
    }

    private nonisolated static func gather(_ library: URL, to folder: URL, now: Date) async throws -> LibraryArchive.Manifest {
        // One left behind when the app was closed partway takes space for nothing.
        let left = (try? FileManager.default.contentsOfDirectory(at: workplace, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for url in left {
            let changed = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if changed < now.addingTimeInterval(-86_400) { try? FileManager.default.removeItem(at: url) }
        }
        let usage = StorageUsage.measure(library: library)
        let size = StorageGuard.Operation.archive(bytes: usage.notebooks + usage.books)
        let space = WorkspaceModel.availableCapacity(at: library)
        if StorageGuard.blocks(available: space, for: size) {
            throw Failure.noRoom(StorageGuard.warning(available: space, for: size) ?? "There isn't enough free space for the archive.")
        }
        return try LibraryArchive.write(to: folder, notebooks: library, now: now, between: { try Task.checkCancellation() })
    }

    private nonisolated static func notebook(at url: URL) async throws -> DomainDocument {
        try JSONDecoder().decode(DomainDocument.self, from: Data(contentsOf: url))
    }

    private nonisolated static func zip(_ folder: URL, manifest: LibraryArchive.Manifest) async throws -> (url: URL, bytes: Int64) {
        try LibraryArchive.finish(manifest, in: folder)
        let target = folder.deletingLastPathComponent().appendingPathComponent(folder.lastPathComponent + ".zip", isDirectory: false)
        var refused: NSError?
        var failure: Error? = Failure.incomplete
        // Reading a folder for uploading hands over a ZIP of it, which is gone when the block ends.
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &refused) { url in
            do {
                try FileManager.default.copyItem(at: url, to: target)
                failure = nil
            } catch { failure = error }
        }
        if let refused { throw refused }
        if let failure { throw failure }
        try Task.checkCancellation()
        let bytes = Int64(try target.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
        // From 4 GB a ZIP keeps its sizes in another part of the file, which ZipIndex doesn't read.
        if bytes < Int64(UInt32.max) {
            let index = try ZipIndex(Data(contentsOf: target, options: .alwaysMapped))
            guard LibraryArchive.holds(index, everythingIn: folder) else { throw Failure.incomplete }
        }
        try? FileManager.default.removeItem(at: folder)
        return (target, bytes)
    }
}

extension ProofExport {
    /// Writes a notebook's pages to a PDF file as they look now. The app answers between pages.
    /// False when a page can't be drawn.
    static func writePDF(_ document: DomainDocument, to url: URL) async throws -> Bool {
        guard let first = document.pages.first else { return false }
        var sheet = rect(first)
        guard let context = CGContext(url as CFURL, mediaBox: &sheet, nil) else { return false }
        var failed = false
        for page in document.pages where !failed && !Task.isCancelled {
            autoreleasepool {
                var sheet = rect(page)
                context.beginPage(mediaBox: &sheet)
                // A PDF's own pages start at the bottom; everything here is drawn from the top.
                context.translateBy(x: 0, y: CGFloat(page.height))
                context.scaleBy(x: 1, y: -1)
                UIGraphicsPushContext(context)
                draw(page, context, onFailure: { failed = true })
                UIGraphicsPopContext()
                context.endPage()
            }
            await Task.yield()
        }
        context.closePDF()
        try Task.checkCancellation()
        guard !failed, let made = CGPDFDocument(url as CFURL) else { return false }
        return made.numberOfPages == document.pages.count
    }
}

/// Settings › Storage › Export everything: one ZIP that can be read without Grimoire (KAN-59).
struct LibraryArchiveView: View {
    let library: URL
    /// Saves the open notebook first, so the archive has the last stroke.
    let save: () -> Bool
    @StateObject private var archiver = LibraryArchiver()
    @State private var withPDFs = true
    @State private var saving = false
    @State private var report: [String] = []

    var body: some View {
        List {
            ManuscriptSection("Archive", footer: "A ZIP of your whole library that can be read without Grimoire, to keep or take elsewhere. To move to another iPad, use a backup instead: an archive has no brushes, fonts, desks or settings.") {
                Toggle("A PDF of each notebook", isOn: $withPDFs).disabled(archiver.isWorking)
                if archiver.isWorking {
                    progress
                    Button("Stop", systemImage: "xmark.circle") { archiver.stop() }
                } else {
                    Button("Make an archive…", systemImage: "archivebox") { make() }
                }
                if let problem = archiver.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(ReleaseAppearance.accent)
                }
                ForEach(report, id: \.self) { Text($0).foregroundStyle(ReleaseAppearance.inkMuted) }
            }
            ManuscriptSection("What is in it") {
                part("Notebooks", "book.closed", "As files Grimoire can import, and as PDFs if you choose.")
                part("Books", "books.vertical", "The EPUB and PDF files you added.")
                part("Highlights and notes", "highlighter", "As Markdown to read, and as W3C annotations for other apps.")
                part("Assets and tables", "photo.on.rectangle", "Saved pictures and ink, and correspondences for a spreadsheet.")
                part("A list of everything", "list.bullet.rectangle", "What each file is, with the ids that links use.")
            }
        }
        .manuscriptList()
        .navigationTitle("Export everything")
        .onChange(of: archiver.finished) { _, finished in saving = finished != nil }
        .onChange(of: archiver.isWorking) { _, working in UIApplication.shared.isIdleTimerDisabled = working }
        .onDisappear {
            archiver.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .sheet(isPresented: $saving, onDismiss: { archiver.discard() }) {
            if let finished = archiver.finished {
                BackupExportPicker(url: finished.url, onSaved: {
                    Haptics.success()
                    report = LibraryArchive.report(finished.manifest, bytes: finished.bytes)
                }, onFinished: { saving = false })
            }
        }
    }

    @ViewBuilder private var progress: some View {
        switch archiver.phase {
        case .idle: EmptyView()
        case .gathering: waiting("Gathering your library…")
        case .zipping: waiting("Making the ZIP…")
        case .drawing(let title, let done, let count):
            ProgressView(value: Double(done), total: Double(max(1, count))) {
                Text("Drawing “\(title)”")
            } currentValueLabel: {
                Text("\(done + 1) of \(count). Stay on this screen until it is done.").manuscriptNote()
            }
            .tint(ReleaseAppearance.accent)
        }
    }

    private func waiting(_ text: String) -> some View {
        HStack(spacing: ReleaseAppearance.Spacing.panel) {
            ProgressView()
            Text(text)
        }
        .accessibilityElement(children: .combine)
    }

    private func part(_ title: String, _ symbol: String, _ detail: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                Text(title)
                Text(detail).manuscriptNote()
            }
        } icon: { Image(systemName: symbol) }
        .accessibilityElement(children: .combine)
    }

    private func make() {
        report = save() ? [] : ["The open notebook couldn't be saved, so the archive may not have its last changes."]
        archiver.make(from: library, withPDFs: withPDFs)
    }
}
