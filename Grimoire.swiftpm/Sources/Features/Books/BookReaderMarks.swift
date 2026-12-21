import SwiftUI
import UIKit
import UniformTypeIdentifiers

// The highlights and bookmarks sheet, split from BookReader.swift.
extension BookReaderView {
    var marksSheet: some View {
        NavigationStack {
            List {
                if let bookmarks = state.bookmarks, !bookmarks.isEmpty {
                    Section("Bookmarks") {
                        ForEach(bookmarks) { mark in
                            Button {
                                showingMarks = false
                                go(to: mark.position, remember: true)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Label {
                                        Text(mark.excerpt.isEmpty ? "Bookmark" : mark.excerpt).lineLimit(2)
                                    } icon: {
                                        Image(systemName: "bookmark.fill").foregroundStyle(chrome.text)
                                    }
                                    Text(chapterTitle(mark.position.chapter)).manuscriptText(.caption).foregroundStyle(chrome.secondary)
                                }
                            }.buttonStyle(.plain)
                        }
                        .onDelete { offsets in
                            var kept = state.bookmarks ?? []
                            kept.remove(atOffsets: offsets)
                            state.bookmarks = kept.isEmpty ? nil : kept
                            persist()
                        }
                    }
                    .listRowBackground(chrome.background)
                }
                Section {
                    if state.annotations.isEmpty && state.bookmarks?.isEmpty == false {
                        Text("Select text to highlight, underline or quote it to your notes.").foregroundStyle(chrome.secondary)
                    }
                    ForEach(state.annotations.sorted { $0.start < $1.start }) { mark in
                        Button {
                            showingMarks = false
                            go(to: mark.start, remember: true)
                        } label: {
                            markRow(mark)
                        }.buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        let sorted = state.annotations.sorted { $0.start < $1.start }
                        let ids = Set(offsets.map { sorted[$0].id })
                        state.annotations.removeAll { ids.contains($0.id) }
                        persist(); rebuild()
                    }
                } header: {
                    if state.bookmarks?.isEmpty == false { Text("Highlights") }
                }
                .listRowBackground(chrome.background)
                if let orphans = state.orphans, !orphans.isEmpty {
                    UnanchoredMarksSection(chrome: chrome, orphans: orphans, removeOrphans: removeOrphans,
                                           attachSuggested: { mark in
                                               if let start = mark.suggestedStart, let end = mark.suggestedEnd { attach(mark, start: start, end: end) }
                                           },
                                           reattach: { mark in
                                               reattaching = mark
                                               BookMarkMenu.reattaching = true
                                               showingMarks = false
                                           })
                        .listRowBackground(chrome.background)
                }
            }
            .scrollContentBackground(.hidden)
            .overlay {
                if state.annotations.isEmpty && (state.bookmarks ?? []).isEmpty && (state.orphans ?? []).isEmpty {
                    ContentUnavailableView("No highlights yet", systemImage: "highlighter",
                                           description: Text("Select text in the book to highlight, underline or quote it to your notes. Bookmarks you add are listed here too."))
                }
            }
            .navigationTitle("Highlights and bookmarks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { showingMarks = false } }
                ToolbarItem(placement: .primaryAction) {
                    if let book { exportMenu(book) }
                }
            }
            .sheet(item: $editingNote) { mark in noteEditor(mark) }
            .sheet(item: $shareFile) { file in ShareFileSheet(url: file.url).ignoresSafeArea() }
            .fileImporter(isPresented: $importingMarks, allowedContentTypes: [.json]) { result in importMarks(result) }
        }
        .readerSheet(chrome)
    }

    /// A highlight in the list: its words in its colour, its note, and where it is.
    func markRow(_ mark: BookAnnotation) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(mark.excerpt)
                .underline(mark.style == .underline, color: Color(uiColor: BookTheme.color(hex: mark.colorHex))) // content color
                .lineLimit(3)
                .padding(.horizontal, ReleaseAppearance.Spacing.small)
                .background(mark.style == .highlight ? Color(uiColor: BookTheme.color(hex: mark.colorHex)).opacity(0.5) : Color.clear) // content color
            if let text = mark.note, !text.isEmpty {
                Text(text).manuscriptText(.callout).lineLimit(4).padding(.leading, ReleaseAppearance.Spacing.small)
            }
            HStack {
                Text(chapterTitle(mark.start.chapter)).manuscriptText(.caption).foregroundStyle(chrome.secondary)
                if mark.anchor == .fuzzy {
                    Label("Text changed since marked", systemImage: "arrow.triangle.branch")
                        .manuscriptText(.caption).foregroundStyle(chrome.secondary)
                }
                Spacer()
                Button {
                    editingNote = mark
                } label: {
                    Label(mark.note?.isEmpty == false ? "Edit note" : "Add note", systemImage: "square.and.pencil").manuscriptText(.caption)
                }
                .buttonStyle(.bordered)
                if mark.colorHex == Self.quoteColor && onOpenNote != nil {
                    Button {
                        showingMarks = false
                        openNote(mark)
                    } label: {
                        Label("Open note", systemImage: "note.text").manuscriptText(.caption)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    func exportMenu(_ book: ReflowBook) -> some View {
        let empty = state.annotations.isEmpty && (state.orphans ?? []).isEmpty
        return Menu {
            Section("Export highlights and notes") {
                ForEach(BookHighlightsExport.Format.allCases) { format in
                    Button(format.title, systemImage: format == .json ? "curlybraces" : format == .csv ? "tablecells" : "doc.plaintext") {
                        export(format, book: book)
                    }
                    .disabled(empty)
                }
            }
            if let onNotesPages, !state.annotations.isEmpty {
                Button("Add as notes pages", systemImage: "doc.text") {
                    showingMarks = false
                    let entries = BookNotesExport.entries(book: book, annotations: state.annotations, quoteColor: Self.quoteColor)
                    onNotesPages(book.title, BookNotesExport.notePages(book: book, entries: entries))
                }
            }
            Button("Import highlights (JSON)…", systemImage: "square.and.arrow.down") { importingMarks = true }
        } label: {
            Label("Export", systemImage: "square.and.arrow.up")
        }
    }

    func export(_ format: BookHighlightsExport.Format, book: ReflowBook) {
        // The file's hash in each link lets it find the book after it is imported again (KAN-82).
        let data = BookHighlightsExport.data(format, book: book, marks: state.annotations, orphans: state.orphans ?? [],
                                             sha256: library.identity(book.id)?.sha256)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Highlights", isDirectory: true)
        let url = folder.appendingPathComponent(BookHighlightsExport.fileName(book, format))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            shareFile = SharedFile(url: url)
        } catch {
            message = "The highlights could not be written for sharing. \(error.localizedDescription)"
        }
    }

    /// Highlights from a JSON export, of this book or another copy of it, found in this book's text.
    func importMarks(_ result: Result<URL, Error>) {
        guard let book, case .success(let url) = result else { return }
        let accessed = url.startAccessingSecurityScopedResource()
        let data = try? Data(contentsOf: url)
        if accessed { url.stopAccessingSecurityScopedResource() }
        guard let data else { message = "That file could not be read."; return }
        do {
            let read = try BookHighlightsExport.read(data)
            let merged = BookHighlightsExport.merge(read.marks, into: state, book: book)
            state = merged.state
            persist(); rebuild()
            var told = "Added \(merged.added) highlight\(merged.added == 1 ? "" : "s")"
            if read.bookID != book.id && read.title != book.title { told += " from “\(read.title)”" }
            told += merged.orphaned > 0 ? ". \(merged.orphaned) could not be found in this book and are listed under Unanchored." : "."
            message = told
        } catch {
            message = error.localizedDescription
        }
    }

    /// Puts an unanchored highlight on the chosen passage and takes it off the Unanchored list.
    func attach(_ orphan: BookAnnotation, start: BookPosition, end: BookPosition) {
        guard let book, let mark = BookAnchoring.reattach(orphan, start: start, end: end, in: book) else {
            message = "Select the passage to attach the highlight to."
            return
        }
        guard state.annotations.count < BookState.maxAnnotations else { message = "This book has the most marks it can hold."; return }
        state.annotations.append(mark)
        let kept = (state.orphans ?? []).filter { $0.id != orphan.id }
        state.orphans = kept.isEmpty ? nil : kept
        endReattach()
        persist(); rebuild()
        message = "Highlight attached."
        Haptics.tap()
    }

    func endReattach() {
        reattaching = nil
        BookMarkMenu.reattaching = false
    }

    /// Shown while an unanchored highlight waits for its passage.
    func reattachBanner(_ orphan: BookAnnotation) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "link.badge.plus").accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Select the passage, then choose Attach highlight here.").manuscriptText(.callout).fontWeight(.semibold)
                Text(orphan.excerpt).manuscriptText(.caption).foregroundStyle(chrome.secondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            Button("Cancel") { endReattach() }.buttonStyle(.bordered)
        }
        .padding(ReleaseAppearance.Spacing.panel)
        .foregroundStyle(chrome.text)
        .background(chrome.background, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card))
        .padding(.horizontal, ReleaseAppearance.Spacing.inset).padding(.top, ReleaseAppearance.Spacing.margin)
        .accessibilityElement(children: .contain)
    }

    func removeOrphans(_ ids: Set<UUID>) {
        let kept = (state.orphans ?? []).filter { !ids.contains($0.id) }
        state.orphans = kept.isEmpty ? nil : kept
        persist()
    }

    func noteEditor(_ mark: BookAnnotation) -> some View {
        BookNoteEditor(chrome: chrome, excerpt: mark.excerpt, note: mark.note ?? "", themes: mark.themes) { text, themes in
            guard let i = state.annotations.firstIndex(where: { $0.id == mark.id }) else { return }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            state.annotations[i].note = trimmed.isEmpty ? nil : String(trimmed.prefix(BookAnnotation.maxNote))
            state.annotations[i].themes = themes
            state.annotations[i].modified = Date()
            persist()
        }
    }
}
