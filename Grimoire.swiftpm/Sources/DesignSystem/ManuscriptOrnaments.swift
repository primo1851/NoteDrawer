import SwiftUI

// Ornaments of the Illuminated manuscript look (KAN-128). Decoration only: each is hidden from
// VoiceOver, and none uses textures, gradients or deep shadows.

/// Two hairlines with a gilt star at the center; divides a screen's header from its content.
struct ManuscriptDoubleRule: View {
    var body: some View {
        HStack(spacing: ReleaseAppearance.Spacing.control) {
            lines
            Text("\u{2726}").manuscriptText(.footnote).foregroundStyle(ReleaseAppearance.gilt)
            lines
        }
        .accessibilityHidden(true)
    }

    private var lines: some View {
        VStack(spacing: 2) {
            Rectangle().fill(ReleaseAppearance.border).frame(height: 1)
            Rectangle().fill(ReleaseAppearance.border).frame(height: 1)
        }
    }
}

/// A `panel` card with a hairline frame; `framed` adds a second hairline 5 points inside, for the
/// Grimoire home and calendar. Plain cards everywhere else, including reader and work notebooks.
struct ManuscriptCard: ViewModifier {
    var framed: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card)
        return content
            .padding(ReleaseAppearance.Spacing.inset + (framed ? 5 : 0))
            .background(shape.fill(ReleaseAppearance.panel))
            .overlay {
                ZStack {
                    shape.strokeBorder(ReleaseAppearance.border, lineWidth: 1)
                    if framed {
                        shape.strokeBorder(ReleaseAppearance.border, lineWidth: 1).padding(5)
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
    }
}

extension View {
    func manuscriptCard(framed: Bool = false) -> some View { modifier(ManuscriptCard(framed: framed)) }
}

/// A display heading whose first letter is a rubric drop capital. At accessibility text sizes the
/// heading is set plain. VoiceOver reads the whole heading once.
struct ManuscriptDropCapHeading: View {
    let text: String
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .largeTitle) private var displaySize = ManuscriptType.spec(.display).size

    init(_ text: String) { self.text = text }

    var body: some View {
        heading
            .foregroundStyle(ReleaseAppearance.ink)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var heading: some View {
        if let first = text.first, ManuscriptType.showsDropCap(accessibilitySize: textSize.isAccessibilitySize) {
            let face = ManuscriptFace.fellRoman.rawValue
            let capital = UIFont(name: face, size: 12) != nil
                ? Font.custom(face, fixedSize: displaySize * ManuscriptType.dropCapScale)
                : Font.system(size: displaySize * ManuscriptType.dropCapScale, design: .serif)
            (Text(String(first)).font(capital).foregroundColor(ReleaseAppearance.accent)
                + Text(text.dropFirst()).font(.manuscript(.display)))
        } else {
            Text(text).font(.manuscript(.display))
        }
    }
}

/// The 3-point rubric bar at the leading edge of the selected navigation row. Pair it with the
/// `selection` fill and semibold text, so selection never depends on color alone.
struct ManuscriptSelectionMark: View {
    var body: some View {
        Rectangle().fill(ReleaseAppearance.accent).frame(width: 3)
            .accessibilityHidden(true)
    }
}

#Preview("Ornaments, light") { ManuscriptOrnamentsPreview().preferredColorScheme(.light) }
#Preview("Ornaments, dark") { ManuscriptOrnamentsPreview().preferredColorScheme(.dark) }
#Preview("Ornaments, largest text") { ManuscriptOrnamentsPreview().dynamicTypeSize(.accessibility3) }

private struct ManuscriptOrnamentsPreview: View {
    var body: some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.section) {
            ManuscriptDropCapHeading("Monday, the 21st of December")
            ManuscriptDoubleRule()
            HStack(spacing: ReleaseAppearance.Spacing.section) {
                Text("Today's sky").manuscriptText(.rubric).foregroundStyle(ReleaseAppearance.accent)
                    .frame(maxWidth: .infinity, alignment: .leading).manuscriptCard(framed: true)
                Text("Continue").manuscriptText(.rubric).foregroundStyle(ReleaseAppearance.accent)
                    .frame(maxWidth: .infinity, alignment: .leading).manuscriptCard()
            }
            HStack(spacing: ReleaseAppearance.Spacing.control) {
                ManuscriptSelectionMark().frame(height: 44)
                Text("Home").manuscriptText(.headline).foregroundStyle(ReleaseAppearance.ink)
            }
            .background(ReleaseAppearance.selection)
        }
        .padding(ReleaseAppearance.Spacing.margin)
        .background(ReleaseAppearance.shelf)
    }
}
