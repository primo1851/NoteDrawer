import Foundation

/// Library appearance only. The notebook package, page size and drawing layers are independent.
struct NotebookJacket: Equatable {
    enum Shade: String, CaseIterable {
        case forest = "Forest", midnight = "Midnight", parchment = "Parchment", lavender = "Lavender"
        case lagoon = "Lagoon", oxblood = "Oxblood"
    }
    enum Material: String, CaseIterable { case linen = "Linen", leather = "Leather", kraft = "Kraft" }
    enum Binding: String, CaseIterable { case sewn = "Sewn", spiral = "Spiral" }

    var shade: Shade
    var material: Material
    var binding: Binding

    init(shade: Shade = .lagoon, material: Material = .linen, binding: Binding = .sewn) {
        self.shade = shade
        self.material = material
        self.binding = binding
    }

    // Keep existing single-color names readable. "First page" and images use their own renderer.
    init?(style: String) {
        if let shade = Shade(rawValue: style) {
            self.init(shade: shade)
            return
        }
        let parts = style.components(separatedBy: "|")
        guard parts.count == 4, parts[0] == "v1", let shade = Shade(rawValue: parts[1]),
              let material = Material(rawValue: parts[2]), let binding = Binding(rawValue: parts[3]) else { return nil }
        self.init(shade: shade, material: material, binding: binding)
    }

    var style: String { ["v1", shade.rawValue, material.rawValue, binding.rawValue].joined(separator: "|") }

    /// Continue showing the original title plate until the owner explicitly saves a design.
    static func designed(_ style: String) -> Self? {
        style.hasPrefix("v1|") ? Self(style: style) : nil
    }

    static let storageKey = "grimoire.gallery.covers"

    static func replacing(_ id: UUID, with style: String, in stored: String) throws -> String {
        var styles = try JSONDecoder().decode([String: String].self, from: Data(stored.utf8))
        styles[id.uuidString] = style
        return String(decoding: try JSONEncoder().encode(styles), as: UTF8.self)
    }
}

enum ShelfDensity: String, CaseIterable {
    case compact = "Compact", standard = "Standard", large = "Large"

    var minimum: CGFloat {
        switch self {
        case .compact: return 132
        case .standard: return 184
        case .large: return 240
        }
    }
}
