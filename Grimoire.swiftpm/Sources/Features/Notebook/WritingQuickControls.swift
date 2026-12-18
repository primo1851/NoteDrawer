import SwiftUI

/// A sample uses the stored nib and the same outline renderer as saved vector ink.
struct WritingStrokePreview: View {
    let profile: VectorBrushProfile
    let ink: Color
    @AppStorage("grimoire.pressureGamma") private var pressureGamma = 1.0

    var body: some View {
        Canvas { context, size in
            let width = min(profile.size, 28)
            let samples = (0...64).map { index -> VectorInkSample in
                let t = Double(index) / 64
                let pressure = 0.15 + 0.8 * sin(t * .pi)
                return VectorInkSample(x: 24 + (size.width - 48) * t,
                                       y: size.height / 2 + 12 * sin(4 * .pi * t),
                                       radius: profile.radius(diameter: width, pressure: pressure, globalGamma: pressureGamma),
                                       pressure: pressure, time: t)
            }
            var sample = VectorInkStroke(samples: samples, rgba: [0, 0, 0, profile.opacity], curveFit: true)
            sample.brushProfile = profile
            context.fill(Path(sample.outline), with: .color(ink.opacity(profile.opacity)))
        }
        .frame(height: 76)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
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
        ScrollView {
            controls
        }
        .frame(minWidth: 260, idealWidth: 320, maxWidth: 340,
               minHeight: 280, idealHeight: profile.pen == .parallel ? 560 : 500,
               maxHeight: typeSize.isAccessibilitySize ? 620 : 560)
        .background(ReleaseAppearance.panel)
        .onDisappear(perform: commit)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Pen adjustments").font(.headline)
                    Text(profile.name).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: dismiss) {
                    Image(systemName: "xmark").frame(width: 44, height: 44)
                }.accessibilityLabel("Close pen adjustments")
            }
            WritingStrokePreview(profile: live, ink: ink)
            Text("Sample stroke").font(.caption).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Width")
                    Spacer()
                    Text(widthLabel).monospacedDigit()
                }
                Slider(value: $width, in: 0.5...max(120, profile.size),
                       onEditingChanged: { if !$0 { commit() } }) { Text("Pen width") }
                    .accessibilityValue(widthLabel)
                    .accessibilityIdentifier("pen.quick.width")
                if profile.pen == .parallel {
                    HStack {
                        ForEach([1.5, 2.4, 3.8], id: \.self) { millimetres in
                            Button {
                                width = millimetres * PenFeel.pointsPerMillimetre
                                commit()
                            } label: {
                                Text(millimetres.formatted(.number.precision(.fractionLength(1))) + " mm")
                                    .font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.bordered)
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
        .padding(16)
        .tint(ReleaseAppearance.accent)
    }

    private var widthLabel: String {
        let value = profile.pen == .parallel ? width / PenFeel.pointsPerMillimetre : width
        return value.formatted(.number.precision(.fractionLength(0...2))) + (profile.pen == .parallel ? " mm" : " pt")
    }
}
