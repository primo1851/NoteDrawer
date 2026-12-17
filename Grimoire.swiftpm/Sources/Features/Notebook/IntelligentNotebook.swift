import SwiftUI
import UIKit
import PencilKit
import Vision
import CryptoKit

extension DomainPage {
    var handwritingFingerprint: String? {
        guard let bytes = try? recognitionBytes() else { return nil }
        return SHA256.hash(data:bytes).map { String(format:"%02x",$0) }.joined()
    }
}

private enum RecognitionError: LocalizedError {
    case empty, render, unsupportedLanguage, changed
    var errorDescription: String? {
        switch self {
        case .empty: return "No visible handwriting or painted strokes on this page."
        case .render: return "Could not render the handwriting for recognition. Original artwork is unchanged."
        case .unsupportedLanguage: return "The selected language is unavailable in this device's recognition model."
        case .changed: return "The source artwork changed. Recognize the page again."
        }
    }
}

// Render the handwriting only on white, excluding the template, PDF, images,
// geometry and typed text. Use the existing layer renderer for raster art.
@MainActor private enum HandwritingImage {
    static func make(_ page: DomainPage) throws -> Data {
        let p = page.recognitionArtwork
        guard !p.layers.isEmpty else { throw RecognitionError.empty }
        let scale = min(3.0, 3200.0/max(p.width,p.height))
        let pixels = PagePixels(width:max(1,Int((p.width*scale).rounded())),height:max(1,Int((p.height*scale).rounded())))
        let bounds = CGRect(x:0,y:0,width:p.width,height:p.height)
        let f = UIGraphicsImageRendererFormat(); f.scale = 1; f.opaque = true; f.preferredRange = .standard
        var failed = false
        let image = UIGraphicsImageRenderer(size:CGSize(width:pixels.width,height:pixels.height),format:f).image { r in
            let c = r.cgContext
            UIColor.white.setFill(); c.fill(CGRect(x:0,y:0,width:pixels.width,height:pixels.height))
            c.scaleBy(x:CGFloat(pixels.width)/bounds.width,y:CGFloat(pixels.height)/bounds.height)
            ProofExport.drawLayers(p.layers,page:p,context:c,previewPixels:pixels,highPrecision:false,onFailure:{failed=true})
        }
        guard !failed, let bytes = image.pngData() else { throw RecognitionError.render }
        return bytes
    }
}

private enum HandwritingVision {
    static func recognize(_ image: Data, language: String, priority: TaskPriority) async throws -> String {
        try await withThrowingTaskGroup(of: String.self) { group in
            group.addTask(priority: priority) {
                try Task.checkCancellation()
                let text = try recognizeImage(image, language: language)
                try Task.checkCancellation()
                return text
            }
            guard let result = try await group.next() else { throw CancellationError() }
            try Task.checkCancellation()
            return result
        }
    }

    private static func recognizeImage(_ image:Data, language:String) throws -> String {
        let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let supported = try request.supportedRecognitionLanguages()
        let desired = language == "Portuguese" ? ["pt-BR"] : language == "English" ? ["en-US"] : ["en-US","pt-BR"]
        let available = desired.filter { supported.contains($0) }
        guard !available.isEmpty else { throw RecognitionError.unsupportedLanguage }
        request.recognitionLanguages = available
        try VNImageRequestHandler(data:image,options:[:]).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator:"\n")
    }
}

@MainActor func indexHandwritingAfterPause(
    _ model: WorkspaceModel, notebookID: UUID, pageID: UUID, language: String
) async throws {
    try await Task.sleep(nanoseconds: 1_200_000_000)
    while !PencilPreviewActivity.isIdle {
        try await Task.sleep(nanoseconds: 200_000_000)
    }
    guard model.document.id == notebookID, (model.document.selectedPageID ?? model.document.pages.first?.id) == pageID,
          let page = model.document.pages.first(where: { $0.id == pageID }),
          let fingerprint = page.handwritingFingerprint else { return }
    let store = model.package(notebookID).recognitionStore
    guard store.load(pageID, fingerprint: fingerprint) == nil else { return }
    let image: Data
    do { image = try HandwritingImage.make(page) }
    catch RecognitionError.empty { return }
    let text = try await HandwritingVision.recognize(image, language: language, priority: .utility)
    try Task.checkCancellation()
    guard !text.isEmpty, model.document.id == notebookID, (model.document.selectedPageID ?? model.document.pages.first?.id) == pageID,
          model.document.pages.first(where: { $0.id == pageID })?.handwritingFingerprint == fingerprint,
          store.load(pageID, fingerprint: fingerprint) == nil else { return }
    try store.save(RecognitionRecord(fingerprint: fingerprint, text: text, language: language), page: pageID)
}

@MainActor struct HandwritingPanel28: View {
    @ObservedObject var model: WorkspaceModel
    let pageID: UUID
    let notebookID: UUID
    @Environment(\.dismiss) private var dismiss
    @AppStorage("grimoire.ocr.language") private var language = "English + Portuguese"
    @AppStorage("grimoire.ocr.automatic") private var automatic = false
    @State private var text = ""
    @State private var fingerprint: String?
    @State private var message = "Recognize the visible handwriting and review the result."
    @State private var running = false
    @State private var work: Task<Void,Never>?
    private var page: DomainPage? { model.document.id == notebookID ? model.document.pages.first(where:{$0.id == pageID}) : nil }
    private var store: RecognitionStore { model.package(notebookID).recognitionStore }
    var body: some View {
        NavigationStack {
            Form {
                Section("Recognition") {
                    Toggle("Automatically index handwriting", isOn: $automatic)
                    Picker("Language",selection:$language) { ForEach(["English + Portuguese","English","Portuguese"],id:\.self) { Text($0) } }
                    Button("Recognize this page",systemImage:"text.viewfinder") { start(all:false) }.disabled(running)
                    Button("Index all pages in this notebook",systemImage:"doc.text.magnifyingglass") { start(all:true) }.disabled(running)
                    if running { ProgressView(); Button("Cancel",role:.cancel) { work?.cancel() } }
                    Text(message).font(.caption).foregroundStyle(.secondary)
                }
                if let page {
                    Section("Source page") {
                        PagePreview23(page: page, maxWidth: 190, maxDimension: 330)
                            .frame(maxWidth: .infinity).accessibilityLabel(page.name)
                    }.listRowBackground(ReleaseAppearance.panel)
                }
                Section("Recognized text · editable") {
                    TextEditor(text:$text).frame(minHeight:180).disabled(running)
                    Button("Save corrected text to search index") { saveText() }.disabled(running || fingerprint == nil)
                    Button("Copy text",systemImage:"doc.on.doc") { UIPasteboard.general.string = text }.disabled(text.isEmpty || running)
                    Button("Add as editable text layer",systemImage:"textformat") { convert() }.disabled(text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || running || fingerprint == nil)
                }
                Section { Text("Recognition stays on your device. Original strokes are kept. Edited handwriting needs to be recognized again. Printed PDF backgrounds and images are not recognized here.").font(.caption) }
            }.scrollContentBackground(.hidden).grimoireSheetSurface().navigationTitle("Handwriting recognition").toolbar { Button("Done") { dismiss() } }
            .onAppear { load() }.onDisappear { work?.cancel() }
        }
    }
    private func load() {
        guard let p = page, let hash = p.handwritingFingerprint, let record = store.load(p.id,fingerprint:hash) else { return }
        text = record.text; fingerprint = hash; message = "Saved recognition loaded. You can correct the text."
    }
    private func saveText() {
        do {
            guard let p = page, let hash = fingerprint, hash == p.handwritingFingerprint else { throw RecognitionError.changed }
            try store.save(RecognitionRecord(fingerprint:hash,text:text,language:language),page:p.id)
            message = "Search index saved."
        } catch { message = error.localizedDescription }
    }
    private func convert() {
        guard let p = page, let hash = fingerprint, hash == p.handwritingFingerprint else { message = RecognitionError.changed.localizedDescription; return }
        var layer = DomainLayer(name:"Recognized text",kind:.text); layer.payload = Data(text.utf8)
        model.execute([.addLayer(p.id,layer)]); message = "Added editable text layer; original handwriting preserved."
    }
    private func start(all:Bool) {
        guard let p = page else { return }
        let ids = all ? model.document.pages.map(\.id) : [p.id]
        let chosenLanguage = language
        running = true
        work = Task { @MainActor in
            defer { running = false }
            var indexed = 0, skipped = 0, failed = 0
            for (i,id) in ids.enumerated() {
                if Task.isCancelled { message = "Cancelled after \(indexed) indexed pages."; return }
                // Another notebook opened: stop rather than count every remaining page as failed.
                guard model.document.id == notebookID else { message = "Stopped after \(indexed) indexed pages: another notebook was opened."; return }
                guard let source = model.document.pages.first(where:{$0.id == id}), let hash = source.handwritingFingerprint else { skipped += 1; continue }
                message = "Recognizing page \(i+1) of \(ids.count)…"
                if all, store.load(id,fingerprint:hash)?.language == chosenLanguage { skipped += 1; continue }
                do {
                    await Task.yield()
                    let bytes = try HandwritingImage.make(source)
                    let result = try await HandwritingVision.recognize(bytes, language: chosenLanguage, priority: .userInitiated)
                    try Task.checkCancellation()
                    guard model.document.id == notebookID, model.document.pages.first(where:{$0.id == id})?.handwritingFingerprint == hash else { throw RecognitionError.changed }
                    try store.save(RecognitionRecord(fingerprint:hash,text:result,language:chosenLanguage),page:id)
                    if id == pageID { text = result; fingerprint = hash }
                    indexed += 1
                } catch is CancellationError { message = "Cancelled after \(indexed) indexed pages."; return }
                catch RecognitionError.empty { skipped += 1; if !all { message = RecognitionError.empty.localizedDescription; return } }
                catch { failed += 1; if !all { message = error.localizedDescription; return } }
            }
            message = all ? "Indexed \(indexed) · skipped \(skipped) · failed \(failed)." : (text.isEmpty ? "No text recognized. Try another language or darker writing." : "Recognition complete. Review the text below.")
        }
    }
}

@MainActor struct GlobalSearch28: View {
    @ObservedObject var model: WorkspaceModel
    var initialQuery: String = ""
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var all = true
    @State private var loading = true
    @State private var entries: [NotebookSearchEntry] = []
    @State private var message = ""
    @AppStorage("grimoire.search.recent") private var recentJSON = "[]"
    let onSelect: (NotebookSearchEntry)->Bool

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var recentSearches: [String] { (try? JSONDecoder().decode([String].self, from: Data(recentJSON.utf8))) ?? [] }

    private func remember(_ text: String) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        var list = recentSearches.filter { $0.caseInsensitiveCompare(value) != .orderedSame }
        list.insert(value, at: 0)
        if let bytes = try? JSONEncoder().encode(Array(list.prefix(8))) { recentJSON = String(decoding: bytes, as: UTF8.self) }
    }

    private var matches: [NotebookSearchEntry] {
        entries.filter { (all || $0.notebookID == model.document.id) && $0.matches(query) }
    }

    /// Results grouped by notebook, the current notebook first.
    struct ResultGroup: Identifiable {
        var id: UUID
        var title: String
        var hits: [NotebookSearchEntry]
    }

    private func grouped(_ hits: [NotebookSearchEntry]) -> [ResultGroup] {
        var order: [UUID] = []
        var titles: [UUID: String] = [:]
        var buckets: [UUID: [NotebookSearchEntry]] = [:]
        for hit in hits {
            if buckets[hit.notebookID] == nil { order.append(hit.notebookID); titles[hit.notebookID] = hit.notebook }
            buckets[hit.notebookID, default: []].append(hit)
        }
        let current = model.document.id
        let sorted = order.filter { $0 == current } + order.filter { $0 != current }
        return sorted.map { ResultGroup(id: $0, title: titles[$0] ?? "Notebook", hits: buckets[$0] ?? []) }
    }

    private func symbol(_ kind: String) -> String {
        switch kind {
        case "Page": return "doc.text"
        case "Handwriting": return "pencil.and.scribble"
        case "Text": return "textformat"
        default: return "square.3.layers.3d"
        }
    }

    private func resultRow(_ hit: NotebookSearchEntry) -> some View {
        Button {
            remember(query)
            if onSelect(hit) { dismiss() } else { message = model.status }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol(hit.kind))
                    .foregroundStyle(ReleaseAppearance.accent)
                    .frame(width: 28, height: 28)
                    .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(MatchHighlight.terms(hit.title.isEmpty ? hit.page : hit.title, query: query))
                        .font(.body.weight(.medium)).lineLimit(2)
                    Text(hit.kind == "Page" ? hit.kind : hit.kind + " · " + (hit.page.isEmpty ? "Untitled page" : hit.page))
                        .font(.caption).foregroundStyle(.secondary)
                    if !hit.content.isEmpty {
                        Text(MatchHighlight.terms(hit.excerpt(for: query), query: query)).font(.subheadline)
                            .foregroundStyle(.secondary).lineLimit(3)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var startState: some View {
        if !recentSearches.isEmpty {
            Section {
                ForEach(recentSearches, id: \.self) { text in
                    Button { query = text } label: {
                        Label(text, systemImage: "clock.arrow.circlepath").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Button("Clear recent searches", role: .destructive) { recentJSON = "[]" }.font(.subheadline)
            } header: { Text("Recent searches") }
        }
        Section {
            Label("Notebook and page names", systemImage: "doc.text")
            Label("Typed text and captions", systemImage: "textformat")
            Label("Handwriting you have recognized", systemImage: "pencil.and.scribble")
            Label("Tags and links", systemImage: "link")
        } header: { Text("Search looks in") }
            .font(.subheadline).foregroundStyle(.secondary)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Scope", selection: $all) {
                        Text("All notebooks").tag(true)
                        Text("Current notebook").tag(false)
                    }.pickerStyle(.segmented)
                }
                if loading { ProgressView("Building search index…") }
                if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary) }
                if !loading && trimmedQuery.isEmpty { startState }
                if !loading && !trimmedQuery.isEmpty {
                    let hits = matches
                    if hits.isEmpty {
                        ContentUnavailableView {
                            Label("No matching notes", systemImage: "magnifyingglass")
                        } description: {
                            Text(all ? "Try fewer words, or recognize handwriting on more pages." : "Try searching all notebooks.")
                        } actions: {
                            if !all { Button("Search all notebooks") { all = true }.grimoirePrimaryButton() }
                            Button("Clear search") { query = "" }
                        }.listRowBackground(Color.clear)
                    } else {
                        Text(hits.count == 1 ? "1 result" : "\(min(hits.count, 500)) results")
                            .font(.caption).foregroundStyle(.secondary)
                        ForEach(grouped(Array(hits.prefix(500)))) { group in
                            Section {
                                ForEach(group.hits) { resultRow($0) }
                            } header: {
                                Label(group.title, systemImage: "book.closed")
                            }
                        }
                        if hits.count > 500 { Text("Showing the first 500 results. Add a word to narrow them.").font(.caption) }
                    }
                }
            }
            .scrollContentBackground(.hidden).grimoireSheetSurface().tint(ReleaseAppearance.accent)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search notes and handwriting")
            .onSubmit(of: .search) { remember(query) }
            .navigationTitle("Search notebooks").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .task {
                if query.isEmpty { query = initialQuery }
                await rebuild()
            }
        }
    }
    private func rebuild() async {
        let root = model.root, current = model.document, ids = model.books.filter{$0 != current.id}
        let result = await Task.detached(priority:.userInitiated) {
            SearchCorpus.build(notebooks: root, current: current, others: ids) { $0.handwritingFingerprint }
        }.value
        guard !Task.isCancelled else { return }
        entries = result.entries; loading = false
        message = result.unreadable == 0 ? "" : "\(result.unreadable) notebooks could not be read."
    }
}
