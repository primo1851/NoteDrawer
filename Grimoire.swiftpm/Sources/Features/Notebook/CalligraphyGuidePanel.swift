import SwiftUI
import UIKit

extension CalligraphyRuling {
    func paths(in size: CGSize) -> (baseline: CGPath, light: CGPath) {
        let baseline = CGMutablePath(), light = CGMutablePath()
        let right = Double(size.width) - margin, bottom = Double(size.height) - margin
        guard valid, right > margin, bottom > margin else { return (baseline, light) }
        func line(_ path: CGMutablePath, _ x: Double, _ y: Double, _ endX: Double, _ endY: Double) {
            path.move(to: CGPoint(x: x, y: y))
            path.addLine(to: CGPoint(x: endX, y: endY))
        }
        let height = (ascender + xHeight + descender) * nibWidth
        let offset = height * tan(slant * .pi / 180)
        for top in stride(from: margin, through: bottom - height, by: linePitch) {
            let base = top + (ascender + xHeight) * nibWidth
            line(baseline, margin, base, right, base)
            line(light, margin, top + ascender * nibWidth, right, top + ascender * nibWidth)
            if ascender > 0 { line(light, margin, top, right, top) }
            if descender > 0 { line(light, margin, top + height, right, top + height) }
            for x in stride(from: margin + max(0, -offset), through: right - max(0, offset), by: max(24, 8 * nibWidth)) {
                line(light, x, top + height, x + offset, top)
            }
        }
        return (baseline, light)
    }
}

struct CalligraphyGuidePanel: View {
    @State var draft: CalligraphyRuling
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
                        let ink = Color(red: 0.36, green: 0.23, blue: 0.41)
                        context.stroke(Path(lines.light), with: .color(ink.opacity(draft.opacity * 0.55)), lineWidth: 0.75)
                        context.stroke(Path(lines.baseline), with: .color(ink.opacity(draft.opacity)), lineWidth: 1)
                    }.frame(height: 200).background(ReleaseAppearance.paper).accessibilityLabel("Ruling preview")
                    Toggle("Show on page", isOn: $draft.visible)
                }
                Section("Letter proportions") {
                    Menu {
                        ForEach(PracticeHand.allCases, id: \.self) { hand in
                            Button(hand.rawValue) { draft = hand.applying(to: draft) }
                        }
                    } label: {
                        LabeledContent("Practice hand", value: practiceHandLabel)
                    }
                    .accessibilityHint("Sets letter proportions and slant. You can adjust each value below.")
                    step("Nib width", $draft.nibWidth, 1...12, 0.5, "pt")
                    step("Letter height", $draft.xHeight, 2...10, 0.5, "nibs")
                    step("Ascender", $draft.ascender, 0...6, 0.5, "nibs")
                    step("Descender", $draft.descender, 0...6, 0.5, "nibs")
                }
                Section("Page ruling") {
                    step("Line gap", $draft.gap, 1...10, 0.5, "nibs")
                    step("Slant", $draft.slant, -30...30, 1, "°")
                    step("Margin", $draft.margin, 0...72, 2, "pt")
                    VStack(alignment: .leading) {
                        LabeledContent("Guide opacity", value: draft.opacity.formatted(.percent))
                        Slider(value: $draft.opacity, in: 0.1...0.8).accessibilityLabel("Guide opacity")
                    }
                }
            }.navigationTitle("Calligraphy guides")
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
                Text(value.wrappedValue.formatted() + " " + unit).foregroundStyle(.secondary)
            }
        }
    }
}
