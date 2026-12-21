import Foundation

func notebookAppearanceTest() throws {
    let id = UUID(), other = UUID()
    let original = "{\"\(id.uuidString)\":\"Forest\",\"\(other.uuidString)\":\"First page\"}"
    for color in NotebookJacket.Shade.allCases {
        precondition(NotebookJacket(style: color.rawValue)?.shade == color)
        precondition(NotebookJacket.designed(color.rawValue) == nil)
        for material in NotebookJacket.Material.allCases {
            for binding in NotebookJacket.Binding.allCases {
                let jacket = NotebookJacket(shade: color, material: material, binding: binding)
                precondition(NotebookJacket.designed(jacket.style) == jacket)
                let updated = try NotebookJacket.replacing(id, with: jacket.style, in: original)
                let styles = try JSONDecoder().decode([String: String].self, from: Data(updated.utf8))
                precondition(styles == [id.uuidString: jacket.style, other.uuidString: "First page"])
            }
        }
    }
    for invalid in ["First page", "", "v2|Forest|Linen|Sewn", "v1|Forest||Sewn", "v1|Forest|Linen|Unknown"] {
        precondition(NotebookJacket(style: invalid) == nil)
    }
    do {
        _ = try NotebookJacket.replacing(id, with: "First page", in: "bad data")
        preconditionFailure("Must not replace damaged preferences")
    } catch is DecodingError {}
    precondition(ShelfDensity.compact.minimum < ShelfDensity.standard.minimum)
    precondition(ShelfDensity.standard.minimum < ShelfDensity.large.minimum)
    print("PASS: cover designs round trip, isolate changes and reject damaged preferences")
}
