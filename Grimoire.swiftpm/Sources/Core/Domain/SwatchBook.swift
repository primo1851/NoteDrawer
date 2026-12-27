import Foundation

/// One entry of the swatch book (KAN-153): an ink and the pen that wrote it, as a row of the page.
struct InkSwatch: Codable, Equatable, Identifiable {
    var id = UUID()
    var row: Int
    /// The first stroke written in the row. The entry follows it when the writing is moved.
    var stroke: UUID
    var rgb: [Double]
    var profile: VectorBrushProfile?
    var width: Double
    var opacity: Double
    var made: Date

    /// The pen being held, which a new entry records exactly.
    struct Hand {
        var profile: VectorBrushProfile?
        var width: Double
        var opacity: Double
    }

    var inkName: String {
        guard rgb.count == 3 else { return "Ink" }
        return ManuscriptInk.matching(rgb)?.rawValue ?? "#" + ColorHex.string(red: rgb[0], green: rgb[1], blue: rgb[2])
    }
    var penName: String {
        let name = profile?.name.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? profile?.pen?.name ?? "Pen" : name
    }
    /// The pen and its width: in millimeters for the Parallel pen, as it is sold, or in points.
    func detail(locale: Locale = .current) -> String {
        let numbers = NumberFormatter()
        numbers.locale = locale
        numbers.numberStyle = .decimal
        numbers.maximumFractionDigits = 1
        func text(_ value: Double) -> String { numbers.string(from: NSNumber(value: value)) ?? "\(value)" }
        guard profile?.pen == .parallel else { return "\(penName) · \(text(width)) pt" }
        var parts = [penName, text(width / PenFeel.pointsPerMillimetre) + " mm"]
        if let nib = profile?.nib, !nib.followsAzimuth, nib.followsRoll != true { parts.append("\(Int((-nib.angle * 180 / .pi).rounded()))°") }
        return parts.joined(separator: " · ")
    }
    func day(locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        let dates = DateFormatter()
        dates.locale = locale
        dates.timeZone = timeZone
        dates.dateStyle = .medium
        dates.timeStyle = .none
        return dates.string(from: made)
    }

    /// The pen to pick up again: the same ink, width and nib.
    var preset: WritingPreset {
        WritingPreset(id: id, name: penName, penProfile: profile, width: min(960, max(0.5, width)),
                      opacity: min(1, max(0.05, opacity)), color: rgb)
    }
}

/// A page where every row holds an ink, written by hand, with the name of the pen and the day. A
/// new ink needs no setting up: writing in an empty row labels it. The writing is ordinary ink, so
/// it dries, ages, exports and prints like the rest of the notebook.
enum SwatchBook {
    static let title = "Swatch book"
    /// The page is ruled at this distance, and each row is written on its line.
    static let rowHeight = 64.0
    static let margin = 32.0
    static let labelsName = "Swatch labels"

    /// The rows to write in. The first strip of the page is its title.
    static func rows(_ page: DomainPage) -> Range<Int> { 1..<max(1, Int(page.height / rowHeight)) }
    static func labelWidth(_ page: DomainPage) -> Double { min(200, max(110, page.width * 0.36)) }
    static func labelX(_ page: DomainPage) -> Double { page.width - margin - labelWidth(page) }
    static func isFull(_ page: DomainPage) -> Bool { (page.swatches ?? []).count >= rows(page).count }

    /// The entry in the row at this height of the page.
    static func swatch(atHeight y: Double, in page: DomainPage) -> InkSwatch? {
        guard y.isFinite, y >= 0 else { return nil }
        let row = Int(y / rowHeight)
        return page.swatches?.first { $0.row == row }
    }

    /// A new, empty swatch book page on the same paper as `source`.
    static func page(like source: DomainPage, pen: DomainLayer = .vectorInk()) -> DomainPage {
        var page = DomainPage()
        page.name = title
        if source.kind == .fixed, source.width >= 300, source.height >= rowHeight * 5 {
            page.width = source.width
            page.height = source.height
        }
        page.sectionID = source.sectionID
        page.paperFinish = source.paperFinish
        page.grainPercent = source.grainPercent
        page.paperStyle = "Ruled"
        page.paperSpacing = rowHeight
        page.swatches = []
        page.layers = [labels(on: page), pen]
        return page
    }

    /// The page with an entry for every row that has writing in it. An entry stays for as long as
    /// its row holds ink, follows its writing to another row, and goes when the row is erased.
    static func refreshed(_ page: DomainPage, hand: InkSwatch.Hand? = nil, now: Date = Date(),
                          locale: Locale = .current, timeZone: TimeZone = .current) -> DomainPage {
        guard let before = page.swatches else { return page }
        var written: [Int: [(stroke: VectorInkStroke, last: Bool)]] = [:]
        var places: [UUID: Int] = [:]
        let rows = rows(page), edge = labelX(page)
        for layer in LayerTree.rows(page.layers).map(\.layer)
        where layer.kind == .vectorInk && !Highlighter.isHighlighter(layer) {
            // Ink that can't be read is no reason to drop what the page already lists.
            guard let ink = try? VectorInkArtwork.decode(layer.payload) else { return page }
            for stroke in ink.strokes where !stroke.isTrace {
                let xs = stroke.samples.map(\.x), ys = stroke.samples.map(\.y)
                guard let left = xs.min(), let right = xs.max(), let top = ys.min(), let bottom = ys.max(), (left + right) / 2 < edge else { continue }
                let row = Int(((top + bottom) / 2 / rowHeight).rounded(.down))
                guard rows.contains(row) else { continue }
                written[row, default: []].append((stroke, stroke.id == ink.strokes.last?.id))
                places[stroke.id] = row
            }
        }
        var entries: [Int: InkSwatch] = [:]
        for var entry in before {
            guard let row = places[entry.stroke] ?? (written[entry.row] == nil ? nil : entry.row), entries[row] == nil else { continue }
            entry.row = row
            if places[entry.stroke] == nil, let first = written[row]?.first { entry.stroke = first.stroke.id }
            entries[row] = entry
        }
        for (row, strokes) in written where entries[row] == nil {
            guard let first = strokes.first, first.stroke.rgba.count == 4 else { continue }
            let stroke = first.stroke
            var entry = InkSwatch(row: row, stroke: stroke.id, rgb: Array(stroke.rgba.prefix(3)), profile: stroke.brushProfile,
                                  width: stroke.brushProfile?.size ?? 2 * (stroke.samples.map(\.radius).max() ?? 1),
                                  opacity: stroke.rgba[3], made: stroke.written ?? now)
            // How one stroke was swept is not part of the pen.
            entry.profile?.nib?.sweepVersion = nil
            if let hand, first.last, hand.profile?.pen == stroke.brushProfile?.pen {
                entry.profile = hand.profile
                entry.width = hand.width
                entry.opacity = hand.opacity
            }
            entries[row] = entry
        }
        let after = entries.values.sorted { $0.row < $1.row }
        guard after != before else { return page }
        var next = page
        next.swatches = after
        relabel(&next, from: before, to: after, locale: locale, timeZone: timeZone)
        return next
    }

    // MARK: Labels

    private static func text(_ name: String, _ body: String, on page: DomainPage, x: Double, y: Double, width: Double, size: Double) -> DomainLayer {
        var layer = DomainLayer(name: name, kind: .text, payload: Data(body.utf8))
        var box = TextBoxStyle(x: x, y: y, width: width)
        box.size = size
        box.face = .serif
        layer.textBox = box
        return layer
    }
    private static func labels(on page: DomainPage) -> DomainLayer {
        var group = DomainLayer(name: labelsName, kind: .group)
        group.children = [text(title, title, on: page, x: margin, y: 20, width: page.width - margin * 2, size: 22)]
        return group
    }

    /// Adds, moves and removes labels with their entries. A label is only written once, so what the
    /// writer changes in it stays.
    private static func relabel(_ page: inout DomainPage, from before: [InkSwatch], to after: [InkSwatch], locale: Locale, timeZone: TimeZone) {
        let index: Int
        if let found = page.layers.firstIndex(where: { $0.kind == .group && $0.name == labelsName }) { index = found } else {
            page.layers.insert(labels(on: page), at: 0)
            index = 0
        }
        let edge = labelX(page) - margin
        let rowNow = Dictionary(after.map { ($0.id, $0.row) }, uniquingKeysWith: { first, _ in first })
        page.layers[index].children = page.layers[index].children.compactMap { layer in
            guard var box = layer.textBox, box.x >= edge, box.y >= 0, box.y < page.height,
                  let entry = before.first(where: { $0.row == Int(box.y / rowHeight) }) else { return layer }
            guard let row = rowNow[entry.id] else { return nil }
            guard row != entry.row else { return layer }
            var moved = layer
            box.y += Double(row - entry.row) * rowHeight
            moved.textBox = box
            return moved
        }
        let known = Set(before.map(\.id))
        for entry in after where !known.contains(entry.id) {
            let body = "**\(entry.inkName)**\n\(entry.detail(locale: locale))\n\(entry.day(locale: locale, timeZone: timeZone))"
            page.layers[index].children.append(text(entry.inkName, body, on: page, x: labelX(page), y: Double(entry.row) * rowHeight + 9,
                                                    width: labelWidth(page), size: 10))
        }
    }
}

extension DomainDocument {
    /// The swatch book page to open: the last one with an empty row, or the last one there is.
    var swatchPage: DomainPage? {
        let books = pages.filter { $0.swatches != nil }
        return books.last { !SwatchBook.isFull($0) } ?? books.last
    }
}
