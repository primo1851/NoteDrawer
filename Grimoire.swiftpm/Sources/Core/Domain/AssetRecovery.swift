import Foundation

// GRI-903: a linked instance keeps its asset ID even when the library no longer holds the
// master (the asset was deleted, or the notebook came from another install). Such layers are
// reported as missing, and the master can be rebuilt from any one of its instances.

extension DomainDocument {
    /// Asset IDs that layers in this notebook link to but `assets` does not contain.
    func missingLinkedAssets(in assets: [ReusableAsset]) -> Set<UUID> {
        let known = Set(assets.map(\.id))
        var missing = Set<UUID>()
        func visit(_ layers: [DomainLayer]) {
            for layer in layers {
                if let id = layer.assetID, !known.contains(id) { missing.insert(id) }
                visit(layer.children)
            }
        }
        for page in pages { visit(page.layers) }
        return missing
    }
}

extension ReusableAsset {
    /// Rebuilds the master of a linked instance under the asset's original ID, so this and
    /// every other instance of it resume updating. Object IDs are mapped back to the master's
    /// own, so updating the instance from the rebuilt master leaves its artwork unchanged.
    static func recovered(from instance: DomainLayer) throws -> ReusableAsset {
        guard let id = instance.assetID, instance.kind != .group else { throw DomainError.invalid }
        var inverse: [UUID: UUID] = [:]
        for (master, local) in instance.assetObjectIDs ?? [:] { inverse[local] = master }
        var master = instance
        master.id = UUID()
        master.detachAsset()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if instance.kind == .vectorInk, instance.payload != nil {
            var artwork = try VectorInkArtwork.decode(instance.payload)
            for index in artwork.strokes.indices {
                artwork.strokes[index].id = inverse[artwork.strokes[index].id] ?? artwork.strokes[index].id
            }
            master.payload = try encoder.encode(artwork)
        } else if instance.kind == .vector, let data = instance.payload {
            var artwork = try NativeSVGArtwork.decode(data)
            for index in artwork.shapes.indices {
                artwork.shapes[index].id = inverse[artwork.shapes[index].id] ?? artwork.shapes[index].id
            }
            master.payload = try encoder.encode(artwork)
        }
        return ReusableAsset(id: id, name: instance.name, layer: master)
    }
}
