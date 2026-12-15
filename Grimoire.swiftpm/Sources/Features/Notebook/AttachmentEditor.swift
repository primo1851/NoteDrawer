import SwiftUI
import CoreText

/// Which note or clip is open for editing.
struct AttachmentEditTarget: Identifiable, Equatable {
    let pageID: UUID
    let attachment: PageAttachment
    var id: UUID { attachment.id }
}

/// Writes on a sticky note, or looks after a clipped photo. Changes are kept when the sheet
/// closes, as one step to undo.
struct AttachmentEditor: View {
    let original: PageAttachment
    let onSave: (PageAttachment) -> Void
    let onDelete: () -> Void
    let onFront: () -> Void
    @State private var draft: PageAttachment
    @State private var deleted = false
    @FocusState private var writing: Bool
    @Environment(\.dismiss) private var dismiss

    init(original: PageAttachment, onSave: @escaping (PageAttachment) -> Void,
         onDelete: @escaping () -> Void, onFront: @escaping () -> Void) {
        self.original = original
        self.onSave = onSave
        self.onDelete = onDelete
        self.onFront = onFront
        _draft = State(initialValue: original)
    }

    private var noteColor: Color { Color(uiColor: AttachmentRenderer.noteColor(draft.color)) }

    var body: some View {
        NavigationStack {
            Group {
                if draft.kind == .note { noteBody } else { clipBody }
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .navigationTitle(draft.kind == .note ? "Sticky note" : "Clipped photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .destructiveAction) {
                    Button(role: .destructive) {
                        deleted = true
                        onDelete()
                        dismiss()
                    } label: { Label("Delete", systemImage: "trash") }
                    .grimoireTip(draft.kind == .note ? "Peel off this note" : "Remove this clip")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .grimoireSheetSurface()
        .presentationDetents([.medium, .large])
        .onAppear { if draft.kind == .note && (draft.text ?? "").isEmpty { writing = true } }
        .onDisappear {
            guard !deleted else { return }
            var result = draft
            result.text = draft.text.map { String($0.prefix(PageAttachment.maxText)) }
            if result != original, result.valid { onSave(result) }
        }
    }

    private var noteBody: some View {
        VStack(alignment: .leading, spacing: 16) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 2).fill(noteColor)
                    .shadow(color: .black.opacity(0.18), radius: 6, x: 1, y: 3)
                TextEditor(text: Binding(get: { draft.text ?? "" }, set: { draft.text = $0 }))
                    .font(Font(AttachmentRenderer.noteFont(size: 20) as CTFont))
                    .foregroundStyle(Color(red: 0.16, green: 0.14, blue: 0.2))
                    .scrollContentBackground(.hidden)
                    .focused($writing)
                    .padding(14)
                    .accessibilityLabel("Note text")
                if (draft.text ?? "").isEmpty {
                    Text("Write a note…")
                        .font(Font(AttachmentRenderer.noteFont(size: 20) as CTFont))
                        .foregroundStyle(.black.opacity(0.3))
                        .padding(.horizontal, 19).padding(.vertical, 22)
                        .allowsHitTesting(false)
                }
            }
            .frame(minHeight: 180)
            HStack(spacing: 12) {
                ForEach(PageAttachment.noteColors, id: \.self) { name in
                    Button {
                        Haptics.selection()
                        draft.color = name
                    } label: {
                        Circle().fill(Color(uiColor: AttachmentRenderer.noteColor(name)))
                            .frame(width: 30, height: 30)
                            .overlay(Circle().strokeBorder((draft.color ?? "Yellow") == name ? ReleaseAppearance.accent : ReleaseAppearance.border,
                                                           lineWidth: (draft.color ?? "Yellow") == name ? 3 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(name)
                    .accessibilityAddTraits((draft.color ?? "Yellow") == name ? .isSelected : [])
                }
                Spacer()
                Toggle(isOn: Binding(get: { draft.folded == true }, set: { draft.folded = $0 ? true : nil })) {
                    Label("Folded", systemImage: "rectangle.compress.vertical")
                }
                .toggleStyle(.button)
                .grimoireTip("A folded note shows only its first line")
            }
            sizeControls
            Button("Bring to front", systemImage: "square.3.layers.3d.top.filled") { onFront() }
                .buttonStyle(.bordered)
        }
    }

    private var clipBody: some View {
        VStack(spacing: 16) {
            if let data = draft.image, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFit()
                    .padding(7).background(Color.white)
                    .shadow(color: .black.opacity(0.2), radius: 6, x: 1, y: 3)
                    .frame(maxHeight: 260)
                    .accessibilityLabel("Clipped photo")
            }
            sizeControls
            Button("Bring to front", systemImage: "square.3.layers.3d.top.filled") { onFront() }
                .buttonStyle(.bordered)
            Text("Drag a clip with one finger to move it. Apple Pencil writes on the page around it.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }

    private var sizeControls: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Size")
                Slider(value: Binding(get: { draft.width }, set: { resize(to: $0) }), in: 100...520)
                    .accessibilityLabel("Size")
            }
            HStack {
                Text("Tilt")
                Slider(value: $draft.rotation, in: -12...12, step: 0.5)
                    .accessibilityLabel("Tilt")
                    .accessibilityValue("\(Int(draft.rotation)) degrees")
            }
        }
        .font(.subheadline)
    }

    private func resize(to width: Double) {
        let ratio = draft.height / max(1, draft.width)
        draft.width = width
        draft.height = max(24, min(2000, width * ratio))
    }
}
