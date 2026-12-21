import SwiftUI

// Shared controls of the illuminated-manuscript look (KAN-131), in tokens only: the toolbar's
// tool label, panel titles, the outlined button, the swatch ring and the panel surface.

/// Shared by toolbar buttons and menu labels. The outline also distinguishes selection by shape.
struct ReleaseToolLabel: View {
    let symbol: String
    var title: String? = nil
    var selected = false
    var emphasized = false
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        HStack(spacing: ReleaseAppearance.Spacing.small) {
            Image(systemName: symbol)
                .font(.grimoireSymbol(size: ReleaseAppearance.iconSize))
            if let title, !textSize.isAccessibilitySize {
                Text(title).manuscriptText(.subheadline).fontWeight(.semibold).fixedSize()
            }
        }
        .padding(.horizontal, title != nil && !textSize.isAccessibilitySize ? ReleaseAppearance.Spacing.control : 0)
        .frame(minWidth: ReleaseAppearance.touchTarget, minHeight: ReleaseAppearance.touchTarget)
        .foregroundStyle(selected || emphasized ? ReleaseAppearance.accent : ReleaseAppearance.ink)
        .background {
            if selected || emphasized {
                RoundedRectangle(cornerRadius: ReleaseAppearance.controlRadius)
                    .fill(ReleaseAppearance.selection)
            }
        }
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: ReleaseAppearance.controlRadius)
                    .strokeBorder(ReleaseAppearance.accent, lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
    }
}

/// A panel's title: the name in the display face, its symbol in gilt.
struct ReleasePanelTitle: View {
    let title: String
    let symbol: String

    var body: some View {
        Label {
            Text(title).manuscriptText(.title2).foregroundStyle(ReleaseAppearance.ink)
        } icon: {
            Image(systemName: symbol).foregroundStyle(ReleaseAppearance.gilt)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A label with its symbol in gilt, for the moon and the sabbats.
struct GiltIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: ReleaseAppearance.Spacing.small) {
            configuration.icon.foregroundStyle(ReleaseAppearance.gilt)
            configuration.title
        }
    }
}

/// An empty list or a search that found nothing: the system's layout in the manuscript lettering.
struct ManuscriptEmptyState<Actions: View>: View {
    let title: String
    let symbol: String
    var note: String?
    let actions: Actions

    init(_ title: String, symbol: String, note: String? = nil, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.symbol = symbol
        self.note = note
        self.actions = actions()
    }

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(title).manuscriptText(.title2).foregroundStyle(ReleaseAppearance.ink)
            } icon: {
                Image(systemName: symbol).foregroundStyle(ReleaseAppearance.gilt)
            }
        } description: {
            if let note { Text(note).manuscriptNote(.callout) }
        } actions: {
            actions.manuscriptText(.callout)
        }
    }
}

extension ManuscriptEmptyState where Actions == EmptyView {
    init(_ title: String, symbol: String, note: String? = nil) {
        self.init(title, symbol: symbol, note: note) { EmptyView() }
    }
}

/// A titled section of a `manuscriptList()`: a rubric heading, vellum rows and, when given, a note.
struct ManuscriptSection<Content: View>: View {
    let title: String
    var footer: String?
    let content: Content

    init(_ title: String, footer: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        Section {
            content
        } header: {
            Text(title).rubricHeading()
        } footer: {
            if let footer { Text(footer).manuscriptNote() }
        }
        .listRowBackground(ReleaseAppearance.panel)
    }
}

/// The outlined button for a screen's other actions, beside `grimoirePrimaryButton()`.
struct GrimoireSecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .manuscriptText(.headline)
            .foregroundStyle(ReleaseAppearance.accent)
            .padding(.horizontal, ReleaseAppearance.Spacing.inset)
            .frame(minHeight: ReleaseAppearance.touchTarget)
            .background(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).fill(ReleaseAppearance.panel))
            .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)
                .strokeBorder(ReleaseAppearance.controlBorder, lineWidth: 1))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .contentShape(Rectangle())
    }
}

/// The ring every color swatch wears: a hairline always, and when selected an accent ring with a
/// check mark, so selection never rests on color alone. The swatch's own fill is content.
struct GrimoireSwatchRing: View {
    let selected: Bool

    var body: some View {
        ZStack {
            Circle().strokeBorder(ReleaseAppearance.border, lineWidth: 1)
            if selected {
                Circle().strokeBorder(ReleaseAppearance.accent, lineWidth: 2)
                Image(systemName: "checkmark")
                    .font(.grimoireSymbol(size: 11, weight: .bold))
                    .foregroundStyle(ReleaseAppearance.onPrimary)
                    .padding(ReleaseAppearance.Spacing.small)
                    .background(Circle().fill(ReleaseAppearance.accent))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// A list or form in the manuscript look (KAN-144): its lettering, ink, sheet surface and tint.
    /// Give its sections `.listRowBackground(ReleaseAppearance.panel)`.
    func manuscriptList() -> some View {
        manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
            .scrollContentBackground(.hidden).grimoireSheetSurface().tint(ReleaseAppearance.accent)
    }

    /// A section's heading, as in "Today's sky".
    func rubricHeading() -> some View {
        manuscriptText(.rubric).foregroundStyle(ReleaseAppearance.accent).textCase(nil)
    }

    /// Muted supporting text: section footers, hints and details.
    func manuscriptNote(_ style: ManuscriptTextStyle = .footnote) -> some View {
        manuscriptText(style).foregroundStyle(ReleaseAppearance.inkMuted)
    }

    func grimoireSecondaryButton() -> some View { buttonStyle(GrimoireSecondaryButtonStyle()) }

    /// A panel or popover body: the panel fill, a hairline and card corners.
    func grimoirePanelSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.card)
        return background(shape.fill(ReleaseAppearance.panel))
            .overlay(shape.strokeBorder(ReleaseAppearance.border, lineWidth: 1).allowsHitTesting(false))
    }
}
