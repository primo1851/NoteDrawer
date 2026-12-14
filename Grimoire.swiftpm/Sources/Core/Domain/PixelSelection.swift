import Foundation

extension DomainPage {
    // Preserve original brush operations as a hidden layer, insert the pixel copy
    // immediately above it. Repeated selections of an existing image replace it.
    mutating func applyPixelSelection(layerID:UUID,png:Data)throws->UUID {
        guard !png.isEmpty, let original = LayerTree.find(layers, layerID), original.assetID == nil,
              [.raster, .ink, .image].contains(original.kind) else { throw DomainError.invalid }
        var replacementID = layerID
        LayerTree.siblings(&layers, layerID) { siblings, index in
            if original.kind == .image {
                siblings[index].payload = png
                return
            }
            var copy = original
            copy.id = UUID()
            copy.name += " (pixels)"
            copy.kind = .image
            copy.payload = png
            copy.brushDefinition = nil
            copy.writingBrushLayer = nil
            copy.inkRGBA = nil
            copy.brushSize = nil
            copy.alphaLocked = nil
            siblings[index].visible = false
            siblings.insert(copy, at: index + 1)
            replacementID = copy.id
        }
        return replacementID
    }
}
enum PageExportProfile:String,Codable,CaseIterable {case sRGB="sRGB",displayP3="Display P3"}
