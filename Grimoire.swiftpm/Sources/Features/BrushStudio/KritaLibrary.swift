import Foundation
import UIKit
import Compression
import ImageIO

/// A Krita preset's thumbnail is not a brush tip. Only supported tips are
/// converted. Original archives remain in BrushArchiveStore.
struct KritaCollection {
    let name: String
    let brushes: [NativeBrush]
    let skipped: [String]
    static func supports(_ url: URL) -> Bool { ["kpp","bundle"].contains(url.pathExtension.lowercased()) }
    init(url: URL) throws {
        name=url.deletingPathExtension().lastPathComponent
        var output:[NativeBrush]=[], failures:[String]=[]
        if url.pathExtension.lowercased() == "kpp" {
            let data=try Data(contentsOf:url,options:.mappedIfSafe)
            output=[try Self.convert(data,zip:nil)]
        } else {
            let zip=try ZipReader(url)
            let paths=zip.entries.keys.filter { $0.lowercased().hasSuffix(".kpp") && !$0.hasPrefix("__MACOSX/") }.sorted()
            guard !paths.isEmpty, paths.count <= 512 else { throw KritaImportError.invalid("bundle must contain 1–512 presets") }
            var usedBytes = 0
            for path in paths {
                do {
                    guard let data=try zip.read(path) else { throw KritaImportError.invalid("missing preset") }
                    let brush=try Self.convert(data,zip:zip)
                    let brushBytes = Self.resourceBytes(brush)
                    guard usedBytes + brushBytes <= 96_000_000 else { throw KritaImportError.unsupported("collection memory budget reached") }
                    output.append(brush)
                    usedBytes += brushBytes
                } catch { failures.append("\((path as NSString).lastPathComponent): \(error.localizedDescription)") }
            }
        }
        guard !output.isEmpty else { throw KritaImportError.unsupported(failures.first ?? "no supported pixel presets") }
        brushes=output; skipped=failures
    }
    private static func inflate(_ data:Data) throws -> Data {
        // PNG zTXt uses a zlib wrapper; Apple's COMPRESSION_ZLIB uses raw DEFLATE.
        guard data.count >= 6 else { throw KritaImportError.invalid("compressed metadata") }
        let b=[UInt8](data.prefix(2))
        guard b[0]&15 == 8, (Int(b[0])*256+Int(b[1]))%31 == 0, b[1]&32 == 0 else { throw KritaImportError.invalid("zlib header") }
        let input=Data(data.dropFirst(2).dropLast(4))
        var output=Data(count:4_000_001)
        let count=output.withUnsafeMutableBytes { dst in input.withUnsafeBytes { src -> Int in
            guard let d=dst.bindMemory(to:UInt8.self).baseAddress,let s=src.bindMemory(to:UInt8.self).baseAddress else { return 0 }
            return compression_decode_buffer(d,dst.count,s,src.count,nil,COMPRESSION_ZLIB)
        } }
        guard count > 0,count <= 4_000_000 else { throw KritaImportError.invalid("compressed XML size") }
        output.count=count; return output
    }
    private static func maskPNG(_ values: [UInt8], width:Int,height:Int) throws -> Data {
        guard values.count == width*height else { throw KritaImportError.invalid("brush mask dimensions") }
        var rgba=Data(count:values.count*4)
        rgba.withUnsafeMutableBytes { raw in
            let bytes=raw.bindMemory(to:UInt8.self)
            for (i,v) in values.enumerated() { let j=i*4;bytes[j]=v;bytes[j+1]=v;bytes[j+2]=v;bytes[j+3]=255 }
        }
        guard let provider=CGDataProvider(data:rgba as CFData),let cg=CGImage(width:width,height:height,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue).union(.byteOrder32Big),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent),let png=UIImage(cgImage:cg).pngData() else { throw KritaImportError.invalid("brush mask") }
        return png
    }
    private static func procedural(_ p:KritaPreset) throws -> Data {
        let n=256
        let pixels=(0..<(n*n)).map { i -> UInt8 in
            let x=2*(Double(i%n)+0.5)/Double(n)-1,y=2*(Double(i/n)+0.5)/Double(n)-1
            return UInt8((255*p.maskValue(x:x,y:y,edge:2/Double(n))).rounded())
        }
        return try maskPNG(pixels,width:n,height:n)
    }
    private static func externalTip(_ data:Data, filename:String) throws -> (Data,Int) {
        if ["gbr", "gih"].contains(URL(fileURLWithPath: filename).pathExtension.lowercased()) {
            let tip = try KritaImageTip.decode(data, filename: filename)
            guard let frame = tip.frames.first else { throw KritaImportError.invalid("empty image tip") }
            return (try maskPNG(frame.squareCoverage, width: frame.side, height: frame.side), frame.side)
        }
        guard filename.lowercased().hasSuffix(".png"),let source=CGImageSourceCreateWithData(data as CFData,nil),let info=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],let w=info[kCGImagePropertyPixelWidth] as? Int,let h=info[kCGImagePropertyPixelHeight] as? Int,w>0,h>0,w<=2048,h<=2048,let cg=CGImageSourceCreateImageAtIndex(source,0,nil) else { throw KritaImportError.unsupported("expected a PNG, grayscale GBR or grayscale GIH tip up to 2048 px") }
        let side=max(w,h); var rgba=[UInt8](repeating:0,count:side*side*4)
        let ok=rgba.withUnsafeMutableBytes { ptr -> Bool in
            guard let ctx=CGContext(data:ptr.baseAddress,width:side,height:side,bitsPerComponent:8,bytesPerRow:side*4,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue|CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
            ctx.draw(cg,in:CGRect(x:CGFloat(side-w)/2,y:CGFloat(side-h)/2,width:CGFloat(w),height:CGFloat(h))); return true
        }
        guard ok else { throw KritaImportError.invalid("PNG tip") }
        // Krita's monochrome image tip is black ink on white/transparent background.
        let mask=(0..<(side*side)).map { i -> UInt8 in
            let j=i*4,lum=(299*Int(rgba[j])+587*Int(rgba[j+1])+114*Int(rgba[j+2]))/1000
            return UInt8(max(0,Int(rgba[j+3])-lum))
        }
        guard mask.contains(where:{$0>0}) else { throw KritaImportError.unsupported("empty monochrome tip") }
        return (try maskPNG(mask,width:side,height:side),side)
    }
    private static func resourceBytes(_ brush: NativeBrush) -> Int {
        brush.shape.count + (brush.grain?.count ?? 0) + (brush.sourcePreview?.count ?? 0)
    }

    private static func bundledResource(_ filename: String, directory: String, in zip: ZipReader) throws -> Data {
        let basename = (filename as NSString).lastPathComponent
        let paths = zip.entries.keys.filter {
            $0.split(separator: "/").dropLast().last?.lowercased() == directory &&
            ($0 as NSString).lastPathComponent == basename
        }
        guard paths.count == 1, let bytes = try zip.read(paths[0]) else {
            throw KritaImportError.unsupported("missing or ambiguous resource \(basename)")
        }
        return bytes
    }

    private static func grainImage(_ data: Data, preset: KritaPreset) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int,
              (1...2048).contains(width), (1...2048).contains(height),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw KritaImportError.invalid("grain image")
        }
        let prefix = "Texture/Pattern/"
        let brightness = preset.limit(preset.number(preset.properties[prefix + "Brightness"], 0), -1, 1)
        let contrast = preset.limit(preset.number(preset.properties[prefix + "Contrast"], 1), 0, 4)
        let inverted = preset.enabled(prefix + "Invert")
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let read = pixels.withUnsafeMutableBytes { bytes -> Bool in
            let format = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: format) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height)))
            return true
        }
        guard read else { throw KritaImportError.invalid("grain pixels") }
        let mask: [UInt8] = (0..<(width * height)).map { index in
            let offset = index * 4
            let values = (Double(pixels[offset]), Double(pixels[offset + 1]), Double(pixels[offset + 2]))
            let luma = (0.299 * values.0 + 0.587 * values.1 + 0.114 * values.2) / 255
            let alpha = Double(pixels[offset + 3]) / 255
            let value = inverted ? 1 - luma : luma + 1 - alpha
            let adjusted = preset.limit((value - 0.5) * contrast + 0.5 + brightness, 0, 1)
            return UInt8((adjusted * 255).rounded())
        }
        return try maskPNG(mask, width: width, height: height)
    }

    private static func convert(_ data: Data, zip: ZipReader?) throws -> NativeBrush {
        let xml = try KritaPNGText.preset(data, inflate: inflate)
        let preset = try KritaPreset.parse(xml)
        let shape: Data
        let diameter: Double
        var notes = preset.warnings
        if preset.isAuto {
            shape = try procedural(preset)
            diameter = preset.diameter
        } else {
            guard let filename = preset.filename, let zip else {
                throw KritaImportError.unsupported("external tip; import a bundle containing the tip")
            }
            let bytes = try bundledResource(filename, directory: "brushes", in: zip)
            let tip = try externalTip(bytes, filename: filename)
            shape = tip.0
            diameter = Double(tip.1) * preset.limit(preset.number(preset.tip["scale"], 1), 0.01, 8)
            if filename.lowercased().hasSuffix(".gih") {
                notes.append("Animated tip uses its first frame")
            }
        }

        var grain: Data?
        if let filename = preset.patternFilename {
            do {
                guard let zip else { throw KritaImportError.unsupported("pattern needs its bundle") }
                let bytes = try bundledResource(filename, directory: "patterns", in: zip)
                grain = try grainImage(bytes, preset: preset)
            } catch {
                notes.append("Could not load pattern \(filename)")
            }
        }
        var advanced = AdvancedDynamics()
        advanced.adaptiveInput = true
        advanced.flow = preset.flow
        advanced.pressureSizeCurve = preset.pressureCurve("Size")
        advanced.pressureOpacityCurve = preset.pressureCurve("Opacity")
        advanced.pressureFlowCurve = preset.pressureCurve("Flow")
        advanced.tiltSizeCurve = preset.declinationCurve("Size")
        advanced.tiltOpacityCurve = preset.declinationCurve("Opacity")
        advanced.tiltFlowCurve = preset.declinationCurve("Flow")
        advanced.pressureGrainCurve = preset.pressureCurve("Texture/Strength/")
        advanced.accumulation = preset.wash ? .glazeStroke : .legacy
        advanced.fixedTipAngle = (preset.angle + preset.rotationDrawingAngleOffset).truncatingRemainder(dividingBy: 2 * .pi)
        advanced.shapeAzimuth = preset.rotationSensors.contains("ascension") ? true : nil
        advanced.shapeRotation = preset.rotationSensors.contains("drawingangle") ? 1 : nil
        if grain != nil && preset.properties["Texture/Pattern/TexturingMode"] == "1" { advanced.subtractGrain = true }

        let density = preset.limit(preset.number(preset.tip["density"], 1), 0, 1)
        if preset.isAuto && density < 1 {
            advanced.flow = max(0.05, advanced.flow * density)
        }
        var tool: String?
        if preset.isEraser {
            tool = "eraser"
        } else if preset.isColorSmudge {
            let rate = preset.limit(preset.number(preset.properties["SmudgeRateValue"], 0.65), 0, 1)
            let deposit = preset.limit(preset.number(preset.properties["ColorRateValue"], 1), 0, 1)
            advanced.wetMix = rate
            advanced.wetDeposit = deposit
            advanced.wetPickupRadius = preset.limit(preset.number(preset.properties["SmudgeRadiusValue"], 0.15), 0, 1)
            if deposit == 0 { tool = "smudge" }
        }

        let size = preset.limit(diameter * 72 / 300, 0.5, 960)
        let keys = ["brush_definition", "OpacityValue", "FlowValue", "PaintOpAction", "SizeSensor",
                    "OpacitySensor", "FlowSensor", "RotationSensor", "CompositeOp", "requiredBrushFile"]
        var properties = preset.properties.filter { keys.contains($0.key) && $0.value.utf8.count <= 16_384 }
        properties["sourceFormat"] = "Krita KPP"
        properties["kritaTool"] = tool
        properties["kritaImportNotes"] = (notes + ["Approximate Krita pixel and smudge settings"]).joined(separator: "\n")
        properties["maxSize"] = String(max(1, size / 120))
        let grainScale = preset.limit(preset.number(preset.properties["Texture/Pattern/Scale"], 1) * 72 / 300, 0.1, 32)
        let depth = preset.limit(preset.number(preset.properties["Texture/Strength/Value"], 1), 0, 1)
        let settings = BrushSettings(
            size: size, opacity: preset.opacity, spacing: preset.spacing, scale: grainScale,
            grainDepth: grain == nil ? 0 : depth, grainInvert: false, sizeResponse: 1, opacityResponse: 1,
            smoothing: 0.15, textured: grain != nil, pressure: advanced.pressureSizeCurve != nil,
            pressureOpacity: advanced.pressureOpacityCurve != nil, roll: false,
            moving: false, invert: false, advanced: advanced
        )
        // Retain a thumbnail without embedded XML or resource metadata.
        let preview: Data?
        if let source = CGImageSourceCreateWithData(data as CFData, nil),
           let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, [
               kCGImageSourceCreateThumbnailFromImageAlways: true,
               kCGImageSourceThumbnailMaxPixelSize: 200
           ] as CFDictionary) {
            preview = UIImage(cgImage: thumbnail).pngData()
        } else {
            preview = nil
        }
        return NativeBrush(version: 2, name: preset.name, shape: shape, grain: grain, settings: settings,
                           sourceProperties: properties, sourcePreview: preview)
    }
}
