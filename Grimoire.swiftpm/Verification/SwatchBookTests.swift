import Foundation

func swatchBookTest() {
    let english = Locale(identifier: "en_US"), utc = TimeZone(identifier: "UTC")!
    let day = Date(timeIntervalSinceReferenceDate: 819_800_000)
    func color(_ ink: ManuscriptInk) -> [Double] {
        let v = Int(ink.hex, radix: 16)!
        return [v >> 16, v >> 8 & 255, v & 255].map { Double($0) / 255 } + [1]
    }
    func word(_ row: Int, _ ink: ManuscriptInk, _ profile: VectorBrushProfile?, x: Double = 60) -> VectorInkStroke {
        let y = Double(row) * SwatchBook.rowHeight + 40
        let samples = stride(from: 0.0, through: 80, by: 4).map { VectorInkSample(x: x + $0, y: y + 8 * sin($0 / 6), radius: 1.2) }
        return VectorInkStroke(samples: samples, rgba: color(ink), brushProfile: profile, written: day)
    }
    func ink(_ page: DomainPage) -> VectorInkArtwork { try! VectorInkArtwork.decode(page.layers[1].payload) }
    func write(_ page: DomainPage, _ strokes: [VectorInkStroke]) -> DomainPage {
        var next = page
        next.layers[1].payload = try! JSONEncoder().encode(VectorInkArtwork(strokes: strokes))
        return next
    }
    func refresh(_ page: DomainPage, _ hand: InkSwatch.Hand? = nil) -> DomainPage {
        SwatchBook.refreshed(page, hand: hand, now: day, locale: english, timeZone: utc)
    }
    func labels(_ page: DomainPage) -> [String] {
        page.layers[0].children.dropFirst().map { String(decoding: $0.payload!, as: UTF8.self) }
    }

    // A new page: ruled, titled and empty, the size of the page before it.
    var a5 = DomainPage(); a5.width = 420; a5.height = 595; a5.paperFinish = PaperFinish.laid.rawValue
    let small = SwatchBook.page(like: a5), empty = SwatchBook.page(like: DomainPage())
    precondition(small.width == 420 && small.inkPaper == .laid && SwatchBook.rows(small).count == 8 && SwatchBook.rows(empty).count == 12)
    precondition(empty.swatches == [] && !SwatchBook.isFull(empty) && refresh(empty) == empty && labels(empty).isEmpty)
    for page in [small, empty] {
        precondition(SwatchBook.labelX(page) > page.width / 2 && SwatchBook.labelX(page) + SwatchBook.labelWidth(page) < page.width)
        precondition(page.layers[0].children.allSatisfy { $0.textBox!.valid })
    }

    // Writing in an empty row adds its entry with the pen in hand, exactly.
    let dip = PenFeel.profile(.dip, width: 1.8), broad = PenFeel.profile(.parallel, width: 2.4 * PenFeel.pointsPerMillimetre, angle: 35)
    let first = word(1, .ironGall, dip)
    var page = refresh(write(empty, [first]), InkSwatch.Hand(profile: dip, width: 1.8, opacity: 1))
    precondition(page.swatches!.count == 1 && page.swatches![0].row == 1 && page.swatches![0].made == day)
    precondition(labels(page) == ["**Iron gall**\nDip pen · 1.8 pt\nDec 24, 2026"], "\(labels(page))")
    // The stroke's nib was adjusted to the zoom. The entry keeps the nib that was held.
    let swept = PenFeel.visibleHairline(PenFeel.continuousParallel(broad, diameter: broad.size), diameter: broad.size, zoom: 0.5)
    let second = word(3, .vermilion, swept)
    page = refresh(write(page, [first, second]), InkSwatch.Hand(profile: broad, width: broad.size, opacity: 0.8))
    precondition(page.swatches!.map(\.row) == [1, 3] && page.swatches![0].id == SwatchBook.swatch(atHeight: 70, in: page)?.id)
    precondition(labels(page)[1] == "**Vermilion**\nParallel pen · 2.4 mm · 35°\nDec 24, 2026", labels(page)[1])
    let picked = SwatchBook.swatch(atHeight: 3 * 64 + 1, in: page)!.preset
    precondition(picked.valid && picked.penProfile == broad && picked.width == broad.size && picked.opacity == 0.8)
    precondition(picked.color == Array(color(.vermilion).prefix(3)) && ManuscriptInk.matching(picked.color) == .vermilion)
    precondition(SwatchBook.swatch(atHeight: 2 * 64 + 1, in: page) == nil && SwatchBook.swatch(atHeight: -5, in: page) == nil)

    // More writing in a row, a label of the writer's own, and writing beside the rows change nothing.
    LayerTree.edit(&page.layers, page.layers[0].children[1].id) { $0.payload = Data("Grandmother's ink".utf8) }
    let more = write(page, [first, second, word(1, .sepia, dip, x: 160), word(5, .sepia, dip, x: 420), word(0, .sepia, dip)])
    precondition(refresh(more) == more)

    // Moved to another row, an entry and its label follow. The entry is the same.
    var moved = first; for i in moved.samples.indices { moved.samples[i].y += 4 * SwatchBook.rowHeight }
    let after = refresh(write(page, [moved, second]))
    precondition(after.swatches!.map(\.row) == [3, 5] && after.swatches![1].id == page.swatches![0].id && after.swatches![1].profile == dip)
    let label = after.layers[0].children[1]
    precondition(String(decoding: label.payload!, as: UTF8.self) == "Grandmother's ink" && Int(label.textBox!.y / 64) == 5)

    // Erased, a row is free again, and its label is gone. A trace is not a swatch.
    var scraped = VectorInkArtwork(strokes: [first, second])
    _ = scraped.scrape(path: [LassoPoint(x: 60, y: 104)], radius: 3, whole: true)
    for left in [[second], scraped.strokes] {
        let erased = refresh(write(page, left))
        precondition(erased.swatches!.map(\.row) == [3] && labels(erased).count == 1)
        let again = refresh(write(erased, left + [word(1, .carbon, nil)]), InkSwatch.Hand(profile: nil, width: 3, opacity: 1))
        precondition(again.swatches!.map(\.inkName) == ["Carbon black", "Vermilion"] && labels(again).last!.contains("Pen · 3 pt"))
    }
    // Part of the first stroke erased, or all of it with more writing beside it: still the entry.
    var part = VectorInkArtwork(strokes: [first, second])
    _ = part.erase(path: [LassoPoint(x: 100, y: 60), LassoPoint(x: 100, y: 130)], radius: 4)
    precondition(refresh(write(page, part.strokes)).swatches == page.swatches)
    let other = word(1, .ironGall, dip, x: 160)
    let kept = refresh(write(page, [other, second])).swatches!
    precondition(kept.map(\.id) == page.swatches!.map(\.id) && kept[0].stroke == other.id)

    // Without the pen in hand, for ink pasted here, the stroke says what it was. A color that is no
    // historical ink goes by its number.
    var custom = word(2, .sepia, swept); custom.rgba = [1, 0, 0.5, 0.7]
    let pasted = refresh(write(empty, [custom])).swatches![0]
    precondition(pasted.inkName == "#FF0080" && pasted.profile?.nib?.sweepVersion == nil && pasted.profile?.nib?.angle == broad.nib?.angle && pasted.opacity == 0.7)
    precondition(refresh(write(empty, [word(2, .sepia, dip)]), InkSwatch.Hand(profile: broad, width: 9, opacity: 1)).swatches![0].profile == dip, "a pen of another kind is not the one that wrote")

    // Copied, saved, hidden or damaged, the page keeps its list.
    let copy = page.duplicated()
    precondition(refresh(copy).swatches!.map(\.id) == page.swatches!.map(\.id) && labels(refresh(copy)) == labels(page))
    precondition(try! JSONDecoder().decode(DomainPage.self, from: JSONEncoder().encode(page)) == page)
    precondition(!String(decoding: try! JSONEncoder().encode(DomainPage()), as: UTF8.self).contains("swatches"))
    var hidden = page; hidden.layers[1].visible = false
    precondition(refresh(hidden) == hidden)
    var damaged = page; damaged.layers[1].payload = Data("no".utf8)
    precondition(refresh(damaged) == damaged)
    var plain = page; plain.swatches = nil
    precondition(refresh(plain) == plain)

    // Full pages, the page to open, and the page after one.
    let full = refresh(write(small, SwatchBook.rows(small).map { word($0, .sepia, dip) }))
    precondition(SwatchBook.isFull(full) && labels(full).count == 8)
    var book = DomainDocument()
    precondition(book.swatchPage == nil)
    book.pages = [DomainPage(), full]; precondition(book.swatchPage?.id == full.id)
    book.pages = [page, DomainPage(), full]; precondition(book.swatchPage?.id == page.id)
    let next = book.newPage(following: page, layers: [.vectorInk()]).page
    precondition(next.swatches == nil && next.paperStyle != "Ruled" && next.paperSpacing == nil)
    // Listing a swatch does not make its page be read again.
    precondition(page.swatches != nil && page.recognitionArtwork.swatches == nil)
    print("PASS: the swatch book lists each ink as it is written and gives back the pen that wrote it")
}
