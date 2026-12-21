import SwiftUI
import UIKit

enum NotebookPaperStyle: String, CaseIterable, Identifiable {
    case blank = "Blank", ruled = "Ruled", grid = "Grid", dotted = "Dotted", triangle = "Triangle", polar = "Polar"
    var id: Self { self }
}

extension NotebookPaperStyle {
    init(stored: String?) { self = NotebookPaperStyle(rawValue: stored ?? "Blank") ?? .blank }

    var detail: String {
        switch self {
        case .blank: return "Drawing and sketches"
        case .ruled: return "Writing and notes"
        case .grid: return "Diagrams and lettering"
        case .dotted: return "Journals and layouts"
        case .triangle: return "Isometric drawing and patterns"
        case .polar: return "Wheels, circles and sigils"
        }
    }
}

/// Line spacing choices for ruled, grid and dotted paper, in points on an A4 page.
enum PaperSpacingChoice: String, CaseIterable, Identifiable {
    case narrow = "Narrow", standard = "Standard", wide = "Wide"
    var id: Self { self }
    var points: Double {
        switch self {
        case .narrow: return 20
        case .standard: return 32
        case .wide: return 44
        }
    }
    var millimetres: String { String(format: "%.0f mm", points / 72 * 25.4) }
    init(points: Double?) {
        let value = points ?? 32
        if value < 26 { self = .narrow } else if value > 38 { self = .wide } else { self = .standard }
    }
}

/// A page-shaped paper preview. Drawn to true scale the lines of a 112-point tile would be
/// 4 points apart and fade into one haze, so the preview is stylised: standard spacing shows
/// as 9 points, narrower and wider spacings in proportion, in ink strong enough to tell
/// Ruled, Grid and Dotted apart at a glance.
struct PaperPreview: View {
    var style: NotebookPaperStyle
    var spacing: Double = 32
    var height: CGFloat = 112
    var format: NotebookPageFormat? = nil

    var body: some View {
        let dimensions = (format ?? NotebookPageFormat()).dimensions
        Canvas { context, size in
            guard size.height > 0 else { return }
            let scale = size.height / CGFloat(dimensions.height)
            let step = CGFloat(spacing) * (format == nil ? 9 * size.height / 112 / 32 : scale)
            let ink = Color(red: 0.50, green: 0.40, blue: 0.36).opacity(0.7) // content color
            var path = Path()
            switch style {
            case .blank:
                break
            case .ruled, .grid:
                for y in stride(from: step, to: size.height, by: step) {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                }
                if style == .grid {
                    for x in stride(from: step, to: size.width, by: step) {
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: size.height))
                    }
                }
                context.stroke(path, with: .color(ink), lineWidth: 0.75)
                if style == .ruled {
                    // The margin line of a ruled page.
                    var margin = Path()
                    margin.move(to: CGPoint(x: size.width * 0.18, y: 0))
                    margin.addLine(to: CGPoint(x: size.width * 0.18, y: size.height))
                    context.stroke(margin, with: .color(Color(red: 0.78, green: 0.36, blue: 0.36).opacity(0.65)), lineWidth: 0.75) // content color
                }
            case .dotted:
                for x in stride(from: step, to: size.width, by: step) {
                    for y in stride(from: step, to: size.height, by: step) {
                        path.addEllipse(in: CGRect(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8))
                    }
                }
                context.fill(path, with: .color(ink))
            case .triangle, .polar:
                // The same pattern as the page, at the preview's spacing.
                let pageSpacing = Double(step / scale)
                for line in GridPaper.lines(style: style.rawValue, spacing: pageSpacing, width: dimensions.width, height: dimensions.height) {
                    guard let first = line.first else { continue }
                    path.move(to: CGPoint(x: first.x * scale, y: first.y * scale))
                    for point in line.dropFirst() { path.addLine(to: CGPoint(x: point.x * scale, y: point.y * scale)) }
                }
                context.stroke(path, with: .color(ink), lineWidth: 0.6)
            }
        }
        .frame(width: height * CGFloat(dimensions.width / dimensions.height), height: height)
        .background(ReleaseAppearance.paper)
        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small).strokeBorder(Color.black.opacity(0.08), lineWidth: 0.5)) // content color
        .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
        .accessibilityHidden(true)
    }
}

/// One choosable paper card: a page preview, a name, and an accent outline when chosen.
struct PaperCard: View {
    var title: String
    var subtitle: String? = nil
    var selected: Bool
    var preview: AnyView
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: ReleaseAppearance.Spacing.control) {
                preview
                    .padding(ReleaseAppearance.Spacing.control)
                    .frame(maxWidth: .infinity)
                    .background(selected ? ReleaseAppearance.selection : ReleaseAppearance.tile,
                                in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                    .overlay {
                        RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)
                            .strokeBorder(selected ? ReleaseAppearance.accent : ReleaseAppearance.border,
                                          lineWidth: selected ? 2.5 : 1)
                    }
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(ReleaseAppearance.onPrimary, ReleaseAppearance.accent)
                                .font(.grimoireSymbol(.title3)).padding(ReleaseAppearance.Spacing.small)
                        }
                    }
                Text(title).manuscriptText(.subheadline).fontWeight(selected ? .semibold : .regular).lineLimit(1)
                if let subtitle {
                    Text(subtitle).manuscriptNote(.caption).lineLimit(2)
                        .multilineTextAlignment(.center)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct PaperStylePicker: View {
    @Binding var selection: NotebookPaperStyle
    var spacing: Double = 32
    var previewHeight: CGFloat = 112

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: previewHeight * 0.95), spacing: 12)], spacing: 14) {
            ForEach(NotebookPaperStyle.allCases) { style in
                PaperCard(title: style.rawValue, subtitle: style.detail, selected: selection == style,
                          preview: AnyView(PaperPreview(style: style, spacing: spacing, height: previewHeight))) {
                    selection = style
                }
            }
        }
        .padding(.vertical, ReleaseAppearance.Spacing.small)
    }
}

/// Spacing chips shown under the paper grid when the paper has lines or dots.
struct PaperSpacingPicker: View {
    @Binding var spacing: Double?

    var body: some View {
        Picker("Line spacing", selection: Binding(get: { PaperSpacingChoice(points: spacing) },
                                                  set: { spacing = $0 == .standard ? nil : $0.points })) {
            ForEach(PaperSpacingChoice.allCases) { choice in
                Text(choice.rawValue + " · " + choice.millimetres).tag(choice)
            }
        }
        .pickerStyle(.segmented)
    }
}

struct CreateNotebookSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: NotebookCreation
    @State private var folder = ""
    /// Cover design, paper and pen: the collection's suggestions until something else is chosen.
    @State private var look: NotebookStart
    /// An illustrated cover, used in place of a design.
    @State private var cover: IllustratedCover?
    @State private var designing = false
    @State private var creationError: String?
    @AppStorage(SpaceList.storageKey) private var spaceListData = ""
    let folders: [String]
    let onCreate: (NotebookCreation, String, IllustratedCover?, NotebookJacket?) -> String?

    init(folders: [String], initialSpace: LibrarySpace?,
         onCreate: @escaping (NotebookCreation, String, IllustratedCover?, NotebookJacket?) -> String?) {
        self.folders = folders
        self.onCreate = onCreate
        _draft = State(initialValue: NotebookCreation(space: initialSpace))
        _look = State(initialValue: SpaceList.load().start(initialSpace))
    }

    private var spaceList: SpaceList { SpaceList(stored: spaceListData) }
    private var paper: NotebookPaperStyle { NotebookPaperStyle(stored: look.paper.style) }
    private var spacing: Double? { look.paper.spacing }
    private var jacket: NotebookJacket? { cover == nil ? look.jacket : nil }

    private var chosenPen: VectorBrushProfile? {
        guard let pen = look.penKind else { return nil }
        let width = WritingNibPicker.realPens.first { $0.kind == pen }?.width ?? 2.4 * PenFeel.pointsPerMillimetre
        return PenFeel.profile(pen, width: width)
    }

    private var inside: some View {
        let dimensions = draft.format.dimensions
        let width = Int((dimensions.width / PenFeel.pointsPerMillimetre).rounded())
        let height = Int((dimensions.height / PenFeel.pointsPerMillimetre).rounded())
        return VStack(spacing: ReleaseAppearance.Spacing.panel) {
            PaperPreview(style: paper, spacing: spacing ?? 32,
                         height: draft.format.landscape ? 120 : 172, format: draft.format)
                .overlay {
                    if let profile = chosenPen, let kind = profile.pen {
                        PenStrokeSample(kind: kind, width: profile.size, angle: PenFeel.blackletterAngle)
                            .fill(Color.black).frame(width: 74, height: 26) // content color
                    }
                }
                .accessibilityHidden(true)
            Text("\(paper.rawValue) · \(width) × \(height) mm")
                .manuscriptText(.subheadline)
        }
        .frame(maxWidth: .infinity)
    }

    private var coverOptions: some View {
        ManuscriptSection("Cover") {
            Button { designing = true } label: {
                HStack {
                    if let jacket {
                        NotebookJacketView(design: jacket, title: draft.title)
                            .frame(width: 98, height: 132)
                            .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                    }
                    VStack(alignment: .leading) {
                        Label("Design cover", systemImage: "paintpalette")
                        if let jacket {
                            Text("\(jacket.shade.rawValue) · \(jacket.material.rawValue) · \(jacket.binding.rawValue)")
                                .manuscriptNote(.caption)
                        }
                    }
                }
                .frame(minHeight: ReleaseAppearance.touchTarget)
            }
            .accessibilityAddTraits(jacket == nil ? [] : .isSelected)
            coverPicker
            Button {
                cover = nil
                look.cover = nil
            } label: {
                HStack {
                    Text("Use first page as cover")
                    if cover == nil && jacket == nil { Image(systemName: "checkmark") }
                }
            }
            .accessibilityAddTraits(cover == nil && jacket == nil ? .isSelected : [])
        }.listRowBackground(ReleaseAppearance.panel)
    }

    private var pageOptions: some View {
        ManuscriptSection("Inside pages") {
            inside
            Picker("Page size", selection: $draft.format.size) {
                ForEach(NotebookPageFormat.Size.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            Picker("Orientation", selection: $draft.format.landscape) {
                Text("Portrait").tag(false)
                Text("Landscape").tag(true)
            }
            Picker("Default pen", selection: $look.penChoice) {
                Text("Standard").tag(PenKind?.none)
                ForEach(PenKind.allCases) { kind in Text(kind.name).tag(Optional(kind)) }
            }
            PaperStylePicker(selection: $look.paperStyle, spacing: spacing ?? 32)
            if paper != .blank {
                Picker("Line spacing", selection: $look.paperSpacing) {
                    ForEach(PaperSpacingChoice.allCases) { choice in
                        Text(choice.rawValue + " · " + choice.millimetres)
                            .tag(choice == .standard ? nil : Optional(choice.points))
                    }
                }
            }
        }.listRowBackground(ReleaseAppearance.panel)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Notebook name", text: $draft.name)
                    Picker("Collection", selection: $draft.space) {
                        Text("None").tag(LibrarySpace?.none)
                        ForEach(spaceList.spaces) { space in
                            Label(spaceList.name(space), systemImage: spaceList.symbol(space)).tag(Optional(space))
                        }
                    }
                    .onChange(of: draft.space) { old, new in
                        look.follow(from: spaceList.start(old), to: spaceList.start(new))
                    }
                    Picker("Folder", selection: $folder) {
                        Text("Unfiled").tag("")
                        ForEach(folders, id: \.self) { Text($0).tag($0) }
                    }
                } header: {
                    Text("Notebook details").rubricHeading()
                } footer: {
                    if let space = draft.space, spaceList.start(space) != NotebookStart() {
                        Text("\(spaceList.name(space)) suggests a cover, paper and pen. You can change them below.").manuscriptNote()
                    }
                }.listRowBackground(ReleaseAppearance.panel)
                coverOptions
                pageOptions
            }
            .manuscriptList()
            .navigationTitle("New notebook")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        var configuration = draft
                        configuration.pen = chosenPen
                        configuration.paper = PaperPreset(style: paper.rawValue, spacing: paper == .blank ? nil : spacing)
                        if let error = onCreate(configuration, folder, cover, jacket) { creationError = error }
                        else { dismiss() }
                    }
                }
            }
            .sheet(isPresented: $designing) {
                NotebookCoverDesigner(title: draft.title, initial: jacket ?? NotebookJacket()) { design in
                    look.cover = design.style
                    cover = nil
                    return true
                }
            }
            .alert("Could not create notebook", isPresented: Binding(
                get: { creationError != nil }, set: { if !$0 { creationError = nil } }
            )) {
                Button("OK", role: .cancel) { creationError = nil }
            } message: {
                Text(creationError ?? "")
            }
        }
    }

    private var coverPicker: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 10)], spacing: 10) {
            ForEach(IllustratedCover.allCases) { item in
                Button { cover = item } label: {
                    VStack(spacing: ReleaseAppearance.Spacing.small) {
                        IllustratedCoverPreview(cover: item).frame(height: 76)
                        Text(item.title).manuscriptText(.subheadline)
                    }.padding(ReleaseAppearance.Spacing.control)
                    .background(cover == item ? ReleaseAppearance.selection : ReleaseAppearance.tile,
                                in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                    .overlay {
                        if cover == item {
                            RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)
                                .strokeBorder(ReleaseAppearance.accent, lineWidth: 1)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(cover == item ? .isSelected : [])
            }
        }
    }
}

struct AddPaperTemplateSheet: View {
    @Environment(\.dismiss) private var dismiss
    private enum Choice: Hashable { case current, style(NotebookPaperStyle), saved(UUID) }
    @State private var choice: Choice = .current
    @State private var spacing: Double? = nil
    let presets: [ReusableAsset]
    var current: PaperPreset? = nil
    var currentHasImage = false
    let onAdd: (PaperPreset?, Data?) -> Void

    private var currentStyle: NotebookPaperStyle { NotebookPaperStyle(stored: current?.style) }
    private var currentSpacing: Double { current?.spacing ?? 32 }

    private var chosenStyle: NotebookPaperStyle {
        switch choice {
        case .current: return currentStyle
        case .style(let style): return style
        case .saved(let id): return NotebookPaperStyle(stored: presets.first { $0.id == id }?.paperPreset?.style)
        }
    }

    private var showsSpacing: Bool {
        if case .style(let style) = choice { return style != .blank }
        return false
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.section) {
                    section("Continue with") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 12)], spacing: 14) {
                            PaperCard(title: "Same as this page",
                                      subtitle: currentHasImage ? "Custom paper" : currentStyle.rawValue,
                                      selected: choice == .current,
                                      preview: AnyView(PaperPreview(style: currentStyle, spacing: currentSpacing))) {
                                choice = .current
                            }
                        }
                    }
                    section("Paper") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 12)], spacing: 14) {
                            ForEach(NotebookPaperStyle.allCases) { style in
                                PaperCard(title: style.rawValue, subtitle: style.detail,
                                          selected: choice == .style(style),
                                          preview: AnyView(PaperPreview(style: style, spacing: spacing ?? 32))) {
                                    choice = .style(style)
                                }
                            }
                        }
                        if showsSpacing {
                            PaperSpacingPicker(spacing: $spacing).padding(.top, ReleaseAppearance.Spacing.control)
                        }
                    }
                    if !presets.isEmpty {
                        section("Your templates") {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 12)], spacing: 14) {
                                ForEach(presets) { preset in
                                    PaperCard(title: preset.name,
                                              subtitle: preset.layer.payload == nil ? nil : "With background",
                                              selected: choice == .saved(preset.id),
                                              preview: AnyView(savedPreview(preset))) {
                                        choice = .saved(preset.id)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(ReleaseAppearance.Spacing.inset)
            }
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
            .grimoireSheetSurface()
            .tint(ReleaseAppearance.accent)
            .navigationTitle("New page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Insert page", action: insert).grimoirePrimaryButton()
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
            Text(title).rubricHeading().accessibilityAddTraits(.isHeader)
            content()
        }
    }

    @ViewBuilder
    private func savedPreview(_ preset: ReusableAsset) -> some View {
        if let data = preset.layer.payload, let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFill()
                .frame(width: 112 * 210 / 297, height: 112)
                .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
        } else {
            PaperPreview(style: NotebookPaperStyle(stored: preset.paperPreset?.style),
                         spacing: preset.paperPreset?.spacing ?? 32)
        }
    }

    private func insert() {
        switch choice {
        case .current:
            onAdd(nil, nil)
        case .style(let style):
            onAdd(PaperPreset(style: style.rawValue, spacing: style == .blank ? nil : spacing), nil)
        case .saved(let id):
            if let preset = presets.first(where: { $0.id == id }) { onAdd(preset.paperPreset, preset.layer.payload) }
        }
        dismiss()
    }
}
