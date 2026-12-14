import Foundation

// Logical drawing coordinates are PostScript points (72 per inch). Resolution
// changes never modify coordinates or recorded brush stamps.
struct PagePixels: Equatable {
    let width: Int
    let height: Int
    var count: Int { width * height }
}
extension DomainPage {
    var effectiveDPI: Int { printDPI ?? 72 }
    var rasterScale: Double { Double(effectiveDPI) / 72 }
    var rasterPixels: PagePixels? {
        guard width.isFinite, height.isFinite, width > 0, height > 0,
              [72,150,300].contains(effectiveDPI) else { return nil }
        let w = max(1,(width * rasterScale).rounded()), h = max(1,(height * rasterScale).rounded())
        guard w <= 8192, h <= 8192, w*h <= 16_000_000 else { return nil }
        return PagePixels(width:Int(w),height:Int(h))
    }
    func previewPixels(rasterLayers: Int, workingSurfaces: Int = 1, widePreview:Bool = false, composite:Bool = false,extraCompositeSurface:Bool=false) -> PagePixels? {
        guard let p = rasterPixels else { return nil }
        // Keep the historical aggregate pixel limit and additionally account for
        // half-float caches, BGRA display textures and active half-float scratch.
        let layers=Double(max(1,rasterLayers))
        let bytesPerPixel=(widePreview ? 16.0 : 12.0)*layers+8*Double(max(0,min(2,workingSurfaces)))+(composite ? 16.0 : 0.0)+(extraCompositeSurface ? 8.0:0.0)
        let budget = min(12_000_000.0/layers, 192*1024*1024/bytesPerPixel)
        let s = min(1,sqrt(budget / Double(p.count)))
        return PagePixels(width:max(1,Int(Double(p.width)*s)),height:max(1,Int(Double(p.height)*s)))
    }
}

// Screen-resolution preview only. The document and export retain rasterPixels.
enum InteractivePreview {
    static func pixels(full:PagePixels, logicalWidth:Double, logicalHeight:Double, zoom:Double, displayScale:Double) -> PagePixels {
        guard logicalWidth.isFinite,logicalHeight.isFinite,logicalWidth>0,logicalHeight>0,zoom.isFinite,zoom>0,displayScale.isFinite,displayScale>0 else{return full}
        let desired = zoom * displayScale * 1.15
        // Quantize upward to prevent tiny zoom changes from reallocating textures.
        let bucket = pow(1.25,ceil(log(max(0.01,desired))/log(1.25)))
        let ratio = min(1,max(1024.0/Double(max(full.width,full.height)),max(logicalWidth*bucket/Double(full.width),logicalHeight*bucket/Double(full.height))))
        return PagePixels(width:max(1,Int((Double(full.width)*ratio).rounded(.up))),height:max(1,Int((Double(full.height)*ratio).rounded(.up))))
    }
}

// Keep the tapped line under the finger unless doing so would expose empty desk.
enum PageWidthFit {
    static func placement(pageWidth: Double, pageHeight: Double, width: Double, height: Double,
                          pageY: Double, screenY: Double) -> (scale: Double, centerY: Double)? {
        guard [pageWidth, pageHeight, width, height].allSatisfy({ $0.isFinite && $0 > 0 }),
              pageY.isFinite, screenY.isFinite else { return nil }
        let scale = width / pageWidth
        let scaledHeight = pageHeight * scale
        guard scale.isFinite, scaledHeight.isFinite else { return nil }
        if scaledHeight <= height { return (scale, height / 2) }
        let origin = min(0, max(height - scaledHeight, screenY - pageY * scale))
        return (scale, origin + scaledHeight / 2)
    }
}
