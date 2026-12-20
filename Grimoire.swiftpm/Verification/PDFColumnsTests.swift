import Foundation

/// KAN-73: a page set in two columns reflows column by column, a full-width heading breaks
/// the columns, and a page in one column, or with a short table, keeps its order.
func pdfColumnsTest() {
    func line(_ text: String, _ y: Double, x: Double = 72, width: Double = 220, size: Double = 10, page: Int = 0) -> PDFTextLine {
        PDFTextLine(text: text, size: size, x: x, y: y, width: width, page: page, pageWidth: 612, pageHeight: 792)
    }
    // Two columns of 220 points with a 24-point gutter, a full-width heading between two bands.
    var lines: [PDFTextLine] = [line("Columns and Gutters", 60, x: 150, width: 300, size: 18)]
    let leftA = ["The left column opens the page and runs down its", "side of the gutter, line after line, until the", "paragraph comes to its natural end here."]
    let rightA = ["The right column follows on after the left one", "and must be read only once the left column has", "finished, which is the point of this test."]
    for (i, t) in leftA.enumerated() { lines.append(line(t, 100 + Double(i) * 13, width: i == 2 ? 120 : 220)) }
    for (i, t) in rightA.enumerated() { lines.append(line(t, 100 + Double(i) * 13, x: 316, width: i == 2 ? 110 : 220)) }
    lines.append(line("A Heading Across Both", 200, x: 72, width: 464, size: 14))
    let leftB = ["Below the heading the left column starts again", "with a new paragraph that also ends after a few", "lines of ordinary prose set in ten points."]
    let rightB = ["And the right column below the heading closes", "the page, after which nothing else is printed", "on it at all, not even a page number."]
    for (i, t) in leftB.enumerated() { lines.append(line(t, 240 + Double(i) * 13, width: i == 2 ? 130 : 220)) }
    for (i, t) in rightB.enumerated() { lines.append(line(t, 240 + Double(i) * 13, x: 316, width: i == 2 ? 100 : 220)) }
    lines.sort { ($0.y, $0.x) < ($1.y, $1.x) }   // as PDFKit gives them: across the page, row by row
    precondition(PDFColumns.gutter(lines) != nil, "no gutter found")
    let blocks = PDFReflow.chapters(from: lines, title: "Columns").flatMap(\.blocks)
    let texts = blocks.map(\.text)
    let expected = [leftA, rightA, leftB, rightB].map { $0.joined(separator: " ") }
    var at = 0
    for paragraph in expected {
        guard let i = texts[at...].firstIndex(of: paragraph) else { preconditionFailure("missing or out of order: \(paragraph)\n\(texts)") }
        at = i + 1
    }
    let heading = texts.firstIndex { $0.contains("A Heading Across Both") }
    precondition(heading != nil && heading! > texts.firstIndex(of: expected[1])! && heading! < texts.firstIndex(of: expected[2])!, "\(texts)")

    // One column: nothing is reordered.
    var single: [PDFTextLine] = []
    for i in 0..<12 { single.append(line("Single column line number \(i) of plain prose that fills the measure", 100 + Double(i) * 13, width: i == 11 ? 200 : 460)) }
    precondition(PDFColumns.gutter(single) == nil)
    precondition(PDFColumns.ordered(single).map(\.text) == single.map(\.text))

    // A short two-column table in one column of text: its rows stay together.
    var table: [PDFTextLine] = []
    for i in 0..<10 {
        table.append(line("Term \(i)", 100 + Double(i) * 13, width: 50))
        table.append(line("Meaning \(i)", 100 + Double(i) * 13, x: 330, width: 70))
    }
    precondition(PDFColumns.gutter(table) == nil, "a table read as columns")
    precondition(PDFColumns.ordered(table).map(\.text) == table.map(\.text))

    // Two pages keep their page order, each read in its columns.
    let second = lines.map { var l = $0; l.page = 1; return l }
    let both = PDFColumns.ordered(lines + second)
    precondition(both.prefix(lines.count).allSatisfy { $0.page == 0 } && both.suffix(lines.count).allSatisfy { $0.page == 1 })
    print("pdfColumnsTest passed")
}
