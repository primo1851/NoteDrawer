import UIKit

extension LayerBlend {
    var cgMode:CGBlendMode {
        switch self {
        case .normal:return .normal;case .multiply:return .multiply;case .screen:return .screen;case .overlay:return .overlay;case .softLight:return .softLight;case .hardLight:return .hardLight;case .darken:return .darken;case .lighten:return .lighten;case .add:return .plusLighter;case .colorDodge:return .colorDodge;case .colorBurn:return .colorBurn;case .difference:return .difference;case .exclusion:return .exclusion;case .hue:return .hue;case .saturation:return .saturation;case .color:return .color;case .luminosity:return .luminosity
        }
    }
}
extension VectorLayerMask {
    func path(in bounds:CGRect)->CGPath {
        let r=CGRect(x:bounds.minX+bounds.width*CGFloat(x),y:bounds.minY+bounds.height*CGFloat(y),width:bounds.width*CGFloat(width),height:bounds.height*CGFloat(height))
        return shape == .rectangle ? CGPath(rect:r,transform:nil):CGPath(ellipseIn:r,transform:nil)
    }
}
@MainActor enum LayerEffectRendering {
    // Transparent, page-aligned image; used for alpha clipping and explicit flattening.
    static func isolated(_ source:DomainLayer,page:DomainPage,pixels:PagePixels,highPrecision:Bool=false)->UIImage? {
        var layer=source;layer.blendMode=nil;layer.clippedToBelow=nil
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false;format.preferredRange=highPrecision ? .extended:.standard
        var failed=false
        let image=UIGraphicsImageRenderer(size:CGSize(width:pixels.width,height:pixels.height),format:format).image { r in
            r.cgContext.scaleBy(x:CGFloat(pixels.width)/CGFloat(page.width),y:CGFloat(pixels.height)/CGFloat(page.height))
            ProofExport.drawLayers([layer],page:page,context:r.cgContext,previewPixels:pixels,highPrecision:highPrecision,onFailure:{failed=true})
        }
        return failed ? nil:image
    }
    /// Every visible layer on a transparent page, without paper; what a fill sees when it samples all layers.
    static func visibleLayers(page:DomainPage,pixels:PagePixels)->UIImage? {
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false
        var failed=false
        let image=UIGraphicsImageRenderer(size:CGSize(width:pixels.width,height:pixels.height),format:format).image { r in
            r.cgContext.scaleBy(x:CGFloat(pixels.width)/CGFloat(page.width),y:CGFloat(pixels.height)/CGFloat(page.height))
            ProofExport.drawLayers(page.layers,page:page,context:r.cgContext,previewPixels:pixels,highPrecision:false,onFailure:{failed=true})
        }
        return failed ? nil:image
    }
    static func flatten(_ layer:DomainLayer,page:DomainPage)->DomainLayer? {
        guard let pixels=page.rasterPixels else{return nil}
        var local=layer;local.transform=nil;local.opacity=1;local.visible=true
        // The picture is kept, so ink that is still drying goes into it dry (KAN-148).
        guard let image=InkLook.current.settings.drawing({isolated(local,page:page,pixels:pixels)}),let png=image.pngData() else{return nil}
        return LayerEffects.flattened(layer,png:png)
    }
    static func preview(_ page:DomainPage,maxDimension:Int)->UIImage? {
        let factor=Double(maxDimension)/max(page.width,page.height)
        let pixels=PagePixels(width:max(1,Int((page.width*factor).rounded())),height:max(1,Int((page.height*factor).rounded())))
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=true
        var failed=false
        let image=UIGraphicsImageRenderer(size:CGSize(width:pixels.width,height:pixels.height),format:format).image { r in
            r.cgContext.scaleBy(x:CGFloat(pixels.width)/CGFloat(page.width),y:CGFloat(pixels.height)/CGFloat(page.height))
            ProofExport.draw(page,r.cgContext,previewPixels:pixels,onFailure:{failed=true})
        };return failed ? nil:image
    }
}
