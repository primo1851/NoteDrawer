import Foundation

/// Two A4 sheets on an infinite desk, the later one on top and tilted.
private func overlappingDesk(zoom: CGFloat = 1) -> (desk: PersonalDesk, lower: PersonalDesk.Item, top: PersonalDesk.Item) {
    let lower = PersonalDesk.Item(id: PageAddress(notebookID: UUID(), pageID: UUID()), center: CGPoint(x: 0.45, y: 0.5))
    let top = PersonalDesk.Item(id: PageAddress(notebookID: UUID(), pageID: UUID()), center: CGPoint(x: 0.55, y: 0.5), angle: 10)
    var desk = PersonalDesk(name: "Fixture", infinite: true)
    desk.zoom = zoom
    desk.items = [lower, top]
    return (desk, lower, top)
}

/// The desk point of a spot on a sheet, worked out here from the card's frame alone: `u` and `v`
/// run from 0 to 1 across the paper, below a 48 point header, centered in what is left.
private func spot(_ u: CGFloat, _ v: CGFloat, on item: PersonalDesk.Item, desk: PersonalDesk, in size: CGSize,
                  aspect: CGFloat = 210 / 297) -> CGPoint {
    let card = desk.frame(for: item, in: size)
    let room = CGSize(width: card.width, height: card.height - 48)
    let width = min(room.width, room.height * aspect), height = width / aspect
    let x = (u - 0.5) * width
    let y = 24 + (v - 0.5) * height
    let turn = CGFloat(item.angle) * .pi / 180
    return CGPoint(x: card.midX + x * cos(turn) - y * sin(turn), y: card.midY + x * sin(turn) + y * cos(turn))
}

func testA1RoutePencilcontacttoasheet() {
    let size = CGSize(width: 1180, height: 820)
    var (desk, lower, top) = overlappingDesk()
    let corner = spot(0.01, 0.99, on: lower, desk: desk, in: size)
    let overlap = CGPoint(x: 600, y: 430)
    precondition(deskHit(overlap, in: size, desk: desk) == top.id && deskHit(corner, in: size, desk: desk) == lower.id)

    // Every corner of the tilted sheet, just inside and just outside, at each zoom.
    for zoom in [0.4, 1, 2] as [CGFloat] {
        let (zoomed, _, tilted) = overlappingDesk(zoom: zoom)
        for (u, v) in [(0, 0), (1, 0), (0, 1), (1, 1)] as [(CGFloat, CGFloat)] {
            let inside = spot(u == 0 ? 0.004 : 0.996, v == 0 ? 0.004 : 0.996, on: tilted, desk: zoomed, in: size)
            guard case .paper(let paper, let point) = deskTouch(inside, in: size, desk: zoomed) else {
                preconditionFailure("The corner of a tilted sheet was missed")
            }
            precondition(paper.address == tilted.id)
            // The page point is the same share of the page, and maps back to the same place on the desk.
            precondition(abs(point.x / paper.page.width - (u == 0 ? 0.004 : 0.996)) < 0.0001)
            precondition(abs(point.y / paper.page.height - (v == 0 ? 0.004 : 0.996)) < 0.0001)
            let back = paper.deskPoint(for: point)
            precondition(hypot(back.x - inside.x, back.y - inside.y) < 0.0001)
            let outside = spot(u == 0 ? -0.004 : 1.004, v == 0 ? -0.004 : 1.004, on: tilted, desk: zoomed, in: size)
            precondition(deskHit(outside, in: size, desk: zoomed) != tilted.id)
        }
    }

    // The header and the blank strips beside the paper belong to the card. They never write, and
    // they never let a contact through to the sheet underneath.
    let card = desk.frame(for: top, in: size)
    var level = desk
    level.items[1].angle = 0
    let header = CGPoint(x: card.minX + 60, y: card.minY + 24)
    let margin = CGPoint(x: card.minX + 6, y: card.midY)
    var lowerOnly = level
    lowerOnly.items.removeLast()
    precondition(deskHit(header, in: size, desk: level) == nil && deskHit(margin, in: size, desk: level) == nil)
    precondition(deskTouch(header, in: size, desk: level) == .header(top.id))
    precondition(deskTouch(margin, in: size, desk: level) == .margin(top.id))
    precondition(deskHit(margin, in: size, desk: lowerOnly) == lower.id)

    // Bringing the lower sheet forward gives it the overlap.
    desk.move(lower.id, by: .zero)
    precondition(deskHit(overlap, in: size, desk: desk) == lower.id)

    // Empty desk, bare desk, and values that cannot be mapped.
    precondition(deskHit(overlap, in: size, desk: PersonalDesk(name: "Empty")) == nil)
    precondition(deskTouch(CGPoint(x: 4, y: 4), in: size, desk: desk) == .desk)
    precondition(deskHit(CGPoint(x: CGFloat.nan, y: 430), in: size, desk: desk) == nil)
    precondition(deskHit(overlap, in: .zero, desk: desk) == nil)
    precondition(deskHit(CGPoint(x: 10, y: 10), in: CGSize(width: 300, height: 40), desk: desk) == nil)
    for broken in [CGFloat.nan, .infinity] {
        var bent = desk
        bent.items[1].center.x = broken
        // The card that cannot be placed is passed over; the one beneath still answers.
        precondition(deskHit(overlap, in: size, desk: bent) == top.id)
        bent = desk
        bent.items[1].angle = Double(broken)
        precondition(deskHit(overlap, in: size, desk: bent) == top.id)
    }

    // A page of other proportions has its own margins; a page with no area is not writable.
    var wide = PersonalDesk(name: "Wide", infinite: true)
    wide.items = [PersonalDesk.Item(id: lower.id, center: CGPoint(x: 0.5, y: 0.5))]
    let above = CGPoint(x: 590, y: wide.frame(for: wide.items[0], in: size).minY + 60)
    precondition(deskHit(above, in: size, desk: wide) == lower.id)
    precondition(deskTouch(above, in: size, desk: wide, pages: [lower.id: CGSize(width: 800, height: 400)]) == .margin(lower.id))
    precondition(deskTouch(above, in: size, desk: wide, pages: [lower.id: CGSize(width: 0, height: 400)]) == .margin(lower.id))

    // While a sheet is carried it is found where it is drawn, and it comes to the front once put down.
    var carried = level
    carried.shift(lower.id, by: CGSize(width: -120, height: 30), in: size)
    precondition(carried.items.map(\.id) == level.items.map(\.id))
    let from = level.frame(for: level.items[0], in: size), to = carried.frame(for: carried.items[0], in: size)
    precondition(abs(to.minX - from.minX + 120) < 0.0001 && abs(to.minY - from.minY - 30) < 0.0001)
    var dropped = level
    dropped.drag(lower.id, translation: CGSize(width: -120, height: 30), in: size)
    precondition(dropped.items.last == carried.items.first && dropped.items.first?.id == top.id)
    print("PASS: a contact finds the sheet it touches through tilt, zoom, overlap, header and margins")
}
