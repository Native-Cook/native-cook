import SwiftUI
import MetalKit

struct PortraitBendGallery: View {
    var autoPlay = false
    static let loop = 8.0
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    var body: some View {
        PortraitBendGallerySurface(autoPlay:autoPlay,reduced:reduced,active:scenePhase == .active)
            .ignoresSafeArea().background(Color(PortraitBendGalleryDrawing.mean)).preferredColorScheme(.dark)
    }
}
private struct PortraitBendGallerySurface: UIViewRepresentable {
    var autoPlay: Bool, reduced: Bool, active: Bool
    func makeUIView(context: Context) -> PortraitBendGalleryView { PortraitBendGalleryView() }
    func updateUIView(_ v: PortraitBendGalleryView,context: Context) {
        v.autoPlay = autoPlay; v.core.setStill(reduced); v.metal.isPaused = !active
        if !active { v.core.reanchorClock(DispatchTime.now().uptimeNanoseconds) }
    }
}

final class PortraitBendGalleryRenderer {
    struct Uniforms { var scene: SIMD4<Float>, clock: SIMD4<Float>, layout: SIMD4<Float> }
    let queue: MTLCommandQueue, pipeline: MTLRenderPipelineState
    var textures = [MTLTexture]()
    init(_ device: MTLDevice) {
        queue = device.makeCommandQueue()!
        let library = device.makeDefaultLibrary()!, p = MTLRenderPipelineDescriptor()
        p.vertexFunction = library.makeFunction(name:"PortraitBendGalleryVertex")
        p.fragmentFunction = library.makeFunction(name:"PortraitBendGalleryFragment")
        let a = p.colorAttachments[0]!; a.pixelFormat = .bgra8Unorm; a.isBlendingEnabled = true
        a.sourceRGBBlendFactor = .one; a.destinationRGBBlendFactor = .oneMinusSourceAlpha
        a.sourceAlphaBlendFactor = .one; a.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        pipeline = try! device.makeRenderPipelineState(descriptor:p)
        let prints = ["ines","mara","lou","noor"].map { PortraitBendGalleryDrawing.image($0).cgImage! }
        func rgba(_ im: CGImage) -> [UInt8] {
            var bytes = [UInt8](repeating:0,count:im.width*im.height*4)
            let c = CGContext(data:&bytes,width:im.width,height:im.height,bitsPerComponent:8,bytesPerRow:im.width*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.draw(im,in:CGRect(x:0,y:0,width:im.width,height:im.height)); return bytes
        }
        func cg(_ bytes: [UInt8],_ w: Int,_ h: Int) -> CGImage {
            CGImage(width:w,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:CGDataProvider(data:Data(bytes) as CFData)!,decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
        }
        var levels = [prints]
        for level in 1...4 {
            let w = 1024>>level,h = 1536>>level
            levels.append(levels.last!.map { im in
                let b = rgba(im); var out = [UInt8](repeating:0,count:w*h*4)
                for y in 0..<h { for x in 0..<w { for k in 0..<4 {
                    let i = (y*2*im.width+x*2)*4+k
                    out[(y*w+x)*4+k] = UInt8((Int(b[i])+Int(b[i+4])+Int(b[i+im.width*4])+Int(b[i+im.width*4+4])+2)/4)
                } } }; return cg(out,w,h)
            })
        }
        for (level,extra) in [(0,false),(1,true),(2,true),(4,false)] {
            let w = 1024>>level,h = 1536>>level; var bytes = [UInt8](repeating:0,count:w*4*h*4)
            let c = CGContext(data:&bytes,width:w*4,height:h,bitsPerComponent:8,bytesPerRow:w*16,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.interpolationQuality = .low
            for k in 0..<4 {
                let r = CGRect(x:k*w,y:0,width:w,height:h); c.setAlpha(1); c.draw(levels[level][k],in:r)
                if extra { c.setAlpha(0.5); c.draw(levels[level+1][k],in:r) }
            }
            let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:w*4,height:h,mipmapped:false)
            let texture = device.makeTexture(descriptor:td)!
            texture.replace(region:MTLRegionMake2D(0,0,w*4,h),mipmapLevel:0,withBytes:bytes,bytesPerRow:w*16); textures.append(texture)
        }
    }
    func encode(_ command: MTLCommandBuffer,_ texture: MTLTexture,_ size: CGSize,_ scale: CGFloat,_ f: PortraitBendGalleryMotion.Frame) {
        let pass = MTLRenderPassDescriptor(); pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColorMake(97/255,64/255,45/255,1)
        let enc = command.makeRenderCommandEncoder(descriptor:pass)!
        enc.setRenderPipelineState(pipeline)
        for (i,t) in textures.enumerated() { enc.setFragmentTexture(t,index:i) }
        func scene(_ s: PortraitBendGalleryMotion.Scene,_ alpha: Double) {
            let sy = size.height/852, ox = (size.width-393*sy)/2
            var u = Uniforms(scene:SIMD4(Float(PortraitBendGalleryMotion.mod(s.rot)*0.205),Float(min(4.8,max(-4.8,s.speed))*0.205),Float(PortraitBendGalleryMotion.mod(s.shift)),Float(s.zoom)),clock:SIMD4(Float(f.dust),Float(f.grain),Float(f.flash),Float(alpha)),layout:SIMD4(Float(ox),Float(sy),Float(scale),0))
            enc.setFragmentBytes(&u,length:MemoryLayout<Uniforms>.stride,index:0); enc.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        }
        scene(f.a,1); if let b = f.b { scene(b,f.mix) }; enc.endEncoding()
    }
    func warm(_ device: MTLDevice,_ size: CGSize,_ scale: CGFloat, completion: @escaping () -> Void) {
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:Int(size.width*scale),height:Int(size.height*scale),mipmapped:false)
        td.usage = [.renderTarget,.shaderRead]; let texture = device.makeTexture(descriptor:td)!
        guard let warmQueue = device.makeCommandQueue(), let command = warmQueue.makeCommandBuffer() else { completion(); return }
        for f in [PortraitBendGalleryMotion.loopFrame(0),PortraitBendGalleryMotion.loopFrame(1),PortraitBendGalleryMotion.loopFrame(1.5),PortraitBendGalleryMotion.stillFrame(1.05)] { encode(command,texture,size,scale,f) }
        command.addCompletedHandler { _ in DispatchQueue.main.async { completion() } }; command.commit()
    }
}

private final class PortraitBendGalleryView: UIView, MTKViewDelegate, UIGestureRecognizerDelegate {
    let core = PortraitBendGalleryMotion(), metal: MTKView
    var autoPlay = false
    private var renderer: PortraitBendGalleryRenderer?, preparing = false, preparedSize = CGSize.zero
    private var warmStarted = false, warmed = false
    private let poster = CALayer(), copy = CALayer(), pressed = CALayer(), captions = (0..<4).map { _ in CALayer() }
    private let controls = UIView(), header = UIView(), gallery = PortraitBendGalleryAdjustable(), button = UIButton(type:.custom)
    private var start = CGPoint.zero, lastPoint = CGPoint.zero, lastTime = 0.0, velocity = 0.0, moved = false, accepted = false, onPill = false
    private let inFlight = DispatchSemaphore(value:2)
    override init(frame: CGRect) {
        let d = MTLCreateSystemDefaultDevice()!; metal = MTKView(frame:.zero,device:d)
        super.init(frame:frame); backgroundColor = PortraitBendGalleryDrawing.mean
        metal.colorPixelFormat = .bgra8Unorm; metal.framebufferOnly = true; metal.isOpaque = true
        (metal.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name:CGColorSpace.sRGB)
        metal.preferredFramesPerSecond = 60; metal.isUserInteractionEnabled = false; metal.accessibilityElementsHidden = true
        addSubview(metal); layer.addSublayer(copy); layer.addSublayer(pressed)
        captions.forEach { layer.addSublayer($0) }; layer.addSublayer(poster)
        addSubview(controls); controls.addSubview(gallery); controls.addSubview(header); controls.addSubview(button)
        header.isAccessibilityElement = true; header.accessibilityTraits = .header
        header.accessibilityLabel = "Muse, Studio 8. Women we shot. 48 portraits, drag the arc."
        gallery.isAccessibilityElement = true; gallery.accessibilityTraits = .adjustable; gallery.accessibilityLabel = "Portraits"
        gallery.accessibilityIdentifier = "portrait-bend-gallery-portraits"
        gallery.change = { [weak self] d in self?.core.beginInput(CACurrentMediaTime()*1000); self?.core.adjust(d) }
        button.accessibilityLabel = "Open gallery"; button.accessibilityIdentifier = "portrait-bend-gallery-open"
        button.addTarget(self,action:#selector(openGallery),for:.touchUpInside)
        let gesture = PortraitBendGalleryCatch(target:self,action:#selector(touch(_:))); gesture.delegate = self; gesture.cancelsTouchesInView = true
        controls.addGestureRecognizer(gesture); accessibilityElements = [gallery,header,button]
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func layoutSubviews() {
        super.layoutSubviews(); guard bounds.width > 0 && bounds.height > 0 else { return }
        let sy = bounds.height/852, ox = (bounds.width-393*sy)/2
        metal.frame = bounds; controls.frame = bounds
        gallery.frame = CGRect(x:ox+83.5*sy,y:150*sy,width:226*sy,height:511*sy)
        header.frame = CGRect(x:20,y:630*sy,width:250,height:145*sy); button.frame = CGRect(x:210,y:782*sy,width:153,height:52)
        for l in [poster,copy,pressed]+captions { l.frame = bounds; l.contentsScale = contentScaleFactor }
        if preparedSize != bounds.size && !preparing { prepare() }
    }
    private func prepare() {
        preparing = true; let size = bounds.size, scale = window?.screen.scale ?? UIScreen.main.scale, device = metal.device!
        // Decode the two still pieces first, then install them together. The mean remains until both are ready.
        DispatchQueue.global(qos:.userInitiated).async { [weak self] in
            let scene = PortraitBendGalleryDrawing.image("still-scene"), atlas = PortraitBendGalleryDrawing.image("still-ui")
            let still = PortraitBendGalleryDrawing.poster(size,scale,scene,atlas)
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }; self.poster.contents = still.cgImage
                // Let the still reach a presentation before touching Metal or preparing the live copy.
                DispatchQueue.main.asyncAfter(deadline:.now()+0.05) { [weak self] in
                    DispatchQueue.global(qos:.userInitiated).async { [weak self] in
                        let r = PortraitBendGalleryRenderer(device)
                        let base = PortraitBendGalleryDrawing.copy(size,scale), down = PortraitBendGalleryDrawing.copy(size,scale,pressed:true)
                        let caps = (0..<4).map { PortraitBendGalleryDrawing.copy(size,scale,$0) }
                        DispatchQueue.main.async { [weak self] in
                            guard let self else { return }
                            self.warmStarted = false; self.warmed = false
                            self.renderer = r; self.copy.contents = base.cgImage; self.pressed.contents = down.cgImage
                            for k in 0..<4 { self.captions[k].contents = caps[k].cgImage }
                            self.preparedSize = size; self.preparing = false; self.metal.delegate = self
                        }
                    }
                }
            }
        }
    }
    func mtkView(_ view: MTKView,drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        guard window != nil, let r = renderer else { return }
        let frameTimeNanos = DispatchTime.now().uptimeNanoseconds
        let time = PortraitBendGalleryMotion.milliseconds(frameTimeNanos)
        core.startGate(time)
        if !warmed && !core.inputStarted && time-core.gateStart < 1800 {
            if !warmStarted {
                warmStarted = true
                r.warm(view.device!,bounds.size,view.drawableSize.width/bounds.width) { [weak self] in
                    if self?.renderer === r { self?.warmed = true }
                }
            }
            return
        }
        guard inFlight.wait(timeout:.now()) == .success else { return }
        guard let drawable = view.currentDrawable, let command = r.queue.makeCommandBuffer() else { inFlight.signal(); return }
        core.step(frameTimeNanos,autoPlay:autoPlay)
        let f = core.out; r.encode(command,drawable.texture,bounds.size,view.drawableSize.width/bounds.width,f)
        let sem = inFlight
        command.addCompletedHandler { [weak self] buffer in
            sem.signal(); if buffer.status == .completed { DispatchQueue.main.async { [weak self] in self?.core.armed = true } }
        }
        command.present(drawable); command.commit()
        let (ui,caps) = PortraitBendGalleryMotion.alphas(f)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        copy.opacity = Float(f.pill > 0 ? 0 : ui); pressed.opacity = Float(f.pill > 0 ? ui : 0)
        for k in 0..<4 { captions[k].opacity = Float(caps[k]) }; poster.opacity = Float(1-core.reveal)
        CATransaction.commit()
        let k = PortraitBendGalleryMotion.caption(f.b != nil && f.mix > 0.5 ? f.b! : f.a).0
        gallery.accessibilityValue = "Portrait \(PortraitBendGalleryMotion.numbers[k]) of 48, \(PortraitBendGalleryMotion.names[k])"
        if core.ticks != seenTicks { seenTicks = core.ticks; UIImpactFeedbackGenerator(style:.soft).impactOccurred() }
        if core.taps != seenTaps { seenTaps = core.taps; UIImpactFeedbackGenerator(style:.light).impactOccurred() }
    }
    private var seenTicks = 0, seenTaps = 0
    @objc private func openGallery() { core.beginInput(CACurrentMediaTime()*1000); core.openGallery() }
    @objc private func touch(_ g: PortraitBendGalleryCatch) {
        let p = g.point, sy = bounds.height/852, ox = (bounds.width-393*sy)/2
        switch g.state {
        case .began:
            core.beginInput(g.time*1000); accepted = true; start = p; lastPoint = p; lastTime = g.time; velocity = 0; moved = false
            onPill = button.frame.contains(p)
            if accepted { core.touchDown(); core.pill = onPill ? 1 : 0 }
        case .changed:
            guard accepted else { return }; if hypot(p.x-start.x,p.y-start.y) >= 8 { moved = true; core.pill = 0 }
            if moved { core.drag((p.x-start.x)/sy) }
            if g.time > lastTime { velocity = (p.x-lastPoint.x)/(g.time-lastTime) }; lastPoint = p; lastTime = g.time
        case .ended,.cancelled,.failed:
            guard accepted else { return }; accepted = false
            if !moved && core.now-core.downAt < 300 && g.state == .ended { core.tap((start.x-ox)/sy,start.y/sy,onPill) }
            core.pill = 0; core.touchUp(g.state == .ended && g.time-lastTime < 0.1 ? velocity/sy : 0,(p.x-start.x)/sy,moved)
        default: break
        }
    }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool { true }
}
private final class PortraitBendGalleryAdjustable: UIView {
    var change: ((Double)->Void)?
    override func accessibilityIncrement() { change?(1) }
    override func accessibilityDecrement() { change?(-1) }
}
private final class PortraitBendGalleryCatch: UIGestureRecognizer {
    var point = CGPoint.zero, time = 0.0
    override func touchesBegan(_ touches: Set<UITouch>,with event: UIEvent) { guard let t = touches.first,state == .possible else { return }; point = t.location(in:view); time = t.timestamp; state = .began }
    override func touchesMoved(_ touches: Set<UITouch>,with event: UIEvent) { guard let t = touches.first else { return }; point = t.location(in:view); time = t.timestamp; state = .changed }
    override func touchesEnded(_ touches: Set<UITouch>,with event: UIEvent) { if let t = touches.first { point = t.location(in:view); time = t.timestamp }; state = .ended }
    override func touchesCancelled(_ touches: Set<UITouch>,with event: UIEvent) { state = .cancelled }
}
