import Foundation

/// A rectangle in PDF user space (origin at the bottom left).
struct PDFRect: Equatable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
}

/// A link or checkbox found on a PDF page, as plain values.
struct PDFFoundLink: Equatable {
    enum Target: Equatable {
        /// 0-based source page index.
        case page(Int)
        case url(String)
        case checkbox(on: Bool)
    }
    var rect: PDFRect
    var target: Target
    var name: String?
}

enum PDFLinks {
    /// Converts a PDF-space rectangle into page points (top-left origin) on the displayed page,
    /// after the page's clockwise /Rotate of 0, 90, 180 or 270 (other values are taken mod 360).
    static func pageRect(_ r: PDFRect, cropBox: PDFRect, rotation: Int) -> (x: Double, y: Double, width: Double, height: Double) {
        let w = cropBox.width, h = cropBox.height
        let x = r.x - cropBox.x
        let y = h - (r.y - cropBox.y) - r.height
        let turn = ((rotation % 360) + 360) % 360
        switch turn {
        case 90: return (h - y - r.height, x, r.height, r.width)
        case 180: return (w - x - r.width, h - y - r.height, r.width, r.height)
        case 270: return (y, w - x - r.width, r.height, r.width)
        default: return (x, y, r.width, r.height)
        }
    }

    /// One array of tap areas per source page. `pageIDs[i] == nil` means page `i` was skipped.
    static func resolve(_ links: [[PDFFoundLink]], cropBoxes: [PDFRect], rotations: [Int],
                        pageIDs: [UUID?], forTemplate: Bool) -> [[PageTapArea]] {
        links.indices.map { index in
            guard index < cropBoxes.count, index < rotations.count else { return [] }
            var areas: [PageTapArea] = []
            for link in links[index] {
                if areas.count >= TapAreas.maxPerPage { break }
                let action: PageTapArea.Action
                switch link.target {
                case .page(let source):
                    guard !forTemplate, pageIDs.indices.contains(source), let id = pageIDs[source] else { continue }
                    action = .page(id)
                case .url(let text):
                    guard TapAreas.allowedWeb(text) else { continue }
                    action = .web(text)
                case .checkbox(let on):
                    action = .checkbox(done: forTemplate ? false : on)
                }
                let rect = pageRect(link.rect, cropBox: cropBoxes[index], rotation: rotations[index])
                var label = link.name.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                if let text = label, text.count > TapAreas.maxLabel {
                    label = String(text.prefix(TapAreas.maxLabel)).trimmingCharacters(in: .whitespacesAndNewlines)
                }
                if label?.isEmpty == true { label = nil }
                let area = PageTapArea(x: rect.x, y: rect.y, width: rect.width, height: rect.height,
                                       action: action, label: label)
                let sideways = ((rotations[index] % 360) + 360) % 360 % 180 == 90
                let box = cropBoxes[index]
                let pageWidth = sideways ? box.height : box.width
                let pageHeight = sideways ? box.width : box.height
                guard TapAreas.valid([area], pageWidth: pageWidth, pageHeight: pageHeight) else { continue }
                areas.append(area)
            }
            return areas
        }
    }
}
