import SwiftUI
import MetalKit
import CoreText
import ImageIO

struct DoorwaySplash: UIViewRepresentable {
    static let loop = 6.0
    var autoPlay = false
    func makeUIView(context: Context) -> DoorwaySplashView { DoorwaySplashView(autoPlay: autoPlay) }
    func updateUIView(_ view: DoorwaySplashView, context: Context) { view.autoPlay = autoPlay }
    static func dismantleUIView(_ view: DoorwaySplashView, coordinator: ()) { view.stop() }
}

private struct DoorwaySplashUniforms {
    var res: SIMD2<Float>, map: SIMD2<Float>
    var pd: Float, xf: Float, o: Float, breath: Float, t: Float, gx: Float, gy: Float, gs: Float
    var stir: Float, lens: Float, dust: Float, th: Float, ga: Float, roll: Float, swing: Float
    var flareP: Float, flareS: Float, flareX: Float
    init(_ f: DoorwaySplashFrame, _ size: CGSize, _ scale: CGFloat) {
        res = SIMD2(Float(size.width*scale),Float(size.height*scale)); map = SIMD2(Float(size.width/2),Float(size.height/852))
        pd = Float(scale); xf = Float(f.xf); o = Float(f.o); breath = Float(f.breath); t = Float(f.dustT)
        gx = Float(f.gx); gy = Float(f.gy); gs = Float(f.gs); stir = Float(f.stir); lens = Float(f.lens); dust = Float(f.dust)
        th = Float(f.th); ga = Float(f.ga); roll = Float(f.roll); swing = Float(f.swing)
        flareP = Float(f.flareP); flareS = Float(f.lens > 0 ? f.flareS : 0); flareX = Float(f.flareX)
    }
}

// Drawable-pixel two-pass Metal. Unorm textures preserve the unmatrixed sRGB input bytes;
// only the authored shader boundaries decode and encode pow(2.2). No automatic sRGB/P3 transform.
final class DoorwaySplashView: UIView, MTKViewDelegate {
    var autoPlay: Bool
    let motion = DoorwaySplashMotion()
    private let metal: MTKView, queue: MTLCommandQueue
    private let scenePipeline: MTLRenderPipelineState, lensPipeline: MTLRenderPipelineState, mixPipeline: MTLRenderPipelineState
    private var textures: [MTLTexture] = [], finals: [MTLTexture] = []
    private var scene: MTLTexture?, didWarm = false
    private let type = DoorwaySplashTypeView()
    private let door = UIButton(type: .custom), pill = UIButton(type: .custom)
    private let soft = UIImpactFeedbackGenerator(style: .soft), light = UIImpactFeedbackGenerator(style: .light)
    init(autoPlay: Bool) {
        self.autoPlay = autoPlay
        let device = MTLCreateSystemDefaultDevice()!
        metal = MTKView(frame: .zero,device: device); queue = device.makeCommandQueue()!
        let library = device.makeDefaultLibrary()!
        func pipeline(_ name: String,_ format: MTLPixelFormat) -> MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor(); d.vertexFunction = library.makeFunction(name: "doorwayVertex")
            d.fragmentFunction = library.makeFunction(name: name); d.colorAttachments[0].pixelFormat = format
            return try! device.makeRenderPipelineState(descriptor: d)
        }
        scenePipeline = pipeline("doorwayScene",.rgba16Float); lensPipeline = pipeline("doorwayLens",.bgra8Unorm)
        mixPipeline = pipeline("doorwayMix",.bgra8Unorm)
        super.init(frame: .zero)
        backgroundColor = .black; metal.colorPixelFormat = .bgra8Unorm; metal.preferredFramesPerSecond = 60
        metal.framebufferOnly = false; metal.delegate = self
        (metal.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        addSubview(metal); type.isUserInteractionEnabled = false; addSubview(type)
        func load(_ name: String) -> CGImage {
            let url = Bundle.main.url(forResource: "DoorwaySplash-"+name,withExtension: "webp")!
            return CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(url as CFURL,nil)!,0,[kCGImageSourceShouldCacheImmediately: true] as CFDictionary)!
        }
        func half(_ im: CGImage) -> CGImage {
            let w = im.width, h = im.height, space = CGColorSpace(name: CGColorSpace.sRGB)!
            var input = [UInt8](repeating: 0,count: w*h*4)
            input.withUnsafeMutableBytes { bytes in
                let c = CGContext(data: bytes.baseAddress,width: w,height: h,bitsPerComponent: 8,bytesPerRow: w*4,
                                  space: space,bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                c.draw(im,in: CGRect(x: 0,y: 0,width: w,height: h))
            }
            // Exact premultiplied 2x2 box, round-half-up at every level, as rasterOf/halfOf.
            // CG's low-quality scaler rounded coverage differently (up to 2 LSB at LOD3);
            // source coverage must remain deterministic at every authored LOD.
            var output = [UInt8](repeating: 0,count: w*h)
            for y in 0..<h/2 { for x in 0..<w/2 { for channel in 0..<4 {
                let i = (2*y*w+2*x)*4+channel
                let sum = Int(input[i])+Int(input[i+4])+Int(input[i+w*4])+Int(input[i+w*4+4])
                output[(y*(w/2)+x)*4+channel] = UInt8((sum+2)/4)
            } } }
            return CGImage(width: w/2,height: h/2,bitsPerComponent: 8,bitsPerPixel: 32,bytesPerRow: w*2,
                           space: space,bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                           provider: CGDataProvider(data: Data(output) as CFData)!,decode: nil,
                           shouldInterpolate: true,intent: .defaultIntent)!
        }
        func texture(_ im: CGImage) -> MTLTexture {
            let bytes = UnsafeMutableRawPointer.allocate(byteCount: im.width*im.height*4,alignment: 16); defer { bytes.deallocate() }
            // Source-over leaves transparent pixels untouched. Clear the upload buffer and copy
            // the image so reused heap bytes cannot become stray alpha in the small raster LODs.
            bytes.initializeMemory(as: UInt8.self,repeating: 0,count: im.width*im.height*4)
            let c = CGContext(data: bytes,width: im.width,height: im.height,bitsPerComponent: 8,bytesPerRow: im.width*4,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            c.setBlendMode(.copy); c.draw(im,in: CGRect(x: 0,y: 0,width: im.width,height: im.height))
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm,width: im.width,height: im.height,mipmapped: false)
            d.usage = .shaderRead; let t = device.makeTexture(descriptor: d)!
            t.replace(region: MTLRegionMake2D(0,0,im.width,im.height),mipmapLevel: 0,withBytes: bytes,bytesPerRow: im.width*4); return t
        }
        let girl = load("girl"), g1 = half(girl), g2 = half(g1), g3 = half(g2)
        textures = [texture(load("plate")),texture(load("leaf")),texture(girl),texture(g2),texture(g3)]
        door.accessibilityLabel = "Door"; door.accessibilityHint = "Opens the door. Drag horizontally to move it."
        door.accessibilityIdentifier = "doorway-door"; pill.accessibilityIdentifier = "doorway-open"; pill.accessibilityLabel = "Open the door"
        for b in [door,pill] {
            addSubview(b); b.addTarget(self,action: #selector(tap),for: .touchUpInside)
            b.addTarget(self,action: #selector(down),for: .touchDown)
            b.addTarget(self,action: #selector(up),for: [.touchUpInside,.touchUpOutside,.touchCancel])
        }
        door.addGestureRecognizer(UIPanGestureRecognizer(target: self,action: #selector(pan(_:))))
        motion.onThud = { [weak self] in self?.soft.impactOccurred(intensity: 0.65) }
        motion.onStep = { [weak self] in self?.light.impactOccurred(intensity: 0.45) }
        motion.reduced(UIAccessibility.isReduceMotionEnabled)
        NotificationCenter.default.addObserver(self,selector: #selector(reduceChanged),name: UIAccessibility.reduceMotionStatusDidChangeNotification,object: nil)
        soft.prepare(); light.prepare()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func stop() { metal.isPaused = true; metal.delegate = nil; NotificationCenter.default.removeObserver(self) }
    @objc private func reduceChanged() { motion.reduced(UIAccessibility.isReduceMotionEnabled) }
    @objc private func down() { motion.down(); soft.prepare(); light.prepare() }
    @objc private func up() { motion.up() }
    @objc private func tap() { motion.tap() }
    @objc private func pan(_ g: UIPanGestureRecognizer) {
        let sy = bounds.height/852
        switch g.state {
        case .began: motion.down(); motion.dragStart()
        case .changed: motion.drag(g.translation(in: self).x/sy)
        case .ended,.cancelled: motion.release(g.velocity(in: self).x/sy); motion.up()
        default: break
        }
    }
    override func layoutSubviews() {
        super.layoutSubviews(); metal.frame = bounds; type.frame = bounds
        let sy = bounds.height/852, ox = (bounds.width-393)/2
        door.frame = CGRect(x: bounds.midX+(60-196.5)*sy,y: 72*sy,width: 270*sy,height: 528*sy)
        pill.frame = CGRect(x: ox+32,y: 772*sy,width: 329,height: 58)
        metal.contentScaleFactor = window?.screen.scale ?? traitCollection.displayScale
    }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        func target(_ format: MTLPixelFormat) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format,width: max(1,Int(size.width)),height: max(1,Int(size.height)),mipmapped: false)
            d.usage = [.renderTarget,.shaderRead]; d.storageMode = .private; return view.device!.makeTexture(descriptor: d)!
        }
        scene = target(.rgba16Float); finals = [target(.bgra8Unorm),target(.bgra8Unorm)]; didWarm = false
    }
    private func pass(_ cmd: MTLCommandBuffer,_ pipeline: MTLRenderPipelineState,_ target: MTLTexture,_ f: DoorwaySplashFrame,image: MTLTexture?) {
        let d = MTLRenderPassDescriptor(); d.colorAttachments[0].texture = target
        d.colorAttachments[0].loadAction = .dontCare; d.colorAttachments[0].storeAction = .store
        let e = cmd.makeRenderCommandEncoder(descriptor: d)!; e.setRenderPipelineState(pipeline)
        var u = DoorwaySplashUniforms(f,bounds.size,metal.contentScaleFactor)
        e.setFragmentBytes(&u,length: MemoryLayout<DoorwaySplashUniforms>.stride,index: 0)
        for (i,t) in textures.enumerated() { e.setFragmentTexture(t,index: i) }; e.setFragmentTexture(image ?? textures[0],index: 5)
        e.drawPrimitives(type: .triangle,vertexStart: 0,vertexCount: 3); e.endEncoding()
    }
    func draw(in view: MTKView) {
        guard bounds.height > 0, let scene, finals.count == 2, let drawable = view.currentDrawable, let cmd = queue.makeCommandBuffer() else { return }
        if !didWarm {
            type.prepare()
            for time in [0.0,0.8,1.5,3.0,4.5,5.3] {
                let warm = DoorwaySplashMotion.frame(time)
                pass(cmd,scenePipeline,scene,warm,image: nil)
                pass(cmd,lensPipeline,finals[0],warm,image: scene)
            }
            cmd.commit(); cmd.waitUntilCompleted(); didWarm = true
            // Start autoplay only after complete drawable-pixel pipelines and font/glow work are resident.
            return
        }
        motion.advance(DispatchTime.now().uptimeNanoseconds,autoPlay: autoPlay)
        let f = motion.out
        pass(cmd,scenePipeline,scene,f,image: nil)
        if motion.mode == .still {
            pass(cmd,lensPipeline,finals[0],f,image: scene); let open = DoorwaySplashMotion.still(true)
            pass(cmd,scenePipeline,scene,open,image: nil); pass(cmd,lensPipeline,finals[1],open,image: scene)
            let d = MTLRenderPassDescriptor(); d.colorAttachments[0].texture = drawable.texture
            d.colorAttachments[0].loadAction = .dontCare; d.colorAttachments[0].storeAction = .store
            let e = cmd.makeRenderCommandEncoder(descriptor: d)!; e.setRenderPipelineState(mixPipeline)
            e.setFragmentTexture(finals[0],index: 0); e.setFragmentTexture(finals[1],index: 1)
            var k = Float(motion.fade); e.setFragmentBytes(&k,length: 4,index: 0)
            e.drawPrimitives(type: .triangle,vertexStart: 0,vertexCount: 3); e.endEncoding()
        } else { pass(cmd,lensPipeline,drawable.texture,f,image: scene) }
        type.frameData = f; type.fade = motion.mode == .still ? motion.fade : nil; type.setNeedsDisplay()
        cmd.present(drawable); cmd.commit()
    }
}

private final class DoorwaySplashTypeView: UIView {
    var frameData = DoorwaySplashFrame(), fade: Double?
    private let titleFont: CTFont, medium: CTFont, semibold: CTFont, ringFont: CTFont
    private let glyphs: [CGGlyph], positions: [CGPoint]
    private let phrase = Array("TAKE THE NEXT DOOR · ELSEWHERE · TAKE THE NEXT DOOR · ELSEWHERE · ").map(String.init)
    private var widths: [CGFloat] = []
    override init(frame: CGRect) {
        func font(_ file: String,_ size: CGFloat) -> CTFont {
            let url = Bundle.main.url(forResource: "DoorwaySplash-"+file,withExtension: "ttf")!
            return CTFontCreateWithGraphicsFont(CGFont(CGDataProvider(url: url as CFURL)!)!,size,nil,nil)
        }
        titleFont = font("InstrumentSerif-Italic",78); medium = font("Inter-Medium",15)
        semibold = font("Inter-SemiBold",17); ringFont = font("Inter-SemiBold",15)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Elsewhere",attributes: [.font: titleFont,.kern: -4]))
        let run = (CTLineGetGlyphRuns(line) as! [CTRun])[0], n = CTRunGetGlyphCount((CTLineGetGlyphRuns(line) as! [CTRun])[0])
        var ids = [CGGlyph](repeating: 0,count: n), points = [CGPoint](repeating: .zero,count: n)
        CTRunGetGlyphs(run,CFRange(location: 0,length: n),&ids); CTRunGetPositions(run,CFRange(location: 0,length: n),&points)
        glyphs = ids; positions = points
        super.init(frame: frame); isOpaque = false; backgroundColor = .clear
        isAccessibilityElement = true; accessibilityLabel = "Elsewhere. Weekend trips that start at your door."
        widths = phrase.map { CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(NSAttributedString(string: $0,attributes: [.font: ringFont])),nil,nil,nil)) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func prepare() {
        let format = UIGraphicsImageRendererFormat(); format.scale = contentScaleFactor; format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: bounds.size,format: format)
        _ = renderer.image { output in
            for fraction in [0.0,0.02,0.05,0.1,0.2,0.4,0.6,0.8,1.0] {
                var f = DoorwaySplashMotion.frame(3); f.th = fraction*1.4; f.titleMul = fraction
                drawUI(output.cgContext,f)
            }
        }
    }
    private func color(_ r: Double,_ g: Double,_ b: Double,_ a: Double) -> CGColor { CGColor(srgbRed: r/255,green: g/255,blue: b/255,alpha: min(1,max(0,a))) }
    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        // Crossfade complete UI groups, rather than adding the target glyphs over the source glyphs.
        if let fade {
            c.saveGState(); c.setAlpha(1-fade); c.beginTransparencyLayer(auxiliaryInfo: nil); drawUI(c,DoorwaySplashMotion.still(false)); c.endTransparencyLayer(); c.restoreGState()
            c.saveGState(); c.setBlendMode(.plusLighter); c.setAlpha(fade); c.beginTransparencyLayer(auxiliaryInfo: nil); drawUI(c,DoorwaySplashMotion.still(true)); c.endTransparencyLayer(); c.restoreGState()
        } else { drawUI(c,frameData) }
    }
    private func drawUI(_ c: CGContext,_ f: DoorwaySplashFrame) {
        let sy = bounds.height/852, ox = (bounds.width-393)/2, o = f.open
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),colors: [color(18,8,6,0),color(18,8,6,0.92),color(18,8,6,0.96)] as CFArray,locations: [0,0.45,1])!
        c.saveGState(); c.clip(to: CGRect(x: 0,y: 560*sy,width: bounds.width,height: bounds.height-560*sy))
        c.drawLinearGradient(gradient,start: CGPoint(x: 0,y: 560*sy),end: CGPoint(x: 0,y: bounds.height),options: []); c.restoreGState()
        func line(_ text: String,_ font: CTFont,_ x: CGFloat,_ y: CGFloat,_ fill: CGColor) {
            c.saveGState(); c.translateBy(x: x,y: y); c.scaleBy(x: 1,y: -1); c.textMatrix = .identity
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: text,attributes: [.font: font,.foregroundColor: fill])),c); c.restoreGState()
        }
        c.saveGState(); c.translateBy(x: ox-4,y: 176*sy); c.rotate(by: f.ring)
        let total = widths.reduce(0,+); var angle = 0.0; let ta = 0.25+0.75*o
        for (i,ch) in phrase.enumerated() {
            let a = angle + .pi*widths[i]/total; angle += 2 * .pi*widths[i]/total
            c.saveGState(); c.translateBy(x: 112*sin(a),y: -112*cos(a)); c.rotate(by: a)
            c.setShadow(offset: .zero,blur: 14/3,color: color(255,140,40,0.8*o*ta))
            c.setLineWidth(0.35); c.setTextDrawingMode(.fillStroke); c.setStrokeColor(color(255,215,168,ta))
            line(ch,ringFont,-widths[i]/2,0,color(255,215,168,ta)); c.restoreGState()
        }; c.restoreGState()
        c.saveGState(); c.translateBy(x: ox+28,y: 702*sy); c.scaleBy(x: 1,y: -1); c.textMatrix = .identity
        for i in glyphs.indices {
            let k = min(1,max(0,(f.sw*1.3-Double(i)/Double(glyphs.count))*4))*f.titleMul, a = 0.15+0.85*k
            c.setFillColor(color(255,242,228,a)); c.setShadow(offset: .zero,blur: 22/3*k,color: color(255,150,60,0.9*k*a))
            var g = glyphs[i], p = positions[i]; p.x -= positions[0].x; CTFontDrawGlyphs(titleFont,&g,&p,1,c)
        }; c.restoreGState()
        line("Weekend trips that start at your door.",medium,ox+30,740*sy,color(255,207,166,0.35+0.65*o))
        let pill = CGRect(x: ox+32,y: 772*sy,width: 329,height: 58)
        c.saveGState(); c.setFillColor(color(255,122,26,1)); c.setShadow(offset: .zero,blur: 26/3*o,color: color(255,122,26,0.7*o))
        c.addPath(CGPath(roundedRect: pill,cornerWidth: 29,cornerHeight: 29,transform: nil)); c.fillPath(); c.restoreGState()
        let text = "Open the door", l = CTLineCreateWithAttributedString(NSAttributedString(string: text,attributes: [.font: semibold]))
        line(text,semibold,bounds.midX-CGFloat(CTLineGetTypographicBounds(l,nil,nil,nil))/2,pill.minY+35,color(26,8,0,1))
    }
}
