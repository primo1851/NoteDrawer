import Foundation

/// Where one sheet's paper lies on the desk. The desk draws the page in `paper` and turns the
/// card by `angle` about its middle, and a contact goes back through the same numbers, so ink
/// lands under the Pencil whatever the zoom or tilt.
struct DeskPaper: Equatable {
    let address: PageAddress
    /// The whole card before it is turned: a header, then the page fitted in what is left.
    let card: CGRect
    /// The page itself before the card is turned.
    let paper: CGRect
    /// Radians, clockwise on screen.
    let angle: CGFloat
    /// The page's size in its own points.
    let page: CGSize

    /// Nil when the card has no usable place yet: no area, or a value that is not a number.
    init?(_ item: PersonalDesk.Item, on desk: PersonalDesk, in size: CGSize, page: CGSize) {
        let values = [item.center.x, item.center.y, item.size, CGFloat(item.angle), desk.zoom, desk.offset.x, desk.offset.y,
                      size.width, size.height, page.width, page.height]
        guard values.allSatisfy(\.isFinite), size.width > 0, size.height > 0, page.width > 0, page.height > 0 else { return nil }
        let card = desk.frame(for: item, in: size)
        let room = CGSize(width: card.width, height: card.height - PersonalDesk.headerHeight)
        guard room.width > 0, room.height > 0 else { return nil }
        let scale = min(room.width / page.width, room.height / page.height)
        let fitted = CGSize(width: page.width * scale, height: page.height * scale)
        let paper = CGRect(x: card.midX - fitted.width / 2,
                           y: card.minY + PersonalDesk.headerHeight + (room.height - fitted.height) / 2,
                           width: fitted.width, height: fitted.height)
        guard scale.isFinite, scale > 0, [paper.minX, paper.minY, paper.width, paper.height].allSatisfy(\.isFinite) else { return nil }
        address = item.id
        self.card = card
        self.paper = paper
        self.page = page
        angle = CGFloat(item.angle) * .pi / 180
    }

    /// Screen points per page point.
    var scale: CGFloat { paper.width / page.width }

    /// The place in the card before it was turned.
    private func level(_ point: CGPoint) -> CGPoint {
        let x = point.x - card.midX, y = point.y - card.midY
        return CGPoint(x: card.midX + x * cos(angle) + y * sin(angle), y: card.midY - x * sin(angle) + y * cos(angle))
    }

    func covers(_ point: CGPoint) -> Bool { card.contains(level(point)) }
    func heads(_ point: CGPoint) -> Bool { covers(point) && level(point).y < card.minY + PersonalDesk.headerHeight }
    func holds(_ point: CGPoint) -> Bool { paper.contains(level(point)) }

    /// The page point under a desk point. A contact that began on this sheet keeps using it after
    /// it leaves the paper, so the result may lie outside the page.
    func pagePoint(for point: CGPoint) -> CGPoint {
        let flat = level(point)
        return CGPoint(x: (flat.x - paper.minX) / scale, y: (flat.y - paper.minY) / scale)
    }

    func deskPoint(for point: CGPoint) -> CGPoint {
        let x = paper.minX + point.x * scale - card.midX, y = paper.minY + point.y * scale - card.midY
        return CGPoint(x: card.midX + x * cos(angle) - y * sin(angle), y: card.midY + x * sin(angle) + y * cos(angle))
    }
}

/// What lies under a contact on the desk.
enum DeskTouch: Equatable {
    /// The sheet, and the place on its page in page points.
    case paper(DeskPaper, CGPoint)
    /// The row of buttons above a page.
    case header(PageAddress)
    /// The blank strip around a page. Like the header, it hides whatever is beneath it.
    case margin(PageAddress)
    case desk
}

/// Finds the topmost card under `point`. `pages` holds the sizes of pages that are not A4.
func deskTouch(_ point: CGPoint, in size: CGSize, desk: PersonalDesk, pages: [PageAddress: CGSize] = [:]) -> DeskTouch {
    guard point.x.isFinite, point.y.isFinite else { return .desk }
    let plain = DomainPage()
    for item in desk.items.reversed() {
        guard let card = DeskPaper(item, on: desk, in: size, page: CGSize(width: plain.width, height: plain.height)),
              card.covers(point) else { continue }
        if card.heads(point) { return .header(item.id) }
        guard let sheet = pages[item.id].map({ DeskPaper(item, on: desk, in: size, page: $0) }) ?? card,
              sheet.holds(point) else { return .margin(item.id) }
        return .paper(sheet, sheet.pagePoint(for: point))
    }
    return .desk
}

/// The page a contact at `point` writes on, or nil on a header, a margin or the bare desk.
func deskHit(_ point: CGPoint, in size: CGSize, desk: PersonalDesk) -> PageAddress? {
    guard case .paper(let sheet, _) = deskTouch(point, in: size, desk: desk) else { return nil }
    return sheet.address
}
