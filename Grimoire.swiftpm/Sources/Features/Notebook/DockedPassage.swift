import SwiftUI

/// The passage can fold to its header so the writing line keeps the full canvas width.
struct DockedPassage<Actions: View>: View {
    let title: String
    let text: String
    @Binding var folded: Bool
    let tall: Bool
    let returnToBook: () -> Void
    @ViewBuilder let actions: () -> Actions
    @ScaledMetric(relativeTo: .body) private var shortHeight: CGFloat = 38
    @ScaledMetric(relativeTo: .body) private var tallHeight: CGFloat = 100

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                Text(title).font(.subheadline.weight(.semibold))
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                Button { folded.toggle() } label: {
                    Image(systemName: folded ? "chevron.down" : "chevron.up")
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel(folded ? "Expand reference" : "Collapse reference")
                Menu(content: actions) {
                    Image(systemName: "text.quote").frame(width: 44, height: 44)
                }.accessibilityLabel("Quote actions")
                Button(action: returnToBook) {
                    Image(systemName: "book").frame(width: 44, height: 44)
                }.accessibilityLabel("Return to passage")
            }
            .padding(.leading, 12).padding(.trailing, 4)
            if !folded {
                ScrollView {
                    Text(text).font(.system(.body, design: .serif))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12).padding(.bottom, 8)
                }
                .id(text)
                .frame(height: tall ? tallHeight : shortHeight)
            }
        }
        .foregroundStyle(Color.primary)
        .tint(ReleaseAppearance.accent)
        .background(ReleaseAppearance.panel)
        .accessibilityElement(children: .contain)
    }
}
