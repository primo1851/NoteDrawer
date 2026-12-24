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
            // Plain ink reads best: full strength, with no light parts.
            InkLook.plain.drawing {
                ProofExport.drawLayers(p.layers,page:p,context:c,previewPixels:pixels,highPrecision:false,onFailure:{failed=true})
            }
        }
        guard !failed, let bytes = image.pngData() else { throw RecognitionError.render }
        return bytes
    }
}

/// What the recognizer read on a page: its first reading, the other readings of each line
/// (KAN-113) and where each line is, in page points (KAN-112).
struct HandwritingReading {
    var text: String
    var alternatives: [String]
    var lines: [RecognizedLine]

    func record(fingerprint: String, language: String) -> RecognitionRecord {
        RecognitionRecord(fingerprint: fingerprint, text: text, language: language,
                          alternatives: alternatives.isEmpty ? nil : Array(alternatives.prefix(RecognitionRecord.maxAlternatives)),
                          lines: lines.isEmpty ? nil : lines)
    }
}

private enum HandwritingVision {
    static func recognize(_ image: Data, language: String, pageSize: CGSize, priority: TaskPriority) async throws -> HandwritingReading {
        try await withThrowingTaskGroup(of: HandwritingReading.self) { group in
            group.addTask(priority: priority) {
                try Task.checkCancellation()
                let text = try recognizeImage(image, language: language, pageSize: pageSize)
                try Task.checkCancellation()
                return text
            }
            guard let result = try await group.next() else { throw CancellationError() }
            try Task.checkCancellation()
            return result
        }
    }

    private static func recognizeImage(_ image:Data, language:String, pageSize: CGSize) throws -> HandwritingReading {
        let request = VNRecognizeTextRequest(); request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        let supported = try request.supportedRecognitionLanguages()
        let desired = language == "Portuguese" ? ["pt-BR"] : language == "English" ? ["en-US"] : ["en-US","pt-BR"]
        let available = desired.filter { supported.contains($0) }
        guard !available.isEmpty else { throw RecognitionError.unsupportedLanguage }
        request.recognitionLanguages = available
        try VNImageRequestHandler(data:image,options:[:]).perform([request])
        var reading = HandwritingReading(text: "", alternatives: [], lines: [])
        var first: [String] = []
        for observation in request.results ?? [] {
            let candidates = observation.topCandidates(3)
            guard let best = candidates.first?.string else { continue }
            first.append(best)
            reading.alternatives += candidates.dropFirst().map(\.string).filter { $0 != best }
            // Vision's box is normalized with its origin at the bottom left; the image is the whole page.
            let box = observation.boundingBox
            reading.lines.append(RecognizedLine(text: best, x: Double(box.minX * pageSize.width), y: Double((1 - box.maxY) * pageSize.height),
                                                width: Double(box.width * pageSize.width), height: Double(box.height * pageSize.height)))
        }
        reading.text = first.joined(separator: "\n")
        return reading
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
    let reading = try await HandwritingVision.recognize(image, language: language, pageSize: CGSize(width: page.width, height: page.height), priority: .utility)
    try Task.checkCancellation()
    // A page with no words in it, such as a drawing, is saved as read too, so search stops asking.
    guard model.document.id == notebookID, (model.document.selectedPageID ?? model.document.pages.first?.id) == pageID,
          model.document.pages.first(where: { $0.id == pageID })?.handwritingFingerprint == fingerprint,
          store.load(pageID, fingerprint: fingerprint) == nil else { return }
    try store.save(reading.record(fingerprint: fingerprint, language: language), page: pageID)
}

/// Reads the handwriting of many pages for search: open notebooks as they are now, the others from
/// disk one page at a time. Each page is saved as it is read, so stopping keeps what is done.
@MainActor final class HandwritingReader: ObservableObject {
    struct Progress: Equatable { var done: Int; var total: Int }
    /// nil when nothing is being read.
    @Published private(set) var progress: Progress?
    /// What the last run did, in plain words.
    @Published private(set) var outcome = ""
    /// Goes up as each run ends, for a view that shows what was read.
    @Published private(set) var runs = 0
    private var work: Task<Void, Never>?

    func start(_ pages: [PageAddress], model: WorkspaceModel, language: String) {
        guard progress == nil, !pages.isEmpty else { return }
        outcome = ""
        progress = Progress(done: 0, total: pages.count)
        work = Task { [weak self] in
            var read = 0, failed = 0
            for (index, address) in pages.enumerated() {
                self?.progress = Progress(done: index, total: pages.count)
                do {
                    try Task.checkCancellation()
                    try await Self.read(address, model: model, language: language)
                    read += 1
                } catch is CancellationError {
                    self?.finish(UnreadHandwriting.outcome(read: read, failed: failed, stopped: true))
                    return
                } catch RecognitionError.unsupportedLanguage {
                    // Every other page would fail the same way.
                    self?.finish(RecognitionError.unsupportedLanguage.localizedDescription)
                    return
                } catch { failed += 1 }
            }
            self?.finish(UnreadHandwriting.outcome(read: read, failed: failed, stopped: false))
        }
    }

    func stop() { work?.cancel() }

    private func finish(_ text: String) {
        progress = nil
        work = nil
        outcome = text
        runs += 1
    }

    private static func read(_ address: PageAddress, model: WorkspaceModel, language: String) async throws {
        func available() -> Bool { model.books.contains(address.notebookID) || model.document.id == address.notebookID }
        guard available() else { throw RecognitionError.changed }
        let package = model.package(address.notebookID)
        let document = model.openDocument(address.notebookID)
        let isOpen = document != nil, open = document?.pages.first { $0.id == address.pageID }
        let found = try await Task.detached(priority: .userInitiated) { () -> (page: DomainPage, fingerprint: String)? in
            let source: DomainPage?
            if isOpen { source = open } else { source = try package.previewPage(address.pageID) }
            guard let page = source, let fingerprint = page.handwritingFingerprint else { return nil }
            return (page, fingerprint)
        }.value
        guard let page = found?.page, let fingerprint = found?.fingerprint else { throw RecognitionError.changed }
        let store = package.recognitionStore
        guard store.load(page.id, fingerprint: fingerprint) == nil else { return }
        let image = try HandwritingImage.make(page)
        let reading = try await HandwritingVision.recognize(image, language: language, pageSize: CGSize(width: page.width, height: page.height), priority: .userInitiated)
        try Task.checkCancellation()
        // Saving for a notebook deleted meanwhile would bring its folder back, and text corrected
        // meanwhile is better than this reading.
        guard available(), store.load(page.id, fingerprint: fingerprint) == nil else { return }
        try store.save(reading.record(fingerprint: fingerprint, language: language), page: page.id)
    }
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
                ManuscriptSection("Recognition") {
                    Toggle("Automatically index handwriting", isOn: $automatic)
                    Picker("Language",selection:$language) { ForEach(["English + Portuguese","English","Portuguese"],id:\.self) { Text($0) } }
                    Button("Recognize this page",systemImage:"text.viewfinder") { start(all:false) }.disabled(running)
                    Button("Index all pages in this notebook",systemImage:"doc.text.magnifyingglass") { start(all:true) }.disabled(running)
                    if running { ProgressView(); Button("Cancel",role:.cancel) { work?.cancel() } }
                    Text(message).manuscriptNote(.caption)
                }
                if let page {
                    ManuscriptSection("Source page") {
                        PagePreview23(page: page, maxWidth: 190, maxDimension: 330)
                            .frame(maxWidth: .infinity).accessibilityLabel(page.name)
                    }.listRowBackground(ReleaseAppearance.panel)
                }
                ManuscriptSection("Recognized text · editable") {
                    TextEditor(text:$text).frame(minHeight:180).disabled(running)
                    Button("Save corrected text to search index") { saveText() }.disabled(running || fingerprint == nil)
                    Button("Copy text",systemImage:"doc.on.doc") { UIPasteboard.general.string = text }.disabled(text.isEmpty || running)
                    Button("Add as editable text layer",systemImage:"textformat") { convert() }.disabled(text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || running || fingerprint == nil)
                }
                Section { Text("Recognition stays on your device. Original strokes are kept. Edited handwriting needs to be recognized again. Printed PDF backgrounds and images are not recognized here.").manuscriptNote() }
                .listRowBackground(ReleaseAppearance.panel)
            }.manuscriptList().navigationTitle("Handwriting recognition").toolbar { Button("Done") { dismiss() } }
            .onAppear { load() }.onDisappear { work?.cancel() }
        }
    }
    private func load() {
        guard let p = page, let hash = p.handwritingFingerprint, let record = store.load(p.id,fingerprint:hash) else { return }
        text = record.text; fingerprint = hash
        message = record.text.isEmpty ? "This page was read and no words were found." : "Saved recognition loaded. You can correct the text."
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
                    let reading = try await HandwritingVision.recognize(bytes, language: chosenLanguage, pageSize: CGSize(width: source.width, height: source.height), priority: .userInitiated)
                    try Task.checkCancellation()
                    guard model.document.id == notebookID, model.document.pages.first(where:{$0.id == id})?.handwritingFingerprint == hash else { throw RecognitionError.changed }
                    try store.save(reading.record(fingerprint: hash, language: chosenLanguage),page:id)
                    if id == pageID { text = reading.text; fingerprint = hash }
                    indexed += 1
                } catch is CancellationError { message = "Cancelled after \(indexed) indexed pages."; return }
                catch RecognitionError.empty { skipped += 1; if !all { message = RecognitionError.empty.localizedDescription; return } }
                catch { failed += 1; if !all { message = error.localizedDescription; return } }
            }
            message = all ? "Indexed \(indexed) · skipped \(skipped) · failed \(failed)." : (text.isEmpty ? "No text recognized. Try another language or darker writing." : "Recognition complete. Review the text below.")
        }
    }
}
