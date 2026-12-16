import SwiftUI
import PhotosUI

@MainActor struct PageSetupLibrary: View {
    @ObservedObject var model: WorkspaceModel
    let page: DomainPage
    let changePaper: (String) -> Void
    let changeRuling: (CalligraphyRuling) -> Void
    let loadTexture: (PhotosPickerItem?) -> Void
    let removeTexture: () -> Void
    @State private var texture: PhotosPickerItem?
    @State private var editGuides = false
    let capture: (String) -> ManuscriptSetup
    let apply: (ManuscriptSetup) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var rename: UUID?
    @State private var newName = ""
    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section("This page") {
                    PaperStylePicker(selection: Binding(get: { NotebookPaperStyle(stored: page.paperStyle) },
                                                        set: { changePaper($0.rawValue) }),
                                     spacing: page.guideSpacing, previewHeight: 84)
                    PhotosPicker(selection: $texture, matching: .images) {
                        Label("Choose paper texture", systemImage: "photo")
                    }
                    if page.paperBackground != nil { Button("Remove texture", action: removeTexture) }
                    Button("Edit calligraphy guides") { editGuides = true }
                }
                Section("Save this page’s paper, guides and nib") {
                    TextField("Setup name", text: $name)
                    Button("Save current setup") {
                        var doc = model.document
                        doc.setups = (doc.setups ?? []) + [capture(cleanName)]
                        model.execute([.restoreDocument(doc)])
                        name = ""
                    }.disabled(cleanName.isEmpty)
                }
                Section("Saved setups") {
                    ForEach(model.document.setups ?? []) { setup in
                        DisclosureGroup {
                            Canvas { context, size in
                                if let data = setup.background, let image = UIImage(data: data) {
                                    context.draw(Image(uiImage: image), in: CGRect(origin: .zero, size: size))
                                }
                                if let ruling = setup.ruling, ruling.visible {
                                    let paths = ruling.paths(in: size)
                                    context.stroke(Path(paths.light), with: .color(.purple.opacity(ruling.opacity * 0.55)))
                                    context.stroke(Path(paths.baseline), with: .color(.purple.opacity(ruling.opacity)))
                                }
                            }.frame(height: 112).background(ReleaseAppearance.paper)
                            Text(setup.paperStyle ?? "Plain paper")
                            Button("Apply to this page") { apply(setup); dismiss() }
                            Button(model.document.defaultSetupID == setup.id ? "Use previous page for new pages" : "Use for new pages") {
                                var doc = model.document
                                doc.defaultSetupID = doc.defaultSetupID == setup.id ? nil : setup.id
                                model.execute([.restoreDocument(doc)])
                            }
                            Button("Rename") { newName = setup.name; rename = setup.id }
                        } label: {
                            Label(setup.name, systemImage: model.document.defaultSetupID == setup.id ? "checkmark.seal.fill" : "doc")
                        }
                    }
                }
            }.onChange(of: texture) { _, item in loadTexture(item) }
                .sheet(isPresented: $editGuides) {
                    CalligraphyGuidePanel(draft: page.ruling ?? CalligraphyRuling(), save: changeRuling)
                }
                .navigationTitle("Page setup").navigationBarTitleDisplayMode(.inline).toolbar { Button("Done") { dismiss() } }
                .alert("Rename setup", isPresented: Binding(get: { rename != nil }, set: { if !$0 { rename = nil } })) {
                    TextField("Name", text: $newName)
                    Button("Save") {
                        var doc = model.document
                        let title = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !title.isEmpty, let i = doc.setups?.firstIndex(where: { $0.id == rename }) {
                            doc.setups?[i].name = title
                            model.execute([.restoreDocument(doc)])
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                }
        }
    }
}

@MainActor struct NotebookOutlinePanel: View {
    @ObservedObject var model: WorkspaceModel
    let current: UUID
    let open: (UUID) -> Void
    /// Opens Connections on the named tab ("Links" or "Graph") after the outline closes.
    var openConnections: ((String) -> Void)? = nil
    /// Returns to the passage before the last followed link; nil when there is none.
    var backToPassage: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var collapsed = Set<UUID>()
    @State private var name = ""
    @State private var renaming: UUID?
    @State private var newName = ""
    private func change(_ update: (inout DomainDocument) -> Void) {
        var doc = model.document
        update(&doc)
        model.execute([.restoreDocument(doc)])
    }
    private func rows(in section: UUID?) -> some View {
        ForEach(model.document.pages.filter { $0.sectionID == section }) { page in
            let number = (model.document.pages.firstIndex { $0.id == page.id } ?? 0) + 1
            HStack {
                Button { open(page.id); dismiss() } label: {
                    HStack(spacing: 10) {
                        Text("\(number)")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 28, alignment: .trailing)
                        Label(page.name, systemImage: page.hasBookmark ? "bookmark.fill" : "doc")
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Page \(number), \(page.name)")
                .accessibilityValue(page.hasBookmark ? "Bookmarked" : "")
                if page.id == current { Image(systemName: "checkmark").accessibilityLabel("Current page") }
                Menu("Move") {
                    Button("Unfiled") { move(page, to: nil) }
                    ForEach(model.document.sections ?? []) { section in
                        Button(section.name) { move(page, to: section.id) }
                    }
                }
            }.id(page.id)
        }
    }
    private func move(_ page: DomainPage, to id: UUID?) {
        var moved = page
        moved.sectionID = id
        model.execute([.replacePage(moved)])
    }
    private func shift(_ id: UUID, by delta: Int) {
        change { doc in
            guard var items = doc.sections, let i = items.firstIndex(where: { $0.id == id }),
                  items.indices.contains(i + delta) else { return }
            items.swapAt(i, i + delta)
            doc.sections = items
        }
    }
    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    HStack {
                        TextField("New section", text: $name)
                        Button("Add") {
                            let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
                            change { $0.sections = ($0.sections ?? []) + [NotebookSection(name: title)] }
                            name = ""
                        }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    Section("Unfiled") { rows(in: nil) }
                    ForEach(model.document.sections ?? []) { section in
                        Section {
                            if !collapsed.contains(section.id) { rows(in: section.id) }
                        } header: {
                            HStack {
                                Button {
                                    if !collapsed.insert(section.id).inserted { collapsed.remove(section.id) }
                                } label: { Label(section.name, systemImage: collapsed.contains(section.id) ? "chevron.right" : "chevron.down") }
                                Spacer()
                                Menu {
                                    Button("Rename") { renaming = section.id; newName = section.name }
                                    Button("Move up") { shift(section.id, by: -1) }.disabled(model.document.sections?.first?.id == section.id)
                                    Button("Move down") { shift(section.id, by: 1) }.disabled(model.document.sections?.last?.id == section.id)
                                    Button("Remove section; keep pages", role: .destructive) { change { $0.removeSection(section.id) } }
                                } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                            }
                        }
                    }
                }.onAppear { proxy.scrollTo(current, anchor: .center) }
            }.navigationTitle("Notebook outline").toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    if let backToPassage {
                        Button("Back to previous passage", systemImage: "arrow.uturn.left") { dismiss(); backToPassage() }
                    }
                    if let openConnections {
                        Menu("Connections", systemImage: "link") {
                            Button("Links and backlinks", systemImage: "link") { dismiss(); openConnections("Links") }
                            Button("Graph", systemImage: "point.3.connected.trianglepath.dotted") { dismiss(); openConnections("Graph") }
                        }
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
                .alert("Rename section", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                    TextField("Name", text: $newName)
                    Button("Save") {
                        let title = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                        change { doc in
                            if !title.isEmpty, let i = doc.sections?.firstIndex(where: { $0.id == renaming }) { doc.sections?[i].name = title }
                        }
                    }
                    Button("Cancel", role: .cancel) {}
                }
        }
    }
}
