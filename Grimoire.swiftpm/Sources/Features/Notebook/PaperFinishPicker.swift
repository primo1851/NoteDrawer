import SwiftUI

/// A row of paper samples, each showing its real tint and grain.
struct PaperFinishPicker: View {
    let selection: PaperFinish
    let onNotebook: (PaperFinish) -> Void
    let onPage: (PaperFinish) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(PaperFinish.allCases) { finish in
                    let chosen = finish == selection
                    Button { onNotebook(finish) } label: {
                        VStack(spacing: 6) {
                            Image(uiImage: PaperTexture.tile(finish))
                                .resizable(resizingMode: .tile)
                                .frame(width: 72, height: 92)
                                .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                                .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small)
                                    .strokeBorder(chosen ? ReleaseAppearance.accent : ReleaseAppearance.border, lineWidth: chosen ? 2.5 : 0.5))
                                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                            Text(finish.rawValue).font(.caption.weight(chosen ? .semibold : .regular))
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Use for the whole notebook", systemImage: "book") { onNotebook(finish) }
                        Button("Use on this page only", systemImage: "doc") { onPage(finish) }
                    }
                    .accessibilityLabel("\(finish.rawValue) paper")
                    .accessibilityHint(finish.detail)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            .padding(.vertical, 6)
        }
    }
}
