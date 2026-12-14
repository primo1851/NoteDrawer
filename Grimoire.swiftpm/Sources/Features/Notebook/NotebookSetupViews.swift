import SwiftUI

enum NotebookPaperStyle: String, CaseIterable, Identifiable {
    case blank = "Blank", ruled = "Ruled", grid = "Grid", dotted = "Dotted"
    var id: Self { self }
}

struct PaperStylePicker: View {
    @Binding var selection: NotebookPaperStyle

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 10)], spacing: 10) {
            ForEach(NotebookPaperStyle.allCases) { style in
                Button { selection = style } label: {
                    VStack(spacing: 5) {
                        paperPreview(style)
                        Text(style.rawValue).font(.subheadline)
                    }.frame(maxWidth: .infinity)
                    .padding(7)
                    .background(selection == style ? ReleaseAppearance.selection : ReleaseAppearance.tile,
                                in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == style ? .isSelected : [])
            }
        }
    }

    private func paperPreview(_ style: NotebookPaperStyle) -> some View {
        Canvas { context, size in
            let step: CGFloat = 9
            let rows = stride(from: step, to: size.height, by: step)
            let columns = stride(from: step, to: size.width, by: step)
            let ink = Color(red: 0.57, green: 0.46, blue: 0.41).opacity(0.38)
            var path = Path()
            switch style {
            case .blank:
                break
            case .ruled, .grid:
                for y in rows {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                }
                if style == .grid {
                    for x in columns {
                        path.move(to: CGPoint(x: x, y: 0))
                        path.addLine(to: CGPoint(x: x, y: size.height))
                    }
                }
                context.stroke(path, with: .color(ink), lineWidth: 0.7)
            case .dotted:
                for x in columns {
                    for y in rows {
                        path.addEllipse(in: CGRect(x: x, y: y, width: 1.5, height: 1.5))
                    }
                }
                context.fill(path, with: .color(ink))
            }
        }.frame(height: 52)
        .background(ReleaseAppearance.paper, in: RoundedRectangle(cornerRadius: 5))
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .accessibilityHidden(true)
    }
}

struct CreateNotebookSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var folder = ""
    @State private var paper: NotebookPaperStyle = .blank
    @State private var cover: IllustratedCover?
    @State private var creationError: String?
    let folders: [String]
    let onCreate: (String, String, IllustratedCover?, String) -> String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Notebook details") {
                    TextField("Notebook name", text: $name)
                    Picker("Folder", selection: $folder) {
                        Text("Unfiled").tag("")
                        ForEach(folders, id: \.self) { Text($0).tag($0) }
                    }
                }.listRowBackground(ReleaseAppearance.panel)
                Section("Cover") {
                    coverPicker
                    Button("Use first page as cover") { cover = nil }
                        .accessibilityAddTraits(cover == nil ? .isSelected : [])
                }.listRowBackground(ReleaseAppearance.panel)
                Section("First page") {
                    PaperStylePicker(selection: $paper)
                    LabeledContent("Page size", value: "A4")
                }.listRowBackground(ReleaseAppearance.panel)
            }
            .scrollContentBackground(.hidden)
            .grimoireSheetSurface()
            .navigationTitle("New notebook")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        if let error = onCreate(name, folder, cover, paper.rawValue) { creationError = error }
                        else { dismiss() }
                    }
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
                    VStack(spacing: 5) {
                        IllustratedCoverPreview(cover: item).frame(height: 76)
                        Text(item.title).font(.subheadline)
                    }.padding(6)
                    .background(cover == item ? ReleaseAppearance.selection : ReleaseAppearance.tile,
                                in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(cover == item ? .isSelected : [])
            }
        }
    }
}

struct AddPaperTemplateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var selected: NotebookPaperStyle = .blank
    let presets: [ReusableAsset]
    let onAdd: (PaperPreset?, Data?) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("Paper") {
                    PaperStylePicker(selection: $selected)
                }.listRowBackground(ReleaseAppearance.panel)
                if !presets.isEmpty {
                    Section("Saved templates") {
                        ForEach(presets) { preset in
                            Button(preset.name, systemImage: "doc.on.doc") {
                                onAdd(preset.paperPreset, preset.layer.payload)
                                dismiss()
                            }
                        }
                    }.listRowBackground(ReleaseAppearance.panel)
                }
            }
            .scrollContentBackground(.hidden)
            .grimoireSheetSurface()
            .navigationTitle("Add from template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Insert page") {
                        onAdd(PaperPreset(style: selected.rawValue, spacing: nil), nil)
                        dismiss()
                    }
                }
            }
        }
    }
}
