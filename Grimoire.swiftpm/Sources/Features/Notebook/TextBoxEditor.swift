import SwiftUI
import UIKit

/// Which text layer is open for editing.
struct TextBoxEditTarget: Identifiable, Equatable {
    let pageID: UUID
    let layerID: UUID
    var id: UUID { layerID }
}

/// Writes a text box: headings, bold, italic, bullets and numbered lists, with the box's
/// typeface, size, alignment, width and colour (E2). Changes are kept when the sheet closes.
struct TextBoxEditor: View {
    let pageWidth: Double
    let onSave: (String, TextBoxStyle) -> Void
    /// For a quote from a book: opens the book at the passage.
    var openInBook: (() -> Void)? = nil
    /// Shown above the text, for example on an index page's generated list.
    var note: String? = nil
    private let originalText: String
    private let originalStyle: TextBoxStyle
    @State private var text: String
    @State private var style: TextBoxStyle
    @State private var selection = NSRange(location: 0, length: 0)
    @Environment(\.dismiss) private var dismiss

    init(text: String, style: TextBoxStyle, pageWidth: Double, openInBook: (() -> Void)? = nil, note: String? = nil,
         onSave: @escaping (String, TextBoxStyle) -> Void) {
        self.pageWidth = pageWidth
        self.onSave = onSave
        self.openInBook = openInBook
        self.note = note
        originalText = text
        originalStyle = style
        _text = State(initialValue: text)
        _style = State(initialValue: style)
        _selection = State(initialValue: NSRange(location: (text as NSString).length, length: 0))
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
                if let note {
                    Label(note, systemImage: "info.circle").manuscriptNote(.callout)
                }
                formatBar
                MarkupTextView(text: $text, selection: $selection, style: style)
                    .padding(ReleaseAppearance.Spacing.panel)
                    .background(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).fill(Color(red: 0.99, green: 0.98, blue: 0.95))) // content color
                    .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).strokeBorder(ReleaseAppearance.border))
                    .environment(\.colorScheme, .light)
                    .frame(minHeight: 220)
                Text("# Heading   **bold**   *italic*   - bullet   1. numbered")
                    .manuscriptNote(.caption)
                styleControls
            }
            .padding(ReleaseAppearance.Spacing.section)
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
            .grimoireSheetSurface().tint(ReleaseAppearance.accent)
            .navigationTitle("Text box")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let openInBook {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Open in book", systemImage: "book") { dismiss(); openInBook() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.semibold) }
            }
        }
        .presentationDetents([.large])
        .onDisappear {
            let trimmed = String(text.prefix(20_000))
            if trimmed != originalText || style != originalStyle, style.valid { onSave(trimmed, style) }
        }
    }

    private var formatBar: some View {
        HStack(spacing: ReleaseAppearance.Spacing.control) {
            formatButton("Bold", "bold") { wrap("**") }
            formatButton("Italic", "italic") { wrap("*") }
            Divider().overlay(ReleaseAppearance.border).frame(height: 24)
            formatButton("Heading", "textformat.size.larger") { lines(.heading(1)) }
            formatButton("Subheading", "textformat.size") { lines(.heading(2)) }
            formatButton("Bulleted list", "list.bullet") { lines(.bullet) }
            formatButton("Numbered list", "list.number") { lines(.numbered(1)) }
            formatButton("Plain text", "text.alignleft") { lines(.paragraph) }
        }
        .buttonStyle(.plain).foregroundStyle(ReleaseAppearance.accent)
    }

    private func formatButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: { Haptics.selection(); action() }) {
            Image(systemName: symbol).font(.grimoireSymbol(size: ReleaseAppearance.iconSize))
                .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget)
                .background(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).fill(ReleaseAppearance.panel))
                .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).strokeBorder(ReleaseAppearance.controlBorder))
                .contentShape(Rectangle())
        }
            .grimoireTip(title)
            .accessibilityLabel(title)
    }

    private func wrap(_ marker: String) {
        (text, selection) = TextBoxMarkup.toggleWrap(text, selection: selection, marker: marker)
    }

    private func lines(_ kind: TextBoxMarkup.Kind) {
        (text, selection) = TextBoxMarkup.setLines(text, selection: selection, to: kind)
    }

    private var styleControls: some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
            HStack {
                Picker("Typeface", selection: Binding(get: { style.face ?? .serif }, set: { style.face = $0 })) {
                    Text("Serif").tag(TextBoxStyle.Face.serif)
                    Text("Sans").tag(TextBoxStyle.Face.sans)
                    Text("Hand").tag(TextBoxStyle.Face.hand)
                    Text("Mono").tag(TextBoxStyle.Face.mono)
                }
                .pickerStyle(.segmented)
                Picker("Alignment", selection: Binding(get: { style.alignment ?? .left }, set: { style.alignment = $0 == .left ? nil : $0 })) {
                    Image(systemName: "text.alignleft").tag(TextBoxStyle.Alignment.left).accessibilityLabel("Left")
                    Image(systemName: "text.aligncenter").tag(TextBoxStyle.Alignment.center).accessibilityLabel("Center")
                    Image(systemName: "text.alignright").tag(TextBoxStyle.Alignment.right).accessibilityLabel("Right")
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 160)
                ColorPicker("Color", selection: Binding(get: { Color(uiColor: TextBoxRenderer.color(style)) }, set: { color in // content color
                    var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
                    if UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a) {
                        style.rgba = [r, g, b, a].map { max(0, min(1, Double($0))) }
                    }
                }), supportsOpacity: false)
                .labelsHidden()
                .accessibilityLabel("Text color")
            }
            HStack {
                Text("Size \(Int(style.size)) pt").monospacedDigit().frame(width: 90, alignment: .leading)
                Slider(value: $style.size, in: 9...72, step: 1).accessibilityLabel("Text size")
            }
            HStack {
                Text("Width").frame(width: 90, alignment: .leading)
                Slider(value: $style.width, in: 80...max(81, max(pageWidth, style.width))).accessibilityLabel("Box width")
            }
            Text("Move a text box with Transform; it keeps its place on the page.")
                .manuscriptNote(.caption)
        }
        .manuscriptText(.subheadline)
    }
}

/// A text view that shows the Markdown-style markers dimmed and the words styled as they
/// will look on the page, while keeping the stored text exactly as typed.
struct MarkupTextView: UIViewRepresentable {
    @Binding var text: String
    @Binding var selection: NSRange
    let style: TextBoxStyle

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.backgroundColor = .clear
        view.delegate = context.coordinator
        view.autocapitalizationType = .sentences
        view.smartQuotesType = .yes
        view.keyboardDismissMode = .interactive
        view.textContainerInset = UIEdgeInsets(top: 8, left: 4, bottom: 8, right: 4)
        view.attributedText = TextBoxRenderer.attributed(text, style: style, editing: true)
        view.selectedRange = selection
        DispatchQueue.main.async { view.becomeFirstResponder() }
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        if view.text != text {
            view.attributedText = TextBoxRenderer.attributed(text, style: style, editing: true)
            context.coordinator.styled = style
        } else if context.coordinator.styled != style {
            context.coordinator.restyle(view)
        }
        let length = (view.text as NSString).length
        let wanted = NSRange(location: min(selection.location, length),
                             length: min(selection.length, length - min(selection.location, length)))
        if view.selectedRange != wanted { view.selectedRange = wanted }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MarkupTextView
        var styled: TextBoxStyle?
        init(_ parent: MarkupTextView) { self.parent = parent; styled = parent.style }

        func textViewDidChange(_ view: UITextView) {
            parent.text = view.text
            if view.markedTextRange == nil { restyle(view) }
        }

        func textViewDidChangeSelection(_ view: UITextView) {
            if parent.selection != view.selectedRange { parent.selection = view.selectedRange }
        }

        /// Re-applies styles in place, so the caret, selection and undo are kept.
        func restyle(_ view: UITextView) {
            styled = parent.style
            let styledText = TextBoxRenderer.attributed(view.text, style: parent.style, editing: true)
            guard styledText.length == view.textStorage.length else { return }
            let selected = view.selectedRange
            view.textStorage.beginEditing()
            styledText.enumerateAttributes(in: NSRange(location: 0, length: styledText.length)) { attributes, range, _ in
                view.textStorage.setAttributes(attributes, range: range)
            }
            view.textStorage.endEditing()
            view.selectedRange = selected
            view.typingAttributes = styledText.length > 0
                ? styledText.attributes(at: max(0, min(styledText.length - 1, selected.location - 1)), effectiveRange: nil)
                : [.font: TextBoxRenderer.font(parent.style.face, size: CGFloat(parent.style.size), bold: false, italic: false)]
        }
    }
}
