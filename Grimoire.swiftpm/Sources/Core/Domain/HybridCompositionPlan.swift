import Foundation

// The shared GPU path is deliberately opt-in and limited to flat stacks with supported effects.
// When the active layer needs vector input, keep its live Core Animation path.
enum HybridCompositionPlan {
    static func liveRaster(_ layer:DomainLayer)->Bool{layer.kind == .raster && layer.brushDefinition != nil}
    static func staticLayer(_ layer:DomainLayer)->Bool{[DomainLayerKind.vectorInk,.vector,.ink,.image,.text,.geometry].contains(layer.kind)}
    static func eligible(page:DomainPage,selected:UUID?,enabled:Bool,transforming:Bool,allowEffects:Bool=false)->Bool{
        let visible=page.layers.filter(\.visible)
        guard enabled,!transforming,!visible.isEmpty,visible.count<=8,(page.paperStyle==nil || page.paperStyle=="Blank"),page.paperBackground==nil,page.pdfBackground==nil,page.referenceImage==nil,visible.contains(where:liveRaster) else{return false}
        if let selected,let active=visible.first(where:{$0.id==selected}),!liveRaster(active){return false}
        return visible.allSatisfy{l in
            guard (liveRaster(l) || staticLayer(l)),l.maskPNG==nil,l.vectorMask==nil,(l.transform ?? LayerTransform()) == LayerTransform(),let mode=LayerBlend.resolve(l.blendMode) else{return false}
            if mode != .normal || l.clippedToBelow==true {guard allowEffects else{return false}}
            if l.clippedToBelow==true {guard let base=LayerEffects.clippingBase(page.layers,id:l.id),base.visible else{return false}}
            return true
        }
    }

    static func supportsLiveMasks(page: DomainPage, selected: UUID?, enabled: Bool, transforming: Bool) -> Bool {
        guard enabled, !transforming, page.printDPI != nil,
              page.paperStyle == nil || page.paperStyle == "Blank",
              page.paperBackground == nil, page.pdfBackground == nil, page.referenceImage == nil,
              let active = page.layers.first(where: { $0.id == selected && $0.visible && $0.opacity > 0 }),
              liveRaster(active), (active.transform ?? LayerTransform()) == LayerTransform() else { return false }
        let visible = page.layers.filter { $0.visible && $0.opacity > 0 }
        guard visible.count <= 8,
              visible.contains(where: { $0.clippedToBelow == true || $0.maskPNG != nil || $0.vectorMask != nil }) else { return false }
        return visible.allSatisfy { layer in
            // Static companions can use the export renderer, including groups and transforms.
            guard LayerBlend.resolve(layer.blendMode) == .normal else { return false }
            guard layer.clippedToBelow == true else { return true }
            guard let base = LayerEffects.clippingBase(page.layers, id: layer.id) else { return false }
            return base.visible && base.opacity > 0
        }
    }
}
