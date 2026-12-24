import SwiftUI
import UIKit
import PencilKit

struct WritingPresetRow: View {
    let preset: WritingPreset
    let selected: Bool

    var body: some View {
        HStack(spacing: ReleaseAppearance.Spacing.control) {
            swatch.frame(width: 68, height: 40).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                Text(preset.name).manuscriptText(.subheadline).fontWeight(selected ? .semibold : .regular)
                Text("\(preset.width.formatted(.number.precision(.fractionLength(0...1)))) pt")
                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: ReleaseAppearance.Spacing.small)
            if selected {
                Image(systemName: "checkmark").foregroundStyle(ReleaseAppearance.accent).accessibilityHidden(true)
            }
        }
        .padding(ReleaseAppearance.Spacing.control)
        .frame(minHeight: ReleaseAppearance.touchTarget)
        .background(selected ? ReleaseAppearance.selection : ReleaseAppearance.panel,
                    in: RoundedRectangle(cornerRadius: ReleaseAppearance.controlRadius))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var swatch: some View {
        if let id = preset.brushID {
            BrushSwatch(source: .saved(id), width: preset.width, opacity: preset.opacity,
                        color: SIMD4(Float(preset.color[0]), Float(preset.color[1]), Float(preset.color[2]), 1),
                        placeholder: Image(systemName: "paintbrush.pointed").foregroundStyle(ReleaseAppearance.inkMuted))
        } else {
            WritingPenSwatch(preset: preset)
                .background(ReleaseAppearance.paper, in: RoundedRectangle(cornerRadius: ReleaseAppearance.controlRadius))
                .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.controlRadius))
        }
    }
}

private struct WritingPenSwatch: View {
    let preset: WritingPreset
    @Environment(\.displayScale) private var displayScale

    private let bounds = CGRect(x: 0, y: 0, width: 68, height: 40)

    private var samples: [VectorInkSample] {
        let profile = preset.penProfile ?? VectorBrushProfile(
            name: preset.name, size: preset.width, opacity: preset.opacity, pressureGamma: 1,
            response: 1, pressureEnabled: true, curve: nil
        )
        return (0...20).map { index in
            let progress = Double(index) / 20
            let wave = sin(progress * .pi)
            let pressure = 0.2 + 0.7 * wave
            return VectorInkSample(x: 9 + 50 * progress, y: 23 - 7 * sin(progress * 2 * .pi),
                                   radius: profile.radius(diameter: min(preset.width, 14), pressure: pressure, globalGamma: 1),
                                   pressure: pressure, altitude: .pi / 2, azimuth: 0, time: progress)
        }
    }

    var body: some View {
        if preset.pencilKit == true {
            Image(uiImage: pencilDrawing.image(from: bounds, scale: displayScale))
                .resizable().scaledToFit()
        } else {
            let stroke = VectorInkStroke(samples: samples, rgba: preset.color + [preset.opacity], curveFit: true)
            Canvas { context, _ in
                context.fill(Path(stroke.outline), with: .color(Color(cgColor: stroke.ink))) // content color
            }
        }
    }

    private var pencilDrawing: PKDrawing {
        let points = samples.map { sample in
            let size = min(preset.width, 14)
            return PKStrokePoint(location: CGPoint(x: sample.x, y: sample.y), timeOffset: sample.time,
                                 size: CGSize(width: size, height: size), opacity: 1,
                                 force: sample.pressure, azimuth: 0, altitude: .pi / 2)
        }
        let color = UIColor(red: preset.color[0], green: preset.color[1], blue: preset.color[2], alpha: preset.opacity)
        let path = PKStrokePath(controlPoints: points, creationDate: Date(timeIntervalSinceReferenceDate: 0))
        return PKDrawing(strokes: [PKStroke(ink: PKInk(.pen, color: color), path: path)])
    }
}

struct WritingNibPicker: View {
    let presets: [WritingPreset]
    let selectedID: UUID?
    let select: (WritingPreset) -> Void
    let usePen: (Double?) -> Void
    let manage: () -> Void
    let dismiss: () -> Void
    var recent: [NativeBrush] = []
    var selectRecent: (NativeBrush) -> Void = { _ in }
    /// The plain pen's width when the pen (no preset or brush) is in use; nil otherwise.
    var penWidth: Double? = nil
    var inkColor: Color = Color(red: 0.12, green: 0.09, blue: 0.18) // content color
    var penOpacity: Double = 1
    var openLibrary: ((WorkspaceToolMode) -> Void)? = nil
    /// The real pen in use and its width, if one is.
    var activePen: PenKind? = nil
    var usePenKind: (PenKind, Double) -> Void = { _, _ in }
    @Binding var settings: ParallelSettings
    var parallelChanged: () -> Void = {}
    var openGuides: (() -> Void)? = nil
    @State private var testReset = 0
    @AppStorage("grimoire.ink.corners") private var keepCorners = false
    @AppStorage("grimoire.ink.steadiness") private var steadiness = 0.6
    @AppStorage("grimoire.parallel.continuous") private var continuousNib = false

    @AppStorage("grimoire.ink.profile") private var responseProfile = WritingResponseProfile.everyday
    @AppStorage("grimoire.ink.profiles") private var savedResponses = Data()
    @AppStorage("grimoire.pressureGamma") private var pressureGamma = 1.0

    @AppStorage("grimoire.ink.speedGain") private var speedGain = 1.0

    @AppStorage("grimoire.ink.natural") private var natural = false
    @AppStorage(InkLook.switchKey) private var living = true
    @State private var calibrating = false
    /// Redraws the pen's curve after it is saved; curves live in UserDefaults per pen.
    @State private var curveRevision = 0

    private func curveBinding(_ pen: PenKind) -> Binding<[BrushPressurePoint]?> {
        Binding(get: { _ = curveRevision; return PenPressure.curve(for: pen) },
                set: { PenPressure.save($0, for: pen); curveRevision += 1; testReset += 1 })
    }

    /// Nil when a brush or a pinned preset is in use, which has its own look.
    private var shadingPen: ShadingPen? {
        if let activePen {
            guard InkShading.applies(to: activePen) else { return nil }
            return ShadingPen(pen: activePen, name: activePen.name)
        }
        guard penWidth != nil else { return nil }
        return ShadingPen(pen: nil, name: "Pen")
    }
    private struct ShadingPen {
        var pen: PenKind?
        var name: String
    }
    private var shading: Double {
        _ = curveRevision
        return shadingPen.map { InkShading.strength(for: $0.pen) } ?? 0
    }
    private var shadingBinding: Binding<Double> {
        Binding(get: { InkShading.choices.min { abs($0.value - shading) < abs($1.value - shading) }?.value ?? 0 },
                set: { value in
                    guard let pen = shadingPen else { return }
                    InkShading.save(value, for: pen.pen)
                    curveRevision += 1
                    testReset += 1
                })
    }

    /// How strongly the pen in use goes from light to dark (KAN-147).
    @ViewBuilder private var shadingControl: some View {
        if let pen = shadingPen {
            VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
                Text("Light and dark · " + pen.name).manuscriptText(.subheadline).fontWeight(.semibold)
                    .accessibilityHidden(true)
                Picker("Light and dark in a stroke, " + pen.name, selection: shadingBinding) {
                    ForEach(InkShading.choices, id: \.value) { choice in Text(choice.name).tag(choice.value) }
                }
                .pickerStyle(.segmented)
                Text(living ? "Lighter where the pen is quick, darker where it slows. Ink already on the page doesn't change."
                            : "Living ink is off in Settings, so strokes look flat for now.")
                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var currentProfile: VectorBrushProfile {
        if let activePen {
            return PenFeel.profile(activePen, width: penWidth ?? 3, opacity: penOpacity, angle: settings.angle,
                followsRoll: settings.followsRoll, relativeRoll: settings.relative, streaky: settings.streaky,
                followsAzimuth: settings.direction)
        }
        return VectorBrushProfile(name: "Pen", size: penWidth ?? 3, opacity: penOpacity,
                                  pressureGamma: 1, response: 1, pressureEnabled: true)
    }

    @ViewBuilder private var selectedPenPreview: some View {
        if activePen != nil || penWidth != nil {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(currentProfile.name).manuscriptText(.subheadline).fontWeight(.semibold)
                    Spacer()
                    let parallel = activePen == .parallel
                    let value = parallel ? currentProfile.size / PenFeel.pointsPerMillimetre : currentProfile.size
                    Text(value.formatted(.number.precision(.fractionLength(0...2))) + (parallel ? " mm" : " pt"))
                        .manuscriptText(.caption).monospacedDigit().foregroundStyle(ReleaseAppearance.inkMuted)
                }
                WritingStrokePreview(profile: currentProfile, ink: inkColor, shading: living ? shading : 0)
            }
            .padding(.horizontal, ReleaseAppearance.Spacing.panel)
            .padding(.vertical, ReleaseAppearance.Spacing.control)
            Divider()
        }
    }

    private var responseControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Pencil response", selection: Binding(
                get: { responseProfile },
                set: { next in
                    guard next != responseProfile else { return }
                    let current = WritingResponseProfile.Response(steadiness: steadiness, pressure: pressureGamma, corners: keepCorners, speedGain: speedGain, natural: natural)
                    let saved = responseProfile.saving(current, in: savedResponses)
                    let value = next.response(in: saved, fallback: current)
                    savedResponses = saved
                    steadiness = value.steadiness
                    pressureGamma = value.pressure
                    keepCorners = value.corners
                    speedGain = value.speedGain
                    natural = value.natural ?? false
                    responseProfile = next
                    testReset += 1
                })) {
                ForEach(WritingResponseProfile.allCases, id: \.self) { profile in
                    Text(profile.rawValue).tag(profile)
                }
            }.pickerStyle(.segmented)
            Text("Applies to every pen.")
                .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            Toggle("Natural strokes", isOn: $natural)
            if natural {
                Text(activePen == .parallel
                     ? "Turn on Preserve corners to follow small turns. The flat edge stays square."
                     : "Slow, firm strokes lay down more ink with fountain and dip pens. Quick lifts taper on fountain, dip, sketch and inking pens.")
                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
            LabeledContent("Steadiness") {
                Slider(value: $steadiness, in: 0...1, step: 0.05) { Text("Steadiness") }
                    .accessibilityValue(steadiness.formatted(.percent))
            }
            LabeledContent("Speed response") {
                Slider(value: $speedGain, in: 0.5...1.5, step: 0.05) { Text("Speed response") }
                    .accessibilityValue(speedGain.formatted(.percent))
            }
            Text("Higher values reduce smoothing during fast strokes.")
                .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            Toggle("Preserve corners", isOn: $keepCorners)
            Picker("Pressure", selection: $pressureGamma) {
                ForEach(PressureCalibration.choices, id: \.gamma) { choice in
                    Text(choice.name).tag(choice.gamma)
                }
                if !PressureCalibration.choices.contains(where: { $0.gamma == pressureGamma }) {
                    Text("My hand").tag(pressureGamma)
                }
            }
            .disabled(activePen == .parallel)
            if activePen != .parallel {
                Button("Find my pressure", systemImage: "pencil.and.scribble") { calibrating = true }
                    .frame(minHeight: 44)
                    .sheet(isPresented: $calibrating) {
                        NavigationStack {
                            ScrollView {
                                PressureCalibrationView(current: pressureGamma) { value in
                                    pressureGamma = value
                                    testReset += 1
                                    calibrating = false
                                }
                            }
                            .navigationTitle("Calibrate · " + responseProfile.rawValue)
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button("Cancel") { calibrating = false }
                                }
                            }
                        }
                    }
                if let pen = activePen {
                    DisclosureGroup("Pressure curve · " + pen.name) {
                        PressureCurveEditor(points: curveBinding(pen), title: "Pressure curve for " + pen.name)
                        Text("Bends this pen's response on top of Pressure above. Each pen keeps its own.")
                            .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                    }
                }
                Toggle("Smooth pressure by distance", isOn: Binding(
                    get: { _ = curveRevision; return PenPressure.smoothsByDistance(natural: natural) },
                    set: { UserDefaults.standard.set($0, forKey: PenPressure.byDistanceKey); curveRevision += 1; testReset += 1 }))
                Text("Calms pressure jitter while the nib creeps; a swell shows as soon as it moves. On with Natural strokes unless you change it.")
                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                let kind = activePen ?? .fountain
                let profile = currentProfile
                HStack {
                    Text("Practice · " + kind.name)
                    Spacer()
                    Button("Clear") { testReset += 1 }.frame(minHeight: 44)
                }
                VectorBrushTestSurface(profile: profile, reset: testReset, inkColor: UIColor(inkColor))
                    .frame(height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.sheet))
                    .accessibilityLabel("Practice Pencil response")
            } else {
                Text("The Parallel pen keeps a constant width as pressure changes.")
                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
        }
        .manuscriptText(.subheadline)
    }

    static let nibs: [(name: String, width: Double)] = [("Fine", 1.5), ("Medium", 3), ("Broad", 6)]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Pen and brushes").manuscriptText(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                if !presets.isEmpty {
                    Menu {
                        ForEach(presets) { preset in
                            Button { select(preset) } label: {
                                if preset.id == selectedID {
                                    Label(preset.name, systemImage: "checkmark")
                                } else {
                                    Text(preset.name)
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "pin.fill").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Pinned presets")
                }
                Button(action: dismiss) { ReleaseToolLabel(symbol: "xmark") }
                    .buttonStyle(.plain).accessibilityLabel("Close pen and brushes")
            }
            .padding(.leading, ReleaseAppearance.Spacing.panel)
            .padding(.trailing, ReleaseAppearance.Spacing.small)
            Divider()
            selectedPenPreview
            ScrollView {
                VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.control) {
                    DisclosureGroup("Pencil response · " + responseProfile.rawValue) {
                        responseControls.padding(.top, ReleaseAppearance.Spacing.small)
                    }
                    if activePen == .parallel { parallelSection }
                    shadingControl
                    sectionTitle("Pen")
                    HStack(spacing: ReleaseAppearance.Spacing.control) {
                        ForEach(Self.nibs, id: \.name) { nib in nibChip(nib.name, width: nib.width) }
                    }
                    sectionTitle("Real pens")
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: ReleaseAppearance.Spacing.control)],
                              spacing: ReleaseAppearance.Spacing.control) {
                        ForEach(Self.realPens, id: \.kind) { pen in realPenChip(pen.kind, width: pen.width) }
                    }
                    if activePen != .parallel { parallelSection }
                    if !recent.isEmpty {
                        sectionTitle("Recent writing brushes")
                        ForEach(recent) { brush in
                            Button { selectRecent(brush) } label: {
                                HStack(spacing: 12) {
                                    BrushSwatch(source: .native(brush), width: min(brush.settings.size, 18),
                                                opacity: brush.settings.opacity,
                                                color: SIMD4<Float>(0.23, 0.14, 0.25, 1),
                                                placeholder: Image(systemName: "paintbrush.pointed"))
                                        .frame(width: 78, height: 34)
                                        .accessibilityHidden(true)
                                    Text(brush.name).manuscriptText(.subheadline).multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }
                                .frame(minHeight: ReleaseAppearance.touchTarget)
                                .padding(.horizontal, ReleaseAppearance.Spacing.control)
                                .background(ReleaseAppearance.tile, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }
                .padding(ReleaseAppearance.Spacing.panel)
            }
            .scrollBounceBehavior(.basedOnSize)
            Divider()
            HStack(spacing: 0) {
                if let openLibrary {
                    Menu {
                        Button("Writing brushes", systemImage: "pencil.and.scribble") { openLibrary(.write) }
                        Button("Painting brushes", systemImage: "paintbrush") { openLibrary(.draw) }
                    } label: {
                        Label("Brush Library", systemImage: "books.vertical")
                            .frame(minHeight: ReleaseAppearance.touchTarget)
                    }
                    Spacer(minLength: ReleaseAppearance.Spacing.control)
                }
                Button(action: manage) {
                    Label("Manage presets", systemImage: "pin")
                        .frame(minHeight: ReleaseAppearance.touchTarget)
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
                if openLibrary == nil { Spacer(minLength: 0) }
            }
            .manuscriptText(.subheadline)
            .foregroundStyle(ReleaseAppearance.accent)
            .padding(.horizontal, ReleaseAppearance.Spacing.panel)
        }
        .frame(idealWidth: 340, maxWidth: 380, idealHeight: 520, maxHeight: 620)
        .background(ReleaseAppearance.panel)
        .presentationBackground(ReleaseAppearance.panel)
    }

    static let realPens: [(kind: PenKind, width: Double)] = [(.pencil, 2.2), (.ballpoint, 1.3), (.fineliner, 1.4), (.sketch, 2.4),
                                                             (.inker, 3), (.fountain, 2.6), (.dip, 3.6)]

    private func chipBackground(_ selected: Bool) -> some View {
        RoundedRectangle(cornerRadius: ReleaseAppearance.controlRadius)
            .fill(selected ? ReleaseAppearance.selection : ReleaseAppearance.tile)
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: ReleaseAppearance.controlRadius)
                        .strokeBorder(ReleaseAppearance.accent, lineWidth: 1)
                }
            }
    }

    /// A pen shows a short swelling stroke in its own manner.
    private func realPenChip(_ kind: PenKind, width: Double) -> some View {
        let selected = activePen == kind
        return Button { usePenKind(kind, width) } label: {
            VStack(spacing: 6) {
                PenStrokeSample(kind: kind, width: width, angle: settings.angle)
                    .fill(inkColor)
                    .frame(width: 52, height: 18)
                Text(kind.name).manuscriptText(.caption).fontWeight(selected ? .semibold : .regular)
                    .lineLimit(2).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(chipBackground(selected))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(kind.name)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func parallelChip(_ millimetres: Double) -> some View {
        let width = millimetres * PenFeel.pointsPerMillimetre
        let selected = activePen == .parallel && (penWidth.map { abs($0 - width) < 0.05 } ?? false)
        let label = millimetres.formatted(.number.precision(.fractionLength(1)))
        return Button { usePenKind(.parallel, width) } label: {
            VStack(spacing: 6) {
                PenStrokeSample(kind: .parallel, width: min(width, 14), angle: settings.angle)
                    .fill(inkColor)
                    .frame(width: 44, height: 22)
                Text(label).manuscriptText(.caption).monospacedDigit().fontWeight(selected ? .semibold : .regular)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(chipBackground(selected))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Parallel pen \(label) millimetres")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder private var parallelSection: some View {
        HStack {
            sectionTitle("Parallel pen")
            Spacer()
            if let openGuides {
                Button(action: openGuides) {
                    Label("Guides", systemImage: "ruler").manuscriptText(.subheadline)
                        .frame(minHeight: 44)
                }
                .accessibilityLabel("Calligraphy guides")
            }
        }
        HStack(spacing: ReleaseAppearance.Spacing.small) {
            ForEach(PenFeel.parallelSizes, id: \.self) { size in parallelChip(size) }
        }
        parallelSettings
    }

    private var parallelTest: some View {
        let fallback = 2.4 * PenFeel.pointsPerMillimetre
        let width = activePen == .parallel ? (penWidth ?? fallback) : fallback
        let profile = PenFeel.profile(.parallel, width: width, opacity: penOpacity, angle: settings.angle,
                                      followsRoll: settings.followsRoll, relativeRoll: settings.relative,
                                      streaky: settings.streaky, followsAzimuth: settings.direction)
        return VStack(spacing: 4) {
            HStack {
                Text("Try the nib · \((width / PenFeel.pointsPerMillimetre).formatted(.number.precision(.fractionLength(1)))) mm")
                    .manuscriptText(.subheadline)
                Spacer()
                Button("Clear") { testReset += 1 }.frame(minHeight: 44)
            }
            VectorBrushTestSurface(profile: profile, reset: testReset, inkColor: UIColor(inkColor))
                .frame(height: 128)
                .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.sheet))
                .accessibilityLabel("Parallel pen practice area")
            Text("Practice strokes disappear when you close the pen menu.")
                .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
        }
    }

    private var parallelSettings: some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.small) {
            HStack {
                Text("Nib angle").manuscriptText(.subheadline)
                Spacer(minLength: 8)
                Picker("Nib angle", selection: $settings.angle) {
                    Text("30°").tag(30.0)
                    Text("40°").tag(40.0)
                    Text("45°").tag(45.0)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 170)
                .disabled(settings.direction)
            }
            Picker("Nib rotation", selection: Binding<Int>(
                get: { settings.direction ? 3 : settings.followsRoll ? (settings.relative ? 1 : 2) : 0 },
                set: { settings.direction = $0 == 3; settings.relative = $0 == 1; settings.followsRoll = $0 == 1 || $0 == 2 }
            )) {
                Text("Fixed").tag(0)
                Text("Relative").tag(1)
                Text("Follow").tag(2)
                Text("Tilt").tag(3)
            }
            .pickerStyle(.segmented)
            Text(settings.direction ? "The nib turns with the way Apple Pencil leans, as a pen held in the hand does. Any Apple Pencil." :
                 !settings.followsRoll ? "The nib holds its angle. Try 40° for blackletter." :
                 settings.relative ? "Start at the chosen angle on every stroke. Twist Apple Pencil Pro to turn the nib." :
                 "Apple Pencil Pro keeps its turn between strokes. Choose the pen again to reset.")
                .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            Toggle("Continuous hairlines", isOn: $continuousNib)
                .manuscriptText(.subheadline)
            Text("Applies to every pen. Connects thin strokes even as you turn the nib. Older builds cannot display a layer after you write on it with this option. Try it on a new page.")
                .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            Toggle("Dry, streaky ink", isOn: $settings.streaky)
                .manuscriptText(.subheadline)
            Divider()
            parallelTest
        }
        .onChange(of: settings) { _, _ in parallelChanged() }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).manuscriptText(.caption).fontWeight(.semibold).foregroundStyle(ReleaseAppearance.inkMuted)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, ReleaseAppearance.Spacing.small)
    }

    /// A nib shows its own stroke, so sizes are compared by eye rather than by number.
    private func nibChip(_ name: String, width: Double) -> some View {
        let selected = activePen == nil && (penWidth.map { abs($0 - width) < 0.05 } ?? false)
        return Button { usePen(width) } label: {
            VStack(spacing: 6) {
                Capsule()
                    .fill(inkColor)
                    .frame(width: 44, height: CGFloat(width))
                    .frame(height: 12)
                Text(name).manuscriptText(.caption).fontWeight(selected ? .semibold : .regular)
                Text("\(width.formatted(.number.precision(.fractionLength(0...1)))) pt")
                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(selected ? ReleaseAppearance.selection : ReleaseAppearance.tile,
                        in: RoundedRectangle(cornerRadius: ReleaseAppearance.controlRadius))
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: ReleaseAppearance.controlRadius)
                        .strokeBorder(ReleaseAppearance.accent, lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name) pen")
        .accessibilityValue("\(width.formatted(.number.precision(.fractionLength(0...1)))) points")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// A short sample stroke for a pen chip: a swell for pointed pens, a thick-and-thin
/// diagonal for a flat nib at its angle.
struct PenStrokeSample: Shape {
    let kind: PenKind
    let width: Double
    let angle: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let h = rect.height, w = rect.width
        if kind == .parallel {
            // A flat nib drawn down and across: the edge sweeps a band along the curve.
            let theta = -angle * .pi / 180
            let half = CGFloat(max(2, min(width, Double(h) * 0.8))) / 2
            let ux = CGFloat(cos(theta)) * half, uy = CGFloat(sin(theta)) * half
            let steps = 24
            var left: [CGPoint] = [], right: [CGPoint] = []
            for i in 0...steps {
                let t = CGFloat(i) / CGFloat(steps)
                let x = rect.minX + half + (w - 2 * half) * t
                let y = rect.midY + sin(t * .pi * 2) * (h / 2 - half * 0.6)
                left.append(CGPoint(x: x - ux, y: y - uy))
                right.append(CGPoint(x: x + ux, y: y + uy))
            }
            path.addLines(left + right.reversed())
            path.closeSubpath()
            return path
        }
        let steps = 28
        var top: [CGPoint] = [], bottom: [CGPoint] = []
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            let pressure = sin(t * .pi)
            let r = CGFloat(PenFeel.radius(kind, diameter: min(width * 1.6, Double(h) * 0.7), pressure: pressure, speed: 200))
            let x = rect.minX + w * CGFloat(t)
            let y = rect.midY + CGFloat(sin(t * .pi * 2)) * h * 0.18
            top.append(CGPoint(x: x, y: y - r))
            bottom.append(CGPoint(x: x, y: y + r))
        }
        path.addLines(top + bottom.reversed())
        path.closeSubpath()
        return path
    }
}

struct WritingPresetEditor: View {
    @AppStorage("grimoire.tools.favoritePens") private var favoritePensOnly = false
    @AppStorage("grimoire.tools.hideWhileWriting") private var hideWhileWriting = false
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var editing: UUID?
    @Binding var presets: [WritingPreset]
    let saveCurrent: (String) -> Bool
    let apply: (WritingPreset) -> Void

    var body: some View {
        NavigationStack {
            List {
                Section(editing == nil ? "Save current preset" : "Rename preset") {
                    TextField("Preset name", text: $name)
                    Button(editing == nil ? "Save current preset" : "Rename") { saveName() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if editing != nil { Button("Cancel rename") { editing = nil; name = "" } }
                }
                Section {
                    Toggle("Favorites palette in Write", isOn: $favoritePensOnly)
                    Toggle("Hide tools while writing", isOn: $hideWhileWriting)
                } footer: {
                    Text("Pin pens below and use Edit to reorder them. The floating palette shows up to three in order. Hold the handle to reach all favorites.")
                }
                Section("Presets") {
                    ForEach(presets) { preset in
                        Toggle(isOn: pinBinding(preset.id)) {
                            WritingPresetRow(preset: preset, selected: false)
                        }
                        .swipeActions(edge: .leading) {
                            Button("Use preset", systemImage: "checkmark") {
                                dismiss()
                                apply(preset)
                            }
                            Button("Rename", systemImage: "pencil") {
                                editing = preset.id
                                name = preset.name
                            }
                        }
                        .accessibilityAction(named: Text("Rename preset")) {
                            editing = preset.id
                            name = preset.name
                        }
                        .accessibilityAction(named: Text("Use preset")) {
                            dismiss()
                            apply(preset)
                        }
                    }
                    .onDelete { presets.remove(atOffsets: $0) }
                    .onMove { presets.move(fromOffsets: $0, toOffset: $1) }
                }
            }
            .navigationTitle("Writing presets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private func pinBinding(_ id: UUID) -> Binding<Bool> {
        Binding(get: { presets.first { $0.id == id }?.pinned ?? false }, set: { value in
            if let index = presets.firstIndex(where: { $0.id == id }) { presets[index].pinned = value }
        })
    }

    private func saveName() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let editing, let index = presets.firstIndex(where: { $0.id == editing }) {
            presets[index].name = trimmed
        } else if !saveCurrent(trimmed) {
            return
        }
        editing = nil
        name = ""
    }
}

#if DEBUG
struct WritingNibPicker_Previews: PreviewProvider {
    private static let bodyHand = WritingPreset(name: "Body hand", width: 2.5,
                                                opacity: 0.9, color: [0.18, 0.12, 0.21])
    private static let heading = WritingPreset(name: "Heading", pencilKit: true, width: 6,
                                               opacity: 1, color: [0.32, 0.18, 0.29])

    static var previews: some View {
        Group {
            fixture(width: 1180).previewDisplayName("1180 pt")
            fixture(width: 820).previewDisplayName("820 pt")
            fixture(width: 600).previewDisplayName("600 pt · Dark").preferredColorScheme(.dark)
            fixture(width: 400).previewDisplayName("400 pt")
            fixture(width: 400).previewDisplayName("400 pt · Accessibility")
                .environment(\.dynamicTypeSize, .accessibility2)
        }
        .previewLayout(.sizeThatFits)
    }

    private static func fixture(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: ReleaseAppearance.Spacing.panel) {
            ReleaseToolbarLayout {
                HStack(spacing: ReleaseAppearance.Spacing.small) {
                    Text("Write").manuscriptText(.subheadline).fontWeight(.semibold).padding(.horizontal, ReleaseAppearance.Spacing.small)
                    Text("Draw").manuscriptText(.subheadline).padding(.horizontal, ReleaseAppearance.Spacing.small)
                }
                .frame(minHeight: ReleaseAppearance.touchTarget)
                HStack(spacing: ReleaseAppearance.Spacing.small) {
                    ReleaseToolLabel(symbol: "pencil.line", title: "Pen", selected: true)
                    ReleaseToolLabel(symbol: "pencil.tip", title: "Nib", selected: true)
                    ReleaseToolLabel(symbol: "ruler", title: "Guides", selected: true)
                }
                HStack(spacing: ReleaseAppearance.Spacing.small) {
                    ReleaseToolLabel(symbol: "eraser")
                    ReleaseToolLabel(symbol: "arrow.uturn.backward")
                    ReleaseToolLabel(symbol: "paintbrush.pointed")
                    ReleaseToolLabel(symbol: "circle.fill")
                }
                HStack(spacing: ReleaseAppearance.Spacing.small) {
                    ReleaseToolLabel(symbol: "plus", title: "Add page", emphasized: true)
                    ReleaseToolLabel(symbol: "ellipsis.circle")
                }
            }
            .padding(ReleaseAppearance.Spacing.control)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ReleaseAppearance.chrome)
            WritingNibPicker(presets: [bodyHand, heading], selectedID: bodyHand.id,
                             select: { _ in }, usePen: { _ in }, manage: {}, dismiss: {},
                             settings: .constant(ParallelSettings()))
                .frame(height: 460)
        }
        .frame(width: width)
        .background(ReleaseAppearance.shelf)
    }
}
#endif
