import Foundation

// Logical drawing coordinates are PostScript points (72 per inch). Resolution
// changes never modify coordinates or recorded brush stamps.
struct PagePixels: Equatable {
    let width: Int
    let height: Int
    var count: Int { width * height }
}
// One limit for every full-resolution raster: pages, exports, fills and Metal
// surfaces. 16384 is the Metal texture side limit on Apple silicon; 36 MP fits an
// A4 or US Letter page at 600 DPI.
enum PDFGeometry {
    static func usable(_ rect: CGRect) -> Bool {
        guard !rect.isNull, !rect.isInfinite, rect.size.width > 0, rect.size.height > 0 else { return false }
        return [rect.minX, rect.minY, rect.maxX, rect.maxY].allSatisfy { $0.isFinite && abs($0) <= 10_000_000 }
    }

    static func canRender(_ size: CGSize) -> Bool {
        guard let w = Int(exactly: size.width.rounded(.up)),
              let h = Int(exactly: size.height.rounded(.up)) else { return false }
        return RasterLimits.allows(width: w, height: h)
    }

    /// How much to scale a page and where to put it so that it fills an area, whole and in the middle.
    static func fit(_ page: CGSize, in area: CGSize) -> (scale: CGFloat, x: CGFloat, y: CGFloat) {
        guard page.width > 0, page.height > 0 else { return (1, 0, 0) }
        let scale = min(area.width / page.width, area.height / page.height)
        return (scale, (area.width - page.width * scale) / 2, (area.height - page.height * scale) / 2)
    }
}

/// Pages a PDF import left out because they could not be read safely (KAN-86).
enum UnreadablePages {
    /// What to tell the person after an import that skipped `pages` (numbered from 1), or nil when none were.
    static func note(_ pages: [Int]) -> String? {
        guard !pages.isEmpty else { return nil }
        guard pages.count > 1 else { return "Page \(pages[0]) could not be read and was left out." }
        let shown = pages.prefix(5).map(String.init)
        let list = pages.count > 5
            ? shown.joined(separator: ", ") + " and \(pages.count - 5) more"
            : shown.dropLast().joined(separator: ", ") + " and " + shown.last!
        return "Pages \(list) could not be read and were left out."
    }

    /// An import may leave pages out only while at least one page is still readable.
    static func canSkip(skipped: [Int], total: Int) -> Bool {
        total > 0 && Set(skipped).count < total
    }
}

enum RasterLimits {
    static let supportedDPI = [72, 150, 300, 600]
    static let maxSide = 16384
    static let maxPixels = 36_000_000
    static func allows(width: Int, height: Int) -> Bool {
        width > 0 && height > 0 && width <= maxSide && height <= maxSide && width * height <= maxPixels
    }
    static func allows(_ pixels: PagePixels) -> Bool { allows(width: pixels.width, height: pixels.height) }
}

// How much memory the on-screen canvas may use. Documents and exports always keep
// rasterPixels; only the live preview scales with the device.
struct PreviewMemory: Equatable {
    let pixels: Double
    let bytes: Double
    static let standard = PreviewMemory(pixels: 12_000_000, bytes: 192 * 1024 * 1024)
    static let large = PreviewMemory(pixels: 24_000_000, bytes: 320 * 1024 * 1024)
    static let pro = PreviewMemory(pixels: 36_000_000, bytes: 512 * 1024 * 1024)
    static func forDevice(physicalMemory: UInt64) -> PreviewMemory {
        let gigabytes = Double(physicalMemory) / 1_073_741_824
        if gigabytes >= 7.5 { return .pro }
        if gigabytes >= 5.5 { return .large }
        return .standard
    }
    static let current = forDevice(physicalMemory: ProcessInfo.processInfo.physicalMemory)
}

extension DomainPage {
    var effectiveDPI: Int { printDPI ?? 72 }
    var rasterScale: Double { Double(effectiveDPI) / 72 }
    var rasterPixels: PagePixels? {
        guard width.isFinite, height.isFinite, width > 0, height > 0,
              RasterLimits.supportedDPI.contains(effectiveDPI) else { return nil }
        let w = max(1,(width * rasterScale).rounded()), h = max(1,(height * rasterScale).rounded())
        guard w <= Double(RasterLimits.maxSide), h <= Double(RasterLimits.maxSide),
              w * h <= Double(RasterLimits.maxPixels) else { return nil }
        return PagePixels(width:Int(w),height:Int(h))
    }
    /// Takes the highest of 300, 150 and 72 dots per inch that a page this size can have. False when none fits.
    mutating func fitPrintDPI() -> Bool {
        for dpi in [300, 150, 72] {
            printDPI = dpi
            if rasterPixels != nil { return true }
        }
        return false
    }
    func previewPixels(rasterLayers: Int, workingSurfaces: Int = 1, widePreview:Bool = false, composite:Bool = false,extraCompositeSurface:Bool=false, memory: PreviewMemory = .current) -> PagePixels? {
        guard let p = rasterPixels else { return nil }
        // Aggregate pixel limit scaled to device memory, also accounting for
        // half-float caches, BGRA display textures and active half-float scratch.
        let layers=Double(max(1,rasterLayers))
        let bytesPerPixel=(widePreview ? 16.0 : 12.0)*layers+8*Double(max(0,min(2,workingSurfaces)))+(composite ? 16.0 : 0.0)+(extraCompositeSurface ? 8.0:0.0)
        let budget = min(memory.pixels/layers, memory.bytes/bytesPerPixel)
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
