import UIKit
import MetalKit
import simd
struct Dab: Codable {
    var center: SIMD2<Float>
    var radius: Float
    var alpha: Float
    var texture: Float
    var seed: Float
}
final class PaintView: MTKView, MTKViewDelegate {
    var erasing = false
    var brushSize: Float = 24; var opacity: Float = 0.8; var smoothing: Float = 0.25
    var textured = true; var pressureEnabled = true; var resetID = 0
    private var queue: MTLCommandQueue?
    private var pipeline: MTLRenderPipelineState?
    var dabs: [Dab] = []
    var changed: (() -> Void)?
    func restore(_ value: [Dab]) { dabs = value; previous = nil; active = nil; setNeedsDisplay() }
    private var previous: SIMD2<Float>?
    private var previousForce: Float = 1
    private var active: UITouch?
    private let shader = """
    #include <metal_stdlib>
    using namespace metal;
    struct Dab { float2 center; float radius; float alpha; float texture; float seed; };
    struct Out { float4 position [[position]]; float2 uv; float alpha; float texture; float seed; };
    vertex Out stamp(uint v [[vertex_id]], uint i [[instance_id]], constant Dab* d [[buffer(0)]], constant float2& extent [[buffer(1)]]) {
        const float2 corners[6] = {float2(-1,-1),float2(1,-1),float2(-1,1),float2(-1,1),float2(1,-1),float2(1,1)};
        Dab b=d[i]; float2 uv=corners[v]; float2 p=(b.center+uv*b.radius)/extent;
        Out o; o.position=float4(p.x*2-1,1-p.y*2,0,1); o.uv=uv; o.alpha=b.alpha; o.texture=b.texture; o.seed=b.seed; return o;
    }
    fragment float4 ink(Out in [[stage_in]]) {
        float r=length(in.uv); float a=1-smoothstep(0.72,1.0,r);
        float grain=fract(sin(dot(floor(in.position.xy),float2(12.9898,78.233)))*43758.5453);
        a*=mix(1.0,0.18+0.82*grain,in.texture)*in.alpha;
        return float4(0.12,0.09,0.18,a);
    }
    """
    init() {
        super.init(frame: .zero, device: MTLCreateSystemDefaultDevice())
        colorPixelFormat = .bgra8Unorm; clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        isPaused = true; enableSetNeedsDisplay = true; isMultipleTouchEnabled = true
        isOpaque = false; backgroundColor = .clear; layer.isOpaque = false; delegate = self
        do {
            guard let gpu = device else { throw NSError(domain: "Metal unavailable", code: 1) }
            queue = gpu.makeCommandQueue()
            let lib = try gpu.makeLibrary(source: shader, options: nil)
            let p = MTLRenderPipelineDescriptor(); p.vertexFunction = lib.makeFunction(name: "stamp"); p.fragmentFunction = lib.makeFunction(name: "ink")
            let a = p.colorAttachments[0]!; a.pixelFormat = colorPixelFormat; a.isBlendingEnabled = true; a.sourceRGBBlendFactor = .sourceAlpha; a.destinationRGBBlendFactor = .oneMinusSourceAlpha; a.sourceAlphaBlendFactor = .one; a.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            pipeline = try gpu.makeRenderPipelineState(descriptor: p)
        } catch {
            let label = UILabel(); label.text = "Metal setup failed: \(error.localizedDescription)"; label.numberOfLines = 0; label.textColor = .red; label.frame = CGRect(x: 12,y: 12,width: 300,height: 150); addSubview(label)
        }
    }
    required init(coder: NSCoder) { fatalError("init(coder:) unsupported") }
    func clearInk() { dabs.removeAll(); previous = nil; active = nil; setNeedsDisplay() }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { setNeedsDisplay() }
    func draw(in view: MTKView) {
        guard pipeline != nil, let queue = queue, let pass = currentRenderPassDescriptor, let drawable = currentDrawable, let command = queue.makeCommandBuffer(), let encoder = command.makeRenderCommandEncoder(descriptor: pass) else { return }
        encodeStamps(encoder, size:bounds.size)
        encoder.endEncoding(); command.present(drawable); command.commit()
    }
    private func encodeStamps(_ encoder: MTLRenderCommandEncoder, size: CGSize) {
        guard let pipeline, !dabs.isEmpty, let gpu=device else {return}
        let buffer=dabs.withUnsafeBufferPointer { ptr in gpu.makeBuffer(bytes:ptr.baseAddress!,length:ptr.count*MemoryLayout<Dab>.stride,options:.storageModeShared) }
        guard let buffer else {return}
        var extent=SIMD2<Float>(max(1,Float(size.width)),max(1,Float(size.height)))
        encoder.setRenderPipelineState(pipeline);encoder.setVertexBuffer(buffer,offset:0,index:0);encoder.setVertexBytes(&extent,length:MemoryLayout<SIMD2<Float>>.stride,index:1)
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:6,instanceCount:dabs.count)
    }
    func renderedImage(size:CGSize,pixels:PagePixels)->UIImage? {
        guard let device,let queue,pipeline != nil,pixels.width > 0,pixels.height > 0,pixels.width <= 8192,pixels.height <= 8192,pixels.count <= 16_000_000 else {return nil}
        let w=pixels.width,h=pixels.height
        let descriptor=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:w,height:h,mipmapped:false)
        descriptor.storageMode = .shared;descriptor.usage = .renderTarget
        guard let texture=device.makeTexture(descriptor:descriptor),let command=queue.makeCommandBuffer() else {return nil}
        let pass=MTLRenderPassDescriptor();let attachment=pass.colorAttachments[0]!
        attachment.texture=texture;attachment.loadAction = .clear;attachment.storeAction = .store;attachment.clearColor=MTLClearColorMake(0,0,0,0)
        guard let encoder=command.makeRenderCommandEncoder(descriptor:pass) else {return nil}
        encodeStamps(encoder,size:size);encoder.endEncoding();command.commit();command.waitUntilCompleted()
        guard command.status == .completed else {return nil}
        var bytes=Data(count:w*h*4);bytes.withUnsafeMutableBytes{if let ptr=$0.baseAddress{texture.getBytes(ptr,bytesPerRow:w*4,from:MTLRegionMake2D(0,0,w,h),mipmapLevel:0)}}
        guard let provider=CGDataProvider(data:bytes as CFData),let cg=CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedFirst.rawValue).union(.byteOrder32Little),provider:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else{return nil}
        return UIImage(cgImage:cg)
    }
    private func stamp(_ p: SIMD2<Float>, _ force: Float) {
        if erasing { dabs.removeAll { simd_length($0.center-p) <= brushSize*0.5 }; return }
        let f = pressureEnabled ? max(0.12,force) : 1
        dabs.append(Dab(center: p, radius: brushSize * 0.5 * f, alpha: opacity * (textured ? 0.35 : 0.65), texture: textured ? 1 : 0, seed: 0))
    }
    private func sample(_ touch: UITouch, final: Bool = false) {
        let loc = touch.preciseLocation(in: self); let raw = SIMD2<Float>(Float(loc.x),Float(loc.y))
        let force = min(1,max(0,Float(touch.force / max(touch.maximumPossibleForce,0.001))))
        guard let old = previous else { stamp(raw,force); previous = raw; previousForce = force; return }
        let p = final ? raw : old * smoothing + raw * (1-smoothing)
        let delta = p-old; let distance = simd_length(delta)
        if distance < 0.01 { return }
        let spacing = max(0.6,brushSize * 0.12 * (pressureEnabled ? max(0.12,force) : 1))
        let count = max(1,Int(ceil(distance/spacing)))
        for i in 1...count { let t = Float(i)/Float(count); stamp(old+delta*t,previousForce+(force-previousForce)*t) }
        previous = p; previousForce = force
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard active == nil, let t = touches.first(where: {$0.type == .pencil}) else { return }; active = t; previous = nil; sample(t); setNeedsDisplay()
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = active, touches.contains(t) else { return }; for s in event?.coalescedTouches(for: t) ?? [t] { sample(s) }; setNeedsDisplay()
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = active, touches.contains(t) else { return }; sample(t, final: true); active = nil; previous = nil; setNeedsDisplay(); changed?()
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { guard let t=active,touches.contains(t) else{return}; active = nil; previous = nil; changed?() }
}
