import SwiftUI
import CoreText
import PencilKit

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
    @State private var handwriting = false
    @State private var inkEraser = false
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

    private var noteColor: Color { Color(uiColor: AttachmentRenderer.noteColor(draft.color)) } // content color

    var body: some View {
        NavigationStack {
            Group {
                if draft.kind == .note { noteBody } else { clipBody }
            }
            .padding(ReleaseAppearance.Spacing.section)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink).grimoireSheetSurface().tint(ReleaseAppearance.accent)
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
        .presentationDetents([.medium, .large])
        .onAppear {
            handwriting = draft.ink != nil && (draft.text ?? "").isEmpty
            if draft.kind == .note && (draft.text ?? "").isEmpty && !handwriting { writing = true }
        }
        .onDisappear {
            guard !deleted else { return }
            var result = draft
            result.text = draft.text.map { String($0.prefix(PageAttachment.maxText)) }
            if result != original, result.valid { onSave(result) }
        }
    }

    private var noteBody: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Picker("Note", selection: $handwriting) {
                    Label("Type", systemImage: "keyboard").tag(false)
                    Label("Write", systemImage: "pencil.tip").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 220)
                .onChange(of: handwriting) { _, on in writing = !on }
                Spacer()
                if handwriting {
                    Toggle(isOn: $inkEraser) { Label("Eraser", systemImage: "eraser") }
                        .toggleStyle(.button)
                    Button("Clear", systemImage: "trash.slash") { draft.ink = nil }
                        .disabled(draft.ink == nil)
                }
            }
            if handwriting { inkNote } else { typedNote }
            noteOptions
        }
    }

    /// Handwriting with Apple Pencil, over any typed text.
    private var inkNote: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small).fill(noteColor)
                .shadow(color: .black.opacity(0.18), radius: 6, x: 1, y: 3)
            if let text = draft.text, !text.isEmpty {
                Text(text)
                    .font(Font(AttachmentRenderer.noteFont(size: 17) as CTFont))
                    .foregroundStyle(Color(red: 0.16, green: 0.14, blue: 0.2).opacity(0.5)) // content color
                    .padding(.horizontal, ReleaseAppearance.Spacing.inset).padding(.top, ReleaseAppearance.Spacing.section)
                    .allowsHitTesting(false)
            }
            NoteInkCanvas(ink: $draft.ink, space: draft.inkSize, erasing: inkEraser)
                .accessibilityLabel("Handwriting on the note")
        }
        .aspectRatio(CGFloat(draft.width / max(1, draft.height)), contentMode: .fit)
        .frame(maxWidth: 520, maxHeight: 420)
        .frame(maxWidth: .infinity)
    }

    private var typedNote: some View {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small).fill(noteColor)
                    .shadow(color: .black.opacity(0.18), radius: 6, x: 1, y: 3)
                TextEditor(text: Binding(get: { draft.text ?? "" }, set: { draft.text = $0 }))
                    .font(Font(AttachmentRenderer.noteFont(size: 20) as CTFont))
                    .foregroundStyle(Color(red: 0.16, green: 0.14, blue: 0.2)) // content color
                    .scrollContentBackground(.hidden)
                    .focused($writing)
                    .padding(ReleaseAppearance.Spacing.panel)
                    .accessibilityLabel("Note text")
                if (draft.text ?? "").isEmpty {
                    Text("Write a note…")
                        .font(Font(AttachmentRenderer.noteFont(size: 20) as CTFont))
                        .foregroundStyle(.black.opacity(0.3))
                        .padding(.horizontal, ReleaseAppearance.Spacing.inset).padding(.vertical, ReleaseAppearance.Spacing.inset + ReleaseAppearance.Spacing.small)
                        .allowsHitTesting(false)
                }
            }
            .frame(minHeight: 180)
    }

    private var noteOptions: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                ForEach(PageAttachment.noteColors, id: \.self) { name in
                    Button {
                        Haptics.selection()
                        draft.color = name
                    } label: {
                        Circle().fill(Color(uiColor: AttachmentRenderer.noteColor(name))) // content color
                            .frame(width: 30, height: 30)
                            .overlay(Circle().strokeBorder((draft.color ?? "Yellow") == name ? ReleaseAppearance.accent : ReleaseAppearance.border,
                                                           lineWidth: (draft.color ?? "Yellow") == name ? 3 : 1))
                            .frame(minWidth: 36, minHeight: ReleaseAppearance.touchTarget).contentShape(Rectangle())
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
                .grimoireSecondaryButton()
        }
    }

    private var clipBody: some View {
        VStack(spacing: 16) {
            if let data = draft.image, let image = UIImage(data: data) {
                Image(uiImage: image).resizable().scaledToFit()
                    .padding(ReleaseAppearance.Spacing.control).background(Color.white) // content color
                    .shadow(color: .black.opacity(0.2), radius: 6, x: 1, y: 3)
                    .frame(maxHeight: 260)
                    .accessibilityLabel("Clipped photo")
            }
            sizeControls
            Button("Bring to front", systemImage: "square.3.layers.3d.top.filled") { onFront() }
                .grimoireSecondaryButton()
            Text("Drag a clip with one finger to move it. Apple Pencil writes on the page around it.")
                .manuscriptNote().multilineTextAlignment(.center)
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
        .manuscriptText(.subheadline)
    }

    private func resize(to width: Double) {
        let ratio = draft.height / max(1, draft.width)
        draft.width = width
        draft.height = max(24, min(2000, width * ratio))
    }
}

/// A PencilKit canvas for writing on a note. The drawing is kept in the note's own space
/// (`space`, 360 points wide) and shown scaled to fit, so a note can be resized freely.
struct NoteInkCanvas: UIViewRepresentable {
    @Binding var ink: Data?
    let space: (width: Double, height: Double)
    let erasing: Bool

    func makeCoordinator() -> Coordinator { Coordinator(ink: $ink) }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = PKCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.overrideUserInterfaceStyle = .light
        canvas.drawingPolicy = .default
        canvas.isScrollEnabled = false
        canvas.showsVerticalScrollIndicator = false
        canvas.showsHorizontalScrollIndicator = false
        canvas.bouncesZoom = false
        if let data = ink, let drawing = try? PKDrawing(data: data) { canvas.drawing = drawing }
        canvas.delegate = context.coordinator
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        canvas.tool = erasing ? PKEraserTool(.vector)
            : PKInkingTool(.pen, color: UIColor(red: 0.16, green: 0.14, blue: 0.2, alpha: 1), width: 3)
        if ink == nil, !canvas.drawing.strokes.isEmpty { canvas.drawing = PKDrawing() }
        let width = canvas.bounds.width
        guard width > 0 else { DispatchQueue.main.async { canvas.setNeedsLayout() }; return }
        let zoom = width / CGFloat(space.width)
        canvas.contentSize = CGSize(width: space.width, height: space.height)
        if abs(canvas.minimumZoomScale - zoom) > 0.0001 {
            canvas.minimumZoomScale = zoom
            canvas.maximumZoomScale = zoom
            canvas.zoomScale = zoom
        }
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        let ink: Binding<Data?>
        init(ink: Binding<Data?>) { self.ink = ink }
        func canvasViewDrawingDidChange(_ canvas: PKCanvasView) {
            ink.wrappedValue = canvas.drawing.strokes.isEmpty ? nil : canvas.drawing.dataRepresentation()
        }
    }
}
