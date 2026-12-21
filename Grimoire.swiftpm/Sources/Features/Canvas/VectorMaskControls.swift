import SwiftUI

// An editable geometric mask in layer-local normalized coordinates.
struct VectorMaskControls:View {
    var mask:VectorLayerMask?
    var onChange:(VectorLayerMask?)->Void
    var body:some View {
        if let mask {
            VStack(alignment:.leading,spacing:8){
                Picker("Vector mask",selection:Binding(get:{mask.shape},set:{v in var m=mask;m.shape=v;onChange(m)})){ForEach(VectorLayerMask.Shape.allCases,id:\.self){s in Text(s.rawValue.capitalized).tag(s)}}
                slider("Left",value:mask.x,maxValue:max(0.000001,1-mask.width)){v in var m=mask;m.x=min(1-m.width,v);onChange(m)}
                slider("Top",value:mask.y,maxValue:max(0.000001,1-mask.height)){v in var m=mask;m.y=min(1-m.height,v);onChange(m)}
                slider("Width",value:mask.width,minValue:0.01,maxValue:max(0.01,1-mask.x)){v in var m=mask;m.width=v;onChange(m)}
                slider("Height",value:mask.height,minValue:0.01,maxValue:max(0.01,1-mask.y)){v in var m=mask;m.height=v;onChange(m)}
                Button("Remove vector mask",role:.destructive){onChange(nil)}
            }
        } else {Button("Add vector mask",systemImage:"square.dashed"){onChange(VectorLayerMask())}}
    }
    private func slider(_ title:String,value:Double,minValue:Double=0,maxValue:Double,change:@escaping(Double)->Void)->some View {
        HStack{Text(title).manuscriptText(.caption).frame(width:42,alignment:.leading);Slider(value:Binding(get:{max(minValue,min(maxValue,value))},set:change),in:minValue...max(minValue+0.000001,maxValue)).accessibilityLabel(Text(title));Text("\(Int(value*100))%").manuscriptText(.caption).monospacedDigit()}
    }
}
