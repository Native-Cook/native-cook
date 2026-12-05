import SwiftUI

/// Literal Canvas rendering of StageFX MagicCanvasView, including separate dust,
/// mote, lens-star, streak, ring, bloom and twelve blurred wedge passes.
struct RpgInventoryMagic: View {
    var tint: String
    var intensity: Float = 0
    var dust: Float = 0
    var rays: Float = 1
    var sparkle: Float = 1
    var originX: Float = 0.5
    var originY: Float = 0.3
    var reach: Float = 180
    var calm = false
    var fadeEdges = false
    var burst = Date.distantPast
    var point = CGPoint.zero
    var power: Float = 0
    @State private var engine: RpgInventoryMagicEngine
    @State private var running = true

    init(tint:String,intensity:Float=0,dust:Float=0,rays:Float=1,sparkle:Float=1,originX:Float=0.5,originY:Float=0.3,reach:Float=180,calm:Bool=false,fadeEdges:Bool=false,burst:Date = .distantPast,point:CGPoint = .zero,power:Float=0,seed:UInt32?=nil) {
        self.tint=tint;self.intensity=intensity;self.dust=dust;self.rays=rays;self.sparkle=sparkle;self.originX=originX;self.originY=originY;self.reach=reach;self.calm=calm;self.fadeEdges=fadeEdges;self.burst=burst;self.point=point;self.power=power
        let configuredSeed=UserDefaults.standard.object(forKey:"rpgMagicSeed") as? NSNumber
        _engine=State(initialValue:RpgInventoryMagicEngine(color:Self.rgb(tint),seed:seed ?? configuredSeed?.uint32Value ?? UInt32.random(in:UInt32.min...UInt32.max)))
    }
    private static func rgb(_ hex:String) -> SIMD3<Float> {
        let v=UInt32(hex.replacingOccurrences(of:"#",with:""),radix:16) ?? 0
        return SIMD3(Float((v>>16)&255)/255,Float((v>>8)&255)/255,Float(v&255)/255)
    }
    var body: some View {
        GeometryReader { g in
            let options=RpgInventoryMagicOptions(width:Float(g.size.width),height:Float(g.size.height),originX:originX,originY:originY,reach:reach,intensity:intensity,dust:dust,sparkle:sparkle,color:Self.rgb(tint),calm:calm)
            TimelineView(.animation(minimumInterval:1/60,paused:calm || !running)) { clock in
                let alive=advance(clock.date,options:options)
                Canvas(opaque:false,colorMode:.nonLinear,rendersAsynchronously:false) { context,size in
                    RpgInventoryMagicDrawing.draw(engine:engine,options:options,rays:rays,fade:fadeEdges,context:&context,size:size)
                }
                .onChange(of:alive,initial:true) { _,value in running=value }
                .onChange(of:options) { _,_ in running=true }
                .onChange(of:burst) { _,_ in running=true }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
    private func advance(_ date:Date,options:RpgInventoryMagicOptions) -> Bool {
        if burst>engine.lastBurst {
            engine.lastBurst=burst
            if power>0 { engine.burst(x:Float(point.x),y:Float(point.y),power:power,calm:calm) }
        }
        if calm { return false }
        if engine.lastDate != date {
            let dt=Float(max(1/240,min(1/24,date.timeIntervalSince(engine.lastDate ?? date.addingTimeInterval(-1/60)))))
            engine.lastDate=date;engine.step(dt:dt,options:options)
        }
        return engine.alive(options:options)
    }
}

enum RpgInventoryMagicDrawing {
    private static func color(_ rgb:SIMD3<Float>,alpha:Float,white:Float=0) -> Color {
        let c=rgb+(SIMD3<Float>(repeating:1)-rgb)*white
        return Color(.sRGB,red:Double(c.x),green:Double(c.y),blue:Double(c.z),opacity:Double(max(0,min(1,alpha))))
    }
    private static func circle(_ x:Float,_ y:Float,_ r:Float) -> Path {
        Path(ellipseIn:CGRect(x:CGFloat(x-r),y:CGFloat(y-r),width:CGFloat(r*2),height:CGFloat(r*2)))
    }
    private static func radial(_ c:inout GraphicsContext,x:Float,y:Float,radius:Float,colors:[Color],stops:[Double]) {
        guard radius>0 else { return }
        c.fill(circle(x,y,radius),with:.radialGradient(Gradient(stops:zip(colors,stops).map { .init(color:$0,location:$1) }),center:CGPoint(x:CGFloat(x),y:CGFloat(y)),startRadius:0,endRadius:CGFloat(radius)))
    }
    private static func spike(length:Float,thickness:Float) -> Path {
        var p=Path();p.move(to:CGPoint(x:0,y:CGFloat(-length)))
        p.addQuadCurve(to:CGPoint(x:CGFloat(thickness),y:0),control:.zero)
        p.addQuadCurve(to:CGPoint(x:0,y:CGFloat(length)),control:.zero)
        p.addQuadCurve(to:CGPoint(x:CGFloat(-thickness),y:0),control:.zero)
        p.addQuadCurve(to:CGPoint(x:0,y:CGFloat(-length)),control:.zero);p.closeSubpath()
        return p
    }
    static func draw(engine s:RpgInventoryMagicEngine,options o:RpgInventoryMagicOptions,rays:Float,fade:Bool,context:inout GraphicsContext,size:CGSize) {
        context.drawLayer { c in
            c.blendMode = .plusLighter
            let ox=o.width*o.originX,oy=o.height*o.originY,I=s.intensity,time=o.calm ? 0 : s.time,rgb=s.color
            let origin=CGPoint(x:CGFloat(ox),y:CGFloat(oy))
            if I>0.01 {
                radial(&c,x:ox,y:oy,radius:o.reach,colors:[color(rgb,alpha:0.7*I,white:0.6),color(rgb,alpha:0.28*I),color(rgb,alpha:0)],stops:[0,0.35,1])
                if rays>0.01 {
                    c.drawLayer { blurred in
                        blurred.addFilter(.blur(radius:4))
                        for i in 0..<12 {
                            let k=Float(i),a=k*0.5236+time*0.06*(i%2 != 0 ? 1 : -1)
                            let spread:Float=0.035+0.025*sin(time*0.9+k*1.7)
                            let length=o.reach*(1+0.4*sin(time*0.6+k*2.3))
                            var wedge=Path();wedge.move(to:origin)
                            wedge.addLine(to:CGPoint(x:CGFloat(ox+cos(a-spread)*length),y:CGFloat(oy+sin(a-spread)*length)))
                            wedge.addLine(to:CGPoint(x:CGFloat(ox+cos(a+spread)*length),y:CGFloat(oy+sin(a+spread)*length)));wedge.closeSubpath()
                            let alpha=(0.45+0.35*sin(time*1.3+k*0.9))*rays
                            blurred.fill(wedge,with:.radialGradient(Gradient(colors:[color(rgb,alpha:0.5*I*alpha,white:0.7),color(rgb,alpha:0)]),center:origin,startRadius:0,endRadius:CGFloat(o.reach*1.5)))
                        }
                    }
                }
            }
            for r in s.rings where r.age>=0 {
                let t=r.age/r.life,e:Float=1-pow(1-t,3),radius=r.radius*e,fade:Float=pow(1-t,1.6)
                if t<0.35 {
                    let f:Float=1-t/0.35
                    radial(&c,x:r.x,y:r.y,radius:r.radius*0.55,colors:[color(rgb,alpha:0.85*f,white:0.7),color(rgb,alpha:0.3*f),color(rgb,alpha:0)],stops:[0,0.4,1])
                }
                c.drawLayer { glow in
                    glow.addFilter(.blur(radius:6))
                    glow.stroke(circle(r.x,r.y,radius),with:.color(color(rgb,alpha:0.55*fade)),lineWidth:CGFloat(10*(1-t)+2))
                }
                c.stroke(circle(r.x,r.y,radius),with:.color(color(rgb,alpha:0.9*fade,white:0.65)),lineWidth:CGFloat(2.2*(1-t)+0.6))
            }
            for p in s.sparks {
                let t=p.age/p.life
                var a=sin(t*Float(Double.pi))
                if p.kind == 2 {
                    let twinkle:Float=0.55+0.45*sin(time*2.4+p.spin*3)
                    radial(&c,x:p.x,y:p.y,radius:p.size*3,colors:[color(rgb,alpha:0.5*a*twinkle,white:0.5),color(rgb,alpha:0)],stops:[0,1]);continue
                }
                if p.kind == 0 { c.fill(circle(p.x,p.y,p.size),with:.color(color(rgb,alpha:0.7*a,white:0.6)));continue }
                a *= p.vx == 0 ? 0.72+0.28*sin(time*17+p.spin*7) : 1
                let r=p.size*(0.4+0.6*a),speed=sqrt(p.vx*p.vx+p.vy*p.vy)
                if speed>60 {
                    let trail=min(speed*0.045,18)
                    let head=CGPoint(x:CGFloat(p.x),y:CGFloat(p.y)),tail=CGPoint(x:CGFloat(p.x-p.vx/speed*trail),y:CGFloat(p.y-p.vy/speed*trail))
                    var path=Path();path.move(to:tail);path.addLine(to:head)
                    c.stroke(path,with:.linearGradient(Gradient(colors:[color(rgb,alpha:0),color(rgb,alpha:0.8*a,white:0.6)]),startPoint:tail,endPoint:head),style:StrokeStyle(lineWidth:CGFloat(r*0.7),lineCap:.round))
                }
                radial(&c,x:p.x,y:p.y,radius:r*2.6,colors:[color(rgb,alpha:0.45*a),color(rgb,alpha:0)],stops:[0,1])
                var star=c
                star.translateBy(x:CGFloat(p.x),y:CGFloat(p.y));star.rotate(by:.degrees(Double(p.spin*30+t*50)))
                star.fill(spike(length:r*2.1,thickness:r*1.5),with:.color(color(rgb,alpha:a,white:0.75)))
                star.rotate(by:.degrees(45));star.fill(spike(length:r*0.95,thickness:r*0.8),with:.color(color(rgb,alpha:0.55*a,white:0.5)))
                radial(&star,x:0,y:0,radius:r*0.6,colors:[.white.opacity(Double(a)),.white.opacity(0)],stops:[0,1])
            }
            if fade && size.width>28 && size.height>28 {
                c.blendMode = .destinationOut
                let gradient=Gradient(colors:[.black,.black.opacity(0)])
                c.fill(Path(CGRect(x:0,y:0,width:size.width,height:14)),with:.linearGradient(gradient,startPoint:.zero,endPoint:CGPoint(x:0,y:14)))
                c.fill(Path(CGRect(x:0,y:size.height-14,width:size.width,height:14)),with:.linearGradient(gradient,startPoint:CGPoint(x:0,y:size.height),endPoint:CGPoint(x:0,y:size.height-14)))
                c.fill(Path(CGRect(x:0,y:0,width:14,height:size.height)),with:.linearGradient(gradient,startPoint:.zero,endPoint:CGPoint(x:14,y:0)))
                c.fill(Path(CGRect(x:size.width-14,y:0,width:14,height:size.height)),with:.linearGradient(gradient,startPoint:CGPoint(x:size.width,y:0),endPoint:CGPoint(x:size.width-14,y:0)))
            }
        }
    }
}
