import SwiftUI
import UIKit
import MetalKit
import QuartzCore
import simd
struct BrushSurface: UIViewRepresentable {
    var size: Double; var opacity: Double; var smoothing: Double; var textured: Bool; var pressure: Bool; var reset: Int; var shape: UIImage?; var grain: UIImage?; var spacing: Double; var grainScale: Double; var roll: Bool; var pressureOpacity: Bool; var moving: Bool; var invert: Bool; var grainDepth: Double; var grainInvert: Bool; var sizeResponse: Double; var opacityResponse: Double
    var advanced: AdvancedDynamics = AdvancedDynamics()
    var calibration: Int = 0
    func makeUIView(context: Context) -> AdvancedPaintView { let v = AdvancedPaintView(); v.inkColor = SIMD4<Float>(0,0,0,1); v.load(shape: shape, grain: grain); return v }
    func updateUIView(_ view: AdvancedPaintView, context: Context) {
        view.advanced = advanced
        view.grainDepth = Float(grainDepth); view.grainInvert = grainInvert; view.sizeResponse = Float(sizeResponse); view.opacityResponse = Float(opacityResponse); view.spacing = Float(spacing); view.grainScale = Float(grainScale); view.rollEnabled = roll; view.pressureOpacity = pressureOpacity; view.moving = moving; view.invert = invert; view.load(shape: shape, grain: grain); view.brushSize = Float(size); view.opacity = Float(opacity); view.baseOpacity = Float(opacity); view.smoothing = Float(smoothing); view.textured = textured; view.pressureEnabled = pressure
        if view.resetID != reset { view.resetID = reset; view.clearInk() }
        if view.calibrationID != calibration { view.calibrationID = calibration; view.calibrate() }
    }
}
struct AdvancedDab: Codable {
    var style: UUID? = nil
    var erase: Bool? = nil
    var shapedErase: Bool? = nil
    var alphaLock: Bool? = nil
    var strokeID: UUID? = nil
    var wetAmount: Float? = nil; var wetDeposit: Float? = nil; var pickupOffset: SIMD2<Float>? = nil
    var smoothWetSampling: Bool? = nil
    var wetPickupRadius: Float? = nil
    var strokeMode: BrushAccumulation? = nil
    var strokeOpacity: Float? = nil
    var grainMotion: Float? = nil
    var grainZoom: Float? = nil; var grainRotation: Float? = nil; var grainContrast: Float? = nil; var exposure: Float? = nil
    var grainOffset: Float? = nil
    var center: SIMD2<Float>
    var radius: Float
    var alpha: Float
    var texture: Float
    var seed: Float
    var angle: Float
    var scale: Float
    var flags: Float
}
struct GrimoireStrokeStyle: Codable { var brush: NativeBrush; var color: [Float] }
struct StyledArtwork: Codable { var dabs: [AdvancedDab]; var styles: [UUID:GrimoireStrokeStyle]; var recordedStrokes:[RecordedBrushStroke]? = nil }
private struct GPUDab { var center: SIMD2<Float>; var radius, alpha, texture, seed, angle, scale, flags, grainMotion, grainZoom, grainRotation, grainContrast, exposure, grainOffset: Float
    init(_ d: AdvancedDab) { center=d.center; radius=d.radius; alpha=d.alpha; texture=d.texture; seed=d.seed; angle=d.angle; scale=d.scale; flags=d.erase == true && d.shapedErase != true ? 8 : d.flags; grainMotion=d.grainMotion ?? 0; grainZoom=d.grainZoom ?? 0; grainRotation=d.grainRotation ?? 0; grainContrast=d.grainContrast ?? 1; exposure=d.exposure ?? 1; grainOffset=d.grainOffset ?? 0 }
}
final class AdvancedPaintView: MTKView, MTKViewDelegate {
    static let sharedDevice = MTLCreateSystemDefaultDevice()
    static let sharedQueue = sharedDevice?.makeCommandQueue()
    var surfaceReady: ((MTLTexture)->Void)?
    private var floatDisplayPipeline: MTLRenderPipelineState?
    private var wideDisplay = false
    func setWideDisplay(_ enabled:Bool) {
        let next = enabled && floatDisplayPipeline != nil
        guard next != wideDisplay else{return}
        wideDisplay=next; colorPixelFormat=next ? .rgba16Float : .bgra8Unorm
        (layer as? CAMetalLayer)?.colorspace=CGColorSpace(name:next ? CGColorSpace.displayP3 : CGColorSpace.sRGB)
        setNeedsDisplay()
    }
    var erasing = false
    var shapedEraser = false
    var alphaLocked = false
    private var strokeAlphaLock = false
    var predictedPreviewEnabled = true
    private var predictedDabs: [AdvancedDab] = []
    var smudging = false
    private var lastWetCenter: SIMD2<Float>?
    var baseOpacity: Float = 0.8
    var brushSize: Float = 24; var opacity: Float = 0.8; var smoothing: Float = 0.25
    var textured = true; var pressureEnabled = true; var resetID = 0
    var inkColor = SIMD4<Float>(0.12,0.09,0.18,1)
    var spacing: Float = 0.12; var grainScale: Float = 1; var rollEnabled = true; var pressureOpacity = true; var moving = false; var invert = false
    var grainDepth: Float = 0.35; var grainInvert = false; var sizeResponse: Float = 1; var opacityResponse: Float = 0
    var advanced = AdvancedDynamics()
    private var strokeStart = 0
    private var strokeID = UUID()
    private var travel: Float = 0
    private var sampling = BrushSampling()
    private var calibrationRandom: BrushCalibrationRandom?
    private func randomUnit() -> Float {
        if var generator = calibrationRandom { let value = generator.next(); calibrationRandom = generator; return value }
        return Float.random(in: 0...1)
    }
    private var distances: [Float] = []
    private var lastTime: TimeInterval?
    private var lastRawPosition: SIMD2<Float>?
    private var velocity: Float = 0
    private var tiltAmount: Float = 0
    private var angle: Float = 0
    private var direction: Float = 0
    private var initialRandomRotation: Float = 0
    private var azimuth: Float = 0
    var calibrationID = 0
    func calibrate(singleStroke: Bool = false) {
        clearInk(); strokeAlphaLock=false; guard bounds.width > 20, bounds.height > 20 else { return }; currentStyle = nil; tiltAmount = 0; velocity = 0; angle = 0; direction = 0; azimuth = 0
        calibrationRandom = BrushCalibrationRandom(); defer { calibrationRandom = nil }
        let rows = singleStroke ? 2..<3 : 0..<3
        for row in rows { strokeID = UUID(); initialRandomRotation = (2*randomUnit()-1) * .pi; lastWetCenter=nil; travel = 0; let y = Float(bounds.height) * (singleStroke ? 0.5 : Float(row+1)/4); let width = Float(bounds.width)*0.8; let origin = Float(bounds.width)*0.1
            func force(_ x: Float) -> Float { row == 0 ? 0.25 : row == 1 ? 0.65 : max(0.05,x/width) }
            stamp(SIMD2<Float>(origin,y),force(0))
            var x: Float = 0; var testSampling = BrushSampling()
            while x < width {
                let distance = min(1,width-x)
                let offsets = advanced.adaptiveInput != false
                    ? testSampling.adaptiveOffsets(distance: distance, startInterval: stampInterval(force(x), at:x), endInterval: stampInterval(force(x+distance), at:x+distance), minimum: samplingFloor)
                    : testSampling.offsets(distance: distance, interval: stampInterval(force(x+distance)))
                for offset in offsets {
                    travel = x+offset; stamp(SIMD2<Float>(origin+travel,y),force(travel))
                }
                x += distance
            }
        }; setNeedsDisplay()
    }
    private var shapeTexture: MTLTexture?; private var grainTexture: MTLTexture?
    private var oldShape: UIImage?; private var oldGrain: UIImage?
    func load(shape: UIImage?, grain: UIImage?, redraw: Bool = true) {
        guard let gpu = device else { return }
        if shapeTexture != nil && oldShape === shape && oldGrain === grain { return }
        oldShape = shape
        oldGrain = grain
        let loader = MTKTextureLoader(device: gpu)
        func texture(for image: UIImage?) -> MTLTexture? {
            guard let cg = image?.cgImage else { return nil }
            return try? loader.newTexture(cgImage: cg, options: [.SRGB: false, .generateMipmaps: true])
        }
        shapeTexture = texture(for: shape)
        if let grain {
            grainTexture = texture(for: grain)
        } else {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false
            )
            descriptor.usage = .shaderRead
            let neutralGrain = gpu.makeTexture(descriptor: descriptor)
            let white: [UInt8] = [255, 255, 255, 255]
            white.withUnsafeBytes { bytes in
                if let base = bytes.baseAddress {
                    neutralGrain?.replace(region: MTLRegionMake2D(0, 0, 1, 1),
                                          mipmapLevel: 0, withBytes: base, bytesPerRow: 4)
                }
            }
            grainTexture = neutralGrain
        }
        if redraw { setNeedsDisplay() }
    }
    private var cachedSurface: MTLTexture?
    private var workingSurface: MTLTexture?
    private var predictionSurface: MTLTexture?
    private var liveDryID: UUID?
    private var liveDryCount = 0
        private var wetPipeline: MTLRenderPipelineState?
    private var displayPipeline: MTLRenderPipelineState?
    private var frameInFlight = false
    private var submittedCount = -1
    private var needsAnotherFrame = false
    private var liveWetCount = 0
    private var liveWetStart = -1
    private var cachedCount = 0
    private var cachedExtent = SIMD2<Float>(0,0)
    private func invalidateSurface() { cachedSurface = nil; workingSurface = nil; predictionSurface=nil; liveDryID=nil; liveDryCount=0; maskSurface = nil; cachedCount = 0; liveWetCount=0; liveWetStart = -1 }
    private var queue: MTLCommandQueue?
    private var pipeline: MTLRenderPipelineState?
    private var erasePipeline: MTLRenderPipelineState?
    private var alphaLockPipeline: MTLRenderPipelineState?
    private var alphaLockCompositePipeline: MTLRenderPipelineState?
    private var uniformPipeline: MTLRenderPipelineState?
    private var glazePipeline: MTLRenderPipelineState?
    private var compositePipeline: MTLRenderPipelineState?
    private var maskSurface: MTLTexture?
    var dabs: [AdvancedDab] = []
    var styles: [UUID:GrimoireStrokeStyle] = [:]
    var currentBrush: NativeBrush?
    var legacyBrush: NativeBrush?
    var legacyColor = SIMD4<Float>(0.12,0.09,0.18,1)
    var currentStyle: UUID?
    private var textureCache: [UUID:(MTLTexture,MTLTexture)] = [:]
    private var recordedStrokes:[RecordedBrushStroke]=[]
    private var recording:RecordedBrushStroke?
    private var strokeSeed:UInt64=0
    func artwork() -> StyledArtwork { StyledArtwork(dabs:dabs,styles:styles,recordedStrokes:recordedStrokes.isEmpty ? nil:recordedStrokes) }
    func restoreArtwork(_ data: Data) { if let a=try? JSONDecoder().decode(StyledArtwork.self,from:data) { styles=a.styles; textureCache.removeAll(); restore(a.dabs); recordedStrokes=a.recordedStrokes ?? [] } else { styles=[:]; textureCache.removeAll(); restore((try? JSONDecoder().decode([AdvancedDab].self,from:data)) ?? []); if let brush=legacyBrush, !dabs.isEmpty {let id=UUID();styles[id]=GrimoireStrokeStyle(brush:brush,color:[legacyColor.x,legacyColor.y,legacyColor.z,legacyColor.w]);for i in dabs.indices {dabs[i].style=id}} } }
    func textures(_ id: UUID) -> (MTLTexture,MTLTexture)? {
        if let cached=textureCache[id] { return cached }
        guard let style=styles[id] else { return nil }
        if let currentBrush, currentBrush.shape == style.brush.shape, currentBrush.grain == style.brush.grain, let shapeTexture, let grainTexture {
            let pair=(shapeTexture,grainTexture);if textureCache.count >= 8,let victim=textureCache.keys.first {textureCache.removeValue(forKey:victim)};textureCache[id]=pair;return pair
        }
        let savedShape=shapeTexture, savedGrain=grainTexture, savedOldShape=oldShape, savedOldGrain=oldGrain
        load(shape:UIImage(data:style.brush.shape),grain:style.brush.grain.flatMap{UIImage(data:$0)},redraw:false)
        defer { shapeTexture=savedShape; grainTexture=savedGrain; oldShape=savedOldShape; oldGrain=savedOldGrain }
        guard let shapeTexture,let grainTexture else{return nil}; let pair=(shapeTexture,grainTexture);if textureCache.count >= 8, let victim = textureCache.keys.first { textureCache.removeValue(forKey:victim) }; textureCache[id]=pair;return pair
    }
    var changed: (() -> Void)?
    func restore(_ value: [AdvancedDab]) { recordedStrokes=[];recording=nil;predictedDabs.removeAll(); invalidateSurface(); dabs = value; distances = Array(repeating: 0, count: value.count); active = nil; previous = nil; setNeedsDisplay() }
    func configure(_ brush: NativeBrush) { currentBrush=brush; let p = brush.settings; advanced = p.advanced ?? AdvancedDynamics(); grainDepth = Float(p.grainDepth); grainInvert = p.grainInvert; sizeResponse = Float(p.sizeResponse); opacityResponse = Float(p.opacityResponse); spacing = Float(p.spacing); grainScale = Float(p.scale); rollEnabled = p.followsRoll; pressureOpacity = p.pressureOpacity; moving = p.moving; invert = p.invert; load(shape: UIImage(data: brush.shape), grain: brush.grain.flatMap { UIImage(data: $0) }); brushSize = Float(p.size); opacity = Float(p.opacity); baseOpacity = opacity; smoothing = Float(p.smoothing); textured = p.textured; pressureEnabled = p.pressure }
    private var previous: SIMD2<Float>?
    private var previousForce: Float = 1
    private var strokePressureGamma:Float=1
    private var strokeLimitLag=true
    var inputScreenScale:Float=1
    private var active: UITouch?
    private let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct AdvancedDab { float2 center; float radius; float alpha; float texture; float seed; float angle; float scale; float flags; float grainMotion; float grainZoom; float grainRotation; float grainContrast; float exposure; float grainOffset; };
    struct Out { float4 position [[position]]; float2 uv; float alpha; float texture; float seed; float2 page; float scale; float flags; float grainMotion; float radius; float grainZoom; float grainRotation; float grainContrast; float exposure; float grainOffset; };
    vertex Out stamp(uint v [[vertex_id]], uint i [[instance_id]], constant AdvancedDab* d [[buffer(0)]], constant float2& extent [[buffer(1)]]) {
        const float2 corners[6] = {float2(-1,-1),float2(1,-1),float2(-1,1),float2(-1,1),float2(1,-1),float2(1,1)};
        AdvancedDab b=d[i]; float2 uv=corners[v]; float c=cos(b.angle), sn=sin(b.angle); float2 page=b.center+float2(c*uv.x-sn*uv.y,sn*uv.x+c*uv.y)*b.radius; float2 p=page/extent;
        Out o; o.position=float4(p.x*2-1,1-p.y*2,0,1); o.uv=uv; o.alpha=b.alpha; o.texture=b.texture; o.seed=b.seed; o.page=page; o.scale=b.scale; o.flags=b.flags; o.grainMotion=b.grainMotion; o.radius=b.radius; o.grainZoom=b.grainZoom; o.grainRotation=b.grainRotation; o.grainContrast=b.grainContrast; o.exposure=b.exposure; o.grainOffset=b.grainOffset; return o;
    }
    inline float4 inkValue(Out in, texture2d<float> shape, texture2d<float> grain, float4 color) {
        constexpr sampler edge(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear);
        constexpr sampler repeatS(coord::normalized, address::repeat, filter::linear, mip_filter::linear);
        if (int(in.flags)&8) { return float4(0,0,0,clamp(in.alpha,0.0,1.0)*(1-smoothstep(0.90,1.0,length(in.uv)))); }
        float4 sh=shape.sample(edge,in.uv*0.5+0.5);
        float mask=dot(sh.rgb,float3(0.299,0.587,0.114));
        if (int(in.flags)&1) mask=1-mask;
        mask*=sh.a;
        float2 guv=(int(in.flags)&2) ? (in.uv*0.5+0.5)/in.scale : in.page/(float2(float(grain.get_width()),float(grain.get_height()))*max(0.01,in.scale));
        // New imported brushes transport grain along the stroke instead of resetting it per stamp.
        if (int(in.flags)&32) {
            // Documented endpoints: 0 = drag/follow size; 1 = roll/fixed size.
            float2 period = float2(float(grain.get_width()),float(grain.get_height()))*max(0.01,in.scale);
            period *= mix(max(0.05,in.radius/12.0),1.0,saturate(in.grainZoom));
            float2 dragged = (in.uv*in.radius)/period + 0.5;
            float2 stationary = in.page/period;
            float cr=cos(in.grainRotation), sr=sin(in.grainRotation);
            dragged=float2(cr*dragged.x-sr*dragged.y,sr*dragged.x+cr*dragged.y);
            guv=mix(dragged,stationary,saturate(in.grainMotion));
        } else if (int(in.flags)&16) {
            float2 period = float2(float(grain.get_width()),float(grain.get_height()))*max(0.01,in.scale);
            // Optional grain zoom follows stamp diameter relative to a 24-point reference.
            period *= mix(1.0, max(0.05, in.radius / 12.0), saturate(in.grainZoom));
            float2 stationary = in.page / period;
            float2 rolling = (in.uv*in.radius + float2(in.seed,0)) / period;
            guv = mix(stationary, rolling, saturate(in.grainMotion));
        }
        float cr=cos(in.grainRotation), sr=sin(in.grainRotation);
        if (!(int(in.flags)&32)) guv=float2(cr*guv.x-sr*guv.y,sr*guv.x+cr*guv.y);
        float4 gr=grain.sample(repeatS,guv);
        float g=dot(gr.rgb,float3(0.299,0.587,0.114));
        if (int(in.flags)&4) g=1-g;
        g=saturate((g-0.5)*in.grainContrast+0.5+in.grainOffset);
        float depth=saturate(in.texture);
        float texturedMask=(int(in.flags)&64) ? saturate(mask-(1.0-g)*depth) : mask*mix(1.0,g,depth);
        float coverage=saturate(texturedMask*in.alpha*color.a);
        // Compensate the actual masked coverage, not just the uniform ink alpha.
        if (in.exposure != 1.0) coverage=1.0-pow(1.0-coverage,in.exposure);
        return float4(color.rgb,coverage);
    }
    fragment float4 ink(Out in [[stage_in]], texture2d<float> shape [[texture(0)]], texture2d<float> grain [[texture(1)]], constant float4& color [[buffer(0)]]) { return inkValue(in,shape,grain,color); }
    fragment float4 lockedInk(Out in [[stage_in]], texture2d<float> shape [[texture(0)]], texture2d<float> grain [[texture(1)]], constant float4& color [[buffer(0)]]) { float4 v=inkValue(in,shape,grain,color); return float4(v.rgb*v.a,v.a); }
    fragment float4 wetInk(Out in [[stage_in]], texture2d<float> shape [[texture(0)]], texture2d<float> grain [[texture(1)]], texture2d<float> prior [[texture(2)]], constant float4& color [[buffer(0)]], constant float4& wet [[buffer(1)]], constant uint& wetFlags [[buffer(2)]], constant float2& footprint [[buffer(3)]]) {
        constexpr sampler nearest(coord::pixel, address::clamp_to_edge, filter::nearest);
        float4 dst=prior.sample(nearest,in.position.xy);
        constexpr sampler linearPickup(coord::pixel, address::clamp_to_edge, filter::linear);
        float4 pickup = (wetFlags & 1u) != 0 ? prior.sample(linearPickup,in.position.xy-wet.xy) : prior.sample(nearest,in.position.xy-wet.xy);
        if ((wetFlags & 4u) != 0) {
            float2 q=in.position.xy-wet.xy;
            pickup=pickup*0.5+0.125*(prior.sample(linearPickup,q+float2(footprint.x,0))+prior.sample(linearPickup,q-float2(footprint.x,0))+prior.sample(linearPickup,q+float2(0,footprint.y))+prior.sample(linearPickup,q-float2(0,footprint.y)));
        }
        float coverage=inkValue(in,shape,grain,color).a;
        // Premultiplied transport preserves transparent edges; pigment mixes only where paint exists.
        float4 dragged=mix(dst,pickup,saturate(coverage*wet.z));
        float4 result=dragged;
        if (wet.w > 0.0) {
            float3 sampled=pickup.a > 0.0001 ? pickup.rgb/pickup.a : color.rgb;
            float3 pigment=mix(color.rgb,sampled,saturate(wet.z*pickup.a));
            float a=saturate(coverage*wet.w);
            result=float4(pigment*a+dragged.rgb*(1.0-a),a+dragged.a*(1.0-a));
        }
        // Reproject the mixed straight pigment onto the original destination alpha.
        // A fully transparent destination stays transparent; a blank pickup cannot erase.
        if ((wetFlags & 2u) != 0) {
            if (dst.a <= 0.000001) return float4(0.0);
            if (result.a <= 0.000001) return dst;
            return float4((result.rgb/result.a)*dst.a,dst.a);
        }
        return result;
    }
    vertex float4 cover(uint i [[vertex_id]]) {
        const float2 p[3] = {float2(-1,-1),float2(3,-1),float2(-1,3)};
        return float4(p[i],0,1);
    }
    inline float3 decodeColor(float3 x) { float3 a=abs(x); return sign(x)*select(a/12.92,pow((a+0.055)/1.055,float3(2.4)),a>0.04045); }
    inline float3 encodeColor(float3 x) { float3 a=abs(x); return sign(x)*select(12.92*a,1.055*pow(a,float3(1.0/2.4))-0.055,a>0.0031308); }
    inline float3 toP3(float3 x) { return float3(dot(x,float3(0.8225929,0.1775340,0)),dot(x,float3(0.0331995,0.9667835,0)),dot(x,float3(0.0170853,0.0723957,0.9103015))); }
    fragment float4 presentWide(float4 position [[position]], texture2d<float,access::read> source [[texture(0)]]) {
        float4 c=source.read(uint2(position.xy)); if(c.a<=0.000001) return float4(0);
        return float4(saturate(encodeColor(toP3(decodeColor(c.rgb/c.a))))*c.a,c.a);
    }
    fragment float4 presentInk(float4 position [[position]], texture2d<float, access::read> source [[texture(0)]]) {
        return saturate(source.read(uint2(position.xy)));
    }
    fragment float4 applyMask(float4 position [[position]], texture2d<float, access::read> mask [[texture(0)]], constant float4& color [[buffer(0)]]) {
        float coverage = mask.read(uint2(position.xy)).a;
        return float4(color.rgb,saturate(coverage*color.a));
    }
    fragment float4 lockedMask(float4 position [[position]], texture2d<float, access::read> mask [[texture(0)]], constant float4& color [[buffer(0)]]) {
        float a=saturate(mask.read(uint2(position.xy)).a*color.a); return float4(color.rgb*a,a);
    }
    """
    init() {
        super.init(frame: .zero, device: Self.sharedDevice)
        framebufferOnly = false; colorPixelFormat = .bgra8Unorm; clearColor = MTLClearColorMake(0,0,0,0); isOpaque=false; backgroundColor=UIColor(red:0.96,green:0.94,blue:0.89,alpha:1)
        isPaused = true; enableSetNeedsDisplay = true; preferredFramesPerSecond = 120; isMultipleTouchEnabled = true
        delegate = self
        if let metalLayer=layer as? CAMetalLayer {metalLayer.colorspace=CGColorSpace(name:CGColorSpace.sRGB)}
        do {
            guard let gpu = device else { throw NSError(domain: "Metal unavailable", code: 1) }
            queue = Self.sharedQueue
            let lib = try gpu.makeLibrary(source: shader, options: nil)
            let p = MTLRenderPipelineDescriptor(); p.vertexFunction = lib.makeFunction(name: "stamp"); p.fragmentFunction = lib.makeFunction(name: "ink")
            let a = p.colorAttachments[0]!; a.pixelFormat = .rgba16Float; a.isBlendingEnabled = true; a.sourceRGBBlendFactor = .sourceAlpha; a.destinationRGBBlendFactor = .oneMinusSourceAlpha; a.sourceAlphaBlendFactor = .one; a.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            pipeline = try gpu.makeRenderPipelineState(descriptor: p)
            // Premultiplied source-atop: preserve destination alpha exactly.
            p.fragmentFunction = lib.makeFunction(name:"lockedInk")
            a.sourceRGBBlendFactor = .destinationAlpha; a.destinationRGBBlendFactor = .oneMinusSourceAlpha
            a.sourceAlphaBlendFactor = .zero; a.destinationAlphaBlendFactor = .one
            alphaLockPipeline = try gpu.makeRenderPipelineState(descriptor:p)
            p.fragmentFunction = lib.makeFunction(name:"ink")
            a.sourceRGBBlendFactor = .zero; a.destinationRGBBlendFactor = .oneMinusSourceAlpha; a.sourceAlphaBlendFactor = .zero; a.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            erasePipeline = try gpu.makeRenderPipelineState(descriptor: p)
            // Half-float temporary stroke masks avoid quantizing low-opacity deposits at each stamp.
            a.pixelFormat = .rgba16Float
            a.sourceRGBBlendFactor = .one; a.destinationRGBBlendFactor = .one
            a.sourceAlphaBlendFactor = .one; a.destinationAlphaBlendFactor = .one
            a.rgbBlendOperation = .max; a.alphaBlendOperation = .max
            uniformPipeline = try gpu.makeRenderPipelineState(descriptor: p)
            a.rgbBlendOperation = .add; a.alphaBlendOperation = .add
            a.sourceRGBBlendFactor = .sourceAlpha; a.destinationRGBBlendFactor = .oneMinusSourceAlpha
            a.sourceAlphaBlendFactor = .one; a.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            glazePipeline = try gpu.makeRenderPipelineState(descriptor: p)
            a.pixelFormat = .rgba16Float
            p.vertexFunction = lib.makeFunction(name: "cover"); p.fragmentFunction = lib.makeFunction(name: "applyMask")
            compositePipeline = try gpu.makeRenderPipelineState(descriptor: p)
            p.fragmentFunction = lib.makeFunction(name:"lockedMask")
            a.sourceRGBBlendFactor = .destinationAlpha; a.destinationRGBBlendFactor = .oneMinusSourceAlpha
            a.sourceAlphaBlendFactor = .zero; a.destinationAlphaBlendFactor = .one
            alphaLockCompositePipeline = try gpu.makeRenderPipelineState(descriptor:p)
            a.isBlendingEnabled = false
            p.vertexFunction = lib.makeFunction(name:"stamp"); p.fragmentFunction = lib.makeFunction(name:"wetInk")
            wetPipeline = try gpu.makeRenderPipelineState(descriptor:p)
            a.pixelFormat = colorPixelFormat
            p.vertexFunction = lib.makeFunction(name:"cover"); p.fragmentFunction = lib.makeFunction(name:"presentInk")
            displayPipeline = try gpu.makeRenderPipelineState(descriptor:p)
            a.pixelFormat = .rgba16Float; p.fragmentFunction = lib.makeFunction(name:"presentWide")
            floatDisplayPipeline = try? gpu.makeRenderPipelineState(descriptor:p)
        } catch {
            let label = UILabel(); label.text = "Metal setup failed: \(error.localizedDescription)"; label.numberOfLines = 0; label.textColor = .red; label.frame = CGRect(x: 12,y: 12,width: 300,height: 150); addSubview(label)
        }
    }
    required init(coder: NSCoder) { fatalError("init(coder:) unsupported") }
    func discardPreview() { invalidateSurface();textureCache.removeAll() }
    func clearInk() { recordedStrokes=[];recording=nil;predictedDabs.removeAll(); invalidateSurface(); dabs.removeAll(); distances.removeAll(); previous = nil; active = nil; setNeedsDisplay() }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { setNeedsDisplay() }
    private func encodeStamps(_ encoder: MTLRenderCommandEncoder, lower: Int, upper: Int, extentValue: SIMD2<Float>, maskPipeline: MTLRenderPipelineState? = nil) {
        guard let pipeline else { return }
        if lower < upper, let gpu = device, let shapeTexture, let grainTexture {
            let gpuDabs=dabs[lower..<upper].map(GPUDab.init)
            if let buffer=gpuDabs.withUnsafeBufferPointer({ gpu.makeBuffer(bytes:$0.baseAddress!,length:$0.count*MemoryLayout<GPUDab>.stride,options:.storageModeShared) }) {
                var extent=extentValue
                encoder.setRenderPipelineState(pipeline);encoder.setVertexBytes(&extent,length:MemoryLayout<SIMD2<Float>>.stride,index:1)
                var start=lower
                while start<upper {
                    let id=dabs[start].style;var end=start+1
                    let erase = dabs[start].erase == true
                    let locked = dabs[start].alphaLock == true
                    while end<upper && dabs[end].style==id && (dabs[end].erase == true)==erase && (dabs[end].alphaLock == true)==locked {end += 1}
                    encoder.setRenderPipelineState(maskPipeline ?? (erase ? (erasePipeline ?? pipeline) : (locked ? (alphaLockPipeline ?? pipeline) : pipeline)))
                    let pair=id.flatMap{textures($0)} ?? (shapeTexture,grainTexture)
                    var color=inkColor
                    if let id,let c=styles[id]?.color,c.count==4 {color=SIMD4<Float>(c[0],c[1],c[2],c[3])}
                    if maskPipeline != nil { color = SIMD4<Float>(1,1,1,1) }
                    encoder.setVertexBuffer(buffer,offset:(start-lower)*MemoryLayout<GPUDab>.stride,index:0)
                    encoder.setFragmentBytes(&color,length:MemoryLayout<SIMD4<Float>>.stride,index:0);encoder.setFragmentTexture(pair.0,index:0);encoder.setFragmentTexture(pair.1,index:1)
                    encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:6,instanceCount:end-start);start=end
                }
            }
        }
    }
    private func surface(width: Int, height: Int, readable: Bool = false) -> MTLTexture? {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: readable ? .bgra8Unorm : .rgba16Float, width: width, height: height, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]; d.storageMode = readable ? .shared : .private
        return device?.makeTexture(descriptor: d)
    }
    private func pass(_ command: MTLCommandBuffer, _ target: MTLTexture, clear: Bool, background: MTLClearColor) -> MTLRenderCommandEncoder? {
        let pass = MTLRenderPassDescriptor(); let a = pass.colorAttachments[0]!
        a.texture = target; a.loadAction = clear ? .clear : .load; a.storeAction = .store; a.clearColor = background
        return command.makeRenderCommandEncoder(descriptor: pass)
    }
    private func maskMode(_ i: Int) -> BrushAccumulation? {
        let d = dabs[i]
        guard d.erase != true, d.wetAmount == nil, d.strokeID != nil, let mode = d.strokeMode, mode.usesStrokeMask else { return nil }
        return mode
    }
    private func copy(_ command: MTLCommandBuffer, from: MTLTexture, to: MTLTexture, x: Int = 0, y: Int = 0, width: Int? = nil, height: Int? = nil) -> Bool {
        guard let blit = command.makeBlitCommandEncoder() else { return false }
        let origin=MTLOrigin(x:x,y:y,z:0)
        blit.copy(from:from,sourceSlice:0,sourceLevel:0,sourceOrigin:origin,sourceSize:MTLSize(width:width ?? from.width,height:height ?? from.height,depth:1),to:to,destinationSlice:0,destinationLevel:0,destinationOrigin:origin)
        blit.endEncoding(); return true
    }
    private func present(_ command: MTLCommandBuffer, source: MTLTexture, target: MTLTexture) -> Bool {
        guard let displayPipeline = (target.pixelFormat == .rgba16Float ? floatDisplayPipeline : displayPipeline), let e=pass(command,target,clear:true,background:MTLClearColorMake(0,0,0,0)) else {return false}
        e.setRenderPipelineState(displayPipeline);e.setFragmentTexture(source,index:0);e.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3);e.endEncoding();return true
    }
    private func renderWet(_ command: MTLCommandBuffer, target: MTLTexture, index: Int, extent: SIMD2<Float>) -> Bool {
        let d=dabs[index]
        guard let wetPipeline, let shapeTexture, let grainTexture, d.radius.isFinite, d.radius>0, d.center.x.isFinite, d.center.y.isFinite else {return false}
        if maskSurface?.width != target.width || maskSurface?.height != target.height {maskSurface=surface(width:target.width,height:target.height)}
        guard let scratch=maskSurface else {return false}
        let scale=SIMD2<Float>(Float(target.width)/extent.x,Float(target.height)/extent.y)
        let offset=(d.pickupOffset ?? .zero)*scale
        guard offset.x.isFinite, offset.y.isFinite else {return false}
        let center=d.center*scale, radius=SIMD2<Float>(repeating:d.radius*1.415)*scale
        let footprint = SIMD2<Float>(repeating: max(0,min(1,d.wetPickupRadius ?? 0))*d.radius)*scale
        let low=center-radius-footprint+SIMD2<Float>(min(0,-offset.x),min(0,-offset.y))-SIMD2<Float>(repeating:2)
        let high=center+radius+footprint+SIMD2<Float>(max(0,-offset.x),max(0,-offset.y))+SIMD2<Float>(repeating:2)
        let x=Int(max(0,min(Float(target.width),floor(low.x)))),y=Int(max(0,min(Float(target.height),floor(low.y))))
        let right=Int(max(0,min(Float(target.width),ceil(high.x)))),bottom=Int(max(0,min(Float(target.height),ceil(high.y))))
        if right<=x || bottom<=y {return true}
        guard copy(command,from:target,to:scratch,x:x,y:y,width:right-x,height:bottom-y),let encoder=pass(command,target,clear:false,background:MTLClearColorMake(0,0,0,0)) else {return false}
        let pair=d.style.flatMap{textures($0)} ?? (shapeTexture,grainTexture)
        var color=inkColor
        if let id=d.style,let c=styles[id]?.color,c.count==4 {color=SIMD4<Float>(c[0],c[1],c[2],c[3])}
        var dab=GPUDab(d), extentValue=extent, wet=SIMD4<Float>(offset.x,offset.y,d.wetAmount ?? 0,d.wetDeposit ?? 0)
        encoder.setRenderPipelineState(wetPipeline);encoder.setVertexBytes(&dab,length:MemoryLayout<GPUDab>.stride,index:0);encoder.setVertexBytes(&extentValue,length:MemoryLayout<SIMD2<Float>>.stride,index:1)
        var wetFlags: UInt32 = (d.smoothWetSampling == true ? 1 : 0) | (d.alphaLock == true ? 2 : 0) | (d.wetPickupRadius != nil ? 4 : 0)
        var pickupFootprint=footprint
        encoder.setFragmentBytes(&pickupFootprint,length:MemoryLayout<SIMD2<Float>>.stride,index:3)
        encoder.setFragmentBytes(&wetFlags,length:MemoryLayout<UInt32>.stride,index:2)
        encoder.setFragmentBytes(&color,length:MemoryLayout<SIMD4<Float>>.stride,index:0);encoder.setFragmentBytes(&wet,length:MemoryLayout<SIMD4<Float>>.stride,index:1);encoder.setFragmentTexture(pair.0,index:0);encoder.setFragmentTexture(pair.1,index:1);encoder.setFragmentTexture(scratch,index:2)
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:6,instanceCount:1);encoder.endEncoding();return true
    }
    private func render(_ command: MTLCommandBuffer, into target: MTLTexture, lower: Int, upper: Int, extent: SIMD2<Float>, clear: Bool, background: MTLClearColor) -> Bool {
        var first = clear
        var start = lower
        if start == upper, clear {
            guard let encoder = pass(command,target,clear:true,background:background) else { return false }
            encoder.endEncoding()
        }
        while start < upper {
            var end = start+1
            if dabs[start].wetAmount != nil && dabs[start].erase != true {
                if first {guard let e=pass(command,target,clear:true,background:background) else {return false};e.endEncoding()}
                guard renderWet(command,target:target,index:start,extent:extent) else {return false}
            } else if let mode = maskMode(start) {
                let dab = dabs[start]
                while end < upper && dabs[end].strokeID == dab.strokeID && maskMode(end) == mode { end += 1 }
                guard let maskPipeline = mode.keepsStrongest ? uniformPipeline : glazePipeline, let compositePipeline else { return false }
                if maskSurface?.width != target.width || maskSurface?.height != target.height {
                    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba16Float,width:target.width,height:target.height,mipmapped:false)
                    d.usage = [.renderTarget,.shaderRead]; d.storageMode = .private
                    maskSurface = device?.makeTexture(descriptor:d)
                }
                guard let mask = maskSurface, let encoder = pass(command,mask,clear:true,background:MTLClearColorMake(0,0,0,0)) else { return false }
                encodeStamps(encoder,lower:start,upper:end,extentValue:extent,maskPipeline:maskPipeline); encoder.endEncoding()
                guard let composite = pass(command,target,clear:first,background:background) else { return false }
                var color = inkColor
                if let id = dab.style, let c = styles[id]?.color, c.count == 4 { color = SIMD4<Float>(c[0],c[1],c[2],c[3]) }
                color.w *= dab.strokeOpacity ?? 1
                composite.setRenderPipelineState(dab.alphaLock == true ? (alphaLockCompositePipeline ?? compositePipeline) : compositePipeline); composite.setFragmentTexture(mask,index:0)
                composite.setFragmentBytes(&color,length:MemoryLayout<SIMD4<Float>>.stride,index:0)
                composite.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3); composite.endEncoding()
            } else {
                while end < upper && maskMode(end) == nil && dabs[end].wetAmount == nil { end += 1 }
                guard let encoder = pass(command,target,clear:first,background:background) else { return false }
                encodeStamps(encoder,lower:start,upper:end,extentValue:extent); encoder.endEncoding()
            }
            first = false; start = end
        }
        return true
    }
    func draw(in view: MTKView) {
        let interval = RenderingDiagnostics.signposter.beginInterval("Advanced brush frame")
        defer { RenderingDiagnostics.signposter.endInterval("Advanced brush frame", interval) }
        if frameInFlight {needsAnotherFrame=true;return}
        guard let queue, pipeline != nil, let drawable = currentDrawable, let command = queue.makeCommandBuffer() else { return }
        let w = drawable.texture.width, h = drawable.texture.height
        let extent = SIMD2<Float>(max(1,Float(bounds.width)),max(1,Float(bounds.height)))
        if cachedSurface?.width != w || cachedSurface?.height != h || cachedExtent != extent { invalidateSurface(); cachedExtent = extent }
        let actualCount=dabs.count
        if active != nil { dabs.append(contentsOf:predictedDabs) }
        defer { if dabs.count > actualCount { dabs.removeLast(dabs.count-actualCount) } }
        let stable = active == nil ? actualCount : strokeStart
        if cachedCount > stable { invalidateSurface() }
        let fresh = cachedSurface == nil
        if fresh { cachedSurface = surface(width:w,height:h) }
        guard let cache = cachedSurface else { return }
        if fresh || stable > cachedCount {
            guard render(command, into:cache, lower:cachedCount, upper:stable, extent:extent, clear:fresh, background:clearColor) else { invalidateSurface(); return }
            cachedCount = stable
        }
        var output=cache
        if stable < dabs.count {
            if workingSurface == nil {workingSurface=surface(width:w,height:h);liveWetStart = -1}
            guard let work=workingSurface else {invalidateSurface();return}
            let wetStroke=dabs[stable].wetAmount != nil
            // For ordinary stamp accumulation, keep confirmed active paint in
            // work. Predictions are composited onto a disposable copy only.
            // Whole-stroke masks still require replay; final taper also replays
            // from the completed-stroke cache to preserve the exact result.
            let dryID = !wetStroke && maskMode(stable) == nil && active != nil ? dabs[stable].strokeID : nil
            if let dryID {
                let continuing=liveDryID==dryID && liveDryCount>=stable && liveDryCount<=actualCount
                if !continuing && !copy(command,from:cache,to:work) {invalidateSurface();return}
                let lower=continuing ? liveDryCount : stable
                if lower<actualCount {
                    guard render(command,into:work,lower:lower,upper:actualCount,extent:extent,clear:false,background:clearColor) else {invalidateSurface();return}
                }
                // The first stamp may be corrected once direction is known.
                liveDryID=travel>0 ? dryID : nil;liveDryCount=actualCount;liveWetStart = -1
                output=work
                if actualCount<dabs.count {
                    if predictionSurface == nil {predictionSurface=surface(width:w,height:h)}
                    if let scratch=predictionSurface {
                        guard copy(command,from:work,to:scratch),render(command,into:scratch,lower:actualCount,upper:dabs.count,extent:extent,clear:false,background:clearColor) else {invalidateSurface();return}
                        output=scratch
                    }
                }
            } else {
                liveDryID=nil;liveDryCount=0;predictionSurface=nil
                let continuing=wetStroke && liveWetStart==stable && liveWetCount>=stable && liveWetCount<=dabs.count
                if !continuing && !copy(command,from:cache,to:work) {invalidateSurface();return}
                let lower=continuing ? liveWetCount : stable
                guard render(command,into:work,lower:lower,upper:dabs.count,extent:extent,clear:false,background:clearColor) else {invalidateSurface();return}
                liveWetStart=wetStroke ? stable : -1;liveWetCount=dabs.count
                output=work
            }
        } else {workingSurface=nil;predictionSurface=nil;liveDryID=nil;liveDryCount=0;maskSurface=nil;liveWetStart = -1}
        guard present(command,source:output,target:drawable.texture) else {invalidateSurface();return}
        frameInFlight=true; needsAnotherFrame=false; submittedCount=actualCount
        command.addCompletedHandler { [weak self] buffer in
            let failed=buffer.status != .completed
            DispatchQueue.main.async { [weak self] in
                guard let self else {return};self.frameInFlight=false
                if failed {self.invalidateSurface();return}
                // An input event may have arrived during this frame.
                if self.needsAnotherFrame || self.submittedCount != self.dabs.count || (self.active == nil && self.cachedCount != self.dabs.count) || self.cachedSurface == nil {self.setNeedsDisplay()}
            }
        }
        command.present(drawable);command.commit();surfaceReady?(output)
    }
    func renderedImage(size: CGSize, pixels: PagePixels) -> UIImage? {
        if styles.values.contains(where: { $0.color.prefix(3).contains(where: {$0 < 0 || $0 > 1}) }) {
            return highPrecisionImage(size:size,pixels:pixels).map { UIImage(cgImage:$0) }
        }
        guard let queue, pipeline != nil, erasePipeline != nil, size.width > 0, size.height > 0, RasterLimits.allows(pixels) else { return nil }
        let w = pixels.width, h = pixels.height
        defer { maskSurface = nil }
        guard let artwork = surface(width:w,height:h), let target = surface(width:w,height:h,readable:true), let command = queue.makeCommandBuffer(), render(command,into:artwork,lower:0,upper:dabs.count,extent:SIMD2<Float>(Float(size.width),Float(size.height)),clear:true,background:MTLClearColorMake(0,0,0,0)), present(command,source:artwork,target:target) else { return nil }
        command.commit(); command.waitUntilCompleted(); guard command.status == .completed else { return nil }
        var bytes = Data(count:w*h*4); bytes.withUnsafeMutableBytes { if let ptr = $0.baseAddress { target.getBytes(ptr,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0) } }
        guard let provider = CGDataProvider(data:bytes as CFData), let cg = CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedFirst.rawValue).union(.byteOrder32Little),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else { return nil }
        return UIImage(cgImage:cg)
    }
    // Direct shared half-float render/readback, avoiding the 8-bit display conversion.
    // Metal values use the historical encoded sRGB working values, premultiplied.
    func highPrecisionImage(size: CGSize, pixels: PagePixels) -> CGImage? {
        guard let queue, let device, pipeline != nil, RasterLimits.allows(pixels),
              size.width > 0, size.height > 0 else { return nil }
        let w=pixels.width,h=pixels.height
        defer { maskSurface=nil; workingSurface=nil }
        let descriptor=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba16Float,width:w,height:h,mipmapped:false)
        descriptor.storageMode = .shared; descriptor.usage = [.shaderRead,.renderTarget]
        guard let readback=device.makeTexture(descriptor:descriptor),
              let command=queue.makeCommandBuffer(),render(command,into:readback,lower:0,upper:dabs.count,extent:SIMD2<Float>(Float(size.width),Float(size.height)),clear:true,background:MTLClearColorMake(0,0,0,0)) else {return nil}
        command.commit();command.waitUntilCompleted();guard command.status == .completed else{return nil}
        var bytes=Data(count:w*h*8)
        bytes.withUnsafeMutableBytes { raw in if let ptr=raw.baseAddress {readback.getBytes(ptr,bytesPerRow:w*8,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)} }
        let info=CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue).union(.floatComponents).union(.byteOrder16Little)
        guard let space=CGColorSpace(name:CGColorSpace.extendedSRGB),let provider=CGDataProvider(data:bytes as CFData) else{return nil}
        return CGImage(width:w,height:h,bitsPerComponent:16,bitsPerPixel:64,bytesPerRow:w*8,space:space,bitmapInfo:info,provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent)
    }
    private func stamp(_ p: SIMD2<Float>, _ force: Float) {
        if erasing {
            distances.append(travel)
            if shapedEraser,let style=currentStyle {
                let f = tipSizeResponse(force, tilt: tiltAmount)
                let a=BrushSensors.pressure(force,gamma:Float(advanced.pressureGamma),curve:advanced.pressureOpacityCurve,response:opacityResponse,enabled:pressureOpacity)
                let flags=(invert ? 1 : 0)+(moving ? 2 : 0)+(grainInvert ? 4 : 0)+(advanced.subtractGrain == true ? 64 : 0)
                let orientation=(advanced.shapeAzimuth == true ? azimuth : direction*Float(advanced.shapeRotation ?? 0))+Float(advanced.fixedTipAngle ?? 0)
                dabs.append(AdvancedDab(style:style,erase:true,shapedErase:true,strokeID:strokeID,center:p,radius:max(0.1,brushSize*0.5*f),alpha:BrushQuality.unit(opacity*a),texture: grainStrength(force),seed:travel,angle:angle+orientation,scale:grainScale,flags:Float(flags)))
            } else {dabs.append(AdvancedDab(erase:true,strokeID:strokeID,center:p,radius:max(0.5,brushSize*0.5),alpha:BrushQuality.unit(opacity),texture:0,seed:0,angle:0,scale:1,flags:8))}
            return
        }
        let f = tipSizeResponse(force, tilt: tiltAmount)
        let inkPressure = BrushSensors.pressure(force,gamma:Float(advanced.pressureGamma),curve:advanced.pressureOpacityCurve,response:opacityResponse,enabled:pressureOpacity)
        let taper = advanced.startTaper > 0 ? max(0.05,min(1,travel/Float(advanced.startTaper))) : 1
        let jitter = 1 - Float(advanced.sizeJitter ?? 0) * randomUnit()
        let velocityScale = advanced.signedSpeedSize.map { BrushQuality.speedScale(velocity,response:Float($0)) } ?? (1 - min(0.85,velocity/1200 * Float(advanced.speed)))
        let radius = max(0.1, jitter * brushSize * Float(advanced.sizeCalibration ?? 1) * 0.5 * f * BrushFinishing.strength(taper,Float(advanced.taperSizeStrength ?? 1)) * (1 + tiltAmount * Float(advanced.tilt)) * velocityScale)
        let scatter = Float(advanced.scatter)
        let offset = SIMD2<Float>((2*randomUnit()-1),(2*randomUnit()-1)) * radius * scatter * 0.5
        distances.append(travel)
        let motion=advanced.grainMovement.map { Float($0) } ?? (advanced.grainZoom != nil ? (moving ? Float(1) : Float(0)) : nil)
        let opacityJitter=1-Float(advanced.opacityJitter ?? 0)*randomUnit()
        // A fixed nib angle turns the tip as well, as on a parallel pen.
        let orientation = (advanced.shapeAzimuth == true ? azimuth : direction*Float(advanced.shapeRotation ?? 0)) + Float(advanced.fixedTipAngle ?? 0)
        let randomRotation: Float = advanced.shapeRandomise == true ? (advanced.documentedGrain == true ? initialRandomRotation : ((2*randomUnit()-1) * Float.pi)) : 0
        let flags = (invert ? 1 : 0) + (moving ? 2 : 0) + (grainInvert ? 4 : 0)
            + (motion == nil ? 0 : 16) + (advanced.documentedGrain == true ? 32 : 0)
            + (advanced.subtractGrain == true ? 64 : 0)
        let mode = advanced.accumulation ?? .legacy
        let wetBase = smudging ? BrushQuality.unit(opacity) : Float(advanced.wetMix ?? 0)
        let wet = BrushFinishing.wetPressure(wetBase,pressure:force,response:Float(advanced.wetPressureResponse ?? 0))
        let usesMask = mode.usesStrokeMask && wetBase <= 0
        let flow = BrushFlow.value(Float(advanced.flow),pressure:force,curve:advanced.pressureFlowCurve)
        let tiltFlow = tiltResponse(advanced.tiltFlowCurve, tilt: tiltAmount)
        let tiltOpacity = tiltResponse(advanced.tiltOpacityCurve, tilt: tiltAmount)
        // Intense rendering lays the paint opacity whatever the flow (KAN-84).
        let paintFlow = mode == .intense ? 1 : flow * tiltFlow
        let pressureOpacity = opacityJitter * inkPressure * tiltOpacity
        let taperOpacity = BrushFinishing.strength(taper, Float(advanced.taperOpacityStrength ?? 0))
        let baseAlpha = (usesMask ? 1 : opacity) * paintFlow * pressureOpacity * taperOpacity
        let adjustedAlpha = BrushQuality.opacity(baseAlpha, tilt:tiltAmount, tiltResponse:Float(advanced.tiltOpacity ?? 0), speed:velocity, speedResponse:Float(advanced.speedOpacity ?? 0))
        let exposure = BrushQuality.exposure(interval:stampInterval(force),diameter:radius*2,mode:wet > 0 ? .spacingCompensated : mode)
        let prior = lastWetCenter ?? p; lastWetCenter=p
        let pickupDelta = WetPaint.transport(p-prior,radius:radius)
        if smudging && (wet <= 0 || simd_length(pickupDelta)<0.001) { distances.removeLast();return }
        let contrast = advanced.lightTouchContrast.flatMap { amount -> Float? in
            guard amount > 0, textured else { return nil }
            return BrushCompatibility.grainContrast(base: Float(advanced.grainContrast ?? 1),
                                                     pressure: force, lightTouch: Float(amount))
        } ?? advanced.grainContrast.map(Float.init)
        dabs.append(AdvancedDab(style: currentStyle, alphaLock: strokeAlphaLock ? true : nil, strokeID: strokeID, wetAmount: wetBase > 0 ? wet : nil, wetDeposit: wetBase > 0 ? (smudging ? 0 : Float(advanced.wetDeposit ?? 0.65)) : nil, pickupOffset: wetBase > 0 ? pickupDelta : nil, smoothWetSampling: wetBase > 0 ? true : nil, wetPickupRadius: wetBase > 0 ? Float(advanced.wetPickupRadius ?? 0.15) : nil, strokeMode: usesMask ? mode : nil, strokeOpacity: usesMask ? opacity : nil, grainMotion:motion, grainZoom:advanced.grainZoom.map { Float($0) }, grainRotation:advanced.grainRotation.map { advanced.documentedGrain == true ? BrushCompatibility.directionalRotation(direction:direction,response:Float($0)) : Float($0) * .pi * 2 }, grainContrast:contrast, exposure:exposure, grainOffset:advanced.grainOffset.map(Float.init), center: p + offset, radius: radius, alpha: adjustedAlpha, texture: grainStrength(force), seed: motion == nil ? 0 : travel, angle: angle + orientation + randomRotation + (2*randomUnit()-1) * Float(advanced.shapeScatter ?? advanced.scatter) * .pi, scale: grainScale, flags: Float(flags)))
    }
    private var fineSpacing: Bool { advanced.adaptiveInput != false && advanced.fineStrokeSpacing != false && !erasing && !smudging && (advanced.wetMix ?? 0) <= 0 }
    private var samplingFloor: Float { fineSpacing ? FineStroke.minimumInterval : 0.25 }
    private func grainStrength(_ force: Float) -> Float {
        guard textured else { return 0 }
        return BrushFlow.value(grainDepth, pressure: force, curve: advanced.pressureGrainCurve)
    }
    private func tiltResponse(_ curve: [BrushPressurePoint]?, tilt: Float) -> Float {
        curve.map { BrushPressure.evaluate(1 - tilt, $0) } ?? 1
    }
    private func tipSizeResponse(_ pressure: Float, tilt: Float) -> Float {
        let force = BrushSensors.pressure(pressure, gamma: Float(advanced.pressureGamma),
                                         curve: advanced.pressureSizeCurve, response: sizeResponse,
                                         enabled: pressureEnabled)
        return force * tiltResponse(advanced.tiltSizeCurve, tilt: tilt)
    }
    private func stampInterval(_ force: Float, at position: Float? = nil, tilt sensorTilt: Float? = nil, speed sensorSpeed: Float? = nil) -> Float {
        if erasing { return max(0.25,brushSize*0.12) }
        let response = tipSizeResponse(force, tilt: sensorTilt ?? tiltAmount)
        let diameter=brushSize*Float(advanced.sizeCalibration ?? 1)*response
        if smudging || (advanced.wetMix ?? 0)>0 {return max(2,diameter*max(0.18,spacing))}
        if fineSpacing {
            let speed = sensorSpeed ?? velocity
            let speedScale = advanced.signedSpeedSize.map { BrushQuality.speedScale(speed,response:Float($0)) } ?? (1 - min(0.85,speed/1200 * Float(advanced.speed)))
            let actual = FineStroke.diameter(size:brushSize,calibration:Float(advanced.sizeCalibration ?? 1),pressure:response,travel:position ?? travel,startTaper:Float(advanced.startTaper),tilt:sensorTilt ?? tiltAmount,tiltResponse:Float(advanced.tilt),speedScale:speedScale,taperStrength:Float(advanced.taperSizeStrength ?? 1))
            return FineStroke.interval(diameter:actual,spacing:spacing)
        }
        return max(0.25,diameter*spacing)
    }
    private func sample(_ touch: UITouch, final: Bool = false, confirmed:Bool=true) {
        let oldAngle = angle, oldAzimuth = azimuth, oldTilt = tiltAmount, oldVelocity = velocity
        var rawRoll:Float=0
        if #available(iOS 17.5, *) {rawRoll=Float(touch.rollAngle)}
        let newAngle:Float=rollEnabled ? rawRoll:0
        let newAzimuth = Float(touch.azimuthAngle(in:self))
        let newTilt = max(0, 1 - Float(touch.altitudeAngle / (.pi / 2)))
        let loc = touch.preciseLocation(in: self); let raw = SIMD2<Float>(Float(loc.x),Float(loc.y))
        let elapsed = lastTime.map { touch.timestamp-$0 } ?? 1.0/120
        // Coalesced touches can repeat timestamps; do not calculate speed from
        // a filtered position or process repeated nonterminal samples twice.
        if lastTime != nil && elapsed <= 0 && !final { return }
        let rawVelocity = lastRawPosition.map { elapsed > 0 ? BrushInput.speed(from:$0,to:raw,elapsed:elapsed) : velocity } ?? 0
        let adaptive = advanced.adaptiveInput != false
        let newVelocity = adaptive && previous != nil ? BrushSensors.filtered(previous:velocity,sample:rawVelocity,elapsed:elapsed,milliseconds:advanced.velocitySmoothingMS ?? 18) : rawVelocity
        if elapsed > 0 || lastTime == nil { lastTime = touch.timestamp; lastRawPosition = raw }
        let rawForce = min(1,max(0,Float(touch.force / max(touch.maximumPossibleForce,0.001))))
        if confirmed{recording?.append(RecordedBrushSample(x:Double(raw.x),y:Double(raw.y),pressure:Double(rawForce),altitude:Double(touch.altitudeAngle),azimuth:Double(newAzimuth),roll:Double(rawRoll),time:touch.timestamp))}
        let reportedForce = BrushSensors.globalPressure(rawForce,gamma:strokePressureGamma)
        let force: Float
        if adaptive && previous != nil {
            force = final ? BrushSensors.terminalPressure(reported:reportedForce,previous:previousForce) : BrushSensors.filtered(previous:previousForce,sample:reportedForce,elapsed:elapsed,milliseconds:advanced.pressureSmoothingMS ?? 6)
        } else { force = reportedForce }
        defer { angle=newAngle; azimuth=newAzimuth; tiltAmount=newTilt; velocity=newVelocity; previousForce=force }
        guard let old = previous else {
            angle=newAngle;azimuth=newAzimuth;tiltAmount=newTilt;velocity=newVelocity
            stamp(raw,force); previous=raw; return
        }
        let retain = BrushInput.retention(smoothing,elapsed:elapsed)
        let filtered = final ? raw : old * retain + raw * (1-retain)
        let p = strokeLimitLag && !final ? BrushInput.limitScreenLag(filtered,raw:raw,diameter:brushSize,screenScale:inputScreenScale) : filtered
        let delta = p-old; let distance = simd_length(delta)
        guard distance >= 0.01 else { return }; direction = atan2(delta.y,delta.x)
        // Correct the provisional heading of a directional starting dab once a
        // real motion vector is available. The initial sample has no direction.
        if fineSpacing && travel == 0 && dabs.count == strokeStart + 1 && advanced.shapeAzimuth != true {
            dabs[strokeStart].angle += direction * Float(advanced.shapeRotation ?? 0)
            if advanced.documentedGrain == true, let rotation=advanced.grainRotation {
                dabs[strokeStart].grainRotation = BrushCompatibility.directionalRotation(direction:direction,response:Float(rotation))
            }
        }
        let spacing = stampInterval((previousForce+force)*0.5)
        let startTravel = travel
        let offsets = adaptive
            ? sampling.adaptiveOffsets(distance:distance,startInterval:stampInterval(previousForce,at:startTravel,tilt:oldTilt,speed:oldVelocity),endInterval:stampInterval(force,at:startTravel+distance,tilt:newTilt,speed:newVelocity),minimum:samplingFloor)
            : sampling.offsets(distance:distance,interval:spacing)
        for next in offsets {
            let t = next/distance
            travel = startTravel+next
            angle=BrushInput.angle(oldAngle,newAngle,t); azimuth=BrushInput.angle(oldAzimuth,newAzimuth,t)
            tiltAmount=BrushInput.mix(oldTilt,newTilt,t); velocity=BrushInput.mix(oldVelocity,newVelocity,t)
            stamp(old+delta*t,BrushInput.mix(previousForce,force,t))
        }
        travel = startTravel+distance
        previous = p
        // Close a substantial terminal gap for dry brushes, without duplicating
        // a stamp at a repeated lift-off location or altering wet transport.
        if adaptive && final && !erasing && !smudging && (advanced.wetMix ?? 0) <= 0 && sampling.phase > 0.55 {
            angle=newAngle;azimuth=newAzimuth;tiltAmount=newTilt;velocity=newVelocity
            stamp(p,force)
        }
    }
    // UIKit predictions are speculative. Keep them out of persistent dabs, distance
    // history, sampling phase and the completed-stroke cache. Only use on dry paint.
    private func predict(_ touches:[UITouch]) {
        guard predictedPreviewEnabled, !erasing, !smudging, (advanced.wetMix ?? 0)<=0, travel>0, let lastTime else{return}
        let count=dabs.count, distanceCount=distances.count
        let oldPrevious=previous, oldForce=previousForce, oldTravel=travel, oldSampling=sampling
        let oldTime=self.lastTime, oldRaw=lastRawPosition, oldVelocity=velocity, oldTilt=tiltAmount, oldAngle=angle, oldAzimuth=azimuth, oldDirection=direction, oldWet=lastWetCenter, oldRandom=calibrationRandom
        for t in touches.prefix(4) where t.timestamp>lastTime && t.timestamp-lastTime<=0.035 {sample(t,confirmed:false)}
        predictedDabs=Array(dabs.dropFirst(count))
        dabs.removeLast(dabs.count-count);distances.removeLast(distances.count-distanceCount)
        previous=oldPrevious;previousForce=oldForce;travel=oldTravel;sampling=oldSampling;self.lastTime=oldTime;lastRawPosition=oldRaw;velocity=oldVelocity;tiltAmount=oldTilt;angle=oldAngle;azimuth=oldAzimuth;direction=oldDirection;lastWetCenter=oldWet;calibrationRandom=oldRandom
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard active == nil, !(alphaLocked && erasing), let t = touches.first(where: {$0.type == .pencil}) else { return }; predictedDabs.removeAll(); strokePressureGamma=Float(UserDefaults.standard.object(forKey:"grimoire.pressureGamma") as? Double ?? 1);strokeLimitLag=UserDefaults.standard.object(forKey:"grimoire.responsiveStrokeTracking") as? Bool ?? true;strokeAlphaLock=alphaLocked; active = t; currentStyle=nil; strokeID = UUID();strokeSeed=UInt64.random(in:UInt64.min...UInt64.max);calibrationRandom=BrushCalibrationRandom(seed:strokeSeed);lastWetCenter=nil; initialRandomRotation=(2*randomUnit()-1) * .pi; direction=0
        if let brush=currentBrush, !erasing || shapedEraser { let color=erasing ? [Float(1),1,1,1] : [inkColor.x,inkColor.y,inkColor.z,inkColor.w]; if let match=styles.first(where:{$0.value.color==color && $0.value.brush==brush}) {currentStyle=match.key} else {let id=UUID();styles[id]=GrimoireStrokeStyle(brush:brush,color:color);currentStyle=id} }; previous = nil; strokeStart = dabs.count; travel = 0; sampling.reset(); lastTime = nil; lastRawPosition = nil; velocity = 0; recording=RecordedBrushStroke(id:strokeID,styleID:currentStyle,seed:strokeSeed,size:Double(brushSize),opacity:Double(opacity),pressureGamma:Double(strokePressureGamma),inputScale:Double(inputScreenScale),responsive:strokeLimitLag,erasing:erasing,smudging:smudging,alphaLocked:strokeAlphaLock);sample(t); setNeedsDisplay()
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = active, touches.contains(t) else { return }; predictedDabs.removeAll(); for s in event?.coalescedTouches(for: t) ?? [t] { sample(s) }
        if let predicted=event?.predictedTouches(for:t) { predict(predicted) }; setNeedsDisplay()
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = active, touches.contains(t) else { return }; predictedDabs.removeAll(); sample(t, final: true)
        if !erasing, !smudging, advanced.endTaper > 0, strokeStart < dabs.count {
            for i in strokeStart..<dabs.count {
                let t=max(0.05,min(1,(travel-distances[i])/Float(advanced.endTaper)))
                let factor=advanced.smoothEndTaper == true ? BrushFinishing.taper(t) : t
                dabs[i].radius *= BrushFinishing.strength(factor,Float(advanced.taperSizeStrength ?? 1))
                dabs[i].alpha *= BrushFinishing.strength(factor,Float(advanced.taperOpacityStrength ?? 0))
            }
        }
        if let r=recording,!r.samples.isEmpty,strokeStart<dabs.count{recordedStrokes.append(r)};recording=nil;active = nil; previous = nil; calibrationRandom=nil; setNeedsDisplay(); changed?()
    }
    /// Finishes the stroke where it is, and keeps it, while the Pencil is still down.
    func endEarly() { if let active { touchesCancelled([active], with: nil) } }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { guard let t=active,touches.contains(t) else{return}; predictedDabs.removeAll(); if let r=recording,!r.samples.isEmpty,strokeStart<dabs.count{recordedStrokes.append(r)};recording=nil;active = nil; previous = nil; calibrationRandom=nil; setNeedsDisplay(); changed?() }
}
