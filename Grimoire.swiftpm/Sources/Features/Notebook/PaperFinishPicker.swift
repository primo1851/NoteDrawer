import SwiftUI

/// A row of paper samples, each showing its real tint and grain.
struct PaperFinishPicker: View {
    let selection: PaperFinish
    let strength: GrainStrength
    let changeGrain: (GrainStrength) -> Void
    let select: (PaperFinish) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(PaperFinish.allCases) { finish in
                    let chosen = finish == selection
                    Button { select(finish) } label: {
                        VStack(spacing: 6) {
                            Image(uiImage: PaperTexture.tile(finish, strength: strength))
                                .resizable(resizingMode: .tile)
                                .frame(width: 72, height: 92)
                                .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                                .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small)
                                    .strokeBorder(chosen ? ReleaseAppearance.accent : ReleaseAppearance.border, lineWidth: chosen ? 2.5 : 0.5))
                                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                            Text(finish.rawValue).manuscriptText(.caption).fontWeight(chosen ? .semibold : .regular)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(finish.rawValue) paper")
                    .accessibilityHint(finish.detail)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            .padding(.vertical, ReleaseAppearance.Spacing.control)
        }
        VStack(alignment: .leading, spacing: 6) {
            Text("Paper grain").manuscriptText(.subheadline)
            Picker("Paper grain", selection: Binding(get: { strength }, set: changeGrain)) {
                ForEach(GrainStrength.allCases, id: \.self) { level in
                    Text(level == .flat ? "Off" : "\(level.rawValue)%").tag(level)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityHint("Changes the texture without changing the paper color.")
        }
    }
}
