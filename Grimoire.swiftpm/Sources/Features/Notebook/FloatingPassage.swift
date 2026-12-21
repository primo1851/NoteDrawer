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
                            .manuscriptText(.caption).fontWeight(.semibold).lineLimit(1)
                    }
                    .padding(.leading, ReleaseAppearance.Spacing.panel)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(coordinateSpace: .global)
                        .updating($movement) { value, state, _ in state = value.translation }
                        .onEnded { layout = layout.moved(by: $0.translation, in: size, folded: compact) })
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Move passage, " + (passage.chapter.isEmpty ? passage.title : passage.chapter))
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
                    Divider().overlay(ReleaseAppearance.border)
                    ScrollView {
                        Text(passage.text).manuscriptText(.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, ReleaseAppearance.Spacing.inset).padding(.vertical, ReleaseAppearance.Spacing.control)
                    }
                    .id(passage.text)
                    .padding(.trailing, ReleaseAppearance.touchTarget)
                    .background(ReleaseAppearance.panel)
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
            .buttonStyle(.plain).foregroundStyle(ReleaseAppearance.ink)
            .frame(width: rect.width, height: rect.height, alignment: .top)
            .modifier(WorkspacePanelStyle(radius: 16))
            .position(x: rect.midX, y: rect.midY)
        }
    }
}
