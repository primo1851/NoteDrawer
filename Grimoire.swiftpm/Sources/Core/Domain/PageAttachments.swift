import Foundation

/// Things laid on top of a page rather than drawn on it: sticky notes and clipped photos.
/// Positions are page points (the page centre of the attachment) with a small tilt.
struct PageAttachment: Codable, Equatable, Identifiable {
    enum Kind: String, Codable { case note, clip }
    var id = UUID()
    var kind: Kind
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    /// Degrees; notes and clips sit slightly askew, as they do on paper.
    var rotation: Double = 0
    var text: String? = nil
    var color: String? = nil
    /// JPEG bytes of a clipped photo.
    var image: Data? = nil
    /// A folded note shows only its top strip.
    var folded: Bool? = nil
    /// Handwriting on a note: PencilKit drawing data in the note's own space, `inkWidth`
    /// points wide and scaled with the note (E2).
    var ink: Data? = nil

    static let inkWidth = 360.0
    static let maxInkBytes = 1_000_000

    static let maxCount = 60
    static let maxImageBytes = 2_000_000
    static let maxText = 4_000
    static let noteColors = ["Yellow", "Pink", "Blue", "Green", "Lilac"]

    /// sRGB 0...1 for a note colour name; unknown names are yellow.
    static func noteRGB(_ name: String?) -> (red: Double, green: Double, blue: Double) {
        switch name {
        case "Pink": return (0.98, 0.80, 0.84)
        case "Blue": return (0.78, 0.88, 0.98)
        case "Green": return (0.82, 0.93, 0.78)
        case "Lilac": return (0.88, 0.83, 0.97)
        default: return (0.99, 0.92, 0.62)
        }
    }

    var valid: Bool {
        [x, y, width, height, rotation].allSatisfy(\.isFinite) && (24...2000).contains(width) && (24...2000).contains(height)
            && abs(rotation) <= 45 && (text?.count ?? 0) <= Self.maxText && (image?.count ?? 0) <= Self.maxImageBytes
            && (kind == .note || image != nil) && (ink?.count ?? 0) <= Self.maxInkBytes && (ink == nil || kind == .note)

    /// The note's writing space in ink points, keeping the note's proportions.
    var inkSize: (width: Double, height: Double) { (Self.inkWidth, Self.inkWidth * height / max(1, width)) }
    }

    /// The height drawn on the page: a folded note shows its top strip only.
    var visibleHeight: Double { kind == .note && folded == true ? min(height, 36) : height }

    static func note(on page: DomainPage, at point: (x: Double, y: Double)? = nil, color: String = "Yellow", seed: Int = 0) -> PageAttachment {
        let size = 180.0
        let center = point ?? (page.width - size / 2 - 36, 36 + size / 2)
        return PageAttachment(kind: .note, x: center.x, y: center.y, width: size, height: size,
                              rotation: tilt(seed), text: "", color: color)
    }

    static func clip(on page: DomainPage, image: Data, aspect: Double, seed: Int = 0) -> PageAttachment {
        let width = min(260.0, page.width * 0.45)
        let ratio = aspect.isFinite && aspect > 0 ? min(3, max(0.33, aspect)) : 1
        let height = max(24, min(2000, width / ratio))
        return PageAttachment(kind: .clip, x: page.width / 2, y: 48 + height / 2, width: width, height: height,
                              rotation: tilt(seed + 1), image: image)
    }

    /// A small, repeatable tilt between -3 and 3 degrees.
    static func tilt(_ seed: Int) -> Double { Double((seed &* 37 &+ 11) % 13 - 6) * 0.5 }

    /// Keeps at least a corner on the page.
    func moved(by dx: Double, _ dy: Double, pageWidth: Double, pageHeight: Double) -> PageAttachment {
        var copy = self
        copy.x = min(pageWidth + width / 2 - 24, max(24 - width / 2, x + dx))
        copy.y = min(pageHeight + visibleHeight / 2 - 24, max(24 - visibleHeight / 2, y + dy))
        return copy
    }
}

extension DomainPage {
    var attachmentList: [PageAttachment] { attachments ?? [] }

    /// The page as written, without anything laid on top.
    var withoutAttachments: DomainPage {
        var copy = self
        copy.attachments = nil
        return copy
    }

    mutating func setAttachments(_ items: [PageAttachment]) {
        attachments = items.isEmpty ? nil : items
    }

    /// Adds on top; refuses when the page already holds the maximum.
    @discardableResult mutating func addAttachment(_ item: PageAttachment) -> Bool {
        guard item.valid, attachmentList.count < PageAttachment.maxCount else { return false }
        setAttachments(attachmentList + [item])
        return true
    }

    mutating func updateAttachment(_ id: UUID, _ change: (inout PageAttachment) -> Void) {
        var items = attachmentList
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        var item = items[index]
        change(&item)
        guard item.valid else { return }
        items[index] = item
        setAttachments(items)
    }

    mutating func removeAttachment(_ id: UUID) { setAttachments(attachmentList.filter { $0.id != id }) }

    /// The last item is drawn on top.
    mutating func bringAttachmentToFront(_ id: UUID) {
        var items = attachmentList
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items.append(items.remove(at: index))
        setAttachments(items)
    }
}

/// Flipping through a notebook by sliding a finger along the page's edge: the top of the
/// edge is the first page and the bottom the last, like thumbing a book's fore-edge.
enum Riffle {
    static func index(at fraction: Double, count: Int) -> Int {
        guard count > 1, fraction.isFinite else { return 0 }
        return min(count - 1, max(0, Int((min(1, max(0, fraction)) * Double(count)).rounded(.down))))
    }

    /// Lines drawn for the page stack on each side of the page: more pages, thicker edge.
    static func edgeLines(pages: Int) -> Int {
        guard pages > 0 else { return 0 }
        return min(6, 1 + Int(log2(Double(pages))))
    }
}

/// Fresh ink looks wet for a moment, then settles to its dry colour.
enum InkDrying {
    static let duration = 1.4
    /// Strength of the wet look, 1 when the stroke is laid down, 0 once dry.
    static func wetness(after seconds: Double) -> Double {
        guard seconds.isFinite, seconds > 0 else { return 1 }
        let t = min(1, seconds / duration)
        return (1 - t) * (1 - t)
    }
}

/// How loud a pen or pencil sounds on paper, from its speed (points per second) and pressure.
enum WritingSoundLevel {
    static func level(speed: Double, pressure: Double) -> Double {
        guard speed.isFinite, pressure.isFinite, speed > 4 else { return 0 }
        let motion = min(1, speed / 900)
        let press = 0.35 + 0.65 * min(1, max(0, pressure))
        return min(1, sqrt(motion) * press)
    }
}
