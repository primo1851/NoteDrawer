import SwiftUI
import UIKit
import PencilKit
import ImageIO
import UniformTypeIdentifiers

/// Colour disc in the spirit of a painting app: hue around the edge, saturation toward the centre,
/// and brightness on a gradient bar that also darkens the disc.
struct HueWheel: View {
    @Binding var color: Color
    var diameter: CGFloat = 220
    @State private var hue = 0.0
    @State private var saturation = 1.0
    @State private var brightness = 1.0
    @State private var lastSet: Color? = nil

    var body: some View {
        VStack(spacing: 14) {
            disc
            BrightnessBar(hue: hue, saturation: saturation, brightness: $brightness) { update() }
        }
        .onAppear { sync(from: color) }
        .onChange(of: color) { _, newValue in
            if newValue != lastSet { sync(from: newValue) }
        }
    }

    private var hueColors: [Color] {
        (0...12).map { Color(hue: Double($0) / 12, saturation: 1, brightness: 1) }
    }

    private var disc: some View {
        GeometryReader { g in
            let r = min(g.size.width, g.size.height) / 2
            let angle = hue * 2 * Double.pi
            let knobX = g.size.width / 2 + CGFloat(cos(angle) * saturation) * r
            let knobY = g.size.height / 2 + CGFloat(sin(angle) * saturation) * r
            ZStack {
                Circle().fill(AngularGradient(colors: hueColors, center: .center))
                Circle().fill(RadialGradient(colors: [.white, .white.opacity(0)], center: .center,
                                             startRadius: 0, endRadius: r))
                Circle().fill(Color.black.opacity(1 - brightness))
                Circle().strokeBorder(ReleaseAppearance.border, lineWidth: 1)
                knob.position(x: knobX, y: knobY)
            }
            .contentShape(Circle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                let x = Double(v.location.x - g.size.width / 2)
                let y = Double(v.location.y - g.size.height / 2)
                hue = (atan2(y, x) / (2 * Double.pi) + 1).truncatingRemainder(dividingBy: 1)
                saturation = min(1, hypot(x, y) / Double(max(1, r)))
                update()
            })
        }
        .frame(width: diameter, height: diameter)
        .frame(maxWidth: .infinity)
        .accessibilityElement()
        .accessibilityLabel("Color wheel")
        .accessibilityValue(wheelDescription)
        .accessibilityHint("Swipe up or down to change the hue.")
        .accessibilityAdjustableAction { direction in
            let step = 1.0 / 24
            if direction == .increment { hue = (hue + step).truncatingRemainder(dividingBy: 1) }
            if direction == .decrement { hue = (hue - step + 1).truncatingRemainder(dividingBy: 1) }
            if saturation < 0.2 { saturation = 0.8 }
            update()
        }
    }

    private var knob: some View {
        Circle()
            .fill(Color(hue: hue, saturation: saturation, brightness: brightness))
            .frame(width: 28, height: 28)
            .overlay(Circle().strokeBorder(.white, lineWidth: 3))
            .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
            .allowsHitTesting(false)
    }

    private var wheelDescription: String {
        let degrees = Int((hue * 360).rounded())
        let sat = Int((saturation * 100).rounded())
        return "Hue \(degrees) degrees, saturation \(sat) percent"
    }

    private func sync(from value: Color) {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(value).getHue(&h, saturation: &s, brightness: &b, alpha: &a) else { return }
        if s > 0.01 { hue = Double(h) }
        saturation = Double(s)
        brightness = Double(b)
    }

    private func update() {
        let next = Color(hue: hue, saturation: saturation, brightness: brightness)
        lastSet = next
        color = next
    }
}

/// Brightness bar drawn as a gradient from black to the fully lit colour.
struct BrightnessBar: View {
    var hue: Double
    var saturation: Double
    @Binding var brightness: Double
    var onChange: () -> Void

    var body: some View {
        GeometryReader { g in
            let width = max(1, g.size.width - 28)
            let x = 14 + CGFloat(brightness) * width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(colors: [.black, Color(hue: hue, saturation: saturation, brightness: 1)],
                                         startPoint: .leading, endPoint: .trailing))
                    .overlay(Capsule().strokeBorder(ReleaseAppearance.border, lineWidth: 1))
                    .frame(height: 22)
                Circle()
                    .fill(Color(hue: hue, saturation: saturation, brightness: brightness))
                    .frame(width: 28, height: 28)
                    .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .position(x: x, y: g.size.height / 2)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                let value = Double((v.location.x - 14) / width)
                brightness = min(1, max(0, value))
                onChange()
            })
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityLabel("Brightness")
        .accessibilityValue("\(Int((brightness * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            if direction == .increment { brightness = min(1, brightness + 0.05) }
            if direction == .decrement { brightness = max(0, brightness - 0.05) }
            onChange()
        }
    }
}

// Advanced raster export uses the same Metal pipeline as the canvas.
@MainActor enum ProofExport {
    static func rect(_ p:DomainPage)->CGRect { CGRect(x:0,y:0,width:p.width,height:p.height) }
    static func png(_ p:DomainPage, includePaper: Bool = true, includeGuides: Bool = false)->Data? {
        let interval = RenderingDiagnostics.signposter.beginInterval("PNG export")
        defer { RenderingDiagnostics.signposter.endInterval("PNG export", interval) }
        guard let pixels=p.rasterPixels else { return nil }
        guard let space=CGColorSpace(name:p.exportProfile == .displayP3 ? CGColorSpace.displayP3 : CGColorSpace.sRGB),let converted=CGContext(data:nil,width:pixels.width,height:pixels.height,bitsPerComponent:8,bytesPerRow:0,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return nil}
        converted.translateBy(x:0,y:CGFloat(pixels.height));converted.scaleBy(x:CGFloat(pixels.width)/CGFloat(p.width),y:-CGFloat(pixels.height)/CGFloat(p.height))
        var failed=false
        UIGraphicsPushContext(converted)
        if includePaper {
            draw(p, converted, onFailure: { failed = true })
            if includeGuides { drawGuides(p, in: converted) }
        } else {
            drawLayers(p.layers, page: p, context: converted, previewPixels: nil,
                       highPrecision: false, onFailure: { failed = true })
        }
        UIGraphicsPopContext()
        guard !failed,let cg=converted.makeImage() else{return nil}
        let output=NSMutableData()
        guard let destination=CGImageDestinationCreateWithData(output as CFMutableData,UTType.png.identifier as CFString,1,nil) else {return nil}
        let properties=[kCGImagePropertyDPIWidth:Double(p.effectiveDPI),kCGImagePropertyDPIHeight:Double(p.effectiveDPI)] as CFDictionary
        CGImageDestinationAddImage(destination,cg,properties)
        guard CGImageDestinationFinalize(destination) else { return nil }
        let data = output as Data
        return ProfessionalColor.matchesPNG(data, pixels: pixels, depth: 8) ? data : nil
    }
    static func pdf(_ pages:[DomainPage], includeGuides: Bool = false)->Data? {
        guard let first=pages.first else{return nil}
        let interval = RenderingDiagnostics.signposter.beginInterval("PDF export")
        defer { RenderingDiagnostics.signposter.endInterval("PDF export", interval) }
        var failed=false
        let data=UIGraphicsPDFRenderer(bounds:rect(first)).pdfData { renderer in
            for p in pages { autoreleasepool { renderer.beginPage(withBounds:rect(p),pageInfo:[:]);draw(p,renderer.cgContext,onFailure:{failed=true}); if includeGuides { drawGuides(p, in: renderer.cgContext) } } }
        }
        guard !failed, let provider = CGDataProvider(data: data as CFData),
              let document = CGPDFDocument(provider), document.numberOfPages == pages.count else { return nil }
        for (index, page) in pages.enumerated() {
            guard let output = document.page(at: index + 1) else { return nil }
            let bounds = output.getBoxRect(.mediaBox)
            guard abs(Double(bounds.width) - page.width) < 0.05,
                  abs(Double(bounds.height) - page.height) < 0.05 else { return nil }
        }
        return data
    }
    static func thumbnail(_ page: DomainPage, maxDimension: Int, includePaper: Bool = true,
                          includeGuides: Bool = false, highPrecision: Bool = false) -> UIImage? {
        let factor = Double(maxDimension) / max(page.width, page.height)
        let pixels = PagePixels(width: max(1, Int((page.width * factor).rounded())),
                                height: max(1, Int((page.height * factor).rounded())))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = includePaper
        if highPrecision { format.preferredRange = .extended }
        let size = CGSize(width: pixels.width, height: pixels.height)
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let context = renderer.cgContext
            context.scaleBy(x: size.width / CGFloat(page.width), y: size.height / CGFloat(page.height))
            if includePaper {
                draw(page, context, previewPixels: pixels, highPrecision: highPrecision)
                if includeGuides { drawGuides(page, in: context) }
            } else {
                drawLayers(page.layers, page: page, context: context, previewPixels: pixels,
                           highPrecision: highPrecision, onFailure: nil)
            }
        }
    }
    // Render a non-paint layer without its stacking opacity or transform. The
    // caller handles composition. Shared by PDF/PNG and the mixed Metal preview.
    static func drawStaticLayer(_ l:DomainLayer,in c:CGContext,bounds:CGRect,renderScale:CGFloat)->Bool {
        let data=l.payload ?? Data()
        switch l.kind {
            case .vector: if let a=try? NativeSVGArtwork.decode(data){for s in a.shapes{s.draw(in:c)}}else{return false}
            case .vectorInk: if let a=try? VectorInkArtwork.decode(data){VectorInkView.draw(a,in:c)}else{return false}
            case .ink: if let d=try? PKDrawing(data:data){d.image(from:bounds,scale:renderScale).draw(in:bounds)}else if !data.isEmpty{return false}
            case .image: if let im=UIImage(data:data),im.size.width>0,im.size.height>0 {let s=min(bounds.width/im.size.width,bounds.height/im.size.height);let w=im.size.width*s,h=im.size.height*s;im.draw(in:CGRect(x:bounds.midX-w/2,y:bounds.midY-h/2,width:w,height:h))}else if !data.isEmpty{return false}
            case .text: TextBoxRenderer.draw(String(data:data,encoding:.utf8) ?? "",style:l.textBox,in:c,bounds:bounds)
            case .geometry: let g=(try? JSONDecoder().decode(GeometryItem.self,from:data)) ?? GeometryItem();let r=CGRect(x:g.x-g.width/2,y:g.y-g.height/2,width:g.width,height:g.height);c.setStrokeColor(UIColor.black.cgColor);c.setLineWidth(3);switch g.shape{case "Circle":c.strokeEllipse(in:r);case "Line":c.move(to:CGPoint(x:r.minX,y:r.minY));c.addLine(to:CGPoint(x:r.maxX,y:r.maxY));c.strokePath();case "Triangle":c.move(to:CGPoint(x:r.midX,y:r.minY));c.addLine(to:CGPoint(x:r.maxX,y:r.maxY));c.addLine(to:CGPoint(x:r.minX,y:r.maxY));c.closePath();c.strokePath();default:c.stroke(r)}
        default:return false
        };return true
    }
    private static func drawGuides(_ page: DomainPage, in context: CGContext) {
        guard let ruling = page.ruling, ruling.valid else { return }
        let lines = ruling.paths(in: rect(page).size)
        context.saveGState()
        defer { context.restoreGState() }
        let ink = UIColor(red: 0.36, green: 0.23, blue: 0.41, alpha: 1)
        context.setStrokeColor(ink.cgColor)
        context.setAlpha(CGFloat(ruling.opacity * 0.55))
        context.setLineWidth(0.75)
        context.addPath(lines.light)
        context.strokePath()
        context.setAlpha(CGFloat(ruling.opacity))
        context.setLineWidth(1)
        context.addPath(lines.baseline)
        context.strokePath()
    }
    static func draw(_ p:DomainPage,_ c:CGContext,previewPixels:PagePixels?=nil,highPrecision:Bool=false,onFailure:(()->Void)?=nil){
        let bounds=rect(p); PaperTexture.fill(PaperFinish(stored: p.paperFinish), strength: GrainStrength(stored: p.grainPercent), in: bounds, context: c)
        if let custom=p.paperBackground {if let image=UIImage(data:custom){image.draw(in:bounds)}else{onFailure?()}}
        if let background=p.pdfBackground {if !PDFNotebook.draw(background,in:bounds,context:c){onFailure?()}}
        c.setStrokeColor(UIColor.gray.withAlphaComponent(0.24).cgColor);c.setLineWidth(0.7)
        if p.paperStyle == "Ruled" || p.paperStyle == "Grid" { for y in stride(from:CGFloat(p.guideSpacing),to:bounds.height,by:CGFloat(p.guideSpacing)){c.move(to:CGPoint(x:0,y:y));c.addLine(to:CGPoint(x:bounds.width,y:y))} }
        if p.paperStyle == "Grid" {for x in stride(from:CGFloat(p.guideSpacing),to:bounds.width,by:CGFloat(p.guideSpacing)){c.move(to:CGPoint(x:x,y:0));c.addLine(to:CGPoint(x:x,y:bounds.height))}};c.strokePath()
        if p.paperStyle == "Dotted" {c.setFillColor(UIColor.gray.withAlphaComponent(0.35).cgColor);for y in stride(from:CGFloat(p.guideSpacing),to:bounds.height,by:CGFloat(p.guideSpacing)){for x in stride(from:CGFloat(p.guideSpacing),to:bounds.width,by:CGFloat(p.guideSpacing)){c.fillEllipse(in:CGRect(x:x,y:y,width:1,height:1))}}}
        if let style = p.paperStyle, GridPaper.styles.contains(style) {
            // Triangle and polar paper (E10), clipped to the page, in prints and exports too.
            c.saveGState(); c.clip(to: bounds)
            c.translateBy(x: bounds.minX, y: bounds.minY)
            c.scaleBy(x: bounds.width / CGFloat(p.width), y: bounds.height / CGFloat(p.height))
            for line in GridPaper.lines(style: style, spacing: p.guideSpacing, width: p.width, height: p.height) {
                guard let first = line.first else { continue }
                c.move(to: first.cg)
                for point in line.dropFirst() { c.addLine(to: point.cg) }
            }
            c.setStrokeColor(UIColor.gray.withAlphaComponent(0.24).cgColor); c.setLineWidth(0.7 * CGFloat(p.width) / max(1, bounds.width))
            c.strokePath(); c.restoreGState()
        }
        drawLayers(p.layers,page:p,context:c,previewPixels:previewPixels,highPrecision:highPrecision,onFailure:onFailure)
        // Sticky notes and clipped photos lie on top of the writing.
        if let attachments=p.attachments, !attachments.isEmpty {
            c.saveGState();c.translateBy(x:bounds.minX,y:bounds.minY);c.scaleBy(x:bounds.width/CGFloat(p.width),y:bounds.height/CGFloat(p.height))
            AttachmentRenderer.draw(attachments,in:c);c.restoreGState()
        }
    }
    static func drawLayers(_ layers:[DomainLayer],page p:DomainPage,context c:CGContext,previewPixels:PagePixels?,highPrecision:Bool,onFailure:(()->Void)?){
        let bounds=rect(p)
        var baseImages:[Int:UIImage]=[:]
        for (index,l) in layers.enumerated() where l.visible && l.opacity>0 {
            guard let mode=LayerBlend.resolve(l.blendMode) else{onFailure?();continue}
            var clippingImage:UIImage?
            if l.clippedToBelow==true {
                guard let base=LayerEffects.baseIndex(layers,at:index),layers[base].visible,layers[base].opacity>0 else{continue}
                if let cached=baseImages[base]{clippingImage=cached}
                else {guard let pixels=previewPixels ?? p.rasterPixels,let image=LayerEffectRendering.isolated(layers[base],page:p,pixels:pixels,highPrecision:highPrecision) else{onFailure?();continue};baseImages=[base:image];clippingImage=image}
            }
            // The outer transparency group applies blending and opacity only once.
            c.saveGState();c.setBlendMode(mode.cgMode);c.setAlpha(CGFloat(l.opacity));c.beginTransparencyLayer(auxiliaryInfo:nil)
            if let mask=l.maskPNG,UIImage(data:mask)==nil {onFailure?()}
            c.saveGState();let t=l.transform ?? LayerTransform();c.translateBy(x:bounds.midX+CGFloat(t.x),y:bounds.midY+CGFloat(t.y));c.rotate(by:CGFloat(t.rotation * .pi/180));c.scaleBy(x:CGFloat(t.scale),y:CGFloat(t.scale));c.translateBy(x:-bounds.midX,y:-bounds.midY);c.setAlpha(1);c.setBlendMode(.normal);if let mask=l.vectorMask{c.addPath(mask.path(in:bounds));c.clip()};c.beginTransparencyLayer(auxiliaryInfo:nil)
            let data=l.payload ?? Data()
            switch l.kind {
            case .group: drawLayers(l.children,page:p,context:c,previewPixels:previewPixels,highPrecision:highPrecision,onFailure:onFailure)
            case .vector,.vectorInk,.ink,.image,.text,.geometry:
                if !drawStaticLayer(l,in:c,bounds:bounds,renderScale:previewPixels.map{CGFloat($0.width)/bounds.width} ?? CGFloat(p.rasterScale)){onFailure?()}
            case .raster:
                func stamp(_ x:Float,_ y:Float,_ r:Float,_ a:Float,_ rgba:[Float]){guard rgba.count==4,r.isFinite,r>0 else{return};c.setFillColor(UIColor(red:CGFloat(rgba[0]),green:CGFloat(rgba[1]),blue:CGFloat(rgba[2]),alpha:CGFloat(max(0,min(1,a*rgba[3])))).cgColor);c.fillEllipse(in:CGRect(x:CGFloat(x-r),y:CGFloat(y-r),width:CGFloat(r*2),height:CGFloat(r*2)))}
                let fallback=l.inkRGBA ?? [0.12,0.09,0.18,1]
                if let definition=l.brushDefinition, let brush=try? NativeBrush.decode(definition) {
                    if !data.isEmpty, (try? JSONDecoder().decode(StyledArtwork.self,from:data)) == nil, (try? JSONDecoder().decode([AdvancedDab].self,from:data)) == nil {onFailure?();break}
                    let paint=AdvancedPaintView();paint.configure(brush);paint.legacyBrush=brush
                    if fallback.count==4 {paint.inkColor=SIMD4<Float>(fallback[0],fallback[1],fallback[2],fallback[3]);paint.legacyColor=paint.inkColor}
                    paint.restoreArtwork(data)
                    if highPrecision {
                        if let pixels=previewPixels ?? p.rasterPixels,let cg=paint.highPrecisionImage(size:bounds.size,pixels:pixels) {
                            c.saveGState();c.translateBy(x:0,y:bounds.height);c.scaleBy(x:1,y:-1);c.draw(cg,in:bounds);c.restoreGState()
                        } else {onFailure?()}
                    } else if let pixels=previewPixels ?? p.rasterPixels,let image=paint.renderedImage(size:bounds.size,pixels:pixels) {image.draw(in:bounds)} else { onFailure?(); UIColor.red.setFill(); ("Advanced raster export unavailable" as NSString).draw(at:CGPoint(x:12,y:12),withAttributes:[.foregroundColor:UIColor.red,.font:UIFont.systemFont(ofSize:14)]) }
                    break
                }
                if onFailure != nil && (l.brushDefinition != nil || (!data.isEmpty && (try? JSONDecoder().decode([Dab].self,from:data)) == nil)) {onFailure?();break}
                if let a=try? JSONDecoder().decode(StyledArtwork.self,from:data){for d in a.dabs where d.erase != true {stamp(d.center.x,d.center.y,d.radius,d.alpha,d.style.flatMap{a.styles[$0]?.color} ?? fallback)}}else if let a=try? JSONDecoder().decode([AdvancedDab].self,from:data),l.brushDefinition != nil {for d in a{stamp(d.center.x,d.center.y,d.radius,d.alpha,fallback)}}else if let a=try? JSONDecoder().decode([Dab].self,from:data),!a.isEmpty {let paint=PaintView();paint.restore(a);if let pixels=previewPixels ?? p.rasterPixels,let image=paint.renderedImage(size:bounds.size,pixels:pixels){image.draw(in:bounds)}else{onFailure?();("Basic raster export unavailable" as NSString).draw(at:CGPoint(x:12,y:12),withAttributes:[.foregroundColor:UIColor.red,.font:UIFont.systemFont(ofSize:14)])}}
            };LayerMaskImage.apply(l.maskPNG,in:bounds,context:c);c.endTransparencyLayer();c.restoreGState()
            if let image=clippingImage {c.saveGState();c.setAlpha(1);c.setBlendMode(.destinationIn);image.draw(in:bounds,blendMode:.destinationIn,alpha:1);c.restoreGState()}
            c.endTransparencyLayer();c.restoreGState()
        }
    }
}

extension ProofExport {
    static func stencil(_ p:DomainPage,threshold:UInt8,invert:Bool)->Data? {
        guard let data=png(p),let source=UIImage(data:data)?.cgImage else{return nil}
        let w=source.width,h=source.height
        guard let space=CGColorSpace(name:CGColorSpace.sRGB),let c=CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else{return nil}
        c.draw(source,in:CGRect(x:0,y:0,width:w,height:h))
        guard let buffer=c.data?.assumingMemoryBound(to:UInt8.self) else{return nil}
        for i in stride(from:0,to:w*h*4,by:4) {let v=StencilThreshold.pixel(red:buffer[i],green:buffer[i+1],blue:buffer[i+2],threshold:threshold,invert:invert);buffer[i]=v;buffer[i+1]=v;buffer[i+2]=v;buffer[i+3]=255}
        guard let cg=c.makeImage() else{return nil};let output=NSMutableData()
        guard let destination=CGImageDestinationCreateWithData(output as CFMutableData,UTType.png.identifier as CFString,1,nil) else{return nil}
        let properties=[kCGImagePropertyDPIWidth:Double(p.effectiveDPI),kCGImagePropertyDPIHeight:Double(p.effectiveDPI)] as CFDictionary
        CGImageDestinationAddImage(destination,cg,properties)
        guard CGImageDestinationFinalize(destination) else { return nil }
        let result = output as Data
        return ProfessionalColor.matchesPNG(result, pixels: PagePixels(width: w, height: h), depth: 8) ? result : nil
    }
}
