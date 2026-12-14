import Foundation

// Back-to-front sibling order is authoritative. Grouping retains complete editable
// children; it never replaces paths, stroke IDs, or brush records with pixels.
enum LayerTree {
    struct Row: Identifiable { var layer:DomainLayer; var depth:Int; var parent:UUID?; var id:UUID{layer.id} }
    static func rows(_ layers:[DomainLayer],collapsed:Set<UUID>=[],depth:Int=0,parent:UUID?=nil)->[Row] {
        layers.reversed().flatMap { l in [Row(layer:l,depth:depth,parent:parent)] + (collapsed.contains(l.id) ? [] : rows(l.children,collapsed:collapsed,depth:depth+1,parent:l.id)) }
    }
    static func find(_ layers:[DomainLayer],_ id:UUID?)->DomainLayer? {guard let id else{return nil};for l in layers {if l.id==id{return l};if let child=find(l.children,id){return child}};return nil}
    static func contains(_ layers:[DomainLayer],_ id:UUID?)->Bool{find(layers,id) != nil}
    @discardableResult static func edit(_ layers:inout [DomainLayer],_ id:UUID,_ change:(inout DomainLayer)->Void)->Bool {
        for i in layers.indices {if layers[i].id==id{change(&layers[i]);return true};if edit(&layers[i].children,id,change){return true}};return false
    }
    @discardableResult static func siblings(_ layers:inout [DomainLayer],_ id:UUID,_ change:(inout [DomainLayer],Int)->Void)->Bool {
        if let i=layers.firstIndex(where:{$0.id==id}){change(&layers,i);return true};for i in layers.indices{if siblings(&layers[i].children,id,change){return true}};return false
    }
    static func isVisible(_ layers:[DomainLayer],_ id:UUID?)->Bool {guard let id else{return false};for l in layers where l.visible && l.opacity>0 {if l.id==id || isVisible(l.children,id){return true}};return false}
    static func topVisible(_ layers:[DomainLayer],kind:DomainLayerKind)->UUID?{for l in layers.reversed() where l.visible && l.opacity>0{if l.kind==kind{return l.id};if let id=topVisible(l.children,kind:kind){return id}};return nil}
    // Only contiguous siblings can be grouped without changing stacking order.
    static func group(_ layers:inout [DomainLayer],ids:Set<UUID>,id:UUID)->Bool {
        guard ids.count>=2 else{return false}
        let indices=layers.indices.filter{ids.contains(layers[$0].id)}
        if indices.count==ids.count,let first=indices.first,let last=indices.last,last-first+1==indices.count {
            for i in layers.indices where layers[i].clippedToBelow==true {
                if let base=LayerEffects.baseIndex(layers,at:i),ids.contains(layers[i].id) != ids.contains(layers[base].id){return false}
            }
            var g=DomainLayer(name:"Group",kind:.group);g.id=id;g.children=Array(layers[first...last]);layers.replaceSubrange(first...last,with:[g]);return true
        }
        for i in layers.indices where layers[i].kind == .group {if group(&layers[i].children,ids:ids,id:id){return true}};return false
    }
    static func neutral(_ l:DomainLayer)->Bool{l.visible && l.opacity==1 && l.maskPNG==nil && l.vectorMask==nil && l.clippedToBelow != true && (l.blendMode ?? "normal").lowercased()=="normal" && (l.transform ?? LayerTransform()) == LayerTransform()}
    static func ungroup(_ layers:inout [DomainLayer],id:UUID)->Bool{var ok=false;siblings(&layers,id){a,i in let l=a[i];guard l.kind == .group,neutral(l),!a.indices.contains(where:{LayerEffects.baseIndex(a,at:$0)==i}) else{return};a.replaceSubrange(i...i,with:l.children);ok=true};return ok}
    static func reorder(_ layers:inout [DomainLayer],id:UUID,delta:Int){siblings(&layers,id){a,i in let j=i+delta;if a.indices.contains(j){a.swapAt(i,j)}}}
    static func move(_ layers:inout [DomainLayer],from:UUID,to:UUID)->Bool{var ok=false;siblings(&layers,from){a,_ in guard from != to,a.contains(where:{$0.id==to}) else{return};a=LayerStackOrder.moved(a,from:from,to:to);ok=true};return ok}

    enum GroupMove {
        case into(UUID)
        case outOf(UUID)
    }

    static func moveBetweenGroups(_ layers: inout [DomainLayer], id: UUID, destination: GroupMove) -> Bool {
        var updated = layers
        switch destination {
        case .into(let groupID):
            guard let group = find(layers, groupID), group.kind == .group,
                  !group.children.contains(where: { $0.id == id }) else { return false }
            var block: [DomainLayer] = []
            siblings(&updated, id) { siblings, index in
                let range = clippingChain(siblings, at: index)
                let moving = Array(siblings[range])
                guard !contains(moving, groupID) else { return }
                block = moving
                siblings.removeSubrange(range)
            }
            guard !block.isEmpty,
                  edit(&updated, groupID, { $0.children.append(contentsOf: block) }) else { return false }
        case .outOf(let groupID):
            var moved = false
            siblings(&updated, groupID) { siblings, index in
                guard let childIndex = siblings[index].children.firstIndex(where: { $0.id == id }) else { return }
                let range = clippingChain(siblings[index].children, at: childIndex)
                let block = Array(siblings[index].children[range])
                siblings[index].children.removeSubrange(range)
                let insertion = clippingChain(siblings, at: index).upperBound
                siblings.insert(contentsOf: block, at: insertion)
                moved = true
            }
            guard moved else { return false }
        }
        guard clippingBases(layers) == clippingBases(updated) else { return false }
        layers = updated
        return true
    }

    private static func clippingChain(_ siblings: [DomainLayer], at index: Int) -> Range<Int> {
        let start = LayerEffects.baseIndex(siblings, at: index) ?? index
        var end = start + 1
        while end < siblings.count && siblings[end].clippedToBelow == true {
            end += 1
        }
        return start..<end
    }

    private static func clippingBases(_ layers: [DomainLayer]) -> [UUID: UUID] {
        var bases: [UUID: UUID] = [:]
        func collect(_ siblings: [DomainLayer]) {
            var base: UUID?
            for layer in siblings {
                if layer.clippedToBelow == true {
                    bases[layer.id] = base
                } else {
                    base = layer.id
                }
                collect(layer.children)
            }
        }
        collect(layers)
        return bases
    }
    static func solo(_ layers:[DomainLayer],id:UUID)->[DomainLayer]{guard contains(layers,id) else{return layers};return layers.map{l in var c=l;if l.id==id{c.visible=true}else if contains(l.children,id){c.visible=true;c.children=solo(l.children,id:id)}else{c.visible=false};return c}}
    static func mergeDown(_ layers:inout [DomainLayer],id:UUID)throws->UUID {
        var result:Result<UUID,Error> = .failure(DomainError.invalid)
        siblings(&layers,id){a,i in
            guard i>0 else{return};let upper=a[i],lower=a[i-1]
            guard neutral(upper),neutral(lower),upper.kind==lower.kind,
                  upper.assetID == nil, lower.assetID == nil else{return}
            guard !a.indices.contains(where: { LayerEffects.baseIndex(a, at: $0) == i }) else { return }
            do {var merged=lower
                switch lower.kind {
                case .vectorInk:
                    var ink=try VectorInkArtwork.decode(lower.payload);ink.strokes += try VectorInkArtwork.decode(upper.payload).strokes;guard Set(ink.strokes.map(\.id)).count==ink.strokes.count else{throw DomainError.invalid};merged.payload=try JSONEncoder().encode(ink)
                case .vector:
                    guard let ld=lower.payload,let ud=upper.payload else{throw DomainError.invalid};var svg=try NativeSVGArtwork.decode(ld);svg.shapes += try NativeSVGArtwork.decode(ud).shapes;guard Set(svg.shapes.map(\.id)).count==svg.shapes.count else{throw DomainError.invalid};merged.payload=try JSONEncoder().encode(svg)
                default:throw DomainError.invalid
                };a.replaceSubrange((i-1)...i,with:[merged]);result = .success(merged.id)
            }catch{result = .failure(error)}
        };return try result.get()
    }
}
