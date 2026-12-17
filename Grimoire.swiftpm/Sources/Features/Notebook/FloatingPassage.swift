import SwiftUI

/// Keep drag gestures on the handles so the passage scrolls and the paper stays writable.
struct FloatingPassage<Actions: View>: View {
    let passage: BookQuoteDrag
    @Binding var layout: PassagePanelLayout
    @Binding var folded: Bool
    let dock: () -> Void
    @ViewBuilder let actions: () -> Actions
    @GestureState private var movement = CGSize.zero
    @GestureState private var resize = CGSize.zero

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let compact = folded || size.height < 140
            let base = resize == .zero ? layout : layout.resized(by: resize, in: size)
            let rect = base.moved(by: movement, in: size, folded: compact).frame(in: size, folded: compact)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                        Text(passage.chapter.isEmpty ? passage.title : passage.chapter)
                            .font(.caption.weight(.semibold)).lineLimit(1)
                    }
                    .padding(.leading, 10)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(coordinateSpace: .global)
                        .updating($movement) { value, state, _ in state = value.translation }
                        .onEnded { layout = layout.moved(by: $0.translation, in: size, folded: compact) })
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Move passage, " + passage.chapter)
                    .accessibilityAction(named: "Move left") { layout.anchor.x = 0 }
                    .accessibilityAction(named: "Move right") { layout.anchor.x = 1 }
                    .accessibilityAction(named: "Move up") { layout.anchor.y = 0 }
                    .accessibilityAction(named: "Move down") { layout.anchor.y = 1 }
                    Menu {
                        actions()
                        Button("Reset size and position", systemImage: "arrow.counterclockwise") {
                            layout = PassagePanelLayout()
                            folded = false
                        }
                    } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44) }
                    .accessibilityLabel("Passage actions")
                    if size.height >= 140 {
                        Button { folded.toggle() } label: {
                            Image(systemName: folded ? "chevron.down" : "chevron.up").frame(width: 44, height: 44)
                        }.accessibilityLabel(folded ? "Expand passage" : "Collapse passage")
                    }
                    Button(action: dock) {
                        Image(systemName: "rectangle.topthird.inset.filled").frame(width: 44, height: 44)
                    }.accessibilityLabel("Dock passage above notes")
                }
                .frame(height: 44)
                if !compact {
                    Divider()
                    ScrollView {
                        Text(passage.text).font(.system(.body, design: .serif))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                    }
                    .id(passage.text)
                    .padding(.trailing, 34)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                            .gesture(DragGesture(coordinateSpace: .global)
                                .updating($resize) { value, state, _ in state = value.translation }
                                .onEnded { layout = layout.resized(by: $0.translation, in: size) })
                            .accessibilityLabel("Passage size")
                            .accessibilityAdjustableAction { direction in
                                let step: CGFloat = direction == .increment ? 40 : -40
                                layout = layout.resized(by: CGSize(width: step, height: step), in: size)
                            }
                    }
                }
            }
            .buttonStyle(.plain)
            .frame(width: rect.width, height: rect.height, alignment: .top)
            .background(ReleaseAppearance.panel)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(ReleaseAppearance.border).allowsHitTesting(false))
            .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
            .position(x: rect.midX, y: rect.midY)
        }
    }
}
