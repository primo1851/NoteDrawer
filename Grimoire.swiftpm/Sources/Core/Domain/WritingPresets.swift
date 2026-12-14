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
