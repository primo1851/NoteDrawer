import SwiftUI
import UIKit
import UniformTypeIdentifiers
struct BrushWorkspace: View {
    let zip: ZipReader?; let brush: Brush; var native: NativeBrush? = nil; var onSave: (NativeBrush) -> Void = { _ in }; var onUse: (NativeBrush) -> Void = { _ in }; var autoUse=false
    @State private var name = ""; @State private var message = ""; @State private var picking = false; @State private var pickingGrain = false; @State private var exporting = false; @State private var document = BrushDocument()
    @State private var shape: UIImage?; @State private var grain: UIImage?; @State private var preview: UIImage?
    @State private var advanced = AdvancedDynamics()
    @State private var calibration = 0
    @State private var section: StudioSection = .stroke
    @State private var renderingMethod:BrushRenderingMethod = .automatic
    var allowsVector=true
    @State private var reference: UIImage?; @State private var pickingReference=false
    @State private var ready = false; @State private var inspect = false
    @State private var curveTarget = "Size"
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var size = 32.0; @State private var opacity = 0.7; @State private var spacing = 0.12; @State private var scale = 1.0
    @State private var grainDepth = 0.35; @State private var grainInvert = false; @State private var sizeResponse = 1.0; @State private var opacityResponse = 0.0; @State private var smoothing = 0.15
    @State private var textured = true; @State private var pressure = true; @State private var pressureOpacity = true; @State private var roll = true; @State private var moving = false; @State private var invert = false; @State private var reset = 0
    private var archiveProperties: [String: String]? { native?.sourceProperties ?? (zip != nil ? brush.properties : nil) }
    private var vectorMode: Bool { allowsVector && renderingMethod == .solidVector }
    private var vectorNibNote: String {
        let flat = (try? snapshot())?.vectorNib != nil
        return (flat ? "Vector mode draws this flat nib as sharp outlines that turn with the Pencil as the brush does."
                     : "Vector mode draws round, pressure-sensitive outlines.")
            + " Texture, wet mixing, taper and per-stamp effects are not applied; the original settings are kept."
    }

    // MARK: Drawing pad

    @ViewBuilder
    private var testSurface: some View {
        if vectorMode {
            VectorBrushTestSurface(profile: VectorBrushProfile(name: name, size: size, opacity: opacity,
                                                               pressureGamma: advanced.pressureGamma,
                                                               response: sizeResponse, pressureEnabled: pressure,
                                                               curve: advanced.pressureSizeCurve), reset: reset)
        } else {
            BrushSurface(size: size, opacity: opacity, smoothing: smoothing, textured: textured, pressure: pressure,
                         reset: reset, shape: shape, grain: grain, spacing: spacing, grainScale: scale, roll: roll,
                         pressureOpacity: pressureOpacity, moving: moving, invert: invert, grainDepth: grainDepth,
                         grainInvert: grainInvert, sizeResponse: sizeResponse, opacityResponse: opacityResponse,
                         advanced: advanced, calibration: calibration)
        }
    }

    private var drawingPad: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                Label("Drawing pad", systemImage: "scribble").manuscriptText(.subheadline).fontWeight(.semibold)
                Spacer(minLength: 4)
                if !vectorMode {
                    Button { calibration += 1 } label: {
                        Label("Test strokes", systemImage: "waveform.path").manuscriptText(.subheadline)
                            .frame(minHeight: 44)
                    }.grimoireTip("Calibration strokes", detail: "Draw a repeatable set of light-to-firm strokes.")
                }
                Button { reset += 1 } label: {
                    Image(systemName: "eraser").frame(width: 44, height: 44)
                }.grimoireTip("Clear drawing pad")
            }
            HStack(spacing: 6) {
                if ready, shape != nil {
                    testSurface
                        .frame(maxWidth: .infinity, minHeight: 170)
                        .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
                        .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).strokeBorder(ReleaseAppearance.border, lineWidth: 1))
                } else if ready {
                    ContentUnavailableView("No brush shape", systemImage: "paintbrush",
                                           description: Text("Choose a shape image in Shape and grain."))
                } else {
                    ProgressView("Loading textures").frame(maxWidth: .infinity)
                }
                if let reference {
                    Image(uiImage: reference).resizable().scaledToFit()
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel("External brush comparison reference")
                }
            }.frame(height: 170)
        }
    }

    // MARK: Section navigation

    private func sectionButton(_ item: StudioSection) -> some View {
        let active = section == item
        return Button { section = item } label: {
            HStack(spacing: 8) {
                Image(systemName: item.symbol)
                    .foregroundStyle(active ? ReleaseAppearance.accent : ReleaseAppearance.inkMuted)
                    .frame(width: 22).accessibilityHidden(true)
                Text(item.rawValue).manuscriptText(.subheadline).lineLimit(2)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.horizontal, ReleaseAppearance.Spacing.control)
            .background(active ? ReleaseAppearance.selection : Color.clear, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var sectionSidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(StudioSection.allCases) { sectionButton($0) }
            }.padding(ReleaseAppearance.Spacing.small)
        }
        .frame(width: 180)
        .background(ReleaseAppearance.shelf, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control))
    }

    private var sectionChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(StudioSection.allCases) { item in
                    let active = section == item
                    Button { section = item } label: {
                        Label(item.rawValue, systemImage: item.symbol).manuscriptText(.subheadline)
                            .padding(.horizontal, ReleaseAppearance.Spacing.panel).frame(minHeight: 44)
                            .background(active ? ReleaseAppearance.selection : ReleaseAppearance.tile, in: Capsule())
                            .overlay(Capsule().strokeBorder(active ? ReleaseAppearance.accent : ReleaseAppearance.border,
                                                            lineWidth: active ? 2 : 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }
    }

    // MARK: Sections

    private var strokeSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            StudioGroup(title: "Stroke") {
                StudioSlider(title: "Size (pt)", value: $size, range: 0.5...studioSizeLimit, format: "%.1f")
                StudioSlider(title: "Opacity", value: $opacity, range: 0.05...1)
                StudioSlider(title: "Flow", value: $advanced.flow, range: 0.05...1)
                StudioSlider(title: "Spacing", value: $spacing, range: 0...0.8)
                StudioSlider(title: "Scatter", value: $advanced.scatter, range: 0...1)
            }
            StudioGroup(title: "Stabilization",
                        footer: "Adaptive spacing and sensor filtering affect new strokes only.") {
                StudioSlider(title: "Smoothing", value: $smoothing, range: 0...0.85)
                Toggle("Adaptive stroke engine", isOn: Binding(get: { advanced.adaptiveInput ?? true },
                                                               set: { advanced.adaptiveInput = $0; reset += 1 }))
                if advanced.adaptiveInput != false {
                    Toggle("Fine-line spacing", isOn: Binding(get: { advanced.fineStrokeSpacing ?? true },
                                                              set: { advanced.fineStrokeSpacing = $0; reset += 1 }))
                    StudioSlider(title: "Pressure smoothing (ms)", value: optional(\.pressureSmoothingMS, 6),
                                 range: 0...40, format: "%.0f")
                    StudioSlider(title: "Velocity smoothing (ms)", value: optional(\.velocitySmoothingMS, 18),
                                 range: 0...80, format: "%.0f")
                }
            }
            StudioGroup(title: "Ink build-up",
                        footer: "Uniform: the strongest coverage wins. Glaze: ink builds within a stroke up to its opacity. Intense: full-strength ink where the grain is densest, as Procreate's intense glaze.") {
                Picker("Ink accumulation", selection: Binding(get: { advanced.accumulation ?? .legacy },
                                                              set: { advanced.accumulation = $0 })) {
                    Text("Per stamp").tag(BrushAccumulation.legacy)
                    Text("Spacing compensated").tag(BrushAccumulation.spacingCompensated)
                    Text("Uniform stroke").tag(BrushAccumulation.uniformStroke)
                    Text("Glaze stroke").tag(BrushAccumulation.glazeStroke)
                    Text("Intense").tag(BrushAccumulation.intense)
                }
            }
        }
    }

    private func applyArchiveTaper(_ archive: [String: String]) {
        advanced.startTaper = Double(BrushFinishing.archiveTaperLength(Float(Double(archive["pencilTaperStartLength"] ?? "") ?? 0), diameter: Float(size)))
        advanced.endTaper = Double(BrushFinishing.archiveTaperLength(Float(Double(archive["pencilTaperEndLength"] ?? "") ?? 0), diameter: Float(size)))
        advanced.taperSizeStrength = clamp(Double(archive["pencilTaperSize"] ?? "") ?? 1, 0, 1)
        advanced.taperOpacityStrength = clamp(Double(archive["pencilTaperOpacity"] ?? "") ?? 0, 0, 1)
        advanced.smoothEndTaper = true
        reset += 1
    }

    private var taperSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            StudioGroup(title: "Length") {
                StudioSlider(title: "Start taper (pt)", value: $advanced.startTaper, range: 0...100, format: "%.0f")
                StudioSlider(title: "End taper (pt)", value: $advanced.endTaper, range: 0...100, format: "%.0f")
                Toggle("Smooth ending taper", isOn: Binding(get: { advanced.smoothEndTaper ?? false },
                                                            set: { advanced.smoothEndTaper = $0; reset += 1 }))
            }
            StudioGroup(title: "Strength") {
                StudioSlider(title: "Taper size", value: optional(\.taperSizeStrength, 1), range: 0...1)
                StudioSlider(title: "Taper opacity", value: optional(\.taperOpacityStrength, 0), range: 0...1)
            }
            if let archive = archiveProperties, archive["pencilTaperStartLength"] != nil {
                Button("Use imported taper (approximate)", systemImage: "arrow.down.doc") { applyArchiveTaper(archive) }
            }
        }
    }

    private var pressureSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            StudioGroup(title: "Pressure curve",
                        footer: "Drag points to shape the response. Tap the grid to add a point; double-tap a point to remove it.") {
                Picker("Curve", selection: $curveTarget) {
                    Text("Size").tag("Size")
                    Text("Opacity").tag("Opacity")
                }.pickerStyle(.segmented)
                if curveTarget == "Size" {
                    PressureCurveEditor(points: $advanced.pressureSizeCurve, title: "Pressure size curve")
                } else {
                    PressureCurveEditor(points: $advanced.pressureOpacityCurve, title: "Pressure opacity curve")
                }
            }
            StudioGroup(title: "Pressure") {
                Toggle("Pressure changes size", isOn: $pressure)
                StudioSlider(title: "Size response", value: $sizeResponse, range: 0...1)
                Toggle("Pressure changes opacity", isOn: $pressureOpacity)
                StudioSlider(title: "Opacity response", value: $opacityResponse, range: 0...1)
                StudioSlider(title: "Pressure gamma", value: $advanced.pressureGamma, range: 0.25...4)
                StudioSlider(title: "Size calibration", value: optional(\.sizeCalibration, 1), range: 0.25...4)
            }
            StudioGroup(title: "Tilt and roll") {
                StudioSlider(title: "Tilt size", value: $advanced.tilt, range: 0...1)
                StudioSlider(title: "Tilt opacity", value: optional(\.tiltOpacity, 0), range: 0...1)
                Toggle("Barrel roll turns the shape", isOn: $roll)
            }
            StudioGroup(title: "Speed") {
                StudioSlider(title: "Speed thinning", value: $advanced.speed, range: 0...1)
                StudioSlider(title: "Speed opacity", value: optional(\.speedOpacity, 0), range: 0...1)
                StudioSlider(title: "Signed speed size", value: optional(\.signedSpeedSize, advanced.speed), range: -1...1)
            }
        }
    }

    private func imageTile(_ title: String, image: UIImage?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Group {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFit()
                    } else {
                        Image(systemName: "plus").font(.grimoireSymbol(.title3)).foregroundStyle(ReleaseAppearance.inkMuted)
                    }
                }
                .frame(width: 72, height: 72)
                .background(Color.black, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control)) // content color
                .overlay(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.control).strokeBorder(ReleaseAppearance.border, lineWidth: 1))
                Text(title).manuscriptText(.caption)
            }
        }
        .buttonStyle(.plain)
        .grimoireTip(title, detail: "Choose an image from Files.")
    }

    private var grainSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            StudioGroup(title: "Images") {
                HStack(alignment: .top, spacing: 16) {
                    imageTile("Shape", image: shape) { pickingReference = false; pickingGrain = false; picking = true }
                    imageTile("Grain", image: grain) { pickingReference = false; pickingGrain = true; picking = true }
                    Spacer(minLength: 0)
                }
                if grain != nil {
                    Button("Remove grain", systemImage: "trash", role: .destructive) {
                        grain = nil; textured = false; reset += 1
                    }
                }
                Toggle("Invert shape", isOn: $invert)
            }
            StudioGroup(title: "Grain") {
                Toggle("Use grain", isOn: $textured)
                Toggle("Moving grain", isOn: $moving)
                Toggle("Invert grain", isOn: $grainInvert)
                StudioSlider(title: "Scale", value: $scale, range: 0.1...32)
                StudioSlider(title: "Depth", value: $grainDepth, range: 0...1)
                StudioSlider(title: "Contrast", value: optional(\.grainContrast, 1), range: 0.25...4)
                StudioSlider(title: "Zoom", value: optional(\.grainZoom, 0), range: 0...1)
                StudioSlider(title: advanced.documentedGrain == true ? "Direction response" : "Rotation (turns)",
                             value: optional(\.grainRotation, 0), range: -1...1)
                if advanced.documentedGrain == true {
                    StudioSlider(title: "Movement (drag to roll)", value: optional(\.grainMovement, 1), range: 0...1)
                }
                if textured {
                    StudioSlider(title: "Light-touch contrast", value: optional(\.lightTouchContrast, 0), range: 0...1)
                }
            }
            if advanced.documentedGrain == true {
                Text("Zoom 0 follows the brush size; 1 keeps the grain fixed. Imported grain is an approximation.")
                    .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
            }
        }
    }

    private func applyArchiveWet(_ archive: [String: String]) {
        advanced.wetMix = clamp(Double(archive["dynamicsMix"] ?? "") ?? 0, 0, 1)
        advanced.wetDeposit = clamp(Double(archive["dynamicsLoad"] ?? "") ?? 0.65, 0, 1)
        advanced.smudgeStrength = clamp(Double(archive["smudgeOpacity"] ?? "") ?? 0.65, 0, 1)
        advanced.wetPressureResponse = clamp(Double(archive["dynamicsPressureMix"] ?? "") ?? 0, 0, 1)
        advanced.wetPickupRadius = clamp(Double(archive["dynamicsMixSoftening"] ?? "") ?? 0.15, 0, 1)
        reset += 1
    }

    private var wetSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            StudioGroup(title: "Wet mixing",
                        footer: "Wet mixing picks up color from the current layer and skips whole-stroke opacity limits.") {
                StudioSlider(title: "Color pickup", value: optional(\.wetMix, 0), range: 0...1)
                StudioSlider(title: "Paint load", value: optional(\.wetDeposit, 0.65), range: 0...1)
                StudioSlider(title: "Pickup footprint", value: optional(\.wetPickupRadius, 0.15), range: 0...1)
                StudioSlider(title: "Pressure response", value: optional(\.wetPressureResponse, 0), range: 0...1)
            }
            StudioGroup(title: "Smudge") {
                StudioSlider(title: "Smudge strength", value: optional(\.smudgeStrength, 0.65), range: 0...1)
            }
            if let archive = archiveProperties, archive["dynamicsMix"] != nil {
                Button("Use imported wet settings (approximate)", systemImage: "arrow.down.doc") { applyArchiveWet(archive) }
            }
        }
    }

    private var propertiesSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            StudioGroup(title: "Brush") {
                TextField("Brush name", text: $name).textFieldStyle(.roundedBorder)
                if allowsVector {
                    Picker("Rendering method", selection: $renderingMethod) {
                        Text("Automatic · preserve brush").tag(BrushRenderingMethod.automatic)
                        Text("Solid vector approximation").tag(BrushRenderingMethod.solidVector)
                    }.onChange(of: renderingMethod) { _, _ in reset += 1 }
                    if renderingMethod == .solidVector {
                        Text(vectorNibNote)
                            .manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                    }
                }
                Button("Restore original settings", systemImage: "arrow.uturn.backward") { restore() }
            }
            StudioGroup(title: "Comparison",
                        footer: "Put a picture of the original brush beside the drawing pad to compare strokes.") {
                if let preview {
                    Image(uiImage: preview).resizable().scaledToFit()
                        .frame(maxWidth: .infinity).frame(height: 64)
                        .background(Color.gray, in: RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small)) // content color
                        .accessibilityLabel("Original brush preview")
                }
                HStack {
                    Button(reference == nil ? "Add reference image" : "Replace reference image", systemImage: "photo") {
                        pickingReference = true; picking = true
                    }
                    if reference != nil {
                        Spacer()
                        Button("Remove", role: .destructive) { reference = nil }
                    }
                }
            }
            if let notes = native?.sourceProperties?["kritaImportNotes"] {
                StudioGroup(title: "Import notes") {
                    Text(notes).manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                }
            }
            if let properties = archiveProperties, !BrushImportReport.procreate(properties).isEmpty {
                StudioGroup(title: "Not carried over",
                            footer: "These settings from the original brush are not reproduced, so strokes can differ.") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(BrushImportReport.procreate(properties), id: \.self) { item in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).manuscriptText(.subheadline).fontWeight(.semibold)
                                Text(item.detail).manuscriptText(.caption).foregroundStyle(ReleaseAppearance.inkMuted)
                            }.accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            if let properties = archiveProperties {
                StudioGroup(title: "Imported settings",
                            footer: "Archive values are not exact Procreate rendering instructions.") {
                    DisclosureGroup("Show values") {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Self.diagnosticKeys, id: \.self) { key in
                                if let value = properties[key] {
                                    HStack { Text(key); Spacer(); Text(value).monospacedDigit() }.manuscriptText(.caption)
                                }
                            }
                        }
                    }.manuscriptText(.subheadline)
                }
            }
        }
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch section {
        case .stroke: strokeSection
        case .taper: taperSection
        case .pressure: pressureSection
        case .grain: grainSection
        case .wet: wetSection
        case .properties: propertiesSection
        }
    }

    private var sectionScroll: some View {
        ScrollView {
            sectionContent.padding(.horizontal, ReleaseAppearance.Spacing.small).padding(.vertical, ReleaseAppearance.Spacing.control)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Actions

    private func useBrush() {
        do { onUse(try snapshot()) } catch { message = error.localizedDescription }
    }

    private func saveCopy() {
        do {
            let b = try snapshot()
            onSave(b)
            message = "Saved " + b.name
        } catch { message = error.localizedDescription }
    }

    private func exportBrush() {
        do {
            document = BrushDocument(brush: try snapshot())
            exporting = true
        } catch { message = error.localizedDescription }
    }

    private var moreMenu: some View {
        Menu {
            Button("Save copy", systemImage: "square.and.arrow.down", action: saveCopy)
            Button("Export", systemImage: "square.and.arrow.up", action: exportBrush)
            if zip != nil {
                Button("Inspect", systemImage: "doc.text.magnifyingglass") { inspect = true }
            }
            Divider()
            Button("Restore original settings", systemImage: "arrow.uturn.backward") { restore() }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("Brush actions")
    }

    var body: some View {
        GeometryReader { g in
            let wide = g.size.width >= 620 && !dynamicTypeSize.isAccessibilitySize
            VStack(spacing: 10) {
                drawingPad
                if wide {
                    HStack(alignment: .top, spacing: 12) {
                        sectionSidebar
                        sectionScroll
                    }
                } else {
                    sectionChips
                    sectionScroll
                }
            }
        }
        .padding(ReleaseAppearance.Spacing.control).grimoireSheetSurface().tint(ReleaseAppearance.accent)
        .navigationTitle(name.isEmpty ? brush.name : name).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { moreMenu }
            ToolbarItem(placement: .primaryAction) {
                Button("Use brush", action: useBrush).grimoirePrimaryButton()
            }
        }
        .sheet(isPresented: $inspect) { if let zip { NavigationStack { Inspector(zip: zip, brush: brush).toolbar { Button("Done") { inspect = false } } } } }
        .task { restore(); ready = true; if autoUse { useBrush() } }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.image]) { result in
            do { let url = try result.get(); let access = url.startAccessingSecurityScopedResource(); defer { if access { url.stopAccessingSecurityScopedResource() } }; let data = try Data(contentsOf: url); guard let image = UIImage(data: data), image.cgImage != nil else { throw StudioError.invalid }; if pickingReference { reference=image;return }; if pickingGrain { grain = image; textured = true } else { shape = image; invert = Self.lightBorder(image) }; reset += 1 } catch { message = error.localizedDescription }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: name + ".grimoirebrush") { result in if case .failure(let error) = result { message = error.localizedDescription } }
        .alert("Brush Studio", isPresented: Binding(get: { !message.isEmpty }, set: { if !$0 { message = "" } })) { Button("OK") { message = "" } } message: { Text(message) }
    }
    func restore() {
        advanced = native?.settings.advanced ?? AdvancedDynamics()
        renderingMethod=allowsVector ? (native?.renderingMethod ?? .automatic):.automatic
        name = native?.name ?? brush.name
        if let native {
            shape = UIImage(data: native.shape); grain = native.grain.flatMap { UIImage(data: $0) }; preview = native.sourcePreview.flatMap { UIImage(data: $0) }
            applySettings(native.settings)
        } else {
            if let zip {
                shape = Self.archiveShape(for: brush, in: zip)
                grain = Self.archiveImage("Grain.png", for: brush, in: zip)
                preview = Self.archiveImage("QuickLook/Thumbnail.png", for: brush, in: zip)
            } else {
                shape = NativeBrush.roundShape()
                grain = nil
                preview = nil
            }
            invert = shape.map(Self.lightBorder) ?? false
            if zip != nil, let source = shape { shape = Self.squareShape(source, lightBackground: invert) }
            let settings = Self.importSettings(brush.properties, hasGrain: grain != nil, archive: zip != nil, invert: invert,
                                               grainLuminance: Self.grainLuminance(grain))
            applySettings(settings)
        }
        reset += 1
    }
    func snapshot() throws -> NativeBrush {
        guard let data = shape?.pngData(), !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw StudioError.invalid }
        return NativeBrush(version: 2, name: name, shape: data, grain: grain?.pngData(), settings: BrushSettings(size: size, opacity: opacity, spacing: spacing, scale: scale, grainDepth: grainDepth, grainInvert: grainInvert, sizeResponse: sizeResponse, opacityResponse: opacityResponse, smoothing: smoothing, textured: textured, pressure: pressure, pressureOpacity: pressureOpacity, roll: roll, moving: moving, invert: invert, advanced: advanced, rollChosen: true), sourceProperties: native?.sourceProperties ?? (zip != nil ? brush.properties : nil), sourcePreview: native?.sourcePreview ?? preview?.pngData(),renderingMethod:allowsVector ? renderingMethod:.automatic)
    }

    private func optional(_ key: WritableKeyPath<AdvancedDynamics, Double?>, _ fallback: Double) -> Binding<Double> {
        Binding(get: { advanced[keyPath:key] ?? fallback }, set: { advanced[keyPath:key] = $0 })
    }
    func clamp(_ n: Double, _ low: Double, _ high: Double) -> Double { min(high,max(low,n)) }
    var studioSizeLimit: Double {
        let properties = native?.sourceProperties ?? (zip != nil ? brush.properties : nil)
        return max(120, BrushControlRange(minimum: properties?["minSize"].flatMap(Double.init), maximum: properties?["maxSize"].flatMap(Double.init)).upper)
    }
    private func applySettings(_ settings: BrushSettings) {
        size = settings.size
        opacity = settings.opacity
        spacing = settings.spacing
        scale = settings.scale
        grainDepth = settings.grainDepth
        grainInvert = settings.grainInvert
        sizeResponse = settings.sizeResponse
        opacityResponse = settings.opacityResponse
        smoothing = settings.smoothing
        textured = settings.textured
        pressure = settings.pressure
        pressureOpacity = settings.pressureOpacity
        roll = settings.followsRoll
        moving = settings.moving
        invert = settings.invert
        advanced = settings.advanced ?? AdvancedDynamics()
    }

    static func archiveImage(_ file: String, for brush: Brush, in zip: ZipReader) -> UIImage? {
        guard let data = try? zip.read(brush.id + file) else { return nil }
        return UIImage(data: data)
    }

    /// The brush's tip. A brush that points at one of Procreate's built-in shapes carries
    /// no Shape.png of its own; its Reset copy, then a round tip, stand in.
    static func archiveShape(for brush: Brush, in zip: ZipReader) -> UIImage {
        archiveImage("Shape.png", for: brush, in: zip) ?? archiveImage("Reset/Shape.png", for: brush, in: zip)
            ?? NativeBrush.roundShape()
    }

    /// Luminance of a grain image, sampled at up to 64 × 64, for `BrushIntense.levels`.
    static func grainLuminance(_ image: UIImage?) -> [Float]? {
        guard let cg = image?.cgImage else { return nil }
        let w = min(64, cg.width), h = min(64, cg.height)
        guard w > 0, h > 0 else { return nil }
        var pixels = [UInt8](repeating: 0, count: w * h)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return drawn ? pixels.map { Float($0) / 255 } : nil
    }

    static func importSettings(_ properties: [String: String], hasGrain: Bool, archive: Bool, invert: Bool,
                               grainLuminance: [Float]? = nil) -> BrushSettings {
        func number(_ key: String, _ fallback: Double) -> Double {
            guard let value = properties[key].flatMap(Double.init), value.isFinite else { return fallback }
            return value
        }
        func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double { min(high, max(low, value)) }
        var settings = BrushSettings(size: 32, opacity: 0.7, spacing: 0.12, scale: 1, grainDepth: 0.35,
                                     grainInvert: false, sizeResponse: 1, opacityResponse: 0, smoothing: 0.15,
                                     textured: hasGrain, pressure: true, pressureOpacity: true,
                                     roll: true, moving: false, invert: invert)
        var advanced = AdvancedDynamics()
        let range = BrushControlRange(minimum: number("minSize",0), maximum: number("maxSize",1))
        settings.size = range.value(number("paintSize",0.25))
        settings.opacity = archive ? BrushImportReport.procreateOpacity(properties) : clamp(number("paintOpacity",1),0.05,1)
        settings.spacing = clamp(number("plotSpacing",0.12),0,0.8)
        settings.scale = clamp(number("textureScale",1),0.1,32)
        settings.sizeResponse = clamp(number("dynamicsPressureSize",1),0,1)
        settings.opacityResponse = clamp(number("dynamicsPressureOpacity",0),0,1)
        settings.pressure = settings.sizeResponse > 0; settings.pressureOpacity = settings.opacityResponse > 0
        let movement = clamp(number("textureMovement",0),0,1)
        if archive { advanced.documentedGrain = true; settings.roll = false }
        settings.moving = movement < 1
        advanced.grainMovement = movement
        advanced.grainZoom = clamp(number("textureZoom",0),0,1)
        advanced.grainRotation = clamp(number("textureRotation",0),-1,1)
        advanced.grainContrast = 1
        advanced.accumulation = .spacingCompensated
        advanced.tiltOpacity = clamp(number("dynamicsTiltOpacity",0),0,1)
        advanced.speedOpacity = clamp(number("dynamicsSpeedOpacity",0),0,1)
        advanced.signedSpeedSize = clamp(number("dynamicsSpeedSize",0),-1,1)
        advanced.sizeCalibration = 1
        advanced.opacityJitter = clamp(number("dynamicsJitterOpacity",0),0,1)
        advanced.shapeAzimuth = ["true","1"].contains(properties["shapeAzimuth"]?.lowercased() ?? "")
        advanced.shapeRandomise = ["true","1"].contains(properties["shapeRandomise"]?.lowercased() ?? "")
        advanced.pressureSizeCurve = properties["dynamicsPressureSizeCurvePoints"].flatMap(BrushPressure.parse)
        advanced.pressureOpacityCurve = properties["dynamicsPressureOpacityCurvePoints"].flatMap(BrushPressure.parse)
        settings.grainInvert = ["true","1"].contains(properties["textureInverted"]?.lowercased() ?? "")
        settings.textured = hasGrain
        if archive {
            settings.grainDepth = BrushCompatibility.importedGrainDepth(BrushImportReport.procreateGrainDepth(properties), hasGrain: settings.textured)
        }
        // Procreate's intense glaze: full-strength ink where the grain is densest (KAN-84).
        if archive && BrushIntense.requested(properties) {
            advanced.accumulation = .intense
            if settings.textured, let luminance = grainLuminance,
               let range = BrushIntense.levels(luminance: luminance, inverted: settings.grainInvert) {
                let stretch = BrushIntense.contrastAndOffset(low: range.low, high: range.high)
                advanced.grainContrast = Double(stretch.contrast)
                advanced.grainOffset = Double(stretch.offset)
            }
        }
        // Procreate's Apple Pencil tapers, in proportion to the brush size.
        if archive {
            let diameter = Float(settings.size)
            advanced.startTaper = Double(BrushFinishing.archiveTaperLength(Float(number("pencilTaperStartLength", 0)), diameter: diameter))
            advanced.endTaper = Double(BrushFinishing.archiveTaperLength(Float(number("pencilTaperEndLength", 0)), diameter: diameter))
            if advanced.startTaper > 0 || advanced.endTaper > 0 {
                advanced.taperSizeStrength = clamp(number("pencilTaperSize", 1), 0, 1)
                advanced.taperOpacityStrength = clamp(number("pencilTaperOpacity", 0), 0, 1)
                advanced.smoothEndTaper = true
            }
            // A fixed nib angle, as on parallel and calligraphy pens.
            let angle = number("shapeAngle", 0)
            if abs(angle) > 0.001, abs(angle) <= 2 * .pi { advanced.fixedTipAngle = angle }
        }
        advanced.shapeScatter = clamp(number("shapeScatter",0),0,1)
        advanced.shapeRotation = clamp(number("shapeRotation",0),-1,1)
        advanced.sizeJitter = clamp(number("dynamicsJitterSize",0),0,1)
        advanced.scatter = clamp(number("plotJitter",0),0,1)
        advanced.flow = BrushImportReport.procreateFlow(properties)
        if archive, BrushImportReport.stacksInPlace(properties) {
            advanced.flow = BrushImportReport.stackedFlow(advanced.flow, count: BrushImportReport.procreateStampCount(properties))
        }
        advanced.tilt = clamp(number("dynamicsTiltSize",0),0,1)
        advanced.speed = clamp(number("dynamicsSpeedSize",0),0,1)
        settings.smoothing = clamp(number("plotSmoothing",0.15),0,0.85)
        settings.advanced = advanced
        return settings
    }
    static let diagnosticKeys = ["paintSize", "minSize", "maxSize", "paintOpacity", "plotSpacing", "textureScale", "textureMovement", "textureRotation", "textureZoom", "shapeInverted", "textureOrientation", "shapeOrientation", "shapeRotation", "shapeScatter", "shapeFilterMode", "dynamicsRenderType", "blendMode", "blendGammaCorrect", "maxOpacity", "minOpacity", "dynamicsGlazedFlow", "dynamicsGlazeFlow", "grainDepth", "textureBrightness", "textureContrast", "dynamicsPressureSmoothing", "dynamicsPressureSize", "dynamicsPressureOpacity", "dynamicsTiltOpacity", "dynamicsSpeedOpacity", "dynamicsSpeedSize", "dynamicsMix", "dynamicsLoad", "dynamicsPressureMix", "dynamicsWetAccumulation", "dynamicsSmudgeAccumulation", "smudgeOpacity", "dynamicsMixSoftening"]
    // Pad rectangular sources rather than stretching the nib geometry. Keep legacy native brushes unchanged.
    static func squareShape(_ image: UIImage, lightBackground: Bool) -> UIImage {
        guard let cg = image.cgImage, cg.width != cg.height else { return image }
        let side = CGFloat(max(cg.width,cg.height))
        let width = CGFloat(cg.width), height = CGFloat(cg.height)
        let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width:side,height:side), format:format).image { context in
            (lightBackground ? UIColor.white : UIColor.black).setFill()
            context.fill(CGRect(x:0,y:0,width:side,height:side))
            image.draw(in: CGRect(x:(side-width)/2,y:(side-height)/2,width:width,height:height))
        }
    }
    static func lightBorder(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage else { return false }
        let n = 32
        var pixels = [UInt8](repeating: 0, count: n*n*4)
        return pixels.withUnsafeMutableBytes { bytes in
            guard let context = CGContext(data: bytes.baseAddress, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n*4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: CGFloat(n), height: CGFloat(n)))
            let p = bytes.bindMemory(to: UInt8.self)
            var light = 0; var opaque = 0; var total = 0
            for y in 0..<n { for x in 0..<n where x == 0 || y == 0 || x == n-1 || y == n-1 {
                let i = (y*n+x)*4; total += 1
                if p[i+3] > 240 { opaque += 1; if Int(p[i])+Int(p[i+1])+Int(p[i+2]) > 384 { light += 1 } }
            } }
            return opaque * 4 > total * 3 && light * 2 > opaque
        }
    }
    func control(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View { HStack { Text(name).manuscriptText(.caption).frame(width: 72, alignment: .leading); Slider(value: value, in: range).accessibilityLabel(Text(name)); Text(String(format: "%.2f", value.wrappedValue)).manuscriptText(.caption).monospacedDigit().frame(width: 42) } }
}
