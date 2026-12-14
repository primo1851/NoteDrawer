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
extension DomainPackage {
    var recognitionStore: RecognitionStore { RecognitionStore(root:root.appendingPathComponent("recognition-v1",isDirectory:true)) }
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
                guard model.document.id == notebookID, let source = model.document.pages.first(where:{$0.id == id}), let hash = source.handwritingFingerprint else { failed += 1; continue }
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
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var all = true
    @State private var loading = true
    @State private var entries: [NotebookSearchEntry] = []
    @State private var message = ""
    let onSelect: (NotebookSearchEntry)->Bool
    var body: some View {
        NavigationStack {
            List {
                Section { Picker("Scope",selection:$all) { Text("All notebooks").tag(true); Text("Current notebook").tag(false) }.pickerStyle(.segmented) }
                if loading { ProgressView("Building search index…") }
                if !message.isEmpty { Text(message).font(.caption).foregroundStyle(.secondary) }
                let matches = entries.filter { (all || $0.notebookID == model.document.id) && $0.matches(query) }
                if !loading && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && matches.isEmpty {
                    ContentUnavailableView {
                        Label("No matching notes", systemImage: "magnifyingglass")
                    } actions: {
                        Button("Clear search") { query = "" }
                    }.listRowBackground(Color.clear)
                }
                ForEach(matches.prefix(500)) { hit in
                    Button { if onSelect(hit) { dismiss() } else { message = model.status } } label: {
                        VStack(alignment:.leading,spacing:4) {
                            Text(hit.title).font(.headline); Text("\(hit.notebook) · \(hit.page) · \(hit.kind)").font(.caption).foregroundStyle(.secondary)
                            if !hit.content.isEmpty { Text(hit.content).font(.subheadline).lineLimit(3) }
                        }
                    }
                }
                if matches.count > 500 { Text("Showing first 500 results. Refine your search.").font(.caption) }
                if !loading && query.isEmpty { Text("Search notebook names, page names, typed notes and previously recognized handwriting.").font(.caption).foregroundStyle(.secondary) }
            }.scrollContentBackground(.hidden).grimoireSheetSurface()
                .searchable(text:$query).navigationTitle("Search notebooks").toolbar { Button("Done") { dismiss() } }
            .task { await rebuild() }
        }
    }
    private func rebuild() async {
        let root = model.root, current = model.document, ids = model.books.filter{$0 != current.id}
        let result = await Task.detached(priority:.userInitiated) { () -> ([NotebookSearchEntry],Int) in
            var result:[NotebookSearchEntry] = []; var failed = 0
            func index(_ doc:DomainDocument) {
                let store = DomainPackage(root:root.appendingPathComponent(doc.id.uuidString+".grimoire")).recognitionStore
                var recognized:[UUID:String] = [:]
                for p in doc.pages { if let rec = store.load(p.id), p.handwritingFingerprint == rec.fingerprint { recognized[p.id] = rec.text } }
                result += doc.indexEntries(recognized:recognized)
            }
            index(current)
            for id in ids {
                do { index(try DomainPackage(root:root.appendingPathComponent(id.uuidString+".grimoire")).load()) } catch { failed += 1 }
            }
            return (result,failed)
        }.value
        guard !Task.isCancelled else { return }
        entries = result.0; loading = false
        message = result.1 == 0 ? "" : "\(result.1) notebooks could not be read."
    }
}
