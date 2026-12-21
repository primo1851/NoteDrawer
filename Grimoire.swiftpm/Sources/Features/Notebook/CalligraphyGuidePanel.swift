import SwiftUI
import UIKit

extension CalligraphyRuling {
    func paths(in size: CGSize) -> (baseline: CGPath, light: CGPath) {
        let baseline = CGMutablePath(), light = CGMutablePath()
        for segment in segments(width: Double(size.width), height: Double(size.height)) {
            let path = segment.kind == .baseline ? baseline : light
            path.move(to: CGPoint(x: segment.x0, y: segment.y0))
            path.addLine(to: CGPoint(x: segment.x1, y: segment.y1))
        }
        return (baseline, light)
    }
}

struct CalligraphyGuidePanel: View {
    @State var draft: CalligraphyRuling
    /// The width of the flat nib in use, in points, when a Parallel pen is chosen.
    var penNib: Double? = nil
    let save: (CalligraphyRuling) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Canvas { context, size in
                        let scale = min(1, size.height / (2 * draft.margin + draft.linePitch * 2))
                        context.scaleBy(x: scale, y: scale)
                        let lines = draft.paths(in: CGSize(width: size.width / scale, height: size.height / scale))
                        let ink = Color(red: 0.36, green: 0.23, blue: 0.41) // content color
                        context.stroke(Path(lines.light), with: .color(ink.opacity(draft.opacity * 0.55)), lineWidth: 0.75)
                        context.stroke(Path(lines.baseline), with: .color(ink.opacity(draft.opacity)), lineWidth: 1)
                    }.frame(height: 200).background(ReleaseAppearance.paper).accessibilityLabel("Ruling preview")
                    Toggle("Show on page", isOn: $draft.visible)
                }
                .listRowBackground(ReleaseAppearance.panel)
                ManuscriptSection("Letter proportions") {
                    Menu {
                        ForEach(PracticeHand.allCases, id: \.self) { hand in
                            Button(hand.rawValue) { draft = hand.applying(to: draft) }
                        }
                    } label: {
                        LabeledContent("Practice hand", value: practiceHandLabel)
                    }
                    .accessibilityHint("Sets letter proportions and slant. You can adjust each value below.")
                    Toggle("Follow the Parallel pen", isOn: Binding(get: { draft.followsPen != false }, set: { on in
                        draft.followsPen = on ? nil : false
                        if on, let penNib, let matched = draft.matching(penWidth: penNib) { draft = matched }
                    }))
                    .accessibilityHint("Sizes the guides in widths of the Parallel pen, and resizes them when you change its size.")
                    if let penNib {
                        let millimetres = (penNib / PenFeel.pointsPerMillimetre).formatted(.number.precision(.fractionLength(1)))
                        Text(draft.followsPen != false ? "Sized for the \(millimetres) mm pen in use." : "The pen in use is \(millimetres) mm.")
                            .manuscriptNote(.caption)
                    }
                    step("Nib width", $draft.nibWidth, 1...20, 0.5, "pt")
                    step("Letter height", $draft.xHeight, 2...10, 0.5, "nibs")
                    step("Ascender", $draft.ascender, 0...6, 0.5, "nibs")
                    step("Descender", $draft.descender, 0...6, 0.5, "nibs")
                    Toggle("Nib ladder", isOn: Binding(get: { draft.ladder == true },
                                                        set: { draft.ladder = $0 ? true : nil }))
                }
                ManuscriptSection("Page ruling") {
                    step("Line gap", $draft.gap, 1...10, 0.5, "nibs")
                    step("Slant", $draft.slant, -30...30, 1, "°")
                    step("Margin", $draft.margin, 0...72, 2, "pt")
                    VStack(alignment: .leading) {
                        LabeledContent("Guide opacity", value: draft.opacity.formatted(.percent))
                        Slider(value: $draft.opacity, in: 0.1...0.8).accessibilityLabel("Guide opacity")
                    }
                }
            }.manuscriptList().navigationTitle("Calligraphy guides")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) { Button("Apply") { save(draft); dismiss() } }
                }
        }
    }

    private var practiceHandLabel: String {
        PracticeHand.allCases.first { $0.applying(to: draft) == draft }?.rawValue ?? "Custom"
    }

    private func step(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ amount: Double, _ unit: String) -> some View {
        Stepper(value: value, in: range, step: amount) {
            HStack {
                Text(title)
                Spacer()
                Text(value.wrappedValue.formatted() + " " + unit).foregroundStyle(ReleaseAppearance.inkMuted)
            }
        }
    }
}
