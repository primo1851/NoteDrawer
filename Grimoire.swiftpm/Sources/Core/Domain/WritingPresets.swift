import Foundation

struct WritingPreset: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var brushID: UUID?
    var penProfile: VectorBrushProfile?
    var pencilKit: Bool? = nil
    var width: Double
    var opacity: Double
    var color: [Double]
    var pinned = true

    var valid: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        (0.5...960).contains(width) && (0.05...1).contains(opacity) &&
        color.count == 3 && color.allSatisfy { (0...1).contains($0) }
    }
}

struct WritingPresetCollection: Codable, Equatable {
    private let version: Int
    var presets: [WritingPreset]

    init(presets: [WritingPreset] = []) {
        version = 1
        self.presets = presets
    }

    static func read(_ data: Data) -> Self {
        guard let collection = try? JSONDecoder().decode(Self.self, from: data), collection.version == 1 else { return Self() }
        return Self(presets: collection.presets.filter(\.valid))
    }
}

/// The handle, pen, eraser and current ink have priority. Keep tap targets intact
/// when the notebook is narrow, including when the palette stands on its end.
struct FavoritePenLayout {
    let vertical: Bool
    let slots: Int

    init(size: CGSize, preferVertical: Bool) {
        let preferred = preferVertical ? size.height : size.width
        let alternate = preferVertical ? size.width : size.height
        vertical = preferred < 200 && alternate > preferred ? !preferVertical : preferVertical
        let length = vertical ? size.height : size.width
        // 44 per button, 2 between buttons, 5 padding and 4 clearance at each end.
        slots = length.isFinite ? Int(min(7, max(1, (length - 16) / 46))) : 1
    }

    var favoriteCount: Int { max(0, slots - 4) }

    static func pinned(in presets: [WritingPreset]) -> [WritingPreset] {
        var seen = Set<UUID>()
        return presets.filter { $0.pinned && $0.valid && seen.insert($0.id).inserted }
    }
}
