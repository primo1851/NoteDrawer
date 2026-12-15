import Foundation

/// Reads the Swatches.json inside a Procreate .swatches file into a palette. Each swatch
/// carries hue, saturation and brightness (0...1); empty slots are null and are skipped.
enum ProcreateSwatches {
    struct Unreadable: LocalizedError {
        var errorDescription: String? { "This is not a Procreate palette, or it has no colors." }
    }

    static func palette(from json: Data, fallbackName: String) throws -> NotebookPalette {
        guard let root = try? JSONSerialization.jsonObject(with: json) else { throw Unreadable() }
        // Older exports wrap the palette in an array.
        let object = (root as? [String: Any]) ?? ((root as? [Any])?.first as? [String: Any])
        guard let object, let swatches = object["swatches"] as? [Any] else { throw Unreadable() }
        let named = (object["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var palette = NotebookPalette(name: named.isEmpty ? fallbackName : named)
        for case let swatch as [String: Any] in swatches {
            guard let hue = number(swatch["hue"]), let saturation = number(swatch["saturation"]),
                  let brightness = number(swatch["brightness"]) else { continue }
            let rgb = rgb(hue: hue, saturation: saturation, brightness: brightness)
            palette.add(ColorHex.string(red: rgb.red, green: rgb.green, blue: rgb.blue))
        }
        guard !palette.colors.isEmpty else { throw Unreadable() }
        return palette
    }

    private static func number(_ value: Any?) -> Double? {
        guard let value = (value as? NSNumber)?.doubleValue ?? (value as? Double), value.isFinite else { return nil }
        return min(1, max(0, value))
    }

    static func rgb(hue: Double, saturation: Double, brightness: Double) -> (red: Double, green: Double, blue: Double) {
        let h = (hue >= 1 ? 0 : hue) * 6, s = saturation, v = brightness
        let sector = Int(h.rounded(.down)) % 6, f = h - h.rounded(.down)
        let p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f))
        switch sector {
        case 0: return (v, t, p)
        case 1: return (q, v, p)
        case 2: return (p, v, t)
        case 3: return (p, q, v)
        case 4: return (t, p, v)
        default: return (v, p, q)
        }
    }
}
