import SwiftUI
import UIKit
import UniformTypeIdentifiers
struct BrushWorkspace: View {
    let zip: ZipReader?; let brush: Brush; var native: NativeBrush? = nil; var onSave: (NativeBrush) -> Void = { _ in }; var onUse: (NativeBrush) -> Void = { _ in }; var autoUse=false
    @State private var name = ""; @State private var message = ""; @State private var picking = false; @State private var pickingGrain = false; @State private var exporting = false; @State private var document = BrushDocument()
    @State private var shape: UIImage?; @State private var grain: UIImage?; @State private var preview: UIImage?
    @State private var advanced = AdvancedDynamics()
    @State private var calibration = 0
    @State private var category="Stroke"
    @State private var renderingMethod:BrushRenderingMethod = .automatic
    var allowsVector=true
    private let categories=["Stroke","Dynamics","Texture","Wet paint"]
    @State private var reference: UIImage?; @State private var pickingReference=false
    @State private var ready = false; @State private var inspect = false
    @State private var size = 32.0; @State private var opacity = 0.7; @State private var spacing = 0.12; @State private var scale = 1.0
    @State private var grainDepth = 0.35; @State private var grainInvert = false; @State private var sizeResponse = 1.0; @State private var opacityResponse = 0.0; @State private var smoothing = 0.15
    @State private var textured = true; @State private var pressure = true; @State private var pressureOpacity = true; @State private var roll = true; @State private var moving = false; @State private var invert = false; @State private var reset = 0
    var body: some View {
        VStack(spacing: 6) {
            if let preview { Image(uiImage: preview).resizable().scaledToFit().frame(maxWidth: .infinity).frame(height: 64).background(Color.gray) } else if ready { Text("Original preview unavailable").font(.caption) }
            if ready, shape != nil {
                HStack(spacing:4) { if allowsVector && renderingMethod == .solidVector {VectorBrushTestSurface(profile:VectorBrushProfile(name:name,size:size,opacity:opacity,pressureGamma:advanced.pressureGamma,response:sizeResponse,pressureEnabled:pressure,curve:advanced.pressureSizeCurve),reset:reset).frame(minHeight:120).clipShape(RoundedRectangle(cornerRadius:8))}else{BrushSurface(size: size, opacity: opacity, smoothing: smoothing, textured: textured, pressure: pressure, reset: reset, shape: shape, grain: grain, spacing: spacing, grainScale: scale, roll: roll, pressureOpacity: pressureOpacity, moving: moving, invert: invert, grainDepth: grainDepth, grainInvert: grainInvert, sizeResponse: sizeResponse, opacityResponse: opacityResponse, advanced: advanced, calibration: calibration).frame(minHeight: 120).clipShape(RoundedRectangle(cornerRadius: 8))}
                if let reference { Image(uiImage:reference).resizable().scaledToFit().frame(maxWidth: .infinity).accessibilityLabel("External brush comparison reference") } }.frame(height:120)
            } else if ready { ContentUnavailableView("No embedded shape", systemImage: "paintbrush") } else { ProgressView("Loading textures") }
            Picker("Brush Studio section", selection: $category) {
                ForEach(categories, id: \.self) { Text($0).tag($0) }
            }.pickerStyle(.segmented)
            ScrollView { VStack(alignment:.leading,spacing:8) {
                if category=="Stroke" {
                    TextField("Brush name",text:$name).textFieldStyle(.roundedBorder)
                    if allowsVector{Picker("Rendering method",selection:$renderingMethod){Text("Automatic · preserve brush").tag(BrushRenderingMethod.automatic);Text("Solid vector approximation").tag(BrushRenderingMethod.solidVector)}.onChange(of:renderingMethod){_,_ in reset += 1}
                    if renderingMethod == .solidVector{Text("Vector mode uses round, pressure-sensitive outlines. Texture, wet mixing, taper and per-stamp effects are not applied. Original brush settings are retained.").font(.caption2).foregroundStyle(.secondary)}}
                    Button("Restore original settings"){restore()}
                    control("Size (pt)",$size,0.5...studioSizeLimit);control("Opacity",$opacity,0.05...1);control("Spacing",$spacing,0...0.8);control("Smoothing",$smoothing,0...0.85);control("Scatter",$advanced.scatter,0...1);control("Flow",$advanced.flow,0.05...1);control("Size calibration",optional(\.sizeCalibration,1),0.25...4)
                Toggle("Adaptive stroke engine", isOn: Binding(get: { advanced.adaptiveInput ?? true }, set: { advanced.adaptiveInput = $0; reset += 1 }))
                if advanced.adaptiveInput != false {
                    Toggle("Fine-line spacing", isOn: Binding(get: { advanced.fineStrokeSpacing ?? true }, set: { advanced.fineStrokeSpacing = $0; reset += 1 }))
                    control("Pressure smoothing (ms)", optional(\.pressureSmoothingMS, 6), 0...40)
                    control("Velocity smoothing (ms)", optional(\.velocitySmoothingMS, 18), 0...80)
                }
                Text("Adaptive spacing and sensor filtering affect new strokes only. Disable to compare Beta 21 behavior.").font(.caption2).foregroundStyle(.secondary)
                Picker("Ink accumulation", selection: Binding(get: { advanced.accumulation ?? .legacy }, set: { advanced.accumulation = $0 })) { Text("Per stamp").tag(BrushAccumulation.legacy); Text("Spacing compensated").tag(BrushAccumulation.spacingCompensated); Text("Uniform stroke").tag(BrushAccumulation.uniformStroke); Text("Glaze stroke").tag(BrushAccumulation.glazeStroke) }
                Text("Uniform: strongest coverage wins. Glaze: ink builds within a stroke, then respects its opacity limit. New strokes only.").font(.caption2).foregroundStyle(.secondary)
                }else if category=="Dynamics" {
                    control("Start taper (pt)",$advanced.startTaper,0...100);control("End taper (pt)",$advanced.endTaper,0...100);control("Pressure gamma",$advanced.pressureGamma,0.25...4);control("Tilt size",$advanced.tilt,0...1);control("Speed thinning",$advanced.speed,0...1)
                if let archive=native?.sourceProperties ?? (zip != nil ? brush.properties : nil),archive["pencilTaperStartLength"] != nil {
                    Button("Try archive Pencil taper (approx.)") {
                        advanced.startTaper=Double(BrushFinishing.archiveTaperLength(Float(Double(archive["pencilTaperStartLength"] ?? "") ?? 0),diameter:Float(size)))
                        advanced.endTaper=Double(BrushFinishing.archiveTaperLength(Float(Double(archive["pencilTaperEndLength"] ?? "") ?? 0),diameter:Float(size)))
                        advanced.taperSizeStrength=clamp(Double(archive["pencilTaperSize"] ?? "") ?? 1,0,1)
                        advanced.taperOpacityStrength=clamp(Double(archive["pencilTaperOpacity"] ?? "") ?? 0,0,1)
                        advanced.smoothEndTaper=true;reset += 1
                    }
                }
                control("Taper size strength", optional(\.taperSizeStrength, 1), 0...1)
                control("Taper opacity strength", optional(\.taperOpacityStrength, 0), 0...1)
                    Toggle("Smooth ending taper",isOn:Binding(get:{advanced.smoothEndTaper ?? false},set:{advanced.smoothEndTaper=$0;reset += 1}))
                    control("Tilt opacity",optional(\.tiltOpacity,0),0...1);control("Speed opacity",optional(\.speedOpacity,0),0...1);control("Signed speed size",optional(\.signedSpeedSize,advanced.speed),-1...1);control("Size pressure",$sizeResponse,0...1);control("Ink pressure",$opacityResponse,0...1);Toggle("Pressure size",isOn:$pressure);Toggle("Pressure opacity",isOn:$pressureOpacity);Toggle("Barrel roll",isOn:$roll)
                }else if category=="Texture" {
                    HStack{Button("Shape image"){pickingReference=false;pickingGrain=false;picking=true};Button("Grain image"){pickingReference=false;pickingGrain=true;picking=true};Button("Remove grain"){grain=nil;textured=false;reset += 1}}
                    control("Grain scale",$scale,0.1...32);control("Grain depth",$grainDepth,0...1);Toggle("Invert grain",isOn:$grainInvert);Toggle("Grain",isOn:$textured);Toggle("Moving grain",isOn:$moving);Toggle("Invert shape",isOn:$invert)
                control("Grain zoom", optional(\.grainZoom, 0), 0...1)
                control(advanced.documentedGrain == true ? "Grain direction response" : "Grain rotation (turns)", optional(\.grainRotation, 0), -1...1)
                if advanced.documentedGrain == true { control("Grain movement (drag → roll)", optional(\.grainMovement, 1), 0...1); Text("Grain zoom: 0 follows size, 1 keeps size fixed. Approximate compatibility model.").font(.caption2) }
                if textured { control("Light-touch contrast", optional(\.lightTouchContrast, 0), 0...1) }
                control("Grain contrast", optional(\.grainContrast, 1), 0.25...4)
                }else{
                if let archive = native?.sourceProperties ?? (zip != nil ? brush.properties : nil), archive["dynamicsMix"] != nil {
                    Button("Try archive wet settings (approx.)") {
                        advanced.wetMix=clamp(Double(archive["dynamicsMix"] ?? "") ?? 0,0,1)
                        advanced.wetDeposit=clamp(Double(archive["dynamicsLoad"] ?? "") ?? 0.65,0,1)
                        advanced.smudgeStrength=clamp(Double(archive["smudgeOpacity"] ?? "") ?? 0.65,0,1)
                        advanced.wetPressureResponse=clamp(Double(archive["dynamicsPressureMix"] ?? "") ?? 0,0,1)
                        advanced.wetPickupRadius=clamp(Double(archive["dynamicsMixSoftening"] ?? "") ?? 0.15,0,1)
                        reset += 1
                    }
                }
                control("Wet pressure response", optional(\.wetPressureResponse, 0), 0...1)
                    control("Wet pickup footprint",optional(\.wetPickupRadius,0.15),0...1);control("Wet color pickup",optional(\.wetMix,0),0...1);control("Wet paint deposit",optional(\.wetDeposit,0.65),0...1);control("Smudge strength",optional(\.smudgeStrength,0.65),0...1)
                    Text("Wet mixing samples the current layer and bypasses whole-stroke opacity masks.").font(.caption2)
                }
            }.padding(.horizontal, 4) }.frame(minHeight: 100,maxHeight: .infinity)
            if renderingMethod != .solidVector || !allowsVector {HStack { Button("Calibration strokes") { calibration += 1 }; Text("Repeatable pressure test").font(.caption) }}
            HStack { Button("Reference image") { pickingReference=true;picking=true }; if reference != nil { Button("Remove") { reference=nil } } }
            if let notes=native?.sourceProperties?["kritaImportNotes"] { Text(notes).font(.caption2).foregroundStyle(.secondary) }
            if let properties = native?.sourceProperties ?? (zip != nil ? brush.properties : nil) {
                DisclosureGroup("Imported settings") {
                    ScrollView { VStack(alignment: .leading, spacing: 4) {
                        ForEach(Self.diagnosticKeys, id: \.self) { key in
                            if let value = properties[key] { HStack { Text(key); Spacer(); Text(value).monospacedDigit() }.font(.caption2) }
                        }
                        Text("Archive values are not exact Procreate rendering instructions.").font(.caption2).foregroundStyle(.secondary)
                    } }.frame(maxHeight: 110)
                }.font(.caption)
            }
        }.padding(10).grimoireSheetSurface().navigationTitle(brush.name).navigationBarTitleDisplayMode(.inline).toolbar { Button("Use brush") { do { onUse(try snapshot()) } catch { message = error.localizedDescription } }; Button("Clear") { reset += 1 }; if zip != nil { Button("Inspect") { inspect = true } }; Button("Save copy") { do { let b = try snapshot(); onSave(b); message = "Saved " + b.name } catch { message = error.localizedDescription } }; Button("Export") { do { document = BrushDocument(brush: try snapshot()); exporting = true } catch { message = error.localizedDescription } } }
        .sheet(isPresented: $inspect) { if let zip { NavigationStack { Inspector(zip: zip, brush: brush).toolbar { Button("Done") { inspect = false } } } } }
        .task { restore(); ready = true; if autoUse { do { onUse(try snapshot()) } catch { message = error.localizedDescription } } }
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
                shape = Self.archiveImage("Shape.png", for: brush, in: zip)
                grain = Self.archiveImage("Grain.png", for: brush, in: zip)
                preview = Self.archiveImage("QuickLook/Thumbnail.png", for: brush, in: zip)
            } else {
                shape = NativeBrush.roundShape()
                grain = nil
                preview = nil
            }
            invert = shape.map(Self.lightBorder) ?? false
            if zip != nil, let source = shape { shape = Self.squareShape(source, lightBackground: invert) }
            let settings = Self.importSettings(brush.properties, hasGrain: grain != nil, archive: zip != nil, invert: invert)
            applySettings(settings)
        }
        reset += 1
    }
    func snapshot() throws -> NativeBrush {
        guard let data = shape?.pngData(), !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw StudioError.invalid }
        return NativeBrush(version: 2, name: name, shape: data, grain: grain?.pngData(), settings: BrushSettings(size: size, opacity: opacity, spacing: spacing, scale: scale, grainDepth: grainDepth, grainInvert: grainInvert, sizeResponse: sizeResponse, opacityResponse: opacityResponse, smoothing: smoothing, textured: textured, pressure: pressure, pressureOpacity: pressureOpacity, roll: roll, moving: moving, invert: invert, advanced: advanced), sourceProperties: native?.sourceProperties ?? (zip != nil ? brush.properties : nil), sourcePreview: native?.sourcePreview ?? preview?.pngData(),renderingMethod:allowsVector ? renderingMethod:.automatic)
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
        roll = settings.roll
        moving = settings.moving
        invert = settings.invert
        advanced = settings.advanced ?? AdvancedDynamics()
    }

    static func archiveImage(_ file: String, for brush: Brush, in zip: ZipReader) -> UIImage? {
        guard let data = try? zip.read(brush.id + file) else { return nil }
        return UIImage(data: data)
    }

    static func importSettings(_ properties: [String: String], hasGrain: Bool, archive: Bool, invert: Bool) -> BrushSettings {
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
        settings.opacity = clamp(number("paintOpacity",1),0.05,1)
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
            settings.grainDepth = BrushCompatibility.importedGrainDepth(properties["textureDepth"], hasGrain: settings.textured)
        }
        advanced.shapeScatter = clamp(number("shapeScatter",0),0,1)
        advanced.shapeRotation = clamp(number("shapeRotation",0),-1,1)
        advanced.sizeJitter = clamp(number("dynamicsJitterSize",0),0,1)
        advanced.scatter = clamp(number("plotJitter",0),0,1)
        advanced.flow = clamp(number("dynamicsGlazeFlow",1),0.05,1)
        advanced.tilt = clamp(number("dynamicsTiltSize",0),0,1)
        advanced.speed = clamp(number("dynamicsSpeedSize",0),0,1)
        settings.smoothing = clamp(number("plotSmoothing",0.15),0,0.85)
        settings.advanced = advanced
        return settings
    }
    static let diagnosticKeys = ["paintSize", "minSize", "maxSize", "paintOpacity", "plotSpacing", "textureScale", "textureMovement", "textureRotation", "textureZoom", "shapeInverted", "textureOrientation", "shapeOrientation", "shapeRotation", "shapeScatter", "shapeFilterMode", "dynamicsRenderType", "blendMode", "blendGammaCorrect", "maxOpacity", "minOpacity", "dynamicsGlazeFlow", "dynamicsPressureSize", "dynamicsPressureOpacity", "dynamicsTiltOpacity", "dynamicsSpeedOpacity", "dynamicsSpeedSize", "dynamicsMix", "dynamicsLoad", "dynamicsPressureMix", "dynamicsWetAccumulation", "dynamicsSmudgeAccumulation", "smudgeOpacity", "dynamicsMixSoftening"]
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
    func control(_ name: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View { HStack { Text(name).font(.caption).frame(width: 72, alignment: .leading); Slider(value: value, in: range); Text(String(format: "%.2f", value.wrappedValue)).font(.caption.monospacedDigit()).frame(width: 42) } }
}
