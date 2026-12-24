import UIKit
import MetalKit
import QuartzCore

// Optional, bounded GPU compositor for a flat stack of live advanced raster
// and cached static vector/document layers.
// The standard editable views stay underneath and remain the touch targets.
// All submissions use the same device/queue as the brush views so texture reads
// are ordered after the corresponding writes without CPU readback.
final class LivePageCompositor: MTKView, MTKViewDelegate {
    struct Entry: Equatable {
        let id: UUID
        let opacity: Float
        var mode: UInt32 = 0
        var clip: UUID? = nil
        var clipOpacity: Float = 1
        var hasLiveMask = false
        var receivesLivePaint = false
    }
    private var entries:[Entry]=[]
    private var textures:[UUID:MTLTexture]=[:]
    private struct StaticKey: Equatable { let layer: DomainLayer; let pixels: PagePixels; let size: CGSize; let exportEffects: Bool; let look: InkLook }
    private var staticKeys:[UUID:StaticKey]=[:]
    /// Layers with ink that is still drying (KAN-148), drawn again when its shade changes.
    private var wetLayers: Set<UUID> = []
    private struct MaskKey: Equatable { let raster: Data?; let vector: VectorLayerMask?; let size: CGSize }
    private var maskKeys: [UUID: MaskKey] = [:]
    private var masks: [UUID: MTLTexture] = [:]
    private var generation=0
    private var linearSurface:MTLTexture?
    private var composite:MTLRenderPipelineState?
    private var effectsPipeline:MTLRenderPipelineState?
    private var alternateSurface:MTLTexture?
    var supportsEffects:Bool {effectsPipeline != nil}
    private var presentPipeline:MTLRenderPipelineState?
    private var inFlight=false, dirty=false
    var available:Bool {composite != nil && presentPipeline != nil}
    private let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Vertex {float4 position [[position]];float2 uv;};
    vertex Vertex quad(uint i [[vertex_id]]) {
        const float2 p[3]={float2(-1,-1),float2(3,-1),float2(-1,3)};
        Vertex v; v.position=float4(p[i],0,1);v.uv=float2((p[i].x+1)*0.5,(1-p[i].y)*0.5);return v;
    }
    inline float3 decodeRGB(float3 x) {float3 a=abs(x);return sign(x)*select(a/12.92,pow((a+0.055)/1.055,float3(2.4)),a>0.04045);}
    inline float3 encodeRGB(float3 x) {float3 a=abs(x);return sign(x)*select(a*12.92,1.055*pow(a,float3(1.0/2.4))-0.055,a>0.0031308);}
    inline float3 p3(float3 x) {return float3(dot(x,float3(0.8225929,0.1775340,0)),dot(x,float3(0.0331995,0.9667835,0)),dot(x,float3(0.0170853,0.0723957,0.9103015)));}
    fragment float4 compose(Vertex v [[stage_in]],texture2d<float> layer [[texture(0)]],constant float& opacity [[buffer(0)]]) {
        constexpr sampler s(coord::normalized,address::clamp_to_edge,filter::linear);
        float4 c=layer.sample(s,v.uv);float a=saturate(c.a)*opacity;
        if(c.a<=0.000001) return float4(0);
        return float4(p3(decodeRGB(c.rgb/c.a))*a,a);
    }
    inline float lum(float3 c){return dot(c,float3(0.3,0.59,0.11));}
    inline float sat(float3 c){return max(c.r,max(c.g,c.b))-min(c.r,min(c.g,c.b));}
    inline float3 clipColor(float3 c){float l=lum(c);float n=min(c.r,min(c.g,c.b)),x=max(c.r,max(c.g,c.b));if(n<0)c=l+(c-l)*l/max(0.000001,l-n);if(x>1)c=l+(c-l)*(1-l)/max(0.000001,x-l);return c;}
    inline float3 setLum(float3 c,float l){return clipColor(c+l-lum(c));}
    inline float3 setSat(float3 c,float s){float n=min(c.r,min(c.g,c.b)),x=max(c.r,max(c.g,c.b));return x>n?(c-n)*s/(x-n):float3(0);}
    inline float3 blendRGB(float3 b,float3 s,uint m){
        if(m==0)return s;if(m==1)return b*s;if(m==2)return b+s-b*s;
        if(m==3)return select(2*b*s,1-2*(1-b)*(1-s),b>0.5);
        if(m==4){float3 d=select(((16*b-12)*b+4)*b,sqrt(max(b,float3(0))),b>0.25);return select(b-(1-2*s)*b*(1-b),b+(2*s-1)*(d-b),s>0.5);}
        if(m==5)return select(2*b*s,1-2*(1-b)*(1-s),s>0.5);
        if(m==6)return min(b,s);if(m==7)return max(b,s);if(m==8)return min(float3(1),b+s);
        if(m==9)return select(min(float3(1),b/max(float3(0.000001),1-s)),float3(1),s>=1);
        if(m==10)return select(1-min(float3(1),(1-b)/max(float3(0.000001),s)),float3(0),s<=0);
        if(m==11)return abs(b-s);if(m==12)return b+s-2*b*s;
        if(m==13)return setLum(setSat(s,sat(b)),lum(b));if(m==14)return setLum(setSat(b,sat(s)),lum(b));if(m==15)return setLum(s,lum(b));if(m==16)return setLum(b,lum(s));return s;
    }
    fragment float4 effect(Vertex v [[stage_in]],texture2d<float> layer [[texture(0)]],texture2d<float,access::read> previous [[texture(1)]],texture2d<float> base [[texture(2)]],texture2d<float> mask [[texture(3)]],texture2d<float> baseMask [[texture(4)]],constant float4& args [[buffer(0)]],constant uint& maskFlags [[buffer(1)]]){
        constexpr sampler sampler2(coord::normalized,address::clamp_to_edge,filter::linear);
        float4 source=layer.sample(sampler2,v.uv),dest=previous.read(uint2(v.position.xy));
        float a=saturate(source.a)*args.x;
        if(maskFlags & 1u) a*=mask.sample(sampler2,v.uv).a;
        if(args.z>0.5) {
            a*=saturate(base.sample(sampler2,v.uv).a)*args.w;
            if(maskFlags & 2u) a*=baseMask.sample(sampler2,v.uv).a;
        }
        if(a<=0.000001 || source.a<=0.000001)return dest;
        float3 s=p3(decodeRGB(source.rgb/source.a));uint mode=uint(args.y);
        if(mode==0)return float4(s*a+dest.rgb*(1-a),1);
        if(mode==8)return float4(min(float3(1),dest.rgb+s*a),1);
        float3 b=saturate(dest.rgb);return float4(dest.rgb*(1-a)+blendRGB(b,saturate(s),mode)*a,1);
    }
    fragment float4 finish(Vertex v [[stage_in]],texture2d<float,access::read> artwork [[texture(0)]]) {
        float4 c=artwork.read(uint2(v.position.xy));return float4(saturate(encodeRGB(c.rgb)),1);
    }
    """
    init() {
        super.init(frame:.zero,device:AdvancedPaintView.sharedDevice)
        isOpaque=false;backgroundColor = .clear;isUserInteractionEnabled=false
        colorPixelFormat = .rgba16Float;framebufferOnly=false;autoResizeDrawable=false
        isPaused=true;enableSetNeedsDisplay=true;delegate=self
        (layer as? CAMetalLayer)?.colorspace=CGColorSpace(name:CGColorSpace.displayP3)
        guard let device,let lib=try? device.makeLibrary(source:shader,options:nil) else{return}
        let p=MTLRenderPipelineDescriptor();p.vertexFunction=lib.makeFunction(name:"quad");p.fragmentFunction=lib.makeFunction(name:"compose")
        let a=p.colorAttachments[0]!;a.pixelFormat = .rgba16Float;a.isBlendingEnabled=true
        a.sourceRGBBlendFactor = .one;a.destinationRGBBlendFactor = .oneMinusSourceAlpha
        a.sourceAlphaBlendFactor = .one;a.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        composite=try? device.makeRenderPipelineState(descriptor:p)
        a.isBlendingEnabled=false;p.fragmentFunction=lib.makeFunction(name:"finish")
        presentPipeline=try? device.makeRenderPipelineState(descriptor:p)
        p.fragmentFunction=lib.makeFunction(name:"effect");effectsPipeline=try? device.makeRenderPipelineState(descriptor:p)
    }
    required init(coder:NSCoder){fatalError("init(coder:) unsupported")}
    func configure(_ next:[Entry],pixels:PagePixels){
        let size=CGSize(width:pixels.width,height:pixels.height)
        guard entries != next || drawableSize != size else{return}
        generation+=1;alpha=0.01
        if drawableSize != size {textures.removeAll();staticKeys.removeAll()}
        let oldRoles = Dictionary(keepingFirst: entries.map { ($0.id, $0.receivesLivePaint) })
        for entry in next where oldRoles[entry.id] != entry.receivesLivePaint {
            textures[entry.id] = nil
            staticKeys[entry.id] = nil
        }
        let ids=Set(next.map(\.id));textures=textures.filter{ids.contains($0.key)};staticKeys=staticKeys.filter{ids.contains($0.key)}
        let maskedIDs = Set(next.filter(\.hasLiveMask).map(\.id))
        masks = masks.filter { maskedIDs.contains($0.key) }
        maskKeys = maskKeys.filter { maskedIDs.contains($0.key) }
        entries=next;drawableSize=size;setNeedsDisplay()
    }
    func submitStatic(_ l: DomainLayer, page: DomainPage, bounds: CGRect, pixels: PagePixels, exportEffects: Bool = false) {
        InkLook.onPaper(of: page) { drawStatic(l, page: page, bounds: bounds, pixels: pixels, exportEffects: exportEffects) }
    }
    private func drawStatic(_ l: DomainLayer, page: DomainPage, bounds: CGRect, pixels: PagePixels, exportEffects: Bool) {
        var source = l
        source.opacity = 1
        source.blendMode = nil
        source.clippedToBelow = nil
        let key = StaticKey(layer: source, pixels: pixels, size: bounds.size, exportEffects: exportEffects,
                            look: wetLayers.contains(l.id) ? InkLook.current : InkLook.current.settings)
        guard entries.contains(where:{$0.id==l.id}),staticKeys[l.id] != key || textures[l.id]==nil else{return}
        generation+=1;alpha=0.01;textures[l.id]=nil;staticKeys[l.id]=nil
        guard let device,let space=CGColorSpace(name:CGColorSpace.sRGB),let c=CGContext(data:nil,width:pixels.width,height:pixels.height,bitsPerComponent:8,bytesPerRow:0,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),let bytes=c.data else{return}
        c.translateBy(x:0,y:CGFloat(pixels.height));c.scaleBy(x:CGFloat(pixels.width)/bounds.width,y:-CGFloat(pixels.height)/bounds.height)
        UIGraphicsPushContext(c)
        let ok: Bool
        InkLook.drewWetInk = false
        if exportEffects {
            if let image = LayerEffectRendering.isolated(source, page: page, pixels: pixels) {
                image.draw(in: bounds)
                ok = true
            } else {
                ok = false
            }
        } else {
            ok = ProofExport.drawStaticLayer(source, in: c, bounds: bounds, renderScale: CGFloat(pixels.width)/bounds.width)
        }
        UIGraphicsPopContext()
        guard ok else { return }
        c.flush()
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:pixels.width,height:pixels.height,mipmapped:false);d.usage = .shaderRead;d.storageMode = .shared
        guard let t=device.makeTexture(descriptor:d) else{return};t.replace(region:MTLRegionMake2D(0,0,pixels.width,pixels.height),mipmapLevel:0,withBytes:bytes,bytesPerRow:c.bytesPerRow)
        if InkLook.drewWetInk { wetLayers.insert(l.id) } else { wetLayers.remove(l.id) }
        staticKeys[l.id] = StaticKey(layer: source, pixels: pixels, size: bounds.size, exportEffects: exportEffects,
                                     look: InkLook.drewWetInk ? InkLook.current : InkLook.current.settings)
        submit(t,for:l.id)
    }

    func submitLiveMask(_ layer: DomainLayer, bounds: CGRect) {
        guard entries.contains(where: { $0.id == layer.id && $0.hasLiveMask }) else { return }
        let key = MaskKey(raster: layer.maskPNG, vector: layer.vectorMask, size: bounds.size)
        guard maskKeys[layer.id] != key || masks[layer.id] == nil else { return }
        generation += 1
        alpha = 0.01
        masks[layer.id] = nil
        maskKeys[layer.id] = nil
        guard let device, bounds.width > 0, bounds.height > 0 else { return }
        let scale = min(1, 1024 / max(bounds.width, bounds.height))
        let width = max(1, Int((bounds.width * scale).rounded()))
        let height = max(1, Int((bounds.height * scale).rounded()))
        let bitmap = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: bitmap),
              let bytes = context.data else { return }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: CGFloat(width) / bounds.width, y: -CGFloat(height) / bounds.height)
        if let vector = layer.vectorMask {
            context.addPath(vector.path(in: bounds))
            context.clip()
        }
        if let raster = layer.maskPNG {
            guard let image = UIImage(data: raster) else { return }
            UIGraphicsPushContext(context)
            image.draw(in: bounds)
            UIGraphicsPopContext()
        } else {
            context.setFillColor(UIColor.white.cgColor)
            context.fill(bounds)
        }
        context.flush()
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width,
                                                                  height: height, mipmapped: false)
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else { return }
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
                        withBytes: bytes, bytesPerRow: context.bytesPerRow)
        masks[layer.id] = texture
        maskKeys[layer.id] = key
        setNeedsDisplay()
    }
    func contains(_ id:UUID)->Bool{textures[id] != nil}
    func submitLive(_ texture: MTLTexture, for id: UUID) {
        guard entries.contains(where: { $0.id == id && $0.receivesLivePaint }) else { return }
        submit(texture, for: id)
    }
    private func submit(_ texture: MTLTexture, for id: UUID) {
        textures[id] = texture
        setNeedsDisplay()
    }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize){linearSurface=nil;alternateSurface=nil}
    func draw(in view:MTKView){
        if inFlight{dirty=true;return}
        guard !entries.isEmpty, entries.allSatisfy({ textures[$0.id] != nil && (!$0.hasLiveMask || masks[$0.id] != nil) }),
              let composite, let presentPipeline, let device, let drawable = currentDrawable,
              let command = AdvancedPaintView.sharedQueue?.makeCommandBuffer() else { return }
        let w=drawable.texture.width,h=drawable.texture.height
        if linearSurface?.width != w || linearSurface?.height != h {
            let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba16Float,width:w,height:h,mipmapped:false);d.storageMode = .private;d.usage=[.renderTarget,.shaderRead];linearSurface=device.makeTexture(descriptor:d)
        }
        guard let linearSurface else{return}
        let pass=MTLRenderPassDescriptor();let a=pass.colorAttachments[0]!;a.texture=linearSurface;a.loadAction = .clear;a.storeAction = .store
        let paper=BrushFinishing.linearP3(SIMD3(BrushFinishing.signedDecode(0.96),BrushFinishing.signedDecode(0.94),BrushFinishing.signedDecode(0.89)))
        a.clearColor=MTLClearColorMake(Double(paper.x),Double(paper.y),Double(paper.z),1)
        var result=linearSurface
        let usesEffects=entries.contains{$0.mode != 0 || $0.clip != nil || $0.hasLiveMask}
        if usesEffects {
            guard let effectsPipeline else{return}
            if alternateSurface?.width != w || alternateSurface?.height != h {let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba16Float,width:w,height:h,mipmapped:false);d.storageMode = .private;d.usage=[.renderTarget,.shaderRead];alternateSurface=device.makeTexture(descriptor:d)}
            guard let alternateSurface,let clear=command.makeRenderCommandEncoder(descriptor:pass) else{return};clear.endEncoding()
            var next=alternateSurface
            for entry in entries {
                guard let source=textures[entry.id] else{return}
                let base=entry.clip.flatMap{textures[$0]} ?? source
                let p=MTLRenderPassDescriptor();let target=p.colorAttachments[0]!;target.texture=next;target.loadAction = .dontCare;target.storeAction = .store
                guard let e=command.makeRenderCommandEncoder(descriptor:p) else{return}
                var args=SIMD4<Float>(entry.opacity,Float(entry.mode),entry.clip == nil ? 0:1,entry.clipOpacity)
                let mask = masks[entry.id]
                let baseMask = entry.clip.flatMap { masks[$0] }
                var maskFlags: UInt32 = (mask == nil ? 0 : 1) | (baseMask == nil ? 0 : 2)
                e.setRenderPipelineState(effectsPipeline)
                e.setFragmentTexture(source, index: 0)
                e.setFragmentTexture(result, index: 1)
                e.setFragmentTexture(base, index: 2)
                e.setFragmentTexture(mask ?? source, index: 3)
                e.setFragmentTexture(baseMask ?? base, index: 4)
                e.setFragmentBytes(&args, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
                e.setFragmentBytes(&maskFlags, length: MemoryLayout<UInt32>.stride, index: 1)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
                e.endEncoding()
                swap(&result, &next)
            }
        }else{
            guard let e=command.makeRenderCommandEncoder(descriptor:pass) else{return}
            e.setRenderPipelineState(composite)
            for entry in entries {var opacity=entry.opacity;e.setFragmentTexture(textures[entry.id],index:0);e.setFragmentBytes(&opacity,length:MemoryLayout<Float>.stride,index:0);e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)}
            e.endEncoding()
        }
        let final=MTLRenderPassDescriptor();let b=final.colorAttachments[0]!;b.texture=drawable.texture;b.loadAction = .dontCare;b.storeAction = .store
        guard let f=command.makeRenderCommandEncoder(descriptor:final) else{return};f.setRenderPipelineState(presentPipeline);f.setFragmentTexture(result,index:0);f.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3);f.endEncoding()
        let frameGeneration=generation;inFlight=true;dirty=false;command.present(drawable)
        command.addCompletedHandler{[weak self] buffer in let ok=buffer.status == .completed;DispatchQueue.main.async{[weak self] in guard let self else{return};self.inFlight=false;self.alpha=ok && self.generation==frameGeneration ? 1:0.01;if self.dirty{self.setNeedsDisplay()}}}
        command.commit()
    }
}
