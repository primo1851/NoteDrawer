import PDFKit
import SwiftUI

/// A PDF whose pages are being turned into templates (KAN-163).
final class TemplatePDF: Identifiable {
    let id = UUID()
    let name: String
    let document: PDFDocument

    init(name: String, document: PDFDocument) {
        self.name = name
        self.document = document
    }
}

/// Choose pages of a PDF, a name and a collection; each page becomes a template.
@MainActor struct TemplateFromPDFSheet: View {
    @Environment(\.dismiss) private var dismiss
    let source: TemplatePDF
    let library: TemplateLibrary
    /// The number of templates added, their collection, and pages that could not be read (counted from 1).
    let added: (Int, String, [Int]) -> Void
    @State private var selected: Set<Int> = []
    @State private var name: String
    @State private var collections: [String] = []
    @State private var collection = ""
    @State private var newCollection = ""
    @State private var room = 0
    @State private var progress: Int?
    @State private var work: Task<Void, Never>?
    @State private var message = ""

    init(source: TemplatePDF, library: TemplateLibrary, added: @escaping (Int, String, [Int]) -> Void) {
        self.source = source
        self.library = library
        self.added = added
        _name = State(initialValue: source.name)
    }

    private var count: Int { source.document.pageCount }
    /// Empty while "New collection…" is chosen.
    private var chosenCollection: String? { TemplateImport.collection(collection.isEmpty ? newCollection : collection) }
    private var addTitle: String {
        if let progress { return "Adding \(progress) of \(selected.count)…" }
        return "Add \(selected.count) template\(selected.count == 1 ? "" : "s")"
    }
    private var ready: Bool {
        progress == nil && !selected.isEmpty && selected.count <= room && chosenCollection != nil
            && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.section) {
                    settings
                    pages
                }
                .padding(ReleaseAppearance.Spacing.inset)
            }
            .disabled(progress != nil)
            .manuscriptList()
            .navigationTitle("Template from PDF")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { work?.cancel(); dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(addTitle) { add() }.grimoirePrimaryButton().disabled(!ready)
                }
            }
        }
        .interactiveDismissDisabled(progress != nil)
        .onAppear(perform: load)
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                Text("Name").rubricHeading()
                TextField("Name", text: $name).textFieldStyle(.roundedBorder)
                Text("The first page becomes “\(TemplateImport.title(name, page: (selected.min() ?? 0) + 1))”.").manuscriptNote()
            }
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                Text("Collection").rubricHeading()
                Picker("Collection", selection: $collection) {
                    ForEach(collections, id: \.self) { Text($0).tag($0) }
                    Text("New collection…").tag("")
                }
                .pickerStyle(.menu).frame(minHeight: ReleaseAppearance.touchTarget)
                if collection.isEmpty {
                    TextField("Collection name", text: $newCollection).textFieldStyle(.roundedBorder)
                }
            }
            Text("Room for \(room) more template\(room == 1 ? "" : "s"). Websites and checkboxes on a page keep working; links to other pages of the PDF are left out.")
                .manuscriptNote()
            if !message.isEmpty {
                Label(message, systemImage: "exclamationmark.triangle").manuscriptText(.callout).foregroundStyle(ReleaseAppearance.accent)
            }
        }
    }

    private var pages: some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
            HStack {
                Text("\(selected.count) of \(count) page\(count == 1 ? "" : "s")").rubricHeading()
                Spacer()
                Button(selected.isEmpty ? "Select all" : "Select none") {
                    selected = selected.isEmpty ? Set(0..<count) : []
                }
                .manuscriptText(.callout).frame(minHeight: ReleaseAppearance.touchTarget)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: ReleaseAppearance.Spacing.panel)],
                      spacing: ReleaseAppearance.Spacing.inset) {
                ForEach(0..<count, id: \.self) { index in pageButton(index) }
            }
        }
    }

    private func pageButton(_ index: Int) -> some View {
        let chosen = selected.contains(index)
        return Button {
            if chosen { selected.remove(index) } else { selected.insert(index) }
        } label: {
            VStack(spacing: ReleaseAppearance.Spacing.small) {
                TemplatePDFThumbnail(source: source, index: index)
                    .overlay {
                        RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small)
                            .strokeBorder(chosen ? ReleaseAppearance.accent : ReleaseAppearance.border, lineWidth: chosen ? 2 : 1)
                    }
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                            .font(.grimoireSymbol(.title3))
                            .foregroundStyle(chosen ? ReleaseAppearance.accent : ReleaseAppearance.inkMuted)
                            .background(ReleaseAppearance.panel, in: Circle())
                            .padding(ReleaseAppearance.Spacing.small)
                    }
                Text("\(index + 1)").manuscriptNote(.caption)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Page \(index + 1)")
        .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
    }

    private func load() {
        guard collections.isEmpty else { return }
        let existing = library.load()
        var all = StarterTemplates.collections
        for template in existing where !all.contains(template.collection) { all.append(template.collection) }
        collections = all
        collection = all.first ?? ""
        room = TemplateImport.room(existing: existing.count)
        // A whole planner rarely fits: then the pages are picked one by one.
        if count <= room { selected = Set(0..<count) }
    }

    private func add() {
        guard ready, let collection = chosenCollection else { return }
        message = ""
        progress = 0
        work = Task {
            var made: [PageTemplate] = [], skipped: [Int] = [], bytes = 0
            for index in selected.sorted() {
                progress = made.count + skipped.count + 1
                await Task.yield()  // Lets the count show, and Cancel be tapped, between pages.
                guard !Task.isCancelled else { return }
                if let template = PDFNotebook.template(page: index, in: source.document,
                                                       name: TemplateImport.title(name, page: index + 1), collection: collection) {
                    made.append(template)
                    bytes += template.page.pdfBackground?.count ?? 0
                } else {
                    skipped.append(index + 1)
                }
                guard bytes <= 100_000_000 else { break }
            }
            guard !Task.isCancelled else { return }
            progress = nil
            guard bytes <= 100_000_000 else { message = "These pages hold more than 100 MB. Choose fewer pages."; return }
            guard !made.isEmpty else { message = "None of these pages could be read. Re-export the PDF and try again."; return }
            do {
                try library.save(made)
                added(made.count, collection, skipped)
                dismiss()
            } catch {
                message = StorageGuard.isOutOfSpace(error) ? StorageGuard.failed("Template import", error)
                    : "The templates could not be saved. A page over 40 MB cannot be a template."
            }
        }
    }
}

/// One page of the PDF, drawn when it scrolls into view.
@MainActor private struct TemplatePDFThumbnail: View {
    let source: TemplatePDF
    let index: Int
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: .fit)
            } else {
                ReleaseAppearance.tile.aspectRatio(0.77, contentMode: .fit)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
        .task {
            guard image == nil else { return }
            await Task.yield()
            guard !Task.isCancelled else { return }
            image = source.document.page(at: index)?.thumbnail(of: CGSize(width: 360, height: 480), for: .cropBox)
        }
    }
}

// Importing templates from the workspace's Import… and Library.
extension DomainWorkspace {
    var workspaceTemplateImportSheets: some View {
        AnyView(workspaceTapAreaSheets)
            .onAppear {
                if let data = PenVerification.testPDF() { model.importPDF(data, title: "Test planner"); library = false }
            }
            .sheet(item: $templatePDF) { source in
                TemplateFromPDFSheet(source: source, library: templateLibrary) { count, collection, skipped in
                    pageCardTemplates = templateLibrary.load()
                    Haptics.success()
                    if let note = UnreadablePages.note(skipped) {
                        showToast(note, symbol: "exclamationmark.triangle")
                    } else {
                        showToast("\(count) template\(count == 1 ? "" : "s") added to \(collection)", symbol: "doc.on.doc")
                    }
                }
            }
            .confirmationDialog("A template called “\(clashingTemplate?.name ?? "")” is already here.",
                                isPresented: Binding(get: { clashingTemplate != nil }, set: { if !$0 { clashingTemplate = nil } }),
                                titleVisibility: .visible, presenting: clashingTemplate) { template in
                Button("Replace") { saveImportedTemplate(template, conflict: .replace); clashingTemplate = nil }
                Button("Keep both") { saveImportedTemplate(template, conflict: .keepBoth); clashingTemplate = nil }
                Button("Cancel", role: .cancel) { clashingTemplate = nil }
            } message: { _ in
                Text("Replacing changes pages made from now on. Pages already made can be updated from the template’s menu.")
            }
    }

    /// Shows a PDF's pages to choose templates from.
    func chooseTemplatePages(_ data: Data, name: String) throws {
        let source = TemplatePDF(name: name, document: try PDFNotebook.openDocument(data))
        // After the file picker has closed.
        DispatchQueue.main.async { templatePDF = source }
    }

    /// Adds a template from its file, asking first when it is already in the library.
    func importTemplate(_ data: Data) throws {
        let template = try TemplateFile.decode(data, tables: Correspondences.current)
        if templateLibrary.load().contains(where: { $0.id == template.id }) {
            DispatchQueue.main.async { clashingTemplate = template }
        } else {
            saveImportedTemplate(template, conflict: .keepBoth)
        }
    }

    func saveImportedTemplate(_ template: PageTemplate, conflict: TemplateFile.Conflict) {
        let library = templateLibrary
        let existing = library.load()
        let adding = TemplateFile.adding(template, to: existing, conflict: conflict)
        do {
            try library.save(adding)
            pageCardTemplates = library.load()
            Haptics.success()
            showToast("Template added to \(adding.collection)", symbol: "doc.on.doc")
        } catch {
            model.status = StorageGuard.isOutOfSpace(error) ? StorageGuard.failed("Template import", error)
                : existing.count >= TemplateLibrary.maxCount
                ? "There is room for \(TemplateLibrary.maxCount) templates. Delete one, then import this one again."
                : "The template could not be saved."
            statusAlert = true
        }
    }
}
