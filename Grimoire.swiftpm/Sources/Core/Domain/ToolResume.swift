import Foundation

/// Ink and tool state restored at launch so writing resumes where it stopped (GRI-601).
///
/// The ink is kept as extended sRGB components rather than hex so Display P3
/// colors survive. Values outside a generous extended range, or malformed
/// text, are ignored and the default ink is used.
enum ToolResume {
    enum Tool: String { case pen, eraser, smudge }

    static func encodeInk(red: Double, green: Double, blue: Double) -> String {
        [red, green, blue].map { String(format: "%.6f", $0) }.joined(separator: ",")
    }

    static func decodeInk(_ text: String) -> (red: Double, green: Double, blue: Double)? {
        let parts = text.split(separator: ",").map { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count == 3 else { return nil }
        let values = parts.compactMap { $0 }
        guard values.count == 3, values.allSatisfy({ $0.isFinite && $0 >= -0.5 && $0 <= 1.5 }) else { return nil }
        return (values[0], values[1], values[2])
    }

    static func tool(eraser: Bool, smudge: Bool) -> Tool { smudge ? .smudge : (eraser ? .eraser : .pen) }

    static func decodeTool(_ text: String) -> Tool { Tool(rawValue: text) ?? .pen }
}
