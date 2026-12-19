import SwiftUI
import UIKit
import UniformTypeIdentifiers
struct AdvancedDynamics: Codable, Equatable {
    var startTaper = 0.0; var endTaper = 0.0; var scatter = 0.0
    var shapeScatter: Double? = nil; var shapeRotation: Double? = nil; var sizeJitter: Double? = nil
    var pressureSizeCurve: [BrushPressurePoint]? = nil; var pressureOpacityCurve: [BrushPressurePoint]? = nil
    var documentedGrain: Bool? = nil; var grainMovement: Double? = nil; var opacityJitter: Double? = nil; var shapeAzimuth: Bool? = nil; var shapeRandomise: Bool? = nil
    // Optional fields keep old brushes and recorded artwork readable.
    var adaptiveInput: Bool? = nil
    var fineStrokeSpacing: Bool? = nil
    var pressureFlowCurve: [BrushPressurePoint]? = nil
    var tiltSizeCurve: [BrushPressurePoint]? = nil
    var tiltOpacityCurve: [BrushPressurePoint]? = nil
    var tiltFlowCurve: [BrushPressurePoint]? = nil
    var pressureGrainCurve: [BrushPressurePoint]? = nil
    var lightTouchContrast: Double? = nil
    var subtractGrain: Bool? = nil
    var fixedTipAngle: Double? = nil
    var pressureSmoothingMS: Double? = nil; var velocitySmoothingMS: Double? = nil
    var accumulation: BrushAccumulation? = nil
    var grainZoom: Double? = nil; var grainRotation: Double? = nil; var grainContrast: Double? = nil
    /// Added to the grain after contrast, so a grain's range can be stretched to 0...1 (KAN-84).
    var grainOffset: Double? = nil
    var tiltOpacity: Double? = nil; var speedOpacity: Double? = nil; var sizeCalibration: Double? = nil
    var signedSpeedSize: Double? = nil
    var wetPickupRadius: Double? = nil; var wetPressureResponse: Double? = nil; var smoothEndTaper: Bool? = nil
    var taperSizeStrength: Double? = nil; var taperOpacityStrength: Double? = nil
    var wetMix: Double? = nil; var wetDeposit: Double? = nil; var smudgeStrength: Double? = nil
    var pressureGamma = 1.0; var tilt = 0.0; var speed = 0.0; var flow = 1.0
    var qualityValid: Bool {
        let settings: [(Double?, ClosedRange<Double>)] = [(lightTouchContrast,0...1),(fixedTipAngle,(-2 * Double.pi)...(2 * Double.pi)),(pressureSmoothingMS,0...40),(velocitySmoothingMS,0...80),(grainZoom,0...1),(grainRotation,-1...1),(grainContrast,0.25...4),(grainOffset,-4...4),(tiltOpacity,0...1),(speedOpacity,0...1),(sizeCalibration,0.25...4),(signedSpeedSize,-1...1),(wetPickupRadius,0...1),(wetPressureResponse,0...1),(taperSizeStrength,0...1),(taperOpacityStrength,0...1),(wetMix,0...1),(wetDeposit,0...1),(smudgeStrength,0...1)]
        return settings.allSatisfy { value, range in value.map { $0.isFinite && range.contains($0) } ?? true }
    }
    var valid: Bool { qualityValid && (0...100).contains(startTaper) && (0...100).contains(endTaper) && (0...1).contains(scatter) && (0.25...4).contains(pressureGamma) && (0...1).contains(tilt) && (0...1).contains(speed) && (0.05...1).contains(flow) }
}
struct BrushSettings: Codable, Equatable {
    var size, opacity, spacing, scale, grainDepth: Double
    var grainInvert: Bool
    var sizeResponse, opacityResponse, smoothing: Double
    var textured, pressure, pressureOpacity, roll, moving, invert: Bool
    var advanced: AdvancedDynamics? = nil
    /// Set once the roll toggle has been saved from Brush Studio, so `roll` is the person's choice.
    var rollChosen: Bool? = nil
    /// Whether barrel roll turns the tip. Imported brushes came in with roll off; those whose tip
    /// follows the Pencil's direction (Procreate's Azimuth) also turn with roll on Apple Pencil Pro,
    /// until the person sets it themselves.
    var followsRoll: Bool { rollChosen == true ? roll : (roll || advanced?.shapeAzimuth == true) }
}
enum StudioError: LocalizedError { case invalid; var errorDescription: String? { "Invalid brush name, texture or unsupported brush version." } }
struct NativeBrush: Codable, Identifiable, Equatable {
    var version = 1
    var id = UUID()
    var name: String
    var shape: Data
    var grain: Data?
    var settings: BrushSettings
    var sourceProperties: [String:String]? = nil
    var sourcePreview: Data? = nil
    var renderingMethod:BrushRenderingMethod? = nil
    var isImportedEraser: Bool { sourceProperties?["kritaTool"] == "eraser" }
    var isImportedSmudger: Bool { sourceProperties?["kritaTool"] == "smudge" }
    var vectorProfile:VectorBrushProfile {var p=VectorBrushProfile(name:name,size:settings.size,opacity:settings.opacity,pressureGamma:settings.advanced?.pressureGamma ?? 1,response:settings.sizeResponse,pressureEnabled:settings.pressure,curve:settings.advanced?.pressureSizeCurve);p.nib=vectorNib;return p}
    /// A long, thin tip becomes a flat vector nib with the same angle and Pencil following.
    var vectorNib:VectorNib? {
        let advanced=settings.advanced
        let turns=advanced?.shapeAzimuth == true
        guard turns || advanced?.fixedTipAngle != nil, let extent=Self.tipExtent(shape, invert:settings.invert) else{return nil}
        return VectorNib.fromTip(width:extent.width,height:extent.height,offset:advanced?.fixedTipAngle ?? 0,followsAzimuth:turns)
    }
    static func tipExtent(_ data:Data, invert:Bool)->CGSize? {
        guard let image=UIImage(data:data)?.cgImage else{return nil}
        let w=min(512,image.width),h=min(512,image.height)
        var pixels=[UInt8](repeating:0,count:w*h)
        let drawn=pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let c=CGContext(data:buffer.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w,space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue) else{return false}
            c.draw(image,in:CGRect(x:0,y:0,width:w,height:h));return true
        }
        guard drawn else{return nil}
        var minX=w,maxX = -1,minY=h,maxY = -1
        for y in 0..<h { for x in 0..<w where (invert ? 255-Int(pixels[y*w+x]) : Int(pixels[y*w+x])) >= 128 { minX=min(minX,x);maxX=max(maxX,x);minY=min(minY,y);maxY=max(maxY,y) } }
        guard maxX>=minX,maxY>=minY else{return nil}
        return CGSize(width:CGFloat(maxX-minX+1),height:CGFloat(maxY-minY+1))
    }
    var sizeRange: BrushControlRange {
        BrushControlRange(minimum: sourceProperties?["minSize"].flatMap(Double.init), maximum: sourceProperties?["maxSize"].flatMap(Double.init))
    }
    static var folder: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("StudioBrushes", isDirectory: true) }
    static func decode(_ data: Data) throws -> NativeBrush {
        let b = try JSONDecoder().decode(Self.self, from: data)
        let p = b.settings
        guard (b.version == 1 || b.version == 2), (p.advanced?.valid ?? true), !b.name.isEmpty, UIImage(data: b.shape)?.cgImage != nil, b.grain.map({ UIImage(data: $0)?.cgImage != nil }) ?? true, (0.5...961).contains(p.size), (0.05...1).contains(p.opacity), (0...0.8).contains(p.spacing), (0.1...32).contains(p.scale), (0...1).contains(p.grainDepth), (0...1).contains(p.sizeResponse), (0...1).contains(p.opacityResponse), (0...0.85).contains(p.smoothing) else { throw StudioError.invalid }; return b
    }
    func save() throws { try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true); try JSONEncoder().encode(self).write(to: Self.folder.appendingPathComponent(id.uuidString).appendingPathExtension("grimoirebrush"), options: .atomic) }
    static func loadAll() -> [Self] { ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []).compactMap { url in guard let data = try? Data(contentsOf: url) else { return nil }; return try? decode(data) }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } }
    static func roundShape() -> UIImage { UIGraphicsImageRenderer(size: CGSize(width: 256, height: 256)).image { c in UIColor.black.setFill(); c.fill(CGRect(x: 0,y: 0,width: 256,height: 256)); UIColor.white.setFill(); c.cgContext.fillEllipse(in: CGRect(x: 8,y: 8,width: 240,height: 240)) } }
}
extension UTType { static var grimoireBrush: UTType { UTType(exportedAs: "com.grimoire.brush", conformingTo: .json) } }
struct BrushDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json, .grimoireBrush] }
    var data = Data()
    init() {}
    init(brush: NativeBrush) { data = (try? JSONEncoder().encode(brush)) ?? Data() }
    init(configuration: ReadConfiguration) throws { guard let data = configuration.file.regularFileContents else { throw StudioError.invalid }; self.data = data }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
