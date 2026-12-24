import CoreImage
import CoreImage.CIFilterBuiltins
import ImageIO
import UIKit
import UniformTypeIdentifiers
import Vision
import VisionKit

/// Brings pages of paper in from the camera, photos and PDFs, and makes the finished page (ADR 015).
/// Everything runs away from the main thread, one picture at a time. A page is handed over as soon as
/// it is on disk, so stopping partway, or a full iPad, keeps the pages that already came in.
enum ScanIntake {
    enum Failure: LocalizedError {
        case picture, page
        var errorDescription: String? {
            switch self {
            case .picture: return "This picture could not be read."
            case .page: return "This page could not be prepared."
            }
        }
    }

    /// The most a waiting picture keeps on its long side. A page needs less, but a split one needs half of it.
    private static let maxSide = 4096
    /// A page found in a photo has to be this certain, and this much of the photo, to be used alone.
    private static let minConfidence: Float = 0.8, minShare = 0.25
    private static let filters = CIContext()

    // MARK: Coming in

    static func camera(_ scan: VNDocumentCameraScan, tray: ScanTray, each: @MainActor (ScanItem) throws -> Void) async throws {
        var index = 0
        while let taken = await taken(scan, at: index) {
            try Task.checkCancellation()
            let item = try autoreleasepool { () -> ScanItem in
                guard let picture = upright(taken) else { throw Failure.picture }
                return ScanItem(version: try store(picture, in: tray))
            }
            try await each(item)
            index += 1
        }
    }

    /// The scan belongs to the scanner's screen, so its pages are asked for on the main thread.
    @MainActor private static func taken(_ scan: VNDocumentCameraScan, at index: Int) -> UIImage? {
        index < scan.pageCount ? scan.imageOfPage(at: index) : nil
    }

    /// A file chosen in Files, and whether it is a PDF.
    static func file(_ url: URL) async throws -> (data: Data, isPDF: Bool) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        let isPDF = UTType(filenameExtension: url.pathExtension)?.conforms(to: .pdf) == true
        // Refused before it is read: a file this large may not fit in memory.
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 100_000_000 {
            throw isPDF ? PDFNotebook.ImportError.limit : Failure.picture
        }
        return (try Data(contentsOf: url), isPDF)
    }

    /// One photo or picture file. When a page is found in it, that page is used, straightened, and the
    /// whole photo is kept beside it.
    static func photo(_ data: Data, tray: ScanTray) async throws -> ScanItem {
        try autoreleasepool {
            guard let whole = decoded(data, maxSide: maxSide) else { throw Failure.picture }
            guard let page = straightened(whole) else { return ScanItem(version: try store(whole, in: tray)) }
            return ScanItem(version: try store(page, in: tray), whole: try store(whole, in: tray))
        }
    }

    /// Every page of a PDF, under the rules for importing one. Returns the numbers of the pages it left out.
    static func pdf(_ data: Data, tray: ScanTray, each: @MainActor (ScanItem) throws -> Void) async throws -> [Int] {
        let read = try PDFNotebook.make(data: data, title: "Scan", skipUnreadable: true)
        for page in read.document.pages {
            try Task.checkCancellation()
            guard let bytes = page.pdfBackground else { continue }
            let file = try tray.store(bytes, ext: "pdf")
            try await each(ScanItem(kind: .pdf, version: .init(file: file, width: page.width, height: page.height), paper: .file))
        }
        return read.skipped
    }

    // MARK: Going out

    /// The finished page: a PDF of one page, exactly the size the item asks for.
    static func background(_ item: ScanItem, tray: ScanTray) async throws -> Data {
        try autoreleasepool {
            let data = try Data(contentsOf: tray.url(item.source.file))
            // An untouched page of a PDF stays as it came, with its own text.
            if item.kind == .pdf, item.paper == .file, item.turns == 0, item.crop == ScanItem.Crop() { return data }
            guard let source = Source(item, data: data, maxSide: maxSide) else { throw Failure.page }
            let page = CGSize(width: item.pageSize.width, height: item.pageSize.height)
            guard case .picture = source else {
                return try onePage(page) { context in
                    // Turned upside down, because `draw` counts y from the top and a PDF from the foot.
                    context.translateBy(x: 0, y: page.height)
                    context.scaleBy(x: 1, y: -1)
                    draw(source, of: item, size: page, in: context)
                }
            }
            let size = CGSize(width: item.pixels.width, height: item.pixels.height)
            let picture = rendered(size) { draw(source, of: item, size: size, in: $0) }
            // A PDF keeps a JPEG as it is, so the page takes about what this does.
            guard let jpeg = picture.jpegData(compressionQuality: 0.8), let provider = CGDataProvider(data: jpeg as CFData),
                  let image = CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else {
                throw Failure.page
            }
            return try onePage(page) { $0.draw(image, in: CGRect(origin: .zero, size: page)) }
        }
    }

    /// The page as the review screen shows it, no longer than `maxPixels` on its long side.
    static func preview(_ item: ScanItem, tray: ScanTray, maxPixels: Int) async -> UIImage? {
        autoreleasepool {
            // A half needs a picture twice as long to be as sharp.
            let needed = item.crop == ScanItem.Crop() ? maxPixels : maxPixels * 2
            guard let data = try? Data(contentsOf: tray.url(item.source.file)),
                  let source = Source(item, data: data, maxSide: needed) else { return nil }
            let shown = item.shown, scale = CGFloat(maxPixels) / max(shown.width, shown.height)
            let size = CGSize(width: max(1, (shown.width * scale).rounded()), height: max(1, (shown.height * scale).rounded()))
            return rendered(size) { draw(source, of: item, size: size, in: $0) }
        }
    }

    // MARK: Drawing

    private enum Source {
        case picture(CGImage)
        case pdf(CGPDFDocument)

        init?(_ item: ScanItem, data: Data, maxSide: Int) {
            switch item.kind {
            case .picture:
                guard let image = decoded(data, maxSide: maxSide) else { return nil }
                self = .picture(image)
            case .pdf:
                guard let provider = CGDataProvider(data: data as CFData), let document = CGPDFDocument(provider),
                      document.page(at: 1) != nil else { return nil }
                self = .pdf(document)
            }
        }
    }

    /// Draws the part of an item in use over the whole of `size`. The context's y goes down.
    private static func draw(_ source: Source, of item: ScanItem, size: CGSize, in context: CGContext) {
        let place = item.placement(width: Double(size.width), height: Double(size.height))
        context.saveGState()
        context.clip(to: CGRect(origin: .zero, size: size))
        context.setFillColor(UIColor.white.cgColor)
        context.fill(CGRect(origin: .zero, size: size))
        context.interpolationQuality = .high
        context.concatenate(CGAffineTransform(a: place.a, b: place.b, c: place.c, d: place.d, tx: place.tx, ty: place.ty))
        // The whole file now fills a square of side 1. Core Graphics draws both kinds with y going up.
        context.translateBy(x: 0, y: 1)
        context.scaleBy(x: 1, y: -1)
        switch source {
        case .picture(let image):
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        case .pdf(let document):
            if let page = document.page(at: 1) {
                let box = CGRect(x: 0, y: 0, width: item.source.width, height: item.source.height)
                context.scaleBy(x: 1 / box.width, y: 1 / box.height)
                // Takes in the page's own rotation and crop box.
                context.concatenate(page.getDrawingTransform(.cropBox, rect: box, rotate: 0, preserveAspectRatio: true))
                context.clip(to: page.getBoxRect(.cropBox))
                context.drawPDFPage(page)
            }
        }
        context.restoreGState()
    }

    private static func rendered(_ size: CGSize, _ draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext) }
    }

    private static func onePage(_ size: CGSize, _ draw: (CGContext) -> Void) throws -> Data {
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: size)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { throw Failure.page }
        context.beginPDFPage(nil)
        draw(context)
        context.endPDFPage()
        context.closePDF()
        guard data.length > 0 else { throw Failure.page }
        return data as Data
    }

    // MARK: Pictures

    private static func store(_ image: CGImage, in tray: ScanTray) throws -> ScanItem.Version {
        guard let data = UIImage(cgImage: image).jpegData(compressionQuality: 0.95) else { throw Failure.picture }
        return .init(file: try tray.store(data, ext: "jpg"), width: Double(image.width), height: Double(image.height))
    }

    /// The picture the right way up and no longer than `maxSide`, without holding a larger one in memory.
    private static func decoded(_ data: Data, maxSide: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetCount(source) > 0 else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxSide,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, CGImageSourceGetPrimaryImageIndex(source), options as CFDictionary)
    }

    /// The scanner's picture the right way up and no longer than `maxSide`.
    private static func upright(_ image: UIImage) -> CGImage? {
        let width = image.size.width * image.scale, height = image.size.height * image.scale
        guard width >= 1, height >= 1 else { return nil }
        let scale = min(1, CGFloat(maxSide) / max(width, height))
        if scale == 1, image.imageOrientation == .up, let ready = image.cgImage { return ready }
        let size = CGSize(width: (width * scale).rounded(), height: (height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        format.preferredRange = .standard
        // UIImage's own drawing takes in the orientation.
        return UIGraphicsImageRenderer(size: size, format: format)
            .image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }.cgImage
    }

    /// The page found in a photo, seen from straight above. Nil when none is found for certain.
    private static func straightened(_ photo: CGImage) -> CGImage? {
        let request = VNDetectDocumentSegmentationRequest()
        try? VNImageRequestHandler(cgImage: photo, options: [:]).perform([request])
        guard let found = request.results?.first, found.confidence >= minConfidence else { return nil }
        let corners = [found.topLeft, found.topRight, found.bottomRight, found.bottomLeft]
        var share = 0.0
        for (a, b) in zip(corners, corners.dropFirst() + corners.prefix(1)) { share += Double(a.x * b.y - b.x * a.y) / 2 }
        guard abs(share) >= minShare else { return nil }
        // Vision and Core Image both count from the lower left.
        func point(_ corner: CGPoint) -> CGPoint {
            CGPoint(x: corner.x * CGFloat(photo.width), y: corner.y * CGFloat(photo.height))
        }
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = CIImage(cgImage: photo)
        filter.topLeft = point(found.topLeft)
        filter.topRight = point(found.topRight)
        filter.bottomRight = point(found.bottomRight)
        filter.bottomLeft = point(found.bottomLeft)
        guard let output = filter.outputImage, PDFGeometry.usable(output.extent) else { return nil }
        return filters.createCGImage(output, from: output.extent)
    }
}
