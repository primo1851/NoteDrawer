import Foundation

/// Grayscale GIMP v2 brushes and the sequences of those brushes used in Krita bundles.
struct KritaImageTip {
    struct Frame: Equatable {
        let width: Int
        let height: Int
        let coverage: [UInt8]

        var side: Int { max(width, height) }

        var squareCoverage: [UInt8] {
            guard width != height else { return coverage }
            let x = (side - width) / 2
            let y = (side - height) / 2
            var square = [UInt8](repeating: 0, count: side * side)
            for row in 0..<height {
                let input = row * width
                let output = (y + row) * side + x
                square.replaceSubrange(output..<output + width, with: coverage[input..<input + width])
            }
            return square
        }
    }

    enum Selection: Equatable {
        case single, random, incremental, unsupported
    }

    let frames: [Frame]
    let selection: Selection

    static func decode(_ data: Data, filename: String) throws -> Self {
        guard data.count <= 32 * 1024 * 1024 else { throw KritaImportError.unsupported("brush tip exceeds 32 MiB") }
        let bytes = [UInt8](data)
        var offset = 0
        let count: Int
        let mode: Selection
        switch (filename as NSString).pathExtension.lowercased() {
        case "gbr":
            count = 1
            mode = .single
        case "gih":
            _ = try textLine(bytes, offset: &offset) // Brush pipe name.
            let fields = try textLine(bytes, offset: &offset).split(whereSeparator: \.isWhitespace)
            guard let first = fields.first, let frameCount = Int(first), (1...64).contains(frameCount) else {
                throw KritaImportError.invalid("GIH frame count must be 1–64")
            }
            count = frameCount
            mode = selection(fields.dropFirst(), count: count)
        default:
            throw KritaImportError.unsupported("expected a GBR or GIH tip")
        }

        var frames: [Frame] = []
        for _ in 0..<count {
            frames.append(try frame(bytes, offset: &offset))
        }
        guard offset == bytes.count else { throw KritaImportError.invalid("unexpected brush tip data after its frames") }
        return Self(frames: frames, selection: mode)
    }

    private static func textLine(_ bytes: [UInt8], offset: inout Int) throws -> String {
        let limit = min(bytes.count, offset + 8192)
        guard let lineEnd = bytes[offset..<limit].firstIndex(of: 10) else {
            throw KritaImportError.invalid("unterminated GIH header")
        }
        let text = String(decoding: bytes[offset..<lineEnd], as: UTF8.self)
        offset = lineEnd + 1
        return text
    }

    private static func selection(_ fields: ArraySlice<Substring>, count: Int) -> Selection {
        guard count > 1 else { return .single }
        let parameters = Dictionary(fields.compactMap { field -> (Substring, Substring)? in
            let pair = field.split(separator: ":", maxSplits: 1)
            guard pair.count == 2 else { return nil }
            return (pair[0], pair[1])
        }, uniquingKeysWith: { first, _ in first })
        guard parameters["dim"] == nil || parameters["dim"] == "1",
              parameters["rank0"] == nil || parameters["rank0"].flatMap({ Int($0) }) == count else {
            return .unsupported
        }
        switch (parameters["sel0"] ?? parameters["selection"])?.lowercased() {
        case "random": return .random
        case "incremental": return .incremental
        default: return .unsupported
        }
    }

    private static func frame(_ bytes: [UInt8], offset: inout Int) throws -> Frame {
        guard bytes.count - offset >= 28 else { throw KritaImportError.invalid("truncated GBR header") }
        func read(_ index: Int) -> Int {
            bytes[offset + index..<offset + index + 4].reduce(0) { ($0 << 8) | Int($1) }
        }
        let header = read(0), version = read(4), width = read(8), height = read(12), channels = read(16)
        guard version == 2, channels == 1 else { throw KritaImportError.unsupported("only grayscale GBR v2 tips") }
        guard header >= 28, header <= bytes.count - offset,
              bytes[offset + 20..<offset + 24].elementsEqual([71, 73, 77, 80]),
              (1...2048).contains(width), (1...2048).contains(height) else {
            throw KritaImportError.invalid("GBR header or mask dimensions")
        }
        let start = offset + header
        let pixelCount = width * height
        guard pixelCount <= bytes.count - start else { throw KritaImportError.invalid("truncated GBR pixel data") }
        offset = start + pixelCount
        return Frame(width: width, height: height, coverage: Array(bytes[start..<offset]))
    }
}
