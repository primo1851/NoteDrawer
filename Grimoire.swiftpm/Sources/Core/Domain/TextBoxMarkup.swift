import Foundation

/// Where a text box sits and how it reads (E2). A text layer with no box is a legacy label,
/// centred on the page.
struct TextBoxStyle: Codable, Equatable {
    enum Alignment: String, Codable, CaseIterable { case left, center, right }
    enum Face: String, Codable, CaseIterable { case serif, sans, hand, mono }
    /// Top-left corner and width, in page points.
    var x: Double
    var y: Double
    var width: Double
    /// Body text size in points; headings scale from it.
    var size = 18.0
    var alignment: Alignment? = nil
    var face: Face? = nil
    var rgba: [Double]? = nil

    var valid: Bool {
        [x, y, width, size].allSatisfy(\.isFinite) && (40...4000).contains(width) && (6...144).contains(size)
            && (rgba == nil || (rgba!.count == 4 && rgba!.allSatisfy { $0.isFinite && (0...1).contains($0) }))
    }

    /// A box across the page with standard margins, at `top`.
    static func standard(on page: DomainPage, top: Double? = nil) -> TextBoxStyle {
        let margin = min(72, page.width * 0.1)
        return TextBoxStyle(x: margin, y: top ?? margin, width: max(40, page.width - margin * 2))
    }
}

/// A small Markdown subset for text boxes: `#`, `##` and `###` headings, `- ` bullets,
/// `1. ` numbered items (indented two spaces per level), `**bold**` and `*italic*`.
/// The text stays plain, so search, copy and older versions still read it.
enum TextBoxMarkup {
    struct Run: Equatable {
        var text: String
        var bold = false
        var italic = false
        /// Formatting characters: kept while editing, hidden on the page.
        var marker = false
    }
    enum Kind: Equatable { case paragraph, heading(Int), bullet, numbered(Int) }
    struct Line: Equatable {
        var kind: Kind
        /// Nesting of list items, 0...4.
        var indent: Int
        /// The leading indentation and list or heading marker, as typed.
        var prefix: String
        var runs: [Run]
        /// Every character of the line, prefix included, in order.
        var source: String { prefix + runs.map(\.text).joined() }
    }

    static func parse(_ text: String) -> [Line] {
        text.components(separatedBy: "\n").map(line)
    }

    static func line(_ raw: String) -> Line {
        let chars = Array(raw)
        var i = 0
        while i < chars.count, chars[i] == " " { i += 1 }
        let spaces = i
        let indent = min(4, spaces / 2)
        var kind = Kind.paragraph
        var hashes = 0
        while i + hashes < chars.count, chars[i + hashes] == "#" { hashes += 1 }
        if spaces == 0, (1...3).contains(hashes), i + hashes < chars.count, chars[i + hashes] == " " {
            kind = .heading(hashes); i += hashes + 1
        } else if i + 1 < chars.count, chars[i] == "-" || chars[i] == "•", chars[i + 1] == " " {
            kind = .bullet; i += 2
        } else {
            var digits = 0
            while i + digits < chars.count, digits < 3, chars[i + digits].isASCII, chars[i + digits].isNumber { digits += 1 }
            if digits > 0, i + digits + 1 < chars.count, chars[i + digits] == ".", chars[i + digits + 1] == " ",
               let number = Int(String(chars[i..<(i + digits)])) {
                kind = .numbered(number); i += digits + 2
            }
        }
        if case .paragraph = kind { i = 0 }
        return Line(kind: kind, indent: kind == .paragraph ? 0 : indent,
                    prefix: String(chars[0..<i]), runs: inline(Array(chars[i...])))
    }

    /// Bold and italic spans; a marker without a partner later in the line stays as text.
    static func inline(_ chars: [Character]) -> [Run] {
        var runs: [Run] = []
        var buffer = ""
        var bold = false, italic = false
        func flush() {
            if !buffer.isEmpty { runs.append(Run(text: buffer, bold: bold, italic: italic)); buffer = "" }
        }
        func closes(_ from: Int, double: Bool) -> Bool {
            var j = from
            while j < chars.count {
                if chars[j] == "\\" { j += 2; continue }
                if chars[j] == "*" {
                    let pair = j + 1 < chars.count && chars[j + 1] == "*"
                    if double && pair { return true }
                    if !double && !pair { return j > from }
                    if pair { j += 2; continue }
                }
                j += 1
            }
            return false
        }
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\\", i + 1 < chars.count, chars[i + 1] == "*" {
                flush(); runs.append(Run(text: "\\", bold: bold, italic: italic, marker: true))
                buffer.append("*"); i += 2; continue
            }
            if c == "*" {
                let pair = i + 1 < chars.count && chars[i + 1] == "*"
                if pair, bold || closes(i + 2, double: true) {
                    flush(); runs.append(Run(text: "**", bold: bold, italic: italic, marker: true)); bold.toggle(); i += 2; continue
                }
                if !pair, italic || closes(i + 1, double: false) {
                    flush(); runs.append(Run(text: "*", bold: bold, italic: italic, marker: true)); italic.toggle(); i += 1; continue
                }
            }
            buffer.append(c); i += 1
        }
        flush()
        return runs
    }

    /// The words alone, without markers, for headings in a table of contents.
    static func plain(_ line: Line) -> String {
        line.runs.filter { !$0.marker }.map(\.text).joined().trimmingCharacters(in: .whitespaces)
    }

    // MARK: Editing commands, on the source text and a selected UTF-16 range.

    /// Wraps the selection in `marker` (or removes it when already wrapped). Returns the new
    /// text and selection.
    static func toggleWrap(_ text: String, selection: NSRange, marker: String) -> (String, NSRange) {
        let ns = text as NSString
        let m = (marker as NSString).length
        let range = clamp(selection, ns.length)
        if range.location >= m, range.location + range.length + m <= ns.length,
           ns.substring(with: NSRange(location: range.location - m, length: m)) == marker,
           ns.substring(with: NSRange(location: range.location + range.length, length: m)) == marker {
            let unwrapped = ns.replacingCharacters(in: NSRange(location: range.location - m, length: range.length + 2 * m),
                                                   with: ns.substring(with: range))
            return (unwrapped, NSRange(location: range.location - m, length: range.length))
        }
        let wrapped = ns.replacingCharacters(in: range, with: marker + ns.substring(with: range) + marker)
        return (wrapped, NSRange(location: range.location + m, length: range.length))
    }

    /// Gives the selected lines a heading, bullet or numbered prefix, or takes it off when every
    /// selected line already has it. `kind` .paragraph clears prefixes.
    static func setLines(_ text: String, selection: NSRange, to kind: Kind) -> (String, NSRange) {
        let ns = text as NSString
        let range = clamp(selection, ns.length)
        let block = ns.lineRange(for: range)
        var lines = ns.substring(with: block).components(separatedBy: "\n")
        let trailingNewline = lines.count > 1 && lines.last == ""
        if trailingNewline { lines.removeLast() }
        let parsed = lines.map(line)
        let all = parsed.allSatisfy { same($0.kind, kind) }
        var number = 0
        let rewritten = parsed.map { item -> String in
            let body = item.runs.map(\.text).joined()
            let lead = String(repeating: "  ", count: item.indent)
            if all || kind == .paragraph { return (item.kind == .paragraph ? "" : lead) + body }
            switch kind {
            case .heading(let level): return String(repeating: "#", count: level) + " " + body
            case .bullet: return lead + "- " + body
            case .numbered: number += 1; return lead + "\(number). " + body
            case .paragraph: return body
            }
        }
        let joined = rewritten.joined(separator: "\n") + (trailingNewline ? "\n" : "")
        let result = ns.replacingCharacters(in: block, with: joined)
        let length = (result as NSString).length
        if rewritten.count == 1 {
            // One line: the caret keeps its place in the words as the prefix changes.
            let delta = (joined as NSString).length - block.length
            return (result, clamp(NSRange(location: max(block.location, range.location + delta), length: range.length), length))
        }
        let written = (joined as NSString).length - (trailingNewline ? 1 : 0)
        return (result, clamp(NSRange(location: block.location, length: written), length))
    }

    private static func same(_ a: Kind, _ b: Kind) -> Bool {
        switch (a, b) {
        case (.numbered, .numbered), (.bullet, .bullet), (.paragraph, .paragraph): return true
        case let (.heading(x), .heading(y)): return x == y
        default: return false
        }
    }

    private static func clamp(_ range: NSRange, _ length: Int) -> NSRange {
        let location = min(max(0, range.location), length)
        return NSRange(location: location, length: min(max(0, range.length), length - location))
    }
}

extension DomainPage {
    /// The page's place in the table of contents, if it is marked as a heading.
    var headingLevel: Int? { heading.flatMap { (1...2).contains($0) ? $0 : nil } }
}

/// A notebook's table of contents: pages marked as headings, in page order (E2).
struct NotebookContents: Equatable {
    struct Entry: Equatable {
        var pageID: UUID
        var pageIndex: Int
        var title: String
        /// 1 for a chapter, 2 for a section below it.
        var level: Int
    }
    var entries: [Entry]

    init(_ document: DomainDocument) {
        entries = document.pages.enumerated().compactMap { index, page in
            guard let level = page.headingLevel else { return nil }
            let name = page.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return Entry(pageID: page.id, pageIndex: index, title: name.isEmpty ? "Page \(index + 1)" : name, level: level)
        }
    }
}

extension NotebookContents {
    /// The contents as text-box markup: chapters in bold, sections indented, page numbers
    /// after a dot leader. `firstPageNumber` is the number the notebook's first page will have.
    func markup(firstPageNumber: Int = 1) -> String {
        var lines = ["# Contents", ""]
        for entry in entries {
            let number = entry.pageIndex + firstPageNumber
            let title = entry.title.replacingOccurrences(of: "*", with: "\\*")
            lines.append(entry.level == 1 ? "**\(title)** · \(number)" : "  - \(title) · \(number)")
        }
        if entries.isEmpty { lines.append("Mark pages as chapters or sections to list them here.") }
        return lines.joined(separator: "\n")
    }

    /// A contents page to go first in `document`, matching the first page's size and paper.
    static func page(for document: DomainDocument) -> DomainPage {
        let first = document.pages.first ?? DomainPage()
        var page = DomainPage().inheritPaper(from: first)
        page.name = "Contents"
        page.width = first.width
        page.height = first.height
        page.printDPI = first.printDPI
        var layer = DomainLayer(name: "Contents", kind: .text)
        layer.payload = Data(NotebookContents(document).markup(firstPageNumber: 2).utf8)
        layer.textBox = TextBoxStyle.standard(on: page)
        page.layers = [layer]
        return page
    }
}
