import Foundation

// Pages of paper notebooks brought into Grimoire (ADR 015). The picture is the page's PDF background,
// so everything that draws, saves and exports PDF pages works on it. The mark sets it apart from a
// page of an imported book.

/// Marks a page as a scan of paper. The ID names the picture, so a copy of the page keeps it.
struct PageScan: Codable, Equatable {
    var id = UUID()
}

extension DomainDocument {
    /// The page whose paper a new page after `page` takes. A scan has a picture instead of paper, so
    /// the nearest page before it that isn't a scan answers for it; nil when there is none.
    func paperSource(for page: DomainPage) -> DomainPage? {
        guard page.scan != nil else { return page }
        guard let index = pages.firstIndex(where: { $0.id == page.id }) else { return nil }
        return pages[..<index].last { $0.scan == nil }
    }
}

/// The paper a scan was written on. It sets how large the page is in the notebook.
enum ScanPaper: String, Codable, CaseIterable {
    case a5 = "A5", a4 = "A4", letter = "US Letter", file = "As in the file"

    /// The paper's short side in points; nil keeps the size in the file.
    var shortSide: Double? {
        switch self {
        case .a5: return NotebookPageFormat.Size.a5.points.0
        case .a4: return NotebookPageFormat.Size.a4.points.0
        case .letter: return NotebookPageFormat.Size.letter.points.0
        case .file: return nil
        }
    }
}

/// Where a scanned page goes.
enum ScanDestination: Codable, Hashable {
    case notebook(UUID)
    /// A notebook to make when the pages are added.
    case new(String)
}

/// A page brought in and waiting to be added: a picture, or one page of a PDF, and what was asked of it.
/// The file itself is never changed, so every choice can be taken back.
struct ScanItem: Codable, Equatable, Identifiable {
    enum Kind: String, Codable { case picture, pdf }

    /// A file, and the size it shows at: pixels for a picture, points for a PDF.
    struct Version: Codable, Equatable {
        var file: String
        var width: Double
        var height: Double
    }

    /// The part in use, as fractions of the file before it is turned. y goes down.
    struct Crop: Codable, Equatable {
        var x = 0.0, y = 0.0, width = 1.0, height = 1.0
    }

    var id = UUID()
    var kind = Kind.picture
    var version: Version
    /// The photo as it was taken, when `version` is only the page found in it.
    var whole: Version? = nil
    var usesWhole = false
    /// Quarter turns, clockwise.
    var turns = 0
    var crop = Crop()
    var paper = ScanPaper.a5
    var destination: ScanDestination? = nil

    var source: Version { usesWhole ? whole ?? version : version }

    /// The size of what shows, after cropping and turning.
    var shown: (width: Double, height: Double) {
        let width = source.width * crop.width, height = source.height * crop.height
        return turns % 2 == 0 ? (width, height) : (height, width)
    }

    mutating func turn() { turns = (turns + 1) % 4 }

    /// Between the page found in a photo and the photo itself. A split belongs to one of them, so it goes.
    mutating func useWhole(_ on: Bool) {
        guard whole != nil, on != usesWhole else { return }
        usesWhole = on
        crop = Crop()
    }

    /// Wider than tall and not split yet: perhaps an open notebook.
    var canSplit: Bool { crop == Crop() && shown.width > shown.height }

    /// The left page and the right page, cut down the middle.
    func split() -> [ScanItem] {
        guard canSplit else { return [self] }
        let start = Crop(width: 0.5), end = Crop(x: 0.5, width: 0.5)
        let top = Crop(height: 0.5), foot = Crop(y: 0.5, height: 0.5)
        // Turning clockwise brings the foot of the picture to the left, then its end, then its top.
        let halves = [(start, end), (foot, top), (end, start), (top, foot)][turns]
        var left = self, right = self
        left.crop = halves.0
        right.crop = halves.1
        right.id = UUID()
        return [left, right]
    }

    /// The page's size in points. The short side is the paper's and the long side follows the picture,
    /// so letters are never stretched and there are no white bands.
    var pageSize: (width: Double, height: Double) {
        let shown = shown
        if kind == .pdf, paper == .file { return shown }
        let scale = (paper.shortSide ?? NotebookPageFormat.Size.a5.points.0) / min(shown.width, shown.height)
        return (shown.width * scale, shown.height * scale)
    }

    /// The pixels kept for a picture: 300 to the inch at the page's size, and never more than there are.
    var pixels: (width: Int, height: Int) {
        let scale = min(1, pageSize.width / 72 * 300 / shown.width)
        return (max(1, Int((shown.width * scale).rounded())), max(1, Int((shown.height * scale).rounded())))
    }
}

/// Turning the pages that wait into pages of notebooks.
enum ScanFiling {
    /// The notebook page for an item, ready to write on. `pdf` is its picture as a PDF of one page.
    /// Throws when it is too long or narrow for a page at any resolution.
    static func page(pdf: Data, item: ScanItem) throws -> DomainPage {
        var page = DomainPage()
        let size = item.pageSize
        page.name = "Scanned page"
        page.width = size.width
        page.height = size.height
        page.pdfBackground = pdf
        page.scan = PageScan()
        page.layers = [.vectorInk()]
        guard page.fitPrintDPI() else { throw DomainError.invalid }
        return page
    }
}
