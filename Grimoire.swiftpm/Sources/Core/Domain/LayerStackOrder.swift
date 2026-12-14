import Foundation
enum LayerStackOrder {
    static func moved(_ layers:[DomainLayer],from:UUID,to:UUID)->[DomainLayer] {
        guard from != to,let source=layers.firstIndex(where:{$0.id==from}),let target=layers.firstIndex(where:{$0.id==to}) else{return layers}
        var result=layers;let layer=result.remove(at:source);result.insert(layer,at:min(target,result.count));return result
    }
}
