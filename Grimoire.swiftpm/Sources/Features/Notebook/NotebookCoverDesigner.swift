import SwiftUI

extension NotebookJacket.Shade {
    var color: Color {
        switch self {
        case .forest: return Color(red: 0.23, green: 0.39, blue: 0.32) // content color
        case .midnight: return Color(red: 0.19, green: 0.22, blue: 0.36) // content color
        case .parchment: return Color(red: 0.50, green: 0.39, blue: 0.27) // content color
        case .lavender: return Color(red: 0.49, green: 0.36, blue: 0.59) // content color
        case .lagoon: return Color(red: 0.04, green: 0.28, blue: 0.29) // content color
        case .oxblood: return Color(red: 0.45, green: 0.14, blue: 0.13) // content color
        }
    }
}

/// A decorative face. Its surrounding button or preview supplies the accessible name.
/// Draw in the space supplied by the caller, so title length never changes shelf geometry.
struct NotebookJacketView: View {
    let design: NotebookJacket
    let title: String

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let edge = min(width, proxy.size.height)
            let inset = edge * 0.10
            ZStack {
                design.shade.color
                LinearGradient(colors: [.white.opacity(0.12), .clear, .black.opacity(0.22)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                if edge >= 90 {
                    texture
                    RoundedRectangle(cornerRadius: design.material == .leather ? 9 : 2)
                        .strokeBorder(ReleaseAppearance.paper.opacity(0.40), lineWidth: 1)
                        .padding(inset)
                    VStack(spacing: edge * 0.07) {
                        Image(systemName: "leaf")
                            .font(.grimoireSymbol(size: min(edge * 0.18, 54), weight: .light))
                            .foregroundStyle(Color(red: 1, green: 0.85, blue: 0.54)) // content color
                        Text(title)
                            .manuscriptText(edge >= 200 ? .title2 : .headline)
                            .multilineTextAlignment(.center)
                            .lineLimit(3).minimumScaleFactor(0.7)
                            .foregroundStyle(ReleaseAppearance.paper)
                    }
                    .padding(inset * 1.35)
                } else {
                    Image(systemName: "book.closed").foregroundStyle(ReleaseAppearance.paper)
                }
                binding(edge: edge)
            }
            .frame(width: width, height: proxy.size.height)
            .clipped()
        }
        .accessibilityHidden(true)
    }

    // One batched path per cover. Limit detail on large previews and skip it on list icons.
    private var texture: some View {
        Canvas { context, size in
            var path = Path()
            let step = max(3, max(size.width, size.height) / 120)
            switch design.material {
            case .linen:
                for x in stride(from: CGFloat.zero, to: size.width, by: step) {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                }
                for y in stride(from: CGFloat.zero, to: size.height, by: step) {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                }
            case .leather:
                let rect = CGRect(origin: .zero, size: size).insetBy(dx: step * 1.6, dy: step * 1.6)
                path.addRoundedRect(in: rect, cornerSize: CGSize(width: 8, height: 8))
                context.stroke(path, with: .color(.white.opacity(0.48)),
                               style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                return
            case .kraft:
                for i in 0..<300 {
                    let x = CGFloat(i * 73 % 307) / 307 * size.width
                    let y = CGFloat(i * i * 17 % 311) / 311 * size.height
                    path.move(to: CGPoint(x: x, y: y))
                    path.addLine(to: CGPoint(x: x + step, y: y + 1))
                }
            }
            context.stroke(path, with: .color(.white.opacity(design.material == .kraft ? 0.22 : 0.10)), lineWidth: 0.6)
        }
    }

    @ViewBuilder private func binding(edge: CGFloat) -> some View {
        if design.binding == .sewn {
            LinearGradient(colors: [.black.opacity(0.32), .white.opacity(0.13), .black.opacity(0.18), .clear],
                           startPoint: .leading, endPoint: .trailing)
                .frame(width: edge * 0.09)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Canvas { context, size in
                let pitch = max(7, size.height / 15)
                for y in stride(from: pitch / 2, to: size.height, by: pitch) {
                    let rect = CGRect(x: 0, y: y, width: edge * 0.085, height: max(2, pitch * 0.22))
                    let ring = Path(roundedRect: rect, cornerRadius: rect.height / 2)
                    context.fill(ring, with: .linearGradient(Gradient(colors: [.black, .white, .black]),
                                                            startPoint: rect.origin, endPoint: CGPoint(x: 0, y: rect.maxY)))
                }
            }
        }
    }
}

struct NotebookCoverDesigner: View {
    let title: String
    let save: (NotebookJacket) -> Bool
    @State private var draft: NotebookJacket
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    init(title: String, initial: NotebookJacket, save: @escaping (NotebookJacket) -> Bool) {
        self.title = title
        self.save = save
        _draft = State(initialValue: initial)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                let wide = proxy.size.width >= 560 && !typeSize.isAccessibilitySize
                let layout = wide ? AnyLayout(HStackLayout(spacing: ReleaseAppearance.Spacing.section)) : AnyLayout(VStackLayout(spacing: ReleaseAppearance.Spacing.section))
                ScrollView {
                    layout {
                        NotebookJacketView(design: draft, title: title)
                            .aspectRatio(0.75, contentMode: .fit)
                            .frame(maxWidth: wide ? 232 : 150)
                            .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
                            .shadow(color: .black.opacity(0.18), radius: 8, y: 5)
                        options
                    }
                    .padding(ReleaseAppearance.Spacing.section)
                }
            }
            .manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink)
            .grimoireSheetSurface().tint(ReleaseAppearance.accent)
            .navigationTitle("Design cover")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if save(draft) { dismiss() } else { failed = true }
                    }
                }
            }
            .alert("Couldn’t save the cover", isPresented: $failed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The saved cover preferences could not be updated. Your existing covers are unchanged.")
            }
        }
    }

    private var options: some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
            Text(title).manuscriptText(.title2).fixedSize(horizontal: false, vertical: true)
            Text("Cover color · \(draft.shade.rawValue)").rubricHeading()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], alignment: .leading) {
                ForEach(NotebookJacket.Shade.allCases, id: \.self) { shade in
                    Button { draft.shade = shade } label: {
                        Circle().fill(shade.color).frame(width: 36, height: 36)
                            .overlay {
                                if draft.shade == shade {
                                    Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(.white)
                                }
                            }
                            .frame(width: ReleaseAppearance.touchTarget, height: ReleaseAppearance.touchTarget).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(shade.rawValue)
                    .accessibilityAddTraits(draft.shade == shade ? .isSelected : [])
                }
            }
            Divider().overlay(ReleaseAppearance.border)
            choices("Material", values: NotebookJacket.Material.allCases, selection: $draft.material)
            Divider().overlay(ReleaseAppearance.border)
            choices("Binding", values: NotebookJacket.Binding.allCases, selection: $draft.binding)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func choices<T: RawRepresentable & Hashable>(_ label: String, values: [T],
                                                          selection: Binding<T>) -> some View where T.RawValue == String {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).rubricHeading().accessibilityAddTraits(.isHeader)
            ForEach(values, id: \.self) { value in
                Button { selection.wrappedValue = value } label: {
                    HStack {
                        Text(value.rawValue).manuscriptText(.body)
                        Spacer()
                        if selection.wrappedValue == value { Image(systemName: "checkmark") }
                    }
                    .frame(minHeight: ReleaseAppearance.touchTarget).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection.wrappedValue == value ? .isSelected : [])
            }
        }
    }
}
