import UIKit
import PDFKit
import CoreText

/// Pictures and symbols taken from PDF pages for a reflowed book (E16).
///
/// PDFKit reads a page's text but not its pictures, and a symbol whose font gives no
/// Unicode name comes out as a private-use code that no font can show. The pictures are
/// found in the page's drawing instructions and each is drawn from the page; such a symbol
/// is drawn from the page where it stands, to sit in the line as a small picture.
enum PDFPictures {
    /// Where a picture is drawn on a page, in the page's own space (origin at bottom left).
    struct Placement {
        var rect: CGRect
        /// Drawn through a mask, so it has see-through parts; the rest are opaque.
        var masked: Bool
    }

    static let maxPictures = 2_000
    static let maxSymbols = 900
    static let maxBytes = 200_000_000

    // MARK: Finding pictures

    /// Every picture the page draws, including those inside forms.
    static func placements(on page: PDFPage) -> [Placement] {
        guard let ref = page.pageRef, let table = CGPDFOperatorTableCreate() else { return [] }
        defer { CGPDFOperatorTableRelease(table) }
        let scan = Scan(table: table)
        CGPDFOperatorTableSetCallback(table, "q") { _, info in
            guard let info else { return }
            let scan = Unmanaged<Scan>.fromOpaque(info).takeUnretainedValue()
            scan.saved.append(scan.ctm)
        }
        CGPDFOperatorTableSetCallback(table, "Q") { _, info in
            guard let info else { return }
            let scan = Unmanaged<Scan>.fromOpaque(info).takeUnretainedValue()
            if let last = scan.saved.popLast() { scan.ctm = last }
        }
        CGPDFOperatorTableSetCallback(table, "cm") { scanner, info in
            guard let info else { return }
            let scan = Unmanaged<Scan>.fromOpaque(info).takeUnretainedValue()
            var v = [CGPDFReal](repeating: 0, count: 6)
            for i in (0..<6).reversed() {
                guard CGPDFScannerPopNumber(scanner, &v[i]) else { return }
            }
            let m = CGAffineTransform(a: v[0], b: v[1], c: v[2], d: v[3], tx: v[4], ty: v[5])
            scan.ctm = m.concatenating(scan.ctm)
        }
        CGPDFOperatorTableSetCallback(table, "Do") { scanner, info in
            guard let info else { return }
            let scan = Unmanaged<Scan>.fromOpaque(info).takeUnretainedValue()
            scan.draw(scanner)
        }
        // An image set inline in the drawing instructions.
        CGPDFOperatorTableSetCallback(table, "EI") { _, info in
            guard let info else { return }
            let scan = Unmanaged<Scan>.fromOpaque(info).takeUnretainedValue()
            scan.found.append(Placement(rect: CGRect(x: 0, y: 0, width: 1, height: 1).applying(scan.ctm).standardized, masked: true))
        }
        let content = CGPDFContentStreamCreateWithPage(ref)
        let info = Unmanaged.passUnretained(scan).toOpaque()
        let scanner = CGPDFScannerCreate(content, table, info)
        CGPDFScannerScan(scanner)
        CGPDFScannerRelease(scanner)
        CGPDFContentStreamRelease(content)
        withExtendedLifetime(scan) {}
        // The same picture placed twice in the same spot counts once.
        var unique: [Placement] = []
        for p in scan.found where !unique.contains(where: { $0.rect.equalTo(p.rect) }) { unique.append(p) }
        return unique
    }

    private final class Scan {
        let table: CGPDFOperatorTableRef
        var ctm = CGAffineTransform.identity
        var saved: [CGAffineTransform] = []
        var found: [Placement] = []
        var depth = 0
        init(table: CGPDFOperatorTableRef) { self.table = table }

        func draw(_ scanner: CGPDFScannerRef) {
            var namePointer: UnsafePointer<CChar>?
            guard CGPDFScannerPopName(scanner, &namePointer), let namePointer else { return }
            let stream = CGPDFScannerGetContentStream(scanner)
            guard let object = CGPDFContentStreamGetResource(stream, "XObject", namePointer) else { return }
            var xobject: CGPDFStreamRef?
            guard CGPDFObjectGetValue(object, .stream, &xobject), let xobject, let dict = CGPDFStreamGetDictionary(xobject) else { return }
            var subtype: UnsafePointer<CChar>?
            guard CGPDFDictionaryGetName(dict, "Subtype", &subtype), let subtype else { return }
            switch String(cString: subtype) {
            case "Image":
                var stencil: CGPDFBoolean = 0
                let isStencil = CGPDFDictionaryGetBoolean(dict, "ImageMask", &stencil) && stencil != 0
                var any: CGPDFObjectRef?
                let masked = isStencil || CGPDFDictionaryGetObject(dict, "SMask", &any) || CGPDFDictionaryGetObject(dict, "Mask", &any)
                found.append(Placement(rect: CGRect(x: 0, y: 0, width: 1, height: 1).applying(ctm).standardized, masked: masked))
            case "Form":
                guard depth < 8, found.count < 500 else { return }
                var matrix = CGAffineTransform.identity
                var array: CGPDFArrayRef?
                if CGPDFDictionaryGetArray(dict, "Matrix", &array), let array, CGPDFArrayGetCount(array) == 6 {
                    var v = [CGPDFReal](repeating: 0, count: 6)
                    for i in 0..<6 { _ = CGPDFArrayGetNumber(array, i, &v[i]) }
                    matrix = CGAffineTransform(a: v[0], b: v[1], c: v[2], d: v[3], tx: v[4], ty: v[5])
                }
                var resources: CGPDFDictionaryRef?
                let own = CGPDFDictionaryGetDictionary(dict, "Resources", &resources) ? resources : nil
                let inner = CGPDFContentStreamCreateWithStream(xobject, own ?? dict, stream)
                let before = (ctm, saved)
                ctm = matrix.concatenating(ctm)
                depth += 1
                let nested = CGPDFScannerCreate(inner, table, Unmanaged.passUnretained(self).toOpaque())
                CGPDFScannerScan(nested)
                CGPDFScannerRelease(nested)
                CGPDFContentStreamRelease(inner)
                depth -= 1
                (ctm, saved) = before
            default:
                break
            }
        }
    }

    // MARK: Drawing from the page

    /// Draws part of a page (in the page's own space) as a picture.
    static func render(_ page: PDFPage, rect: CGRect, scale: CGFloat, opaque: Bool) -> UIImage? {
        guard let ref = page.pageRef, PDFGeometry.usable(rect), rect.width >= 0.5, rect.height >= 0.5, scale.isFinite, scale > 0 else { return nil }
        let size = CGSize(width: max(1, (rect.width * scale).rounded(.up)), height: max(1, (rect.height * scale).rounded(.up)))
        guard PDFGeometry.canRender(size) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = opaque
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            if opaque {
                UIColor.white.setFill()
                cg.fill(CGRect(origin: .zero, size: size))
            }
            cg.translateBy(x: 0, y: size.height)
            cg.scaleBy(x: scale, y: -scale)
            cg.translateBy(x: -rect.minX, y: -rect.minY)
            cg.clip(to: rect)
            cg.interpolationQuality = .high
            cg.drawPDFPage(ref)
        }
    }

    /// Whether anything was drawn in a see-through picture.
    static func hasInk(_ image: UIImage) -> Bool {
        guard let data = image.cgImage?.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return false }
        let count = CFDataGetLength(data)
        var i = 0
        while i < count { if bytes[i] != 0 { return true }; i += 1 }
        return false
    }

    // MARK: Symbols

    /// Characters no font on the iPad can show: private-use codes from a symbol font, the
    /// replacement character, controls, and symbols missing from every font.
    final class Coverage {
        private var known: [UInt32: Bool] = [:]
        private let base = CTFontCreateWithName("Georgia" as CFString, 12, nil)

        func needsPicture(_ character: String) -> Bool {
            guard let scalar = character.unicodeScalars.first else { return false }
            let v = scalar.value
            if v == 0x09 || v == 0x0A || v == 0x0D { return false }
            if v < 0x20 || (0x7F...0x9F).contains(v) { return true }
            if (0xE000...0xF8FF).contains(v) || v >= 0xF0000 || v == 0xFFFD || v == 0xFFFC { return true }
            // Letters of the world's scripts: the fonts fall back for these.
            if v < 0x2000 { return false }
            if let answer = known[v] { return answer }
            let text = character as CFString
            let font = CTFontCreateForString(base, text, CFRange(location: 0, length: CFStringGetLength(text)))
            let name = CTFontCopyPostScriptName(font) as String
            var units = Array(character.utf16)
            var glyphs = [CGGlyph](repeating: 0, count: units.count)
            let found = CTFontGetGlyphsForCharacters(font, &units, &glyphs, units.count)
            let missing = !found || name == "LastResort" || glyphs.first == 0
            known[v] = missing
            return missing
        }
    }

    /// A line's text with each symbol no font can show replaced by U+FFFC, and the pictures
    /// drawn from the page for them. A symbol whose place cannot be found is left out.
    static func symbols(in line: PDFSelection, text raw: String, page: PDFPage, pageText: NSString?,
                        coverage: Coverage, pictures: inout [String: Data], drawn: inout [Data: String],
                        bytes: inout Int) -> (text: String, images: [String]) {
        let full = raw as NSString
        var needed: [NSRange] = []
        full.enumerateSubstrings(in: NSRange(location: 0, length: full.length), options: .byComposedCharacterSequences) { piece, range, _, _ in
            if let piece, coverage.needsPicture(piece) { needed.append(range) }
        }
        guard !needed.isEmpty else { return (raw, []) }

        // Where the line starts in the page's text, so each symbol's place can be asked for.
        var start: Int?
        if let pageText, line.numberOfTextRanges(on: page) > 0 {
            let range = line.range(at: 0, on: page)
            if range.location != NSNotFound, range.location + full.length <= pageText.length,
               pageText.substring(with: NSRange(location: range.location, length: full.length)) == raw {
                start = range.location
            } else if range.location != NSNotFound {
                let from = max(0, range.location - 16)
                let window = NSRange(location: from, length: min(pageText.length - from, full.length + 32))
                let found = pageText.range(of: raw, options: .literal, range: window)
                if found.location != NSNotFound { start = found.location }
            }
        }

        let out = NSMutableString(string: raw)
        // From the end, so earlier ranges hold while later ones are replaced.
        var names: [String?] = []
        for range in needed.reversed() {
            var name: String?
            if let start, pictures.count < maxPictures + maxSymbols, drawn.count < maxSymbols, bytes < maxBytes {
                let bounds = page.characterBounds(at: start + range.location)
                if bounds.width >= 0.5, bounds.height >= 0.5, bounds.width < 200, bounds.height < 200 {
                    let rect = bounds.insetBy(dx: -0.5, dy: -0.5)
                    let scale = min(8, max(3, 96 / rect.height))
                    if let image = render(page, rect: rect, scale: scale, opaque: false), hasInk(image), let png = image.pngData() {
                        if let same = drawn[png] {
                            name = same
                        } else {
                            let made = "glyph-\(drawn.count + 1).png"
                            drawn[png] = made
                            pictures[made] = png
                            bytes += png.count
                            name = made
                        }
                    }
                }
            }
            out.replaceCharacters(in: range, with: name == nil ? "" : "\u{FFFC}")
            names.append(name)
        }
        return (out as String, names.reversed().compactMap { $0 })
    }

    // MARK: Pictures

    /// The pictures on a page as figures for the reflow, each drawn from the page.
    static func figures(on page: PDFPage, index: Int, box: CGRect, pictures: inout [String: Data], bytes: inout Int,
                        keep: ([PDFFigure]) -> [PDFFigure]) -> [PDFFigure] {
        let placements = placements(on: page)
        guard !placements.isEmpty else { return [] }
        var candidates: [(PDFFigure, Placement, CGFloat)] = []
        for (n, placement) in placements.enumerated() {
            let rect = placement.rect.intersection(box)
            guard PDFGeometry.usable(rect), rect.width >= 4, rect.height >= 4 else { continue }
            // Drawn at two or three times its size on the page, and named for it ("@2x"), so it
            // opens at the size it has in the book.
            let longest = max(rect.width, rect.height)
            let scale: CGFloat = longest * 3 <= 1800 ? 3 : longest * 2 <= 1800 ? 2 : min(1, 1800 / longest)
            let suffix = scale >= 2 ? "@\(Int(scale))x" : ""
            let name = "pdf-\(index + 1)-\(n + 1)\(suffix).\(placement.masked ? "png" : "jpg")"
            let figure = PDFFigure(name: name, page: index, x: Double(rect.minX - box.minX), y: Double(box.maxY - rect.maxY),
                                   width: Double(rect.width), height: Double(rect.height),
                                   pageWidth: Double(box.width), pageHeight: Double(box.height))
            candidates.append((figure, Placement(rect: rect, masked: placement.masked), scale))
        }
        let kept = Set(keep(candidates.map(\.0)).map(\.name))
        var out: [PDFFigure] = []
        for (figure, placement, scale) in candidates where kept.contains(figure.name) {
            guard pictures.count < maxPictures + maxSymbols, bytes < maxBytes else { break }
            guard let image = render(page, rect: placement.rect, scale: scale, opaque: !placement.masked) else { continue }
            let data = placement.masked ? image.pngData() : image.jpegData(compressionQuality: 0.84)
            guard let data, !placement.masked || hasInk(image) else { continue }
            pictures[figure.name] = data
            bytes += data.count
            out.append(figure)
        }
        return out
    }
}
