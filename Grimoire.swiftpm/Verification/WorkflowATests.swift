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

private func deskSample(_ index: Int, force: Double = 0.4) -> DeskSample {
    DeskSample(x: 100 + Double(index) * 3.25, y: 200 - Double(index), time: 10 + Double(index) / 240,
               force: force, altitude: 1.1, azimuth: 0.3, roll: index == 2 ? nil : 0.1)
}

func testA2Writeinplacewithonelivecanvas() throws {
    let A = PageAddress(notebookID: UUID(), pageID: UUID()), B = PageAddress(notebookID: UUID(), pageID: UUID())
    let layer = UUID()
    let realSamples = (0..<3).map { deskSample($0) }
    let guess = deskSample(9)
    var committed: [PageAddress: [DeskSample]] = [:]
    var staleWriteCount = 0

    // The Pencil lands on A before A is open. Nothing can be written until its revision is known.
    var queue = DeskInkQueue()
    precondition(queue.begin(1, on: A, erasing: false))
    queue.add(1, Array(realSamples.prefix(1)))
    precondition((try? queue.finishFirst(on: A, revision: 7)) == nil)
    queue.open(layer: layer, revision: 7)
    queue.add(1, Array(realSamples.dropFirst()), predicted: [guess])
    precondition(queue.first?.predicted == [guess])

    // A second contact on B while the first is down leaves no ink and takes nothing over.
    precondition(!queue.begin(2, on: B, erasing: false))
    queue.add(2, [deskSample(5)])
    queue.lift(2)
    precondition(queue.first?.lifted == false)
    queue.lift(1)

    // The notebook moved on to revision 8, so the stroke is kept and not written.
    do {
        committed[A] = try queue.finishFirst(on: A, revision: 8)
        staleWriteCount += 1
    } catch { precondition(error as? DeskStroke.Refusal == .changed) }
    do {
        committed[B] = try queue.finishFirst(on: B, revision: 7)
        staleWriteCount += 1
    } catch { precondition(error as? DeskStroke.Refusal == .otherSheet) }
    precondition(queue.first?.samples == realSamples)
    committed[A] = try queue.finishFirst(on: A, revision: 7)
    precondition(committed[A] == realSamples && committed[B] == nil && staleWriteCount == 0)
    // It leaves the queue only once the notebook has it.
    precondition(queue.first?.samples == realSamples)
    queue.wrote()
    precondition(queue.first == nil)

    // A stroke is handed over once.
    var single = DeskStroke(on: A, erasing: false)
    single.add(realSamples)
    single.open(layer: layer, revision: 3)
    precondition((try? single.finish(on: A, revision: 3)) == nil, "Still under way")
    single.lift()
    let handed = try single.finish(on: A, revision: 3)
    precondition(handed == realSamples)
    do { _ = try single.finish(on: A, revision: 3); preconditionFailure("Written twice") }
    catch { precondition(error as? DeskStroke.Refusal == .finished) }

    // Trying again takes the page as it is now, with the same samples.
    precondition(queue.begin(3, on: A, erasing: true))
    queue.add(3, realSamples)
    queue.lift(3)
    queue.open(layer: layer, revision: 8)
    precondition((try? queue.finishFirst(on: A, revision: 9)) == nil)
    queue.reopen()
    precondition(queue.first?.revision == nil)
    queue.open(layer: layer, revision: 9)
    precondition(queue.first?.erasing == true)
    // The notebook refused the edit, so nothing was written and the same stroke goes in again.
    _ = try queue.finishFirst(on: A, revision: 9)
    queue.reopen()
    queue.wrote()
    precondition(queue.first?.samples == realSamples)
    queue.open(layer: layer, revision: 9)
    let retried = try queue.finishFirst(on: A, revision: 9)
    precondition(retried == realSamples)
    queue.wrote()

    // Quick strokes on two sheets are written in the order they were made.
    for (contact, sheet) in [(4, A), (5, B), (6, A)] {
        precondition(queue.begin(contact, on: sheet, erasing: false))
        queue.add(contact, [deskSample(contact)])
        queue.lift(contact)
    }
    var order: [PageAddress] = []
    while let next = queue.first {
        queue.open(layer: layer, revision: 1)
        order.append(next.address)
        let written = try queue.finishFirst(on: next.address, revision: 1)
        precondition(written == next.samples)
        queue.wrote()
    }
    precondition(order == [A, B, A])

    // A cancelled contact leaves nothing; earlier strokes stay.
    precondition(queue.begin(7, on: A, erasing: false))
    queue.add(7, realSamples)
    queue.lift(7)
    precondition(queue.begin(8, on: B, erasing: false))
    queue.add(8, realSamples)
    queue.cancel(8)
    precondition(queue.strokes.map(\.address) == [A])

    // The Pencil's later, truer pressure replaces the first guess. Readings that are not numbers are left out.
    precondition(queue.begin(9, on: A, erasing: false))
    queue.add(9, [deskSample(0, force: 0.1), deskSample(1, force: .nan), deskSample(2)])
    precondition(queue.strokes.last?.samples.count == 2)
    queue.correct(9, sample: 0, force: 0.8, roll: 0.2)
    queue.correct(9, sample: 40, force: 0.8, roll: nil)
    precondition(queue.strokes.last?.samples.first?.force == 0.8 && queue.strokes.last?.samples.first?.roll == 0.2)
    queue.lift(9)
    precondition(queue.current == nil)
    while queue.first != nil { queue.hold() }
    queue.discard(on: A)
    precondition(queue.first == nil && queue.held.isEmpty)

    // B will not open. Its stroke is set aside whole, and the sheet in use goes on taking ink.
    precondition(queue.begin(10, on: B, erasing: false))
    queue.add(10, realSamples)
    queue.hold()
    precondition(queue.held.isEmpty, "A stroke still being drawn stays where it is")
    queue.lift(10)
    queue.hold()
    precondition(queue.first == nil && queue.held.map(\.samples) == [realSamples])
    precondition(queue.begin(11, on: A, erasing: false))
    queue.add(11, [deskSample(0)])
    queue.open(layer: layer, revision: 4)
    // Trying B again, even while A is being written on, neither disturbs A nor loses B.
    queue.retry(on: B)
    queue.add(11, [deskSample(1)])
    queue.lift(11)
    precondition(queue.held.isEmpty && queue.strokes.map(\.address) == [A, B])
    let onA = try queue.finishFirst(on: A, revision: 4)
    precondition(onA == [deskSample(0), deskSample(1)])
    queue.wrote()
    queue.open(layer: layer, revision: 1)
    let onB = try queue.finishFirst(on: B, revision: 1)
    precondition(onB == realSamples)
    queue.wrote()
    // The desk closes under the Pencil: what was drawn is a whole stroke, and later contacts are not locked out.
    precondition(queue.begin(20, on: A, erasing: false))
    queue.add(20, realSamples)
    queue.interrupt()
    precondition(queue.current == nil && queue.first?.lifted == true && queue.first?.samples == realSamples)
    queue.add(20, [deskSample(3)])
    precondition(queue.first?.samples == realSamples)
    queue.hold()
    queue.discard(on: A)
    // A contact that left nothing readable is not kept, and takes no other ink with it.
    for (contact, readings) in [(21, realSamples), (22, [deskSample(0, force: .infinity)])] {
        precondition(queue.begin(contact, on: A, erasing: false))
        queue.add(contact, readings)
        queue.lift(contact)
        queue.hold()
    }
    precondition(queue.first == nil && queue.held.map(\.samples) == [realSamples])
    queue.discard(on: A)
    // Letting one sheet's ink go leaves another's.
    for (contact, sheet) in [(12, A), (13, B)] {
        precondition(queue.begin(contact, on: sheet, erasing: false))
        queue.add(contact, realSamples)
        queue.lift(contact)
        queue.hold()
    }
    queue.discard(on: A)
    precondition(queue.held.map(\.address) == [B])
    print("PASS: desk strokes keep their sheet, order and readings, and never land on a changed or different page")
}

func testA2PagesThatTakeInkOnTheDesk() throws {
    var page = DomainPage()
    page.layers = [.vectorInk()]
    precondition(DeskPageSupport.layer(on: page) == page.layers[0].id && DeskPageSupport.refusal(for: page) == nil)

    // Every other kind of page is opened instead, and says so before any ink is lost.
    var endless = page
    endless.kind = .infinite
    var pdf = page
    pdf.pdfBackground = Data([1])
    var pencilKit = page
    pencilKit.layers = [DomainLayer(name: "Ink", kind: .ink)]
    var paint = page
    paint.layers = [DomainLayer(name: "Paint", kind: .raster)]
    var hidden = page
    hidden.layers[0].visible = false
    var linked = page
    linked.layers[0].assetID = UUID()
    var blended = page
    blended.layers[0].blendMode = "multiply"
    var index = page
    index.indexQuery = PageIndexQuery(title: "Index")
    for other in [endless, pdf, pencilKit, paint, hidden, linked, blended, index] {
        precondition(DeskPageSupport.layer(on: other) == nil && DeskPageSupport.refusal(for: other) != nil)
    }
    // The pen in use on a page with several layers is the one Focus would write with.
    var mixed = page
    mixed.layers.append(DomainLayer(name: "Paint", kind: .raster))
    precondition(DeskPageSupport.layer(on: mixed) == page.layers[0].id)
    print("PASS: plain vector pages take ink on the desk, and other pages say they must be opened")
}
