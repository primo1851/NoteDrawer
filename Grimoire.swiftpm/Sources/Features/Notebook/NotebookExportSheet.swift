import SwiftUI
import UniformTypeIdentifiers

enum NotebookExportFormat: CaseIterable, Identifiable {
    case pdf, png, transparent, highDepth, ink, paths, geometry, editable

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
        }
    }

    var contentType: UTType {
        switch self {
        case .pdf: .pdf
        case .png, .transparent, .highDepth: .png
        case .ink, .paths, .geometry: .svg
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
        case .editable: "Keep pages and layers editable in Grimoire"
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
}

struct NotebookExportSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let dpi: Int
    let pageCount: Int
    let onSelect: (NotebookExportRequest) -> Void
    @State private var options: NotebookExportFormat?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(NotebookExportFormat.allCases) { format in
                        Button { select(format) } label: {
                            HStack(spacing: 12) {
                                Image(systemName: format.symbol).frame(width: 24)
                                    .foregroundStyle(ReleaseAppearance.accent)
                                    .accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(format.title).font(.headline)
                                    Text(format.detail(dpi: dpi)).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right").font(.caption)
                                    .foregroundStyle(.secondary).accessibilityHidden(true)
                            }.frame(minHeight: 44).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                } header: {
                    Text(title)
                }.listRowBackground(ReleaseAppearance.panel)
            }
            .scrollContentBackground(.hidden).grimoireSheetSurface()
            .navigationTitle("Export")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() } }
            .navigationDestination(isPresented: Binding(
                get: { options != nil }, set: { if !$0 { options = nil } }
            )) {
                if let options {
                    NotebookExportOptions(format: options, pageCount: pageCount, dpi: dpi, onExport: onSelect)
                }
            }
        }
    }

    private func select(_ format: NotebookExportFormat) {
        switch format {
        case .pdf, .png, .transparent, .highDepth:
            options = format
        case .ink, .paths, .geometry, .editable:
            onSelect(NotebookExportRequest(format: format))
        }
    }
}

private struct NotebookExportOptions: View {
    let format: NotebookExportFormat
    let pageCount: Int
    let onExport: (NotebookExportRequest) -> Void
    let resolutions: [Int]
    @State private var includeGuides = false
    @State private var allPages = true
    @State private var startPage = 1
    @State private var endPage: Int
    @State private var resolution: Int

    init(format: NotebookExportFormat, pageCount: Int, dpi: Int,
         onExport: @escaping (NotebookExportRequest) -> Void) {
        self.format = format
        self.pageCount = max(1, pageCount)
        self.onExport = onExport
        resolutions = Array(Set([dpi] + RasterLimits.supportedDPI)).sorted()
        _endPage = State(initialValue: max(1, pageCount))
        _resolution = State(initialValue: dpi)
    }

    var body: some View {
        Form {
            if format == .pdf || format == .png {
                Toggle("Include calligraphy guides", isOn: $includeGuides)
            }
            if format == .pdf {
                Section("Pages") {
                    Picker("Export", selection: $allPages) {
                        Text("All pages").tag(true)
                        Text("Page range").tag(false)
                    }.pickerStyle(.segmented)
                    if !allPages {
                        Stepper("From page \(startPage)", value: $startPage, in: 1...endPage)
                        Stepper("Through page \(endPage)", value: $endPage, in: startPage...pageCount)
                    }
                }.listRowBackground(ReleaseAppearance.panel)
            } else {
                Section("Image") {
                    LabeledContent("Page", value: "Current page")
                    Picker("Resolution", selection: $resolution) {
                        ForEach(resolutions, id: \.self) { dpi in
                            Text("\(dpi) DPI").tag(dpi)
                        }
                    }
                }.listRowBackground(ReleaseAppearance.panel)
            }
        }
        .scrollContentBackground(.hidden).grimoireSheetSurface()
        .navigationTitle(format.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Export") {
                    if format == .pdf {
                        onExport(NotebookExportRequest(format: format, pageRange: allPages ? nil : startPage...endPage, includeGuides: includeGuides))
                    } else {
                        onExport(NotebookExportRequest(format: format, imageDPI: resolution, includeGuides: includeGuides))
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
                Section("When a backup notebook already exists") {
                    Picker("Notebook conflicts", selection: $conflict) {
                        ForEach(BackupNotebookConflict.allCases) { choice in Text(choice.rawValue).tag(choice) }
                    }
                }
                ForEach(NotebookImportFormat.allCases) { format in
                    Button { onSelect(format) } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(format.title).font(.headline)
                                Text(format.subtitle).font(.subheadline).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: format.symbol).foregroundStyle(ReleaseAppearance.accent)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).listRowBackground(ReleaseAppearance.panel)
                }
            }
            .scrollContentBackground(.hidden).grimoireSheetSurface()
            .navigationTitle("Import from Files")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() } }
        }
    }
}
