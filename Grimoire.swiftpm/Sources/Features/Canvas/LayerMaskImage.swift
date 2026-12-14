import UIKit
import CoreGraphics

// Non-destructive imported luminance mask. White reveals, black conceals.
@MainActor enum LayerMaskImage {
    static func make(_ data:Data)->Data? {
        guard let source=UIImage(data:data),source.size.width>0,source.size.height>0 else{return nil}
        let scale=min(1,2048/max(source.size.width,source.size.height))
        let w=max(1,Int((source.size.width*scale).rounded())),h=max(1,Int((source.size.height*scale).rounded()))
        let format=UIGraphicsImageRendererFormat();format.scale=1;format.opaque=false;format.preferredRange = .standard
        guard let cg=UIGraphicsImageRenderer(size:CGSize(width:w,height:h),format:format).image(actions:{_ in source.draw(in:CGRect(x:0,y:0,width:w,height:h))}).cgImage else{return nil}
        var pixels=[UInt8](repeating:0,count:w*h*4)
        let bitmap=CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        let space=CGColorSpace(name:CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let drawn=pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let ctx=CGContext(data:buffer.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:space,bitmapInfo:bitmap) else{return false}
            ctx.draw(cg,in:CGRect(x:0,y:0,width:w,height:h));return true
        };guard drawn else{return nil}
        for i in stride(from:0,to:pixels.count,by:4) {
            // Premultiplied input already includes the original alpha.
            let coverage=LayerCompositing.luminanceMask(red:pixels[i],green:pixels[i+1],blue:pixels[i+2])
            pixels[i]=coverage;pixels[i+1]=coverage;pixels[i+2]=coverage;pixels[i+3]=coverage
        }
        guard let provider=CGDataProvider(data:Data(pixels) as CFData),let output=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:space,bitmapInfo:CGBitmapInfo(rawValue:bitmap),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else{return nil}
        return UIImage(cgImage:output).pngData()
    }
    static func apply(_ data:Data?,in bounds:CGRect,context:CGContext) {
        guard let data,let mask=UIImage(data:data) else{return}
        context.saveGState();context.setAlpha(1);context.setBlendMode(.destinationIn);mask.draw(in:bounds,blendMode:.destinationIn,alpha:1);context.restoreGState()
    }
}
