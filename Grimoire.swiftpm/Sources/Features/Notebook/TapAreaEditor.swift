import SwiftUI

/// Draws and changes a page's tap areas (KAN-163): links to pages, website buttons and checkboxes.
/// Full screen, so a planner's small boxes are large enough to draw round with a finger.
@MainActor struct TapAreaEditor: View {
    @Environment(\.dismiss) private var dismiss
    let page: DomainPage
    /// The notebook's pages, for an area that goes to one.
    let pages: [DomainPage]
    let save: ([PageTapArea]?) -> Void
    @State private var areas: [PageTapArea]
    @State private var preview: UIImage?
    @State private var drawing: PageTapArea?
    @State private var editing: PageTapArea?

    init(page: DomainPage, pages: [DomainPage], save: @escaping ([PageTapArea]?) -> Void) {
        self.page = page
        self.pages = pages
        self.save = save
        _areas = State(initialValue: page.tapAreas ?? [])
    }

    private var full: Bool { areas.count >= TapAreas.maxPerPage }

    var body: some View {
        NavigationStack {
            VStack(spacing: ReleaseAppearance.Spacing.panel) {
                Text(full ? "This page holds as many tap areas as it can."
                          : "Drag on the page to draw an area. Tap an area to change it.")
                    .manuscriptNote(.callout).multilineTextAlignment(.center)
                GeometryReader { proxy in
                    paper(scale: max(0.01, min(Double(proxy.size.width) / page.width, Double(proxy.size.height) / page.height)))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .padding(ReleaseAppearance.Spacing.inset)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(ReleaseAppearance.ink).tint(ReleaseAppearance.accent)
            .grimoireSheetSurface()
            .navigationTitle("Tap areas")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    // Without drawing: an area in the middle of the page, placed with its form.
                    Button("Add area", systemImage: "plus") {
                        editing = TapAreas.drawn(from: (page.width / 2 - 60, page.height / 2 - 22),
                                                 to: (page.width / 2 + 60, page.height / 2 + 22), on: page)
                    }
                    .disabled(full)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        guard TapAreas.valid(areas, pageWidth: page.width, pageHeight: page.height) else { return }
                        save(areas.isEmpty ? nil : areas)
                        dismiss()
                    }
                }
            }
        }
        .task(id: page.id) {
            var bare = page
            bare.tapAreas = nil  // Shown as they are being edited, not as they were.
            preview = ProofExport.thumbnail(bare, maxDimension: 2048)
        }
        .sheet(item: $editing) { area in
            TapAreaForm(area: area, isNew: !areas.contains { $0.id == area.id }, page: page, pages: pages) { edited in
                if let i = areas.firstIndex(where: { $0.id == edited.id }) { areas[i] = edited } else { areas.append(edited) }
            } delete: {
                areas.removeAll { $0.id == area.id }
            }
        }
    }

    private func paper(scale: Double) -> some View {
        ZStack(alignment: .topLeading) {
            if let preview {
                Image(uiImage: preview).resizable().accessibilityHidden(true)
            } else {
                ReleaseAppearance.paper
            }
            ForEach(areas) { area in outline(area, scale: scale) }
            if let drawing { box(drawing, scale: scale).accessibilityHidden(true) }
        }
        .frame(width: page.width * scale, height: page.height * scale, alignment: .topLeading)
        .clipped()
        .overlay { Rectangle().strokeBorder(ReleaseAppearance.border) }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 6)
                .onChanged { drag in if !full { drawing = dragged(drag, scale: scale) } }
                .onEnded { drag in
                    drawing = nil
                    if !full { editing = dragged(drag, scale: scale) }
                }
        )
        .simultaneousGesture(
            SpatialTapGesture().onEnded { tap in
                editing = TapAreas.area(x: Double(tap.location.x) / scale, y: Double(tap.location.y) / scale, in: areas, slop: 14 / scale)
            }
        )
    }

    private func dragged(_ drag: DragGesture.Value, scale: Double) -> PageTapArea {
        TapAreas.drawn(from: (Double(drag.startLocation.x) / scale, Double(drag.startLocation.y) / scale),
                       to: (Double(drag.location.x) / scale, Double(drag.location.y) / scale), on: page)
    }

    private func outline(_ area: PageTapArea, scale: Double) -> some View {
        box(area, scale: scale)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(TapAreas.name(of: area, pages: pages))
            .accessibilityHint("Opens this area’s settings.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { editing = area }
    }

    /// An area's outline. Taps go to the page, which finds the area under the finger.
    private func box(_ area: PageTapArea, scale: Double) -> some View {
        let width = max(2, area.width * scale), height = max(2, area.height * scale)
        return Rectangle()
            .fill(ReleaseAppearance.accent.opacity(0.12))
            .overlay { Rectangle().strokeBorder(ReleaseAppearance.accent, lineWidth: 1.5) }
            .overlay {
                if width >= 28, height >= 28 {
                    Image(systemName: TapAreaForm.symbol(area.action, pages: pages))
                        .font(.grimoireSymbol(.footnote)).foregroundStyle(ReleaseAppearance.accent)
                }
            }
            .frame(width: width, height: height)
            .offset(x: area.x * scale, y: area.y * scale)
            .allowsHitTesting(false)
    }
}

/// What one area does, its label and its place on the page.
@MainActor struct TapAreaForm: View {
    enum Kind: String, CaseIterable, Identifiable {
        case page = "Go to page", web = "Open website", checkbox = "Checkbox"
        var id: Self { self }
    }

    @Environment(\.dismiss) private var dismiss
    let isNew: Bool
    let page: DomainPage
    let pages: [DomainPage]
    let save: (PageTapArea) -> Void
    let delete: () -> Void
    @State private var area: PageTapArea
    @State private var kind: Kind
    @State private var target: UUID?
    @State private var web: String
    @State private var done: Bool
    @State private var label: String

    init(area: PageTapArea, isNew: Bool, page: DomainPage, pages: [DomainPage],
         save: @escaping (PageTapArea) -> Void, delete: @escaping () -> Void) {
        self.isNew = isNew
        self.page = page
        self.pages = pages
        self.save = save
        self.delete = delete
        var kind = Kind.checkbox, target: UUID?, web = "", done = false
        switch area.action {
        case .page(let id): kind = .page; target = pages.contains { $0.id == id } ? id : nil
        case .web(let text): kind = .web; web = text
        case .checkbox(let ticked): kind = .checkbox; done = ticked
        }
        _area = State(initialValue: area)
        _kind = State(initialValue: isNew ? .page : kind)
        _target = State(initialValue: target)
        _web = State(initialValue: web)
        _done = State(initialValue: done)
        _label = State(initialValue: area.label ?? "")
    }

    static func symbol(_ action: PageTapArea.Action, pages: [DomainPage]) -> String {
        switch action {
        case .page(let id): return pages.contains { $0.id == id } ? "arrow.right.doc.on.clipboard" : "exclamationmark.triangle"
        case .web: return "safari"
        case .checkbox(let done): return done ? "checkmark.square" : "square"
        }
    }

    /// The finished action, or nil while something is missing.
    private var action: PageTapArea.Action? {
        switch kind {
        case .page: return target.map { .page($0) }
        case .web: return TapAreas.typedWeb(web).map { .web($0) }
        case .checkbox: return .checkbox(done: done)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                ManuscriptSection("When tapped") {
                    Picker("When tapped", selection: $kind) {
                        ForEach(Kind.allCases) { kind in Text(kind.rawValue).tag(kind) }
                    }
                    .pickerStyle(.segmented)
                    switch kind {
                    case .page:
                        Picker("Page", selection: $target) {
                            if target == nil { Text("Choose a page").tag(UUID?.none) }
                            ForEach(Array(pages.enumerated()), id: \.element.id) { index, page in
                                Text("\(index + 1). " + (page.name.isEmpty ? "Page" : page.name)).tag(UUID?.some(page.id))
                            }
                        }
                        .pickerStyle(.navigationLink)
                    case .web:
                        TextField("https://", text: $web)
                            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                            .accessibilityLabel("Address")
                        if !web.isEmpty, action == nil {
                            Label("Use an address starting with https://, http:// or mailto:", systemImage: "exclamationmark.triangle")
                                .manuscriptNote(.callout)
                        }
                    case .checkbox:
                        Toggle("Ticked", isOn: $done)
                    }
                }
                ManuscriptSection("Label", footer: kind == .checkbox
                                  ? "The checkbox’s text in Actions, also read aloud by VoiceOver." : "Read aloud by VoiceOver.") {
                    TextField("Optional", text: $label).accessibilityLabel("Label")
                }
                ManuscriptSection("Place", footer: "In points, from the top left of the page.") {
                    place("From left", value: $area.x, in: 0...max(0, page.width - area.width))
                    place("From top", value: $area.y, in: 0...max(0, page.height - area.height))
                    place("Width", value: $area.width, in: TapAreas.minSide...max(TapAreas.minSide, page.width - max(0, area.x)))
                    place("Height", value: $area.height, in: TapAreas.minSide...max(TapAreas.minSide, page.height - max(0, area.y)))
                }
                if !isNew {
                    Section {
                        Button("Delete area", systemImage: "trash", role: .destructive) { delete(); dismiss() }
                    }
                    .listRowBackground(ReleaseAppearance.panel)
                }
            }
            .manuscriptList()
            .navigationTitle(isNew ? "New area" : "Area")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let action else { return }
                        var edited = area
                        edited.action = action
                        edited.label = TapAreas.typedLabel(label)
                        save(edited)
                        dismiss()
                    }
                    .disabled(action == nil)
                }
            }
        }
    }

    private func place(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>) -> some View {
        Stepper(value: value, in: range, step: 2) {
            LabeledContent(title, value: value.wrappedValue.formatted(.number.precision(.fractionLength(0))))
        }
    }
}
