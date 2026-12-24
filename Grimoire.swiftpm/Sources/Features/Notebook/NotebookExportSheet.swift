import SwiftUI
import UniformTypeIdentifiers

enum NotebookExportFormat: CaseIterable, Identifiable {
    case pdf, png, transparent, highDepth, ink, paths, geometry, markdown, editable

    var id: Self { self }

    var title: String {
        switch self {
        case .pdf: "Notebook PDF"
        case .png: "Page PNG"
        case .transparent: "Transparent PNG"
        case .highDepth: "16-bit PNG"
        case .ink: "Vector ink SVG"
        case .paths: "Imported paths SVG"
        case .geometry: "Geometry SVG"
        case .markdown: "Markdown with artwork"
        case .editable: "Editable notebook"
        }
    }

    var symbol: String {
        switch self {
        case .pdf, .editable: "doc"
        case .png, .highDepth: "photo"
        case .transparent: "checkerboard.rectangle"
        case .ink: "scribble"
        case .paths: "point.topleft.down.to.point.bottomright.curvepath"
        case .geometry: "square.on.circle"
        case .markdown: "doc.zipper"
        }
    }

    var contentType: UTType {
        switch self {
        case .pdf: .pdf
        case .png, .transparent, .highDepth: .png
        case .ink, .paths, .geometry: .svg
        case .markdown: .zip
        case .editable: .json
        }
    }

    func detail(dpi: Int) -> String {
        switch self {
        case .pdf: "Export the full notebook or a page range"
        case .png: "Current page · \(dpi) DPI"
        case .transparent: "Current page artwork with transparency"
        case .highDepth: "Current page in 16-bit color"
        case .ink: "Editable vector ink from the current page"
        case .paths: "Imported vector paths from the current page"
        case .geometry: "Measured shapes from the current page"
        case .markdown: "Current page text, source links and a PNG in a ZIP"
        case .editable: "Keep pages and layers editable in Grimoire"
        }
    }

    var usesPixels: Bool {
        [.png, .transparent, .highDepth, .markdown].contains(self)
    }

    var warning: String {
        switch self {
        case .pdf: "Pages print with their backgrounds. Layers and source links lose editability."
        case .png: "Visible layers, paper and attachments merge into one image."
        case .transparent: "Visible layers merge. Paper, PDF backgrounds and attachments are omitted."
        case .highDepth: "The image is opaque. Basic paint, handwriting and photos retain their original precision."
        case .ink: "Only vector ink becomes outlines. Handwriting and all other layers are omitted."
        case .paths: "Only imported vector paths are included."
        case .geometry: "Only top-level geometry is included."
        case .markdown: "Unzip in Files and keep the assets folder beside Page.md. Text includes full unmasked text boxes and unfolded notes, even where covered. Links require Grimoire and the original sources."
        case .editable: "Includes hidden content. Books, version history and app preferences stay in this library."
        }
    }

    var failure: String {
        switch self {
        case .ink: "Vector ink SVG requires visible, unmasked vector ink with normal blending."
        case .paths: "Path SVG requires visible, unmasked SVG paths with normal blending."
        case .highDepth: "16-bit PNG export failed. Try Page PNG or lower the page resolution."
        default: "\(title) export failed. Check the page contents and resolution."
        }
    }
}

struct NotebookExportRequest {
    let format: NotebookExportFormat
    var pageRange: ClosedRange<Int>? = nil
    var imageDPI: Int? = nil
    var includeGuides = false
    /// Draws the back of each leaf through its paper, as on screen (KAN-150).
    var showsThrough = false
    /// How ink and paper are shown, when it isn't as the page looks now, and what to call it.
    var look: InkLook? = nil
    var lookName: String? = nil
}

struct NotebookExportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let document: DomainDocument
    let pageIndex: Int
    private var page: DomainPage { document.pages[pageIndex] }
    @State private var vectorFormats: Set<NotebookExportFormat> = []
    let onSelect: (NotebookExportRequest) -> Void
    @State private var options: NotebookExportFormat?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(NotebookExportFormat.allCases.filter { format in
                        switch format {
                        case .ink, .paths, .geometry: vectorFormats.contains(format)
                        default: !format.usesPixels || page.rasterPixels != nil
                        }
                    }) { format in
                        Button { options = format } label: {
                            HStack(spacing: ReleaseAppearance.Spacing.panel) {
                                Image(systemName: format.symbol).frame(width: 24)
                                    .foregroundStyle(ReleaseAppearance.accent)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                                    Text(format.title).manuscriptText(.headline)
                                    Text(format.detail(dpi: page.effectiveDPI)).manuscriptNote(.subheadline)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.grimoireSymbol(.caption))
                                    .foregroundStyle(ReleaseAppearance.inkMuted).accessibilityHidden(true)
                            }.frame(minHeight: ReleaseAppearance.touchTarget).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                } header: {
                    Text(document.title).rubricHeading()
                }
                .listRowBackground(ReleaseAppearance.panel)
            }
            .manuscriptList()
            .task(id: page.id) {
                // Use the exporters themselves to reject empty and incompatible SVGs.
                let source = page
                vectorFormats = await Task.detached(priority: .userInitiated) {
                    var available: Set<NotebookExportFormat> = []
                    if LayerTree.topVisible(source.layers, kind: .vectorInk) != nil,
                       (try? VectorInkSVG.data(source)) != nil { available.insert(.ink) }
                    if LayerTree.topVisible(source.layers, kind: .vector) != nil,
                       (try? NativeSVGArtwork.pageSVG(source)) != nil { available.insert(.paths) }
                    let shapes = source.layers.filter { $0.visible && $0.kind == .geometry }
                    if shapes.contains(where: { $0.opacity > 0 }), shapes.allSatisfy({
                        $0.maskPNG == nil && $0.vectorMask == nil && $0.clippedToBelow != true
                            && ($0.blendMode ?? "normal").lowercased() == "normal"
                    }) { available.insert(.geometry) }
                    return available
                }.value
            }
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() } }
            .navigationDestination(isPresented: Binding(
                get: { options != nil }, set: { if !$0 { options = nil } }
            )) {
                if let options {
                    NotebookExportOptions(format: options, document: document, pageIndex: pageIndex, onExport: onSelect)
                }
            }
        }
    }


}

private struct NotebookExportOptions: View {
    let format: NotebookExportFormat
    let document: DomainDocument
    let pageIndex: Int
    private var pageCount: Int { document.pages.count }
    private var previewIndex: Int {
        if format == .pdf { return allPages ? 0 : startPage - 1 }
        return format == .editable ? 0 : pageIndex
    }
    private var previewPage: DomainPage {
        var page = document.pages[previewIndex]
        if format.usesPixels { page.printDPI = resolution }
        return page
    }
    @State private var thumbnail: UIImage?
    let onExport: (NotebookExportRequest) -> Void
    let resolutions: [Int]
    @State private var includeGuides = false
    @State private var showsThrough = false
    private var canShowThrough: Bool {
        document.showsThrough == true && [.pdf, .png, .highDepth].contains(format) && !InkLook.current.isPlain
    }
    @State private var allPages = true
    @State private var startPage = 1
    @State private var endPage: Int
    @State private var resolution: Int

    init(format: NotebookExportFormat, document: DomainDocument, pageIndex: Int,
         onExport: @escaping (NotebookExportRequest) -> Void) {
        self.format = format
        self.document = document
        self.pageIndex = pageIndex
        let source = document.pages[pageIndex]
        self.onExport = onExport
        resolutions = RasterLimits.supportedDPI.filter { dpi in
            var copy = source
            copy.printDPI = dpi
            return copy.rasterPixels != nil
        }
        _endPage = State(initialValue: document.pages.count)
        _resolution = State(initialValue: source.effectiveDPI)
    }

    var body: some View {
        Form {
            ManuscriptSection("Source page \(previewIndex + 1) of \(pageCount)") {
                if let thumbnail {
                    Image(uiImage: thumbnail).resizable().scaledToFit()
                        .frame(maxWidth: .infinity, maxHeight: 150)
                        .accessibilityLabel(previewPage.name)
                }
                LabeledContent("Layers and groups", value: String(LayerTree.rows(previewPage.layers).count))
                if format.usesPixels, let pixels = previewPage.rasterPixels {
                    LabeledContent("Output", value: "\(pixels.width) × \(pixels.height) px")
                } else {
                    Text("Page size \(previewPage.width, specifier: "%.1f") × \(previewPage.height, specifier: "%.1f") pt")
                }
                Label(format.warning, systemImage: "info.circle").manuscriptText(.subheadline)
                Text("Choose a folder in Files after tapping Export.").foregroundStyle(ReleaseAppearance.inkMuted)
            }
            .task(id: previewPage.id) { thumbnail = ProofExport.thumbnail(previewPage, maxDimension: 320) }
            if format == .pdf || format == .png {
                Toggle("Include calligraphy guides", isOn: $includeGuides)
                    .listRowBackground(ReleaseAppearance.panel)
            }
            if format == .pdf {
                ManuscriptSection("Pages") {
                    Picker("Export", selection: $allPages) {
                        Text("All pages").tag(true)
                        Text("Page range").tag(false)
                    }.pickerStyle(.segmented)
                    if !allPages {
                        Stepper("From page \(startPage)", value: $startPage, in: 1...endPage)
                        Stepper("Through page \(endPage)", value: $endPage, in: startPage...pageCount)
                    }
                }
            } else if format.usesPixels {
                ManuscriptSection("Image") {
                    LabeledContent("Page", value: "Current page")
                    Picker("Resolution", selection: $resolution) {
                        ForEach(resolutions, id: \.self) { dpi in
                            Text("\(dpi) DPI").tag(dpi)
                        }
                    }
                }
            }
            if canShowThrough {
                ManuscriptSection("Paper", footer: "Adds what shows faintly from the back of each leaf.") {
                    Toggle("Writing that shows through", isOn: $showsThrough)
                }
            }
        }
        .manuscriptList()
        .navigationTitle(format.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Export") {
                    if format == .pdf {
                        onExport(NotebookExportRequest(format: format, pageRange: allPages ? nil : startPage...endPage, includeGuides: includeGuides, showsThrough: showsThrough))
                    } else {
                        onExport(NotebookExportRequest(format: format, imageDPI: format.usesPixels ? resolution : nil, includeGuides: includeGuides, showsThrough: showsThrough))
                    }
                }
            }
        }
    }
}

enum NotebookImportFormat: CaseIterable, Identifiable {
    case notebook, book, pdf, svg, backup

    var id: Self { self }

    var title: String {
        switch self {
        case .notebook: "Editable notebook"
        case .book: "Book to read"
        case .pdf: "PDF"
        case .svg: "SVG"
        case .backup: "Portable backup"
        }
    }

    var subtitle: String {
        switch self {
        case .notebook: "Open a Grimoire notebook or legacy export"
        case .book: "EPUB or PDF in your own font and size, with notes beside it"
        case .pdf: "Create notebook pages for annotation"
        case .svg: "Insert editable paths into the current notebook"
        case .backup: "Restore notebooks, brushes, and preferences"
        }
    }

    var symbol: String {
        switch self {
        case .notebook: "book.closed"
        case .book: "book"
        case .pdf: "doc.richtext"
        case .svg: "scribble.variable"
        case .backup: "externaldrive.badge.checkmark"
        }
    }

    var allowedTypes: [UTType] {
        switch self {
        case .notebook: [.json, .data]
        case .book: [.epub, .pdf]
        case .pdf: [.pdf]
        case .svg: [.svg]
        case .backup: [.folder]
        }
    }
}

struct NotebookImportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var conflict: BackupNotebookConflict
    let onSelect: (NotebookImportFormat) -> Void

    var body: some View {
        NavigationStack {
            List {
                ManuscriptSection("When a backup notebook already exists") {
                    Picker("Notebook conflicts", selection: $conflict) {
                        ForEach(BackupNotebookConflict.allCases) { choice in Text(choice.rawValue).tag(choice) }
                    }
                }
                ForEach(NotebookImportFormat.allCases) { format in
                    Button { onSelect(format) } label: {
                        Label {
                            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                                Text(format.title).manuscriptText(.headline)
                                Text(format.subtitle).manuscriptNote(.subheadline)
                            }
                        } icon: {
                            Image(systemName: format.symbol).foregroundStyle(ReleaseAppearance.accent)
                        }
                        .frame(maxWidth: .infinity, minHeight: ReleaseAppearance.touchTarget, alignment: .leading)
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).listRowBackground(ReleaseAppearance.panel)
                }
            }
            .manuscriptList()
            .navigationTitle("Import from Files")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() } }
        }
    }
}
