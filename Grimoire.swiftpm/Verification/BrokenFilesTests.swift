import Foundation

/// KAN-78: broken books in Verification/Fixtures/Broken, each with what it should do. A book
/// either opens or fails with a message a person can act on; nothing crashes. An unlisted
/// fixture fails the test. The harness has no inflater, so deflated entries fail to read here;
/// on the iPad, Compression inflates them.
private func importEPUB(_ data: Data) throws -> ReflowBook {
    let zip = try ZipIndex(data)
    return try EPUBImport.book(title: "Fallback", names: zip.names) { try zip.read($0) { _, _ in nil } }.book
}

private let friendlyMessages = [
    "The file is not a readable EPUB.", "This EPUB is protected by DRM", "The EPUB has no readable text.",
    "Unsupported or damaged ZIP archive.",
]

func brokenFilesTest() {
    enum Outcome { case opens(title: String, chapters: [String]), fails(String) }
    let both = ["Chapter One", "Chapter Two"]
    let expected: [String: Outcome] = [
        "valid.epub": .opens(title: "Broken Fixture", chapters: both),
        "missing-container.epub": .opens(title: "Broken Fixture", chapters: both),
        "wrong-container.epub": .opens(title: "Broken Fixture", chapters: both),
        "no-spine.epub": .opens(title: "Broken Fixture", chapters: both),
        "no-package-file.epub": .opens(title: "Fallback", chapters: both),
        "broken-xhtml.epub": .opens(title: "Broken Fixture", chapters: ["Chapter One", "Part 2"]),
        "truncated-directory.epub": .opens(title: "Broken Fixture", chapters: both),
        "data-descriptors.epub": .opens(title: "Broken Fixture", chapters: both),
        "drm.epub": .fails("protected by DRM"),
        "no-text.epub": .fails("no readable text"),
        "deflated.epub": .fails("damaged ZIP"),
        "not-a-zip.epub": .fails("damaged ZIP"),
        "impossible-size.epub": .fails("damaged ZIP"),
    ]
    let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Verification/Fixtures/Broken")
    let found = Set((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).subtracting([".DS_Store"])
    precondition(found == Set(expected.keys), "broken fixtures without expectations, or missing: \(found.symmetricDifference(expected.keys))")
    for (name, outcome) in expected.sorted(by: { $0.key < $1.key }) {
        let data = try! Data(contentsOf: folder.appendingPathComponent(name))
        switch outcome {
        case let .opens(title, chapters):
            guard let book = try? importEPUB(data) else { fatalError("\(name) should open") }
            precondition(book.title == title, "\(name): title \(book.title)")
            precondition(book.chapters.map(\.title) == chapters, "\(name): chapters \(book.chapters.map(\.title))")
            precondition(book.chapters.allSatisfy { $0.blocks.contains { !$0.text.isEmpty } }, "\(name): text")
        case let .fails(message):
            do { _ = try importEPUB(data); fatalError("\(name) should fail") } catch {
                let text = error.localizedDescription
                precondition(text.contains(message), "\(name): \(text)")
                precondition(friendlyMessages.contains { text.hasPrefix($0) }, "\(name): unfriendly message \(text)")
            }
        }
    }
    let streamed = try! ZipIndex(Data(contentsOf: folder.appendingPathComponent("data-descriptors.epub")))
    precondition(streamed.recovered && streamed.entries.count == 4)
    precondition(!(try! ZipIndex(Data(contentsOf: folder.appendingPathComponent("valid.epub")))).recovered)
    print("PASS: broken books: \(expected.count) fixtures open or fail with a clear message")
}

/// A seeded, repeatable mutation fuzzer for the ZIP, EPUB and PDF reflow importers. A crash
/// stops the harness; rerun with GRIMOIRE_FUZZ_TRACE=1 to print each case's number, then add
/// the input to Verification/Fixtures/Broken with its own expectation.
func importFuzzTest() {
    let environment = ProcessInfo.processInfo.environment
    let seed = UInt64(environment["GRIMOIRE_FUZZ_SEED"] ?? "") ?? 78
    let seconds = Double(environment["GRIMOIRE_FUZZ_SECONDS"] ?? "") ?? 15
    let trace = environment["GRIMOIRE_FUZZ_TRACE"] == "1"
    var state = seed &* 0x9E3779B97F4A7C15 | 1
    func next() -> UInt64 { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state }
    func below(_ n: Int) -> Int { n <= 0 ? 0 : Int(next() % UInt64(n)) }

    let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Verification/Fixtures/Broken")
    let seeds = ["valid.epub", "data-descriptors.epub", "no-spine.epub"].map { try! Data(contentsOf: folder.appendingPathComponent($0)) }
    func mutate(_ input: Data) -> Data {
        var bytes = [UInt8](input)
        for _ in 0..<(1 + below(4)) {
            guard !bytes.isEmpty else { bytes = [UInt8](repeating: 0x50, count: 8); continue }
            let at = below(bytes.count)
            switch below(7) {
            case 0: bytes[at] ^= UInt8(1 << below(8))
            case 1: bytes[at] = [0, 0xFF, 0x7F, 0x80][below(4)]
            case 2: bytes.insert(contentsOf: (0..<(1 + below(16))).map { _ in UInt8(below(256)) }, at: at)
            case 3: bytes.removeSubrange(at..<min(bytes.count, at + 1 + below(64)))
            case 4: let end = min(bytes.count, at + 1 + below(64)); bytes.insert(contentsOf: bytes[at..<end], at: below(bytes.count))
            case 5: bytes.removeSubrange(below(bytes.count)...)
            default:
                // Overwrite a little-endian length or offset with an extreme value.
                let value: UInt32 = [0, 1, 0xFFFF, 0xFFFF_FFFF, UInt32(bytes.count), UInt32(below(Int(UInt32.max)))][below(6)]
                for i in 0..<4 where at + i < bytes.count { bytes[at + i] = UInt8((value >> (8 * UInt32(i))) & 0xFF) }
            }
        }
        return Data(bytes)
    }
    let markup = ["<p>", "</p>", "<h1>", "<img src=\"../../x.png\">", "<a href=\"#n\">", "&amp;", "&#xFFFFFF;", "&", "<", "<!--", "]]>",
                  "<itemref idref=\"c1\"/>", "<rootfile full-path=\"/etc/passwd\"/>", "\u{0}", "\u{FFFC}", String(repeating: "<b>", count: 300)]
    func mutateText(_ text: String) -> String {
        var s = Array(text)
        for _ in 0..<(1 + below(4)) {
            let at = below(s.count + 1)
            switch below(3) {
            case 0: s.insert(contentsOf: Array(markup[below(markup.count)]), at: at)
            case 1: if at < s.count { s.removeSubrange(at..<min(s.count, at + 1 + below(20))) }
            default: s = Array(s.prefix(at))
            }
        }
        return String(s)
    }
    let book = try! importEPUB(seeds[0])
    func value() -> Double { [0, -1, 1e308, -1e308, .nan, .infinity, -.infinity, 1e-300, Double(below(2000)) - 500][below(9)] }

    let start = Date()
    var cases = 0, opened = 0
    while Date().timeIntervalSince(start) < seconds && cases < 200_000 {
        cases += 1
        if trace { print("fuzz case \(cases)") }
        switch cases % 3 {
        case 0:
            if (try? importEPUB(mutate(seeds[below(seeds.count)]))) != nil { opened += 1 }
        case 1:
            var files: [String: Data] = [
                "META-INF/container.xml": Data(mutateText("<container><rootfile full-path=\"OEBPS/book.opf\"/></container>").utf8),
                "OEBPS/book.opf": Data(mutateText("<package><manifest><item id=\"c1\" href=\"one.xhtml\" media-type=\"application/xhtml+xml\"/></manifest><spine><itemref idref=\"c1\"/></spine></package>").utf8),
                "OEBPS/one.xhtml": Data(mutateText("<html><body><h1>One</h1><p>Text <a href=\"#n\">1</a></p><aside id=\"n\">Note</aside></body></html>").utf8),
            ]
            if below(4) == 0 { files["OEBPS/x.png"] = Data([0x89]) }
            if (try? EPUBImport.book(title: "Fuzz", names: Array(files.keys)) { files[$0] }) != nil { opened += 1 }
        default:
            // PDF reflow with impossible geometry (the crash KAN-3 found, generalized).
            let lines = (0..<(1 + below(12))).map { i in
                PDFTextLine(text: [book.chapters[0].blocks.first?.text ?? "Text", "", "\u{FFFC}", "1", "Chapter \(i)"][below(5)], size: value(),
                            bold: below(2) == 0, x: value(), y: value(), width: value(), page: below(3), pageWidth: value(), pageHeight: value())
            }
            let figures = (0..<below(3)).map { _ in
                PDFFigure(name: "f.png", page: below(3), x: value(), y: value(), width: value(), height: value(), pageWidth: value(), pageHeight: value())
            }
            if !PDFReflow.chapters(from: lines, figures: figures, title: "Fuzz").isEmpty { opened += 1 }
        }
    }
    precondition(cases >= 100, "the fuzzer ran too few cases to mean anything")
    print("PASS: import fuzzer: seed \(seed), \(cases) cases in \(Int(seconds)) s without a crash (\(opened) opened)")
}
