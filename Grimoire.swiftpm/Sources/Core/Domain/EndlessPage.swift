import Foundation

/// Endless pages (E3, GRI-603): a page marked `.infinite` grows downward when you write near
/// its foot, and any page can be given more room with Add space below. Coordinates stay put;
/// layer transforms, which pivot on the page centre, and images, which fit the page, are
/// adjusted so nothing already on the page moves.
enum EndlessPage {
    /// Writing that ends below this share of an endless page's height adds room.
    static let trigger = 0.8

    enum Refusal: LocalizedError, Equatable {
        case pdfPage, scannedPage, layerMask, unreadableImage, tooLarge
        var errorDescription: String? {
            switch self {
            case .pdfPage: return "PDF pages keep the size of the PDF."
            case .scannedPage: return "Scanned pages keep the size of the scan."
            case .layerMask: return "A layer on this page has an image mask, which is drawn to the page's size. Remove the mask to add space."
            case .unreadableImage: return "An image on this page could not be read, so the page keeps its size."
            case .tooLarge: return "This page is as long as it can be at its resolution. Add a new page, or lower Page settings › Resolution."
            }
        }
    }

    /// How much room one extension adds: about half a page, in page points.
    static func step(for page: DomainPage) -> Double { max(72, (page.width * 0.6).rounded()) }

    static func shouldGrow(_ page: DomainPage, afterWritingAt y: Double) -> Bool {
        page.kind == .infinite && y.isFinite && y >= page.height * trigger
    }

    /// Image layers are drawn aspect-fit in the page; this is where an image of `size` lands.
    static func placement(of size: (width: Double, height: Double), inWidth width: Double, height: Double) -> (x: Double, y: Double, scale: Double) {
        let k = min(width / max(size.width, 0.0001), height / max(size.height, 0.0001))
        return ((width - size.width * k) / 2, (height - size.height * k) / 2, k)
    }

    /// The transform that draws the same thing after the page centre moves from `c` to `c2`,
    /// with the layer's own content mapped by x → origin + factor·(x − newOrigin) first
    /// (identity for everything but images).
    static func compensated(_ transform: LayerTransform?, from c: (x: Double, y: Double), to c2: (x: Double, y: Double),
                            factor s: Double = 1, origin: (x: Double, y: Double) = (0, 0),
                            newOrigin: (x: Double, y: Double) = (0, 0)) -> LayerTransform? {
        let t = transform ?? LayerTransform()
        let a = t.rotation * .pi / 180
        func m(_ x: Double, _ y: Double, _ k: Double) -> (x: Double, y: Double) {
            (k * (cos(a) * x - sin(a) * y), k * (sin(a) * x + cos(a) * y))
        }
        // t' = c + M(o − s·o' − c) + t − c2 + M'·c2, with M = R·S and M' = s·M.
        let inner = m(origin.x - s * newOrigin.x - c.x, origin.y - s * newOrigin.y - c.y, t.scale)
        let outer = m(c2.x, c2.y, t.scale * s)
        var next = LayerTransform(x: c.x + inner.x + t.x - c2.x + outer.x,
                                  y: c.y + inner.y + t.y - c2.y + outer.y,
                                  scale: t.scale * s, rotation: t.rotation)
        // Keep values exact where nothing changed, so untouched layers compare equal.
        if abs(next.x) < 1e-9 { next.x = 0 }
        if abs(next.y) < 1e-9 { next.y = 0 }
        if transform == nil, next == LayerTransform() { return nil }
        return next
    }
}

extension DomainPage {
    /// The page `extra` points taller at the foot, with everything on it where it was.
    /// `imageSizes` gives each image layer's pixel size (the app reads them; Core cannot).
    func extended(by extra: Double, imageSizes: [UUID: (width: Double, height: Double)]) throws -> DomainPage {
        guard extra.isFinite, extra > 0 else { return self }
        guard scan == nil else { throw EndlessPage.Refusal.scannedPage }
        guard pdfBackground == nil, pdfAssetID == nil else { throw EndlessPage.Refusal.pdfPage }
        var next = self
        next.height = height + extra
        guard next.rasterPixels != nil else { throw EndlessPage.Refusal.tooLarge }
        let c = (x: width / 2, y: height / 2), c2 = (x: width / 2, y: next.height / 2)
        func adjust(_ layers: [DomainLayer]) throws -> [DomainLayer] {
            try layers.map { layer in
                guard layer.maskPNG == nil else { throw EndlessPage.Refusal.layerMask }
                var copy = layer
                copy.children = try adjust(layer.children)
                if layer.kind == .image, let data = layer.payload, !data.isEmpty {
                    guard let size = imageSizes[layer.id], size.width > 0, size.height > 0 else { throw EndlessPage.Refusal.unreadableImage }
                    let old = EndlessPage.placement(of: size, inWidth: width, height: height)
                    let new = EndlessPage.placement(of: size, inWidth: width, height: next.height)
                    copy.transform = EndlessPage.compensated(layer.transform, from: c, to: c2, factor: old.scale / new.scale,
                                                             origin: (old.x, old.y), newOrigin: (new.x, new.y))
                } else if layer.kind == .text, layer.textBox == nil, let data = layer.payload, !data.isEmpty {
                    // An old centred label is drawn about the page centre; keep it where it stood.
                    copy.transform = EndlessPage.compensated(layer.transform, from: c, to: c2, newOrigin: (0, extra / 2))
                } else {
                    copy.transform = EndlessPage.compensated(layer.transform, from: c, to: c2)
                }
                return copy
            }
        }
        next.layers = try adjust(layers)
        return next
    }
}
