import SwiftUI
import UIKit
import PencilKit

// Explicit raster snapshot; never silently substitutes a proof rendering.
@MainActor enum PixelArtwork {
    static func image(_ layer:DomainLayer,page:DomainPage)->UIImage? {
        guard let pixels=page.rasterPixels, let data=layer.payload else{return nil}
        let bounds=CGRect(x:0,y:0,width:page.width,height:page.height)
        switch layer.kind {
        case .raster:
            if let definition=layer.brushDefinition,let brush=try? NativeBrush.decode(definition) {
                guard (try? JSONDecoder().decode(StyledArtwork.self,from:data)) != nil || (try? JSONDecoder().decode([AdvancedDab].self,from:data)) != nil else{return nil}
                let paint=AdvancedPaintView();paint.configure(brush);paint.legacyBrush=brush
                if let c=layer.inkRGBA,c.count==4 {paint.inkColor=SIMD4<Float>(c[0],c[1],c[2],c[3]);paint.legacyColor=paint.inkColor}
                paint.restoreArtwork(data);return paint.renderedImage(size:bounds.size,pixels:pixels)
            }
            guard let dabs=try? JSONDecoder().decode([Dab].self,from:data) else{return nil}
            let paint=PaintView();paint.restore(dabs);return paint.renderedImage(size:bounds.size,pixels:pixels)
        case .ink:
            guard let drawing=try? PKDrawing(data:data) else{return nil}
            return raster(pixels:pixels,bounds:bounds){_ in drawing.image(from:bounds,scale:CGFloat(page.rasterScale)).draw(in:bounds)}
        case .image:
            guard let im=UIImage(data:data),im.size.width>0,im.size.height>0 else{return nil}
            return raster(pixels:pixels,bounds:bounds){_ in let s=min(bounds.width/im.size.width,bounds.height/im.size.height);let w=im.size.width*s,h=im.size.height*s;im.draw(in:CGRect(x:bounds.midX-w/2,y:bounds.midY-h/2,width:w,height:h))}
        default:return nil
        }
    }
    static func raster(pixels:PagePixels,bounds:CGRect,draw:(CGContext)->Void)->UIImage {
        let f=UIGraphicsImageRendererFormat();f.scale=1;f.opaque=false;f.preferredRange = .standard
        return UIGraphicsImageRenderer(size:CGSize(width:pixels.width,height:pixels.height),format:f).image{r in
            r.cgContext.scaleBy(x:CGFloat(pixels.width)/bounds.width,y:CGFloat(pixels.height)/bounds.height);draw(r.cgContext)
        }
    }
    static func moved(_ source:UIImage,page:DomainPage,region:LassoRegion,transform:LassoTransform,preview:Bool)->Data? {
        guard transform.valid,let full=page.rasterPixels else{return nil}
        if transform == LassoTransform(), !preview{return source.pngData()}
        let f=min(1,800/Double(max(full.width,full.height)))
        let pixels=preview ? PagePixels(width:max(1,Int(Double(full.width)*f)),height:max(1,Int(Double(full.height)*f))) : full
        let bounds=CGRect(x:0,y:0,width:page.width,height:page.height)
        let path=CGMutablePath();path.addLines(between:region.points.map(\.cg));path.closeSubpath()
        return raster(pixels:pixels,bounds:bounds){c in
            // Remove the selected pixels, then source-over the transformed selection.
            source.draw(in:bounds);c.saveGState();c.setBlendMode(.destinationOut);c.setFillColor(UIColor.black.cgColor);c.addPath(path);c.fillPath(using:.evenOdd);c.restoreGState()
            c.saveGState();c.concatenate(transform.affine(around:region.center));c.addPath(path);c.clip(using:.evenOdd);source.draw(in:bounds);c.restoreGState()
        }.pngData()
    }
}

@MainActor struct PaintMaskPanel:View {
    let page:DomainPage
    let original:DomainLayer
    let onSave:(Data)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var image:UIImage?
    @State private var points:[CGPoint]=[]
    @State private var reveal=false
    @State private var diameter=24.0
    @State private var strength=1.0
    @State private var failed=false
    var body:some View {
        NavigationStack{VStack(spacing:12){
            Text("White reveals · black conceals").manuscriptText(.caption)
            Picker("Mode",selection:$reveal){Text("Conceal").tag(false);Text("Reveal").tag(true)}.pickerStyle(.segmented)
            HStack{Text("Size");Slider(value:$diameter,in:2...100).accessibilityLabel(Text("Size"));Text("\(Int(diameter)) pt")}
            HStack{Text("Strength");Slider(value:$strength,in:0.05...1).accessibilityLabel(Text("Strength"));Text("\(Int(strength*100))%")}
            GeometryReader{g in
                let factor=min(g.size.width/CGFloat(page.width),g.size.height/CGFloat(page.height))
                let size=CGSize(width:CGFloat(page.width)*factor,height:CGFloat(page.height)*factor)
                ZStack{
                    Color.black // content color
                    if let image{Image(uiImage:image).resizable().frame(width:size.width,height:size.height)}
                    if !points.isEmpty {Path{p in p.move(to:points[0]);if points.count==1{p.addLine(to:CGPoint(x:points[0].x+0.01,y:points[0].y))}else{p.addLines(points)}}.stroke(reveal ? Color.white.opacity(strength):Color.black.opacity(strength),style:SwiftUI.StrokeStyle(lineWidth:CGFloat(diameter)*factor,lineCap:.round,lineJoin:.round))} // content color
                }.frame(width:size.width,height:size.height).clipped().contentShape(Rectangle()).gesture(DragGesture(minimumDistance:0).onChanged{v in points.append(v.location)}.onEnded{v in
                    points.append(v.location);let local=points.map{CGPoint(x:$0.x/factor,y:$0.y/factor)};points=[];paint(local)
                }).frame(maxWidth:.infinity,maxHeight:.infinity)
            }
            HStack{Button("Reveal all"){reset(true)};Spacer();Button("Conceal all"){reset(false)}}
            if failed{Text("Mask could not be created at this resolution.").foregroundStyle(ReleaseAppearance.accent)}
        }.padding(ReleaseAppearance.Spacing.inset).manuscriptText(.body).foregroundStyle(ReleaseAppearance.ink).grimoireSheetSurface().tint(ReleaseAppearance.accent).navigationTitle("Paint layer mask").toolbar{ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}};ToolbarItem(placement:.confirmationAction){Button("Apply"){if let data=image?.pngData(){onSave(data);dismiss()}else{failed=true}}.disabled(image==nil)}}}
        .onAppear{if let d=original.maskPNG,let im=UIImage(data:d){image=im}else{reset(true)}}
    }
    private func reset(_ visible:Bool){guard let px=page.rasterPixels else{failed=true;return};let bounds=CGRect(x:0,y:0,width:page.width,height:page.height);image=PixelArtwork.raster(pixels:px,bounds:bounds){c in if visible{c.setFillColor(UIColor.white.cgColor);c.fill(bounds)}}}
    private func paint(_ samples:[CGPoint]){
        guard let px=page.rasterPixels,let old=image,let first=samples.first else{failed=true;return}
        let bounds=CGRect(x:0,y:0,width:page.width,height:page.height)
        image=PixelArtwork.raster(pixels:px,bounds:bounds){c in
            old.draw(in:bounds);c.setBlendMode(reveal ? .normal : .destinationOut);c.setAlpha(CGFloat(strength));c.setStrokeColor(UIColor.white.cgColor);c.setLineWidth(CGFloat(diameter));c.setLineCap(.round);c.setLineJoin(.round);c.move(to:first);for p in samples.dropFirst(){c.addLine(to:p)};if samples.allSatisfy({$0==first}){c.addLine(to:CGPoint(x:first.x+0.01,y:first.y))};c.strokePath()
        }
    }
}
