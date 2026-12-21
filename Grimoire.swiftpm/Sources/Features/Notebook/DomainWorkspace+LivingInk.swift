import SwiftUI

// Ink that behaves like ink (KAN-138). Everything here but shading older strokes only changes
// how a page looks.
extension DomainWorkspace {
    /// Gives this page's older ink light and dark, from the times its strokes were written at,
    /// in one undo step (KAN-147).
    func shadeOlderInk() {
        var updated = page
        var changed = 0
        for row in LayerTree.rows(page.layers) where row.layer.kind == .vectorInk && row.layer.assetID == nil {
            guard var artwork = try? VectorInkArtwork.decode(row.layer.payload) else { continue }
            let count = artwork.shadeOlderInk { InkShading.strength(for: $0) }
            guard count > 0, let data = try? JSONEncoder().encode(artwork) else { continue }
            changed += count
            LayerTree.edit(&updated.layers, row.id) { $0.payload = data }
        }
        guard changed > 0 else {
            showToast("No older ink on this page to shade", symbol: "drop")
            return
        }
        model.execute([.replacePage(updated)])
        Haptics.tap()
        showToast(changed == 1 ? "1 stroke has light and dark now" : "\(changed) strokes have light and dark now", symbol: "drop")
    }
}
