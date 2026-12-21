import SwiftUI
import UIKit

enum BrushSwatchSource {
    case native(NativeBrush)
    case archives(ZipReader, Brush)
    case saved(UUID)

    var identity: String {
        switch self {
        case .native(let brush): return "native:" + brush.id.uuidString
        case .archives(let zip, let brush): return zip.previewIdentity.uuidString + ":" + brush.id
        case .saved(let id): return "saved:" + id.uuidString
        }
    }

    @MainActor func makeBrush() -> NativeBrush? {
        switch self {
        case .native(let brush):
            return brush
        case .saved(let id):
            let url = NativeBrush.folder.appendingPathComponent(id.uuidString).appendingPathExtension("grimoirebrush")
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? NativeBrush.decode(data)
        case .archives(let zip, let brush):
            let tip = BrushWorkspace.archiveShape(for: brush, in: zip)
            let invert = BrushWorkspace.lightBorder(tip)
            guard let shape = BrushWorkspace.squareShape(tip, lightBackground: invert).pngData() else { return nil }
            let grainImage = BrushWorkspace.archiveImage("Grain.png", for: brush, in: zip)
            let grain = grainImage?.pngData()
            let settings = BrushWorkspace.importSettings(brush.properties, hasGrain: grain != nil, archive: true, invert: invert,
                                                         grainLuminance: BrushWorkspace.grainLuminance(grainImage))
            return NativeBrush(version: 2, name: brush.name, shape: shape, grain: grain, settings: settings,
                               sourceProperties: brush.properties, renderingMethod: .automatic)
        }
    }
}

@MainActor private enum BrushSwatchCache {
    private static let images: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 96
        cache.totalCostLimit = 12 * 1024 * 1024
        return cache
    }()
    private static var nextRender = 0.0

    static func image(for key: String, source: BrushSwatchSource, width: Double?, opacity: Double?,
                      color: SIMD4<Float>) async -> UIImage? {
        let key = key as NSString
        if let cached = images.object(forKey: key) { return cached }
        do {
            try await Task.sleep(nanoseconds: 125_000_000)
            while !PencilPreviewActivity.isIdle || ProcessInfo.processInfo.systemUptime < nextRender {
                try await Task.sleep(nanoseconds: 60_000_000)
            }
            try Task.checkCancellation()
        } catch { return nil }
        if let cached = images.object(forKey: key) { return cached }
        nextRender = ProcessInfo.processInfo.systemUptime + 0.06
        guard var brush = source.makeBrush(), !brush.isImportedEraser, !brush.isImportedSmudger,
              brush.renderingMethod != .solidVector, AdvancedPaintView.sharedDevice != nil else { return nil }
        if let width { brush.settings.size = width }
        if let opacity { brush.settings.opacity = opacity }

        let diameter = brush.settings.size
        let canvas = CGSize(width: max(196, diameter * 4.5), height: max(44, diameter * 1.5))
        let pixels = PagePixels(width: 384, height: max(64, Int(384 * canvas.height / canvas.width)))
        let pad = AdvancedPaintView()
        pad.frame = CGRect(origin: .zero, size: canvas)
        pad.configure(brush)
        pad.inkColor = color
        pad.calibrate(singleStroke: true)
        guard let image = pad.renderedImage(size: canvas, pixels: pixels) else { return nil }
        images.setObject(image, forKey: key, cost: pixels.count * 4)
        return image
    }
}

struct BrushSwatch<Placeholder: View>: View {
    let source: BrushSwatchSource
    var width: Double? = nil
    var opacity: Double? = nil
    var color = SIMD4<Float>(0.1, 0.09, 0.13, 1)
    let placeholder: Placeholder
    @State private var image: UIImage?
    @State private var imageKey: String?

    private var key: String {
        "\(source.identity):\(width ?? 0):\(opacity ?? 0):\(color)"
    }

    var body: some View {
        Group {
            if let image, imageKey == key {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxWidth: .infinity)
                    .background(Color(red: 0.96, green: 0.94, blue: 0.89)) // content color
                    .clipShape(RoundedRectangle(cornerRadius: ReleaseAppearance.Radius.small))
            } else {
                placeholder
            }
        }
        .frame(height: 40)
        .task(id: key) {
            let requested = key
            let rendered = await BrushSwatchCache.image(for: requested, source: source, width: width,
                                                       opacity: opacity, color: color)
            guard !Task.isCancelled else { return }
            image = rendered
            imageKey = requested
        }
    }
}
