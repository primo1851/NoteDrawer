import SwiftUI

/// A sample uses the stored nib and the same outline renderer as saved vector ink.
struct WritingStrokePreview: View {
    let profile: VectorBrushProfile
    let ink: Color
    /// Light and dark within the stroke; 0 draws it flat.
    var shading: Double = 0
    @Environment(\.colorScheme) private var scheme
    @AppStorage("grimoire.pressureGamma") private var pressureGamma = 1.0

    var body: some View {
        Canvas { context, size in
            let width = min(profile.size, 28)
            var samples = (0...64).map { index -> VectorInkSample in
                let t = Double(index) / 64
                let pressure = 0.15 + 0.8 * sin(t * .pi)
                return VectorInkSample(x: 24 + (size.width - 48) * t,
                                       y: size.height / 2 + 12 * sin(4 * .pi * t),
                                       radius: profile.radius(diameter: width, pressure: pressure, globalGamma: pressureGamma),
                                       pressure: pressure, time: t)
            }
            // Quick across the middle and slow at the ends and turns, as a hand writes.
            for index in samples.indices {
                samples[index].flow = InkShading.flow(speed: 700 * pow(abs(cos(4 * .pi * samples[index].time)), 2) * sin(samples[index].time * .pi))
            }
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
            UIColor(ink).getRed(&red, green: &green, blue: &blue, alpha: nil)
            var sample = VectorInkStroke(samples: samples, rgba: [Double(red), Double(green), Double(blue), profile.opacity], curveFit: true)
            sample.brushProfile = profile
            sample.shade = StrokeShade(strength: shading, width: width)
            for tone in sample.tones(InkLook()) {
                context.fill(Path(tone.path), with: .color(Color(cgColor: tone.color))) // content color
            }
        }
        .frame(height: 76)
        .background(Color(uiColor: InkPreviewAppearance.paper(for: UIColor(ink), opacity: profile.opacity, // content color
                                                                 darkMode: scheme == .dark)),
                    in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.sheet))
        .accessibilityHidden(true)
    }
}

struct WritingQuickControls: View {
    let profile: VectorBrushProfile
    let ink: Color
    @Binding var width: Double
    @Binding var opacity: Double
    let commit: () -> Void
    let details: () -> Void
    let dismiss: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var live: VectorBrushProfile {
        WritingToolAdjustment.profile(profile, width: width, opacity: opacity)
    }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, ReleaseAppearance.Spacing.inset).padding(.vertical, ReleaseAppearance.Spacing.control)
            Divider()
            ScrollView { controls }
        }
        .frame(minWidth: 260, idealWidth: 320, maxWidth: 340,
               minHeight: 280, idealHeight: profile.pen == .parallel ? 560 : 500,
               maxHeight: typeSize.isAccessibilitySize ? 620 : 560)
        .background(ReleaseAppearance.panel)
        .onDisappear(perform: commit)
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("Pen adjustments").manuscriptText(.headline)
                Text(profile.name).manuscriptText(.subheadline).foregroundStyle(ReleaseAppearance.inkMuted)
            }
            Spacer()
            Button(action: dismiss) {
                Image(systemName: "xmark").frame(width: 44, height: 44)
            }.accessibilityLabel("Close pen adjustments")
        }
    }

    private var widthScale: PenWidthScale { PenWidthScale(current: max(profile.size, width)) }

    private var widthFraction: Binding<Double> {
        Binding(get: { widthScale.fraction(for: width) },
                set: { width = widthScale.width(at: $0) })
    }

    private func nudgeWidth(_ direction: Double) {
        let step = profile.pen == .parallel ? 0.1 * PenFeel.pointsPerMillimetre : 0.1
        width = widthScale.nudged(width, by: step * direction)
        commit()
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            WritingStrokePreview(profile: live, ink: ink)
            Text("Sample stroke").manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Width")
                    Spacer()
                    Text(widthLabel).monospacedDigit()
                }
                Slider(value: widthFraction, in: 0...1,
                       onEditingChanged: { if !$0 { commit() } }) { Text("Pen width") }
                    .accessibilityValue(widthLabel)
                    .accessibilityIdentifier("pen.quick.width")
                HStack {
                    Text(profile.pen == .parallel ? "Fine adjustment · 0.1 mm" : "Fine adjustment · 0.1 pt")
                        .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                    Spacer()
                    Button { nudgeWidth(-1) } label: { Image(systemName: "minus").frame(width: 44, height: 44) }
                        .accessibilityLabel("Decrease pen width")
                        .accessibilityValue(widthLabel)
                        .disabled(width <= widthScale.lower)
                    Button { nudgeWidth(1) } label: { Image(systemName: "plus").frame(width: 44, height: 44) }
                        .accessibilityLabel("Increase pen width")
                        .accessibilityValue(widthLabel)
                        .disabled(width >= widthScale.upper)
                }
                if profile.pen == .parallel {
                    let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout()) : AnyLayout(HStackLayout())
                    layout {
                        ForEach([1.5, 2.4, 3.8], id: \.self) { millimetres in
                            Button {
                                width = millimetres * PenFeel.pointsPerMillimetre
                                commit()
                            } label: {
                                HStack(spacing: 3) {
                                    Text(millimetres.formatted(.number.precision(.fractionLength(1))) + " mm")
                                    if abs(width / PenFeel.pointsPerMillimetre - millimetres) < 0.005 {
                                        Image(systemName: "checkmark").accessibilityHidden(true)
                                    }
                                }
                                .manuscriptText(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.bordered)
                            .accessibilityLabel(millimetres.formatted(.number.precision(.fractionLength(1))) + " mm")
                            .accessibilityAddTraits(abs(width / PenFeel.pointsPerMillimetre - millimetres) < 0.005 ? .isSelected : [])
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Opacity")
                    Spacer()
                    Text(opacity.formatted(.percent)).monospacedDigit()
                }
                Slider(value: $opacity, in: 0.01...1,
                       onEditingChanged: { if !$0 { commit() } }) { Text("Pen opacity") }
                    .accessibilityValue(opacity.formatted(.percent))
                    .accessibilityIdentifier("pen.quick.opacity")
            }
            Button(action: details) {
                Label("Nib and Pencil response", systemImage: "slider.horizontal.3")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }.buttonStyle(.bordered)
        }
        .padding(ReleaseAppearance.Spacing.inset)
        .tint(ReleaseAppearance.accent)
    }

    private var widthLabel: String {
        let value = profile.pen == .parallel ? width / PenFeel.pointsPerMillimetre : width
        return value.formatted(.number.precision(.fractionLength(0...2))) + (profile.pen == .parallel ? " mm" : " pt")
    }
}

/// Uses the active tool's normalized range, including imported brush limits.
/// A drag produces one layer edit on lift. Eraser and smudge keep separate drafts.
struct DrawingSizeControls: View {
    let title: String
    let size: Double
    @Binding var fraction: Double
    let commit: () -> Void
    let dismiss: () -> Void
    @State private var changed = false

    private var value: String {
        size.formatted(.number.precision(.fractionLength(0...2))) + " pt"
    }

    private func finishEditing() {
        guard changed else { return }
        changed = false
        commit()
    }

    var body: some View {
        VStack(spacing: ReleaseAppearance.Spacing.control) {
            HStack {
                Text(title).manuscriptText(.headline)
                Spacer()
                Button(action: dismiss) {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Close size controls")
                .keyboardShortcut(.cancelAction)
            }
            Text(value).monospacedDigit().manuscriptText(.subheadline)
            Slider(value: Binding(get: { fraction }, set: {
                fraction = $0
                changed = true
            }), in: 0...1, onEditingChanged: { if !$0 { finishEditing() } }) {
                Text(title)
            }
            .frame(minHeight: 44)
            .accessibilityValue(value)
            .accessibilityIdentifier("drawing.quick.size")
        }
        .padding(ReleaseAppearance.Spacing.inset)
        .frame(minWidth: 220, idealWidth: 290, maxWidth: 320)
        .background(ReleaseAppearance.panel)
        .tint(ReleaseAppearance.accent)
        .accessibilityAction(.escape, dismiss)
        .onDisappear(perform: finishEditing)
    }
}
