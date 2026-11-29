import SwiftUI
import MetalKit
import CoreText
import ImageIO

struct RebuildFundProgress: UIViewRepresentable {
    static let loop = 8.0
    var autoPlay = false
    func makeUIView(context: Context) -> RebuildFundView { RebuildFundView(autoPlay: autoPlay) }
    func updateUIView(_ view: RebuildFundView, context: Context) { view.autoPlay=autoPlay }
    static func dismantleUIView(_ view: RebuildFundView, coordinator: ()) { view.stop() }
}

/// One full drawable resolution scene. UNORM texture bytes and an sRGB output layer keep
/// color management outside the shader from duplicating its authored decode/encode operations.
final class RebuildFundView: UIView, MTKViewDelegate {
    var autoPlay: Bool
    let motion=RebuildFundMotion()
    private let metal: MTKView, queue: MTLCommandQueue, pipeline: MTLRenderPipelineState
    private var textures: [MTLTexture]=[]
    private var warmTarget: MTLTexture?, warmed=false, warming=false, presented=false, awaitingPresentation=false
    private var gate=RebuildFundGate()
    private let poster=UIImageView()
    private let type=RebuildFundTypeView(), pill=UIButton(type: .custom), progress=UIProgressView(progressViewStyle: .default)
    private let light=UIImpactFeedbackGenerator(style: .light), success=UINotificationFeedbackGenerator()
    init(autoPlay: Bool) {
        self.autoPlay=autoPlay
        let device=MTLCreateSystemDefaultDevice()!
        metal=MTKView(frame: .zero,device: device); queue=device.makeCommandQueue()!
        let library=device.makeDefaultLibrary()!, desc=MTLRenderPipelineDescriptor()
        desc.vertexFunction=library.makeFunction(name: "rebuildFundVertex")
        desc.fragmentFunction=library.makeFunction(name: "rebuildFundScene"); desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipeline=try! device.makeRenderPipelineState(descriptor: desc)
        super.init(frame: .zero)
        backgroundColor=UIColor(red: 10/255,green: 16/255,blue: 32/255,alpha: 1)
        metal.colorPixelFormat = .bgra8Unorm; metal.preferredFramesPerSecond=60; metal.framebufferOnly=false
        (metal.layer as? CAMetalLayer)?.colorspace=CGColorSpace(name: CGColorSpace.sRGB)
        addSubview(metal); addSubview(type); type.isUserInteractionEnabled=false; type.isHidden=true
        poster.isUserInteractionEnabled=false; poster.contentMode = .scaleToFill; addSubview(poster)
        // Explicit premultiplied raster copies, including each authored box-halved LOD.
        func load(_ name: String) -> (Int,Int,[UInt8]) {
            let url=Bundle.main.url(forResource: "RebuildFundProgress-"+name,withExtension: "webp")!
            let im=CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(url as CFURL,nil)!,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary)!
            let w=im.width,h=im.height; var bytes=[UInt8](repeating: 0,count: w*h*4)
            bytes.withUnsafeMutableBytes { p in
                let c=CGContext(data: p.baseAddress,width: w,height: h,bitsPerComponent: 8,bytesPerRow: w*4,space: CGColorSpace(name: CGColorSpace.sRGB)!,bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                c.setBlendMode(.copy); c.draw(im,in: CGRect(x: 0,y: 0,width: w,height: h))
            }; return (w,h,bytes)
        }
        func half(_ src: (Int,Int,[UInt8])) -> (Int,Int,[UInt8]) {
            let (w,h,b)=src, nw=max(1,src.0/2), nh=max(1,src.1/2)
            var o=[UInt8](repeating: 0,count: nw*nh*4)
            // Linear sampling at destination texel centers also handles the 47x71 -> 23x35 level.
            for y in 0..<nh { for x in 0..<nw {
                let sx=(Double(x)+0.5)*Double(w)/Double(nw)-0.5, sy=(Double(y)+0.5)*Double(h)/Double(nh)-0.5
                let x0=Int(sx),y0=Int(sy), fx=sx-Double(x0),fy=sy-Double(y0)
                for k in 0..<4 {
                    let a=Double(b[(y0*w+x0)*4+k]), bb=Double(b[(y0*w+min(w-1,x0+1))*4+k])
                    let cc=Double(b[(min(h-1,y0+1)*w+x0)*4+k]), dd=Double(b[(min(h-1,y0+1)*w+min(w-1,x0+1))*4+k])
                    o[(y*nw+x)*4+k]=UInt8(((a*(1-fx)+bb*fx)*(1-fy)+(cc*(1-fx)+dd*fx)*fy).rounded())
                }
            } }; return (nw,nh,o)
        }
        let p=load("library"),p1=half(p),p2=half(p1),p5=half(half(half(p2)))
        let h=load("couple"),h1=half(h),h2=half(h1)
        textures=[p,p1,p2,p5,h,h1,h2].map { w,h,bytes in
            let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm,width: w,height: h,mipmapped: false)
            d.usage = .shaderRead; let t=device.makeTexture(descriptor: d)!
            bytes.withUnsafeBytes { t.replace(region: MTLRegionMake2D(0,0,w,h),mipmapLevel: 0,withBytes: $0.baseAddress!,bytesPerRow: w*4) }; return t
        }
        metal.delegate=self
        progress.isAccessibilityElement=true; progress.accessibilityTraits = .updatesFrequently
        progress.progress=0.18; progress.accessibilityLabel="Lakeview Library fund"
        progress.accessibilityValue="18 percent, 18,000 dollars of 100,000"
        pill.accessibilityLabel="Give 25 dollars, light a window"
        progress.trackTintColor = .clear; progress.progressTintColor = .clear
        progress.accessibilityIdentifier="rebuild-fund-progress"
        addSubview(progress); addSubview(pill); pill.accessibilityIdentifier="rebuild-fund-give"
        pill.addTarget(self,action: #selector(giveDown),for: .touchDown)
        pill.addTarget(self,action: #selector(giveUp),for: [.touchUpInside,.touchUpOutside,.touchCancel])
        pill.addTarget(self,action: #selector(accessibleGive),for: .primaryActionTriggered)
        let hold=UILongPressGestureRecognizer(target: self,action: #selector(hold(_:))); hold.minimumPressDuration=0
        hold.cancelsTouchesInView=false; hold.delegate=self; addGestureRecognizer(hold)
        motion.onLaunch={ [weak self] in self?.light.impactOccurred(); self?.success.prepare() }
        motion.onBurst={ [weak self] in self?.success.notificationOccurred(.success) }
        motion.onFunded={ UIAccessibility.post(notification: .announcement,argument: "Funded") }
        motion.reduced(UIAccessibility.isReduceMotionEnabled)
        NotificationCenter.default.addObserver(self,selector: #selector(reduceChanged),name: UIAccessibility.reduceMotionStatusDidChangeNotification,object: nil)
        light.prepare(); success.prepare()
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    func stop() {
        metal.isPaused=true; metal.delegate=nil; NotificationCenter.default.removeObserver(self)
    }
    private func beginInput(pill: Bool) {
        gate.requestInput()
        if motion.held { motion.release() }
        motion.down(pill: pill)
    }
    @objc private func reduceChanged() { motion.reduced(UIAccessibility.isReduceMotionEnabled) }
    @objc private func giveDown() { beginInput(pill: true) }
    @objc private func giveUp() { motion.up() }
    @objc private func accessibleGive() { if UIAccessibility.isVoiceOverRunning { beginInput(pill: true); motion.up() } }
    @objc private func hold(_ g: UILongPressGestureRecognizer) {
        if g.state == .began { beginInput(pill: false) }
        else if g.state == .ended || g.state == .cancelled || g.state == .failed { motion.up() }
    }
    override func layoutSubviews() {
        super.layoutSubviews(); metal.frame=bounds; type.frame=bounds; poster.frame=bounds
        metal.contentScaleFactor=window?.screen.scale ?? traitCollection.displayScale; type.contentScaleFactor=metal.contentScaleFactor
        let sy=bounds.height/852
        pill.frame=CGRect(x: 32,y: 770*sy,width: 329,height: 58)
        progress.frame=CGRect(x: 28,y: 70*sy,width: 337,height: 200*sy)
    }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm,width: max(1,Int(size.width)),height: max(1,Int(size.height)),mipmapped: false)
        d.usage = .renderTarget; d.storageMode = .shared; warmTarget=view.device!.makeTexture(descriptor: d); warmed=false; warming=false
    }
    private func pass(_ cmd: MTLCommandBuffer,_ target: MTLTexture,_ f: RebuildFundFrame) {
        let d=MTLRenderPassDescriptor(); d.colorAttachments[0].texture=target
        d.colorAttachments[0].loadAction = .dontCare; d.colorAttachments[0].storeAction = .store
        let e=cmd.makeRenderCommandEncoder(descriptor: d)!; e.setRenderPipelineState(pipeline)
        var values=[f.prog,f.night,f.t,f.cloud,f.rain,f.hx,f.hy,f.hs,f.ha,f.roll,f.hit,f.fund,Double(bounds.width),Double(bounds.height),Double(metal.contentScaleFactor),0]+f.on
        let floats=values.map(Float.init); values.removeAll(keepingCapacity: false)
        floats.withUnsafeBytes { e.setFragmentBytes($0.baseAddress!,length: $0.count,index: 0) }
        for (i,t) in textures.enumerated() { e.setFragmentTexture(t,index: i) }
        e.drawPrimitives(type: .triangle,vertexStart: 0,vertexCount: 3); e.endEncoding()
    }
    private func updateStartup(_ now: Double) {
        gate.armed = presented
        if gate.step(now) && motion.held { motion.release() }
        poster.alpha = 1 - gate.sceneIn
        if gate.phase == .shown {
            poster.image = nil
            poster.isHidden = true
        }
    }
    func draw(in view: MTKView) {
        guard bounds.height > 0, let target = warmTarget else { return }
        let now = CACurrentMediaTime()
        // Art and fonts are loaded before the display callback starts this single deadline.
        gate.start(now)
        updateStartup(now)
        motion.advance(now, autoPlay: autoPlay)
        if !warmed && !gate.deadlinePassed(now) && !gate.inputStarted {
            guard !warming, let command = queue.makeCommandBuffer() else { return }
            warming = true
            type.prepare()
            let openingFrame = motion.out
            for t in [0.0,0.8,1.3,2,4,5.41,6,6.79] { pass(command, target, RebuildFundMotion.frame(t)) }
            pass(command, target, openingFrame)
            command.addCompletedHandler { [weak self] completed in
                DispatchQueue.main.async {
                    guard let self, self.warmTarget === target else { return }
                    guard !self.gate.deadlinePassed(CACurrentMediaTime()), !self.gate.inputStarted else { return }
                    self.warmed = true
                    self.warming = false
                    guard completed.status == .completed, self.motion.held else { return }
                    let w = target.width, h = target.height
                    var bytes = [UInt8](repeating: 0, count: w*h*4)
                    bytes.withUnsafeMutableBytes { target.getBytes($0.baseAddress!,bytesPerRow: w*4,from: MTLRegionMake2D(0,0,w,h),mipmapLevel: 0) }
                    let image = CGImage(width: w,height: h,bitsPerComponent: 8,bitsPerPixel: 32,bytesPerRow: w*4,space: CGColorSpace(name: CGColorSpace.sRGB)!,bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue).union(.byteOrder32Little),provider: CGDataProvider(data: Data(bytes) as CFData)!,decode: nil,shouldInterpolate: false,intent: .defaultIntent)!
                    self.poster.image = self.type.poster(image, openingFrame, self.metal.contentScaleFactor)
                }
            }
            command.commit()
            return
        }
        guard let drawable = view.currentDrawable, let cmd = queue.makeCommandBuffer() else { return }
        let f=motion.out
        pass(cmd,drawable.texture,f); type.data=f; type.isHidden=false; type.setNeedsDisplay()
        let pct=Int((f.prog*100).rounded()), amount=Int((f.prog*1000).rounded())*100
        progress.accessibilityLabel="Lakeview Library fund"
        progress.progress=Float(f.prog)
        progress.accessibilityValue="\(pct) percent, \(amount.formatted(.number.locale(Locale(identifier: "en_US")))) dollars of 100,000"
        pill.accessibilityLabel=f.swap > 0.5 ? "Share the good news" : "Give 25 dollars, light a window"
        pill.accessibilityHint=motion.mode == .still && pct == 100 ? "Replay from 18 percent" : pct == 100 ? "Hold Funded" : "Light the next group of windows"
        if !awaitingPresentation {
            awaitingPresentation=true
            #if targetEnvironment(simulator)
            // Simulator SDK omits presentation handlers. GPU completion arms the three-frame
            // gate; it establishes readiness, not compositor presentation.
            cmd.addCompletedHandler { [weak self] buffer in
                if buffer.status == .completed { DispatchQueue.main.async { self?.presented=true } }
            }
            #else
            // On hardware hold t=0 until the drawable's native presentation callback.
            drawable.addPresentedHandler { [weak self] _ in DispatchQueue.main.async { self?.presented=true } }
            #endif
        }
        cmd.present(drawable); cmd.commit()
    }
}

extension RebuildFundView: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { !(touch.view is UIControl) }
}

private final class RebuildFundTypeView: UIView {
    var data=RebuildFundMotion.frame(0)
    private var fonts=[String: CTFont](), lines=[String: CTLine]()
    /// A continuous conic color field, rasterized once above the maximum displayed ring size.
    private lazy var conic: UIImage = {
        let n=512; var bytes=[UInt8](repeating: 255,count:n*n*4)
        for y in 0..<n { for x in 0..<n {
            let a=atan2(Double(y)-256,Double(x)-256)/(2*Double.pi), phase=a < 0 ? a+1 : a
            let k=1-abs(phase*2-1), i=(y*n+x)*4
            bytes[i+1]=UInt8((176+48*k).rounded()); bytes[i+2]=UInt8((32+106*k).rounded())
        } }
        let im=CGImage(width:n,height:n,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:n*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.premultipliedLast.rawValue),provider:CGDataProvider(data:Data(bytes) as CFData)!,decode:nil,shouldInterpolate:true,intent:.defaultIntent)!
        return UIImage(cgImage:im)
    }()
    override init(frame: CGRect) {
        super.init(frame: frame); isOpaque=false; backgroundColor = .clear
        for (id,file,size) in [("eye","Inter-SemiBold",12.0),("title","Onest-ExtraBold",56),("fund","Onest-ExtraBold",48),("pct","InterDisplay-Bold",22),("count","Inter-SemiBold",15),("pill","Inter-SemiBold",17)] {
            let url=Bundle.main.url(forResource: "RebuildFundProgress-"+file,withExtension: "ttf")!
            fonts[id]=CTFontCreateWithGraphicsFont(CGFont(CGDataProvider(url: url as CFURL)!)!,size,nil,nil)
        }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    private func color(_ r: Double,_ g: Double,_ b: Double,_ a: Double=1) -> CGColor { CGColor(srgbRed: r/255,green: g/255,blue: b/255,alpha: min(1,max(0,a))) }
    private func text(_ c: CGContext,_ s: String,_ style: String,_ x: Double,_ y: Double,_ fill: CGColor,_ alpha: Double=1,_ centered: Bool=false) {
        guard alpha > 0.001 else { return }
        let key=style+s
        let l: CTLine
        if let cached=lines[key] { l=cached } else {
            l=CTLineCreateWithAttributedString(NSAttributedString(string: s,attributes: [.font: fonts[style]!, .kern: style == "eye" ? 4 : style == "title" || style == "fund" ? -2 : 0,.foregroundColor: fill])); lines[key]=l
        }
        c.saveGState(); c.setAlpha(alpha); c.translateBy(x: centered ? x-CTLineGetTypographicBounds(l,nil,nil,nil)/2 : x,y: y)
        c.scaleBy(x: 1,y: -1); c.textMatrix = .identity; CTLineDraw(l,c); c.restoreGState()
    }
    func prepare() {
        let fmt=UIGraphicsImageRendererFormat(); fmt.scale=contentScaleFactor
        _=UIGraphicsImageRenderer(size: bounds.size,format: fmt).image { ctx in
            for t in [0.0,0.8,1.3,2,4,5.41,6,6.79] { drawUI(ctx.cgContext,RebuildFundMotion.frame(t)) }
        }
    }
    func poster(_ scene: CGImage,_ f: RebuildFundFrame,_ scale: CGFloat) -> UIImage {
        let fmt=UIGraphicsImageRendererFormat(); fmt.scale=scale; fmt.opaque=true
        return UIGraphicsImageRenderer(size: bounds.size,format: fmt).image { ctx in
            UIImage(cgImage: scene,scale: scale,orientation: .up).draw(in: bounds)
            drawUI(ctx.cgContext,f)
        }
    }
    override func draw(_ rect: CGRect) { if let c=UIGraphicsGetCurrentContext() { drawUI(c,data) } }
    private func drawUI(_ c: CGContext,_ f: RebuildFundFrame) {
        let sy=bounds.height/852, h=bounds.height, w=bounds.width
        let scrim=CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),colors: [color(8,16,34,0.85),color(8,16,34,0),color(8,16,34,0),color(8,16,34,0.92)] as CFArray,locations: [0,0.36,0.72,1])!
        c.drawLinearGradient(scrim,start: .zero,end: CGPoint(x: 0,y: h),options: [])
        text(c,"LAKEVIEW · COMMUNITY FUND","eye",30,92*sy,color(255,200,112))
        for (i,s) in ["Rebuild","Lakeview","Library"].enumerated() { text(c,s,"title",28,Double(150+52*i)*sy,color(255,255,255),RebuildFundMotion.swapOut(f.swap)) }
        for (i,s) in ["Funded.","Thank you."].enumerated() { text(c,s,"fund",28,Double(150+52*i)*sy,color(255,255,255),RebuildFundMotion.swapIn(f.swap)) }
        let center=CGPoint(x: 318,y: 152*sy), start = -Double.pi/2, end=start+2*Double.pi*f.prog
        c.saveGState(); c.setStrokeColor(color(255,255,255,0.18)); c.setLineWidth(8); c.strokeEllipse(in: CGRect(x: center.x-44,y: center.y-44,width: 88,height: 88))
        c.setLineCap(.round); c.setStrokeColor(color(255,176,32))
        c.setShadow(offset: .zero,blur: (12+16*f.fund+18*f.hit)/3,color: color(255,176,32))
        c.addArc(center: center,radius: 44,startAngle: start,endAngle: end,clockwise: false); c.strokePath()
        c.setShadow(offset: .zero,blur: 0,color: nil)
        c.addArc(center: center,radius: 44,startAngle: start,endAngle: end,clockwise: false)
        c.replacePathWithStrokedPath(); c.clip()
        c.translateBy(x: center.x,y: center.y); c.rotate(by: -Double.pi/2+f.t*Double.pi/2)
        conic.draw(in: CGRect(x: -50,y: -50,width: 100,height: 100)); c.restoreGState()

        text(c,"\(Int((f.prog*100).rounded()))%","pct",318,center.y+8,color(255,255,255),1,true)
        let amount=Int((f.prog*1000).rounded())*100, neighbours=Int((146+f.prog*740).rounded())
        text(c,"$\(amount.formatted(.number.locale(Locale(identifier: "en_US")))) of $100k · \(neighbours) neighbours","count",30,746*sy,color(255,226,176))
        for g in 0..<7 where f.orbs[g] >= 0 { gift(c,g,f.orbs[g],sy,w) }
        let pill=CGRect(x: 32,y: 770*sy,width: 329,height: 58)
        c.saveGState(); c.setFillColor(color(255,194,74)); c.setShadow(offset: .zero,blur: (18+20*f.hit)/3,color: color(255,176,32,0.4+0.6*f.hit))
        c.addPath(CGPath(roundedRect: pill,cornerWidth: 29,cornerHeight: 29,transform: nil)); c.fillPath(); c.restoreGState()
        text(c,"Give $25 · light a window","pill",196.5,770*sy+35,color(42,26,0),RebuildFundMotion.swapOut(f.swap),true)
        text(c,"Share the good news","pill",196.5,770*sy+35,color(42,26,0),RebuildFundMotion.swapIn(f.swap),true)
    }
    private func gift(_ c: CGContext,_ g: Int,_ age: Double,_ sy: Double,_ w: Double) {
        let p=RebuildFundMotion.panes[RebuildFundMotion.groups[g][0]], k=568.0/1024
        let x=w/2-196.5*sy+((p[0]+p[2])/2*k-87.5)*sy,y=(max(p[1],560)+p[3])/2*k*sy
        func at(_ a: Double) -> CGPoint { let e=RebuildFundMotion.oc(a),arc=sin(a*Double.pi); return CGPoint(x: 196+(x-196)*e+40*arc*(g%2 == 0 ? -1 : 1),y: 786*sy+(y-786*sy)*e-70*arc) }
        func dot(_ p: CGPoint,_ r: Double,_ fill: CGColor,_ blur: Double=0,_ halo: CGColor?=nil) {
            c.saveGState(); c.setFillColor(fill); if blur > 0 { c.setShadow(offset: .zero,blur: blur/3,color: halo ?? fill) }
            c.fillEllipse(in: CGRect(x: p.x-r,y: p.y-r,width: r*2,height: r*2)); c.restoreGState()
        }
        if age < 0.45 {
            let a=age/0.45
            for i in stride(from: 14,through: 1,by: -1) { dot(at(max(0,a-Double(i)*0.025)),max(0.8,6-Double(i)*0.35),color(255,190,90,0.55-Double(i)*0.035)) }
            dot(at(a),8,color(255,241,201),34,color(255,176,32)); return
        }
        let b=min(1,(age-0.45)/0.55),r=8+34*b
        for i in 0..<18 {
            let angle=Double(i)/18*6.283+RebuildFundMotion.gifts[g]
            dot(CGPoint(x: x+cos(angle)*r,y: y+sin(angle)*r*0.8+14*b*b),2.2*(1-b)+0.6,color(255,215,140,1-b),16*(1-b),color(255,176,32,1-b))
        }
        c.saveGState(); c.setStrokeColor(color(255,220,150,(1-b)*0.8)); c.setLineWidth(2)
        c.strokeEllipse(in: CGRect(x: x-6-30*b,y: y-6-30*b,width: 12+60*b,height: 12+60*b)); c.restoreGState()
    }
}
