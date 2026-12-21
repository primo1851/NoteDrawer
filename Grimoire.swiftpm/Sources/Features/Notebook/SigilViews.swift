import SwiftUI
import UIKit

/// A page a sigil can open.
struct SigilPageChoice: Identifiable {
    let address: PageAddress
    let title: String
    var id: String { address.id }
}

/// The person's own sigils (E7): a symbol drawn a few times, named, and given an action.
@MainActor struct SigilListSheet: View {
    @Environment(\.dismiss) private var dismiss
    let library: SigilLibrary
    let templates: [PageTemplate]
    /// Pages of the open notebook that a sigil can open, index pages first.
    let pages: [SigilPageChoice]
    @State private var sigils: [Sigil] = []
    @State private var editing: Sigil?
    @State private var message = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(sigils) { sigil in
                        Button { editing = sigil } label: {
                            HStack(spacing: ReleaseAppearance.Spacing.panel) {
                                SigilThumbnail(points: sigil.samples.first ?? []).frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                                    Text(sigil.name).manuscriptText(.headline)
                                    Text(describe(sigil.action)).manuscriptNote(.caption).lineLimit(1)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        var next = sigils; next.remove(atOffsets: offsets); store(next)
                    }
                    Button("New sigil", systemImage: "plus") {
                        editing = Sigil(name: "", samples: [], action: .shortcut(PencilShortcut.templatePage.rawValue))
                    }
                    .disabled(sigils.count >= SigilLibrary.maxSigils)
                } footer: {
                    Text("Draw a sigil in command mode (squeeze for Draw a command, or set it on double-tap) to run its action. Your sigils are matched before the built-in shapes.").manuscriptNote()
                }
                .listRowBackground(ReleaseAppearance.panel)
                ManuscriptSection("Built-in shapes") {
                    ForEach(ShortcutStroke.allCases) { kind in
                        HStack(spacing: ReleaseAppearance.Spacing.panel) {
                            SigilThumbnail(points: kind.templates[0]).frame(width: 36, height: 36)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(kind.title)
                                Text("Draw " + kind.shape).manuscriptNote(.caption)
                            }
                        }
                    }
                }
                if !message.isEmpty { Text(message).foregroundStyle(ReleaseAppearance.accent).listRowBackground(ReleaseAppearance.panel) }
            }
            .manuscriptList()
            .navigationTitle("Sigils")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onAppear { sigils = library.load() }
            .sheet(item: $editing) { sigil in
                SigilEditor(sigil: sigil, templates: templates, pages: pages, others: sigils.filter { $0.id != sigil.id }) { saved in
                    var next = sigils
                    if let i = next.firstIndex(where: { $0.id == saved.id }) { next[i] = saved } else { next.append(saved) }
                    store(next)
                }
            }
        }
    }

    private func store(_ next: [Sigil]) {
        do { try library.save(next); sigils = next; message = "" }
        catch { message = "The sigils could not be saved. \(error.localizedDescription)" }
    }

    private func describe(_ action: SigilAction) -> String {
        switch action {
        case .template(let id): return "New page: " + (templates.first { $0.id == id }?.name ?? "missing template")
        case .page(let address): return "Open " + (pages.first { $0.address == address }?.title ?? "a page")
        case .shortcut(let name): return name
        }
    }
}

@MainActor struct SigilEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var sigil: Sigil
    let templates: [PageTemplate]
    let pages: [SigilPageChoice]
    let others: [Sigil]
    let save: (Sigil) -> Void
    @State private var kind = "Template"
    @State private var templateID: UUID?
    @State private var pageID: String = ""
    @State private var shortcut = PencilShortcut.templatePage
    @State private var padToken = 0

    init(sigil: Sigil, templates: [PageTemplate], pages: [SigilPageChoice], others: [Sigil], save: @escaping (Sigil) -> Void) {
        _sigil = State(initialValue: sigil)
        self.templates = templates; self.pages = pages; self.others = others; self.save = save
        switch sigil.action {
        case .template(let id): _kind = State(initialValue: "Template"); _templateID = State(initialValue: id)
        case .page(let address): _kind = State(initialValue: "Page"); _pageID = State(initialValue: address.id)
        case .shortcut(let name): _kind = State(initialValue: "Shortcut"); _shortcut = State(initialValue: PencilShortcut(rawValue: name) ?? .templatePage)
        }
    }

    private var action: SigilAction? {
        switch kind {
        case "Template": return (templateID ?? templates.first?.id).map { .template($0) }
        case "Page": return (pages.first { $0.address.id == pageID } ?? pages.first).map { .page($0.address) }
        default: return .shortcut(shortcut.rawValue)
        }
    }

    /// What the newest drawing looks like to the recognizer, so a clash is visible before saving.
    private var clash: String? {
        guard let last = sigil.samples.last, let found = StrokeMatcher.match(last, sigils: others) else { return nil }
        switch found.match {
        case .builtIn(let shape): return "Close to the built-in \(shape.title.lowercased()) shape; yours will be used instead."
        case .sigil(let id): return "Close to your sigil “\(others.first { $0.id == id }?.name ?? "")”. Draw it more distinctly."
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                ManuscriptSection("Name") { TextField("Protection, Ritual, Moon index…", text: $sigil.name) }
                Section {
                    SigilPad(token: padToken) { points in
                        guard StrokeMatcher.usable(points) else { return }
                        if sigil.samples.count >= Sigil.maxSamples { sigil.samples.removeFirst() }
                        sigil.samples.append(points)
                    }
                    .frame(height: 220)
                    .listRowInsets(EdgeInsets())
                    HStack {
                        ForEach(Array(sigil.samples.enumerated()), id: \.offset) { item in
                            SigilThumbnail(points: item.element).frame(width: 40, height: 40)
                        }
                        Spacer()
                        Button("Clear") { sigil.samples = []; padToken += 1 }.disabled(sigil.samples.isEmpty)
                    }
                    if let clash { Text(clash).manuscriptText(.caption).foregroundStyle(ReleaseAppearance.accent) }
                } header: {
                    Text("Draw it \(max(0, 3 - sigil.samples.count)) more time\(3 - sigil.samples.count == 1 ? "" : "s")").rubricHeading()
                } footer: {
                    Text("Draw the symbol the way you will draw it on a page, in one stroke, two or three times.").manuscriptNote()
                }
                .listRowBackground(ReleaseAppearance.panel)
                ManuscriptSection("When drawn") {
                    Picker("Action", selection: $kind) {
                        Text("Page from template").tag("Template")
                        Text("Open a page").tag("Page")
                        Text("Shortcut").tag("Shortcut")
                    }
                    switch kind {
                    case "Template":
                        Picker("Template", selection: Binding(get: { templateID ?? templates.first?.id }, set: { templateID = $0 })) {
                            ForEach(templates) { Text("\($0.collection) · \($0.name)").tag(Optional($0.id)) }
                        }
                    case "Page":
                        if pages.isEmpty { Text("This notebook has no pages to open.").foregroundStyle(ReleaseAppearance.inkMuted) }
                        else {
                            Picker("Page", selection: Binding(get: { pageID.isEmpty ? (pages.first?.address.id ?? "") : pageID }, set: { pageID = $0 })) {
                                ForEach(pages) { Text($0.title).tag($0.address.id) }
                            }
                        }
                    default:
                        Picker("Shortcut", selection: $shortcut) {
                            ForEach(PencilShortcut.allCases.filter { $0 != .none && $0 != .command }) { item in
                                Label(item.rawValue, systemImage: item.symbol).tag(item)
                            }
                        }
                    }
                }
            }
            .manuscriptList()
            .navigationTitle(sigil.name.isEmpty ? "New sigil" : sigil.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let action else { return }
                        var saved = sigil
                        saved.name = saved.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        saved.action = action
                        save(saved)
                        dismiss()
                    }
                    .disabled(sigil.name.trimmingCharacters(in: .whitespaces).isEmpty || sigil.samples.count < 2 || action == nil)
                }
            }
        }
    }
}

/// A pad that records one stroke at a time, by Pencil or finger.
struct SigilPad: UIViewRepresentable {
    var token: Int
    let onStroke: ([SigilPoint]) -> Void
    func makeUIView(context: Context) -> CommandStrokeView {
        let view = CommandStrokeView()
        view.keepsTrail = true
        view.acceptsFingers = true
        view.backgroundColor = UIColor(ReleaseAppearance.tile)
        return view
    }
    func updateUIView(_ view: CommandStrokeView, context: Context) {
        view.tint = UIColor(ReleaseAppearance.accent)
        view.onStroke = { points in onStroke(points.map { SigilPoint(Double($0.x), Double($0.y)) }) }
        if context.coordinator.token != token { context.coordinator.token = token; view.clear() }
    }
    func makeCoordinator() -> Coordinator { Coordinator(token: token) }
    final class Coordinator { var token: Int; init(token: Int) { self.token = token } }
}

/// A small drawing of a stroke, fitted into its frame.
struct SigilThumbnail: View {
    let points: [SigilPoint]
    var body: some View {
        Canvas { context, size in
            guard let b = StrokeMatcher.bounds(points) else { return }
            let width = Double(size.width), height = Double(size.height)
            let w = max(b.maxX - b.minX, 1), h = max(b.maxY - b.minY, 1)
            let scale = min((width - 6) / w, (height - 6) / h)
            let ox = (width - w * scale) / 2, oy = (height - h * scale) / 2
            var path = Path()
            for (i, p) in points.enumerated() {
                let q = CGPoint(x: ox + (p.x - b.minX) * scale, y: oy + (p.y - b.minY) * scale)
                if i == 0 { path.move(to: q) } else { path.addLine(to: q) }
            }
            context.stroke(path, with: .color(ReleaseAppearance.accent), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
        .accessibilityHidden(true)
    }
}
