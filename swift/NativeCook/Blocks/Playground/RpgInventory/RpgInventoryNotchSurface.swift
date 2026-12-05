import SwiftUI

private final class RpgInventoryNotchEngine {
    var width,depth:Float
    var center:Float=0
    private var widthSpeed:Float=0,depthSpeed:Float=0,centerSpeed:Float=0
    private var primed=false
    private(set) var time:Float=0
    private var accumulator:Double=0
    private var lastDate:Date?
    init(width:CGFloat,depth:CGFloat) { self.width=Float(width);self.depth=Float(depth) }
    func step(date:Date,width targetWidth:CGFloat,depth targetDepth:CGFloat,center targetCenter:CGFloat,calm:Bool,shimmer:Bool) -> Bool {
        let w=Float(targetWidth),d=Float(targetDepth),cx=Float(targetCenter)
        if !primed { center=cx;primed=true }
        if calm { width=w;depth=d;center=cx;return false }
        accumulator += max(0,min(1/24,date.timeIntervalSince(lastDate ?? date.addingTimeInterval(-1/120))));lastDate=date
        while accumulator+0.0000001>=1/120 {
            let dt:Float=1/120
            widthSpeed += (260*(w-width)-25*widthSpeed)*dt;width += widthSpeed*dt
            depthSpeed += (260*(d-depth)-25*depthSpeed)*dt;depth += depthSpeed*dt
            centerSpeed += (220*(cx-center)-24*centerSpeed)*dt;center += centerSpeed*dt
            time += dt;accumulator -= 1/120
        }
        let motion=abs(widthSpeed)+abs(depthSpeed)+abs(centerSpeed)+abs(width-w)+abs(depth-d)+abs(center-cx)
        if motion<0.02 { width=w;depth=d;center=cx }
        let alive=shimmer || motion>=0.02
        if !alive { lastDate=nil;accumulator=0 }
        return alive
    }
}

/// Literal NotchCanvasView draw order and Float springs. The source's cyan edge
/// is two additive radial strokes, not an ambient shadow around a rounded panel.
struct RpgInventoryNotchSurface: View {
    var width:CGFloat
    var depth:CGFloat
    var edge:CGFloat
    var radius:CGFloat
    var center:CGFloat?
    var hanging=false
    var glow:Double
    var fillTop:String
    var fillBottom:String
    var stroke:String
    var shimmer=true
    @Environment(\.accessibilityReduceMotion) private var calm
    @State private var engine:RpgInventoryNotchEngine
    @State private var running=true
    init(width:CGFloat,depth:CGFloat,edge:CGFloat,radius:CGFloat,center:CGFloat?=nil,hanging:Bool=false,glow:Double,fillTop:String,fillBottom:String,stroke:String,shimmer:Bool=true) {
        self.width=width;self.depth=depth;self.edge=edge;self.radius=radius;self.center=center;self.hanging=hanging;self.glow=glow;self.fillTop=fillTop;self.fillBottom=fillBottom;self.stroke=stroke;self.shimmer=shimmer
        _engine=State(initialValue:RpgInventoryNotchEngine(width:width,depth:depth))
    }
    var body:some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval:1/120,paused:calm || !running)) { clock in
                let alive=engine.step(date:clock.date,width:width,depth:depth,center:center ?? g.size.width/2,calm:calm,shimmer:shimmer)
                Canvas(opaque:false,colorMode:.nonLinear,rendersAsynchronously:false) { context,size in
                    let currentWidth=CGFloat(engine.width),currentDepth=CGFloat(engine.depth)
                    let l:CGFloat=0.75,r=size.width-0.75,b=size.height-0.75
                    let corner=min(radius,min((r-l)/2,(b-edge)/2))
                    var cx=CGFloat(engine.center)
                    if !hanging {
                        if r-l<2*corner+currentWidth+28 { cx=size.width/2 }
                        else { cx=max(l+corner+currentWidth/2+14,min(r-corner-currentWidth/2-14,cx)) }
                    }
                    let shape=RpgInventoryNotch(width:currentWidth,depth:currentDepth,radius:radius,center:cx,hanging:hanging,edgeOverride:edge)
                    let path=shape.path(in:CGRect(origin:.zero,size:size))
                    let top=RpgInventoryStyle.color(fillTop),bottom=RpgInventoryStyle.color(fillBottom)
                    let fill:GraphicsContext.Shading
                    if hanging {
                        fill = .linearGradient(Gradient(stops:[.init(color:top.opacity(0),location:0),.init(color:top,location:0.5),.init(color:bottom,location:1)]),startPoint:.zero,endPoint:CGPoint(x:0,y:edge+currentDepth))
                    } else {
                        fill = .linearGradient(Gradient(colors:[top,bottom]),startPoint:CGPoint(x:0,y:edge-currentDepth),endPoint:CGPoint(x:0,y:b))
                    }
                    context.fill(path,with:fill)
                    context.stroke(path,with:.color(RpgInventoryStyle.color(stroke)),lineWidth:1)
                    let sweep=shimmer && !calm ? sin(CGFloat(engine.time)*0.7)*max(currentWidth,60)*0.4 : 0
                    let lightY=hanging ? edge+currentDepth : edge-currentDepth*0.5
                    let lightCenter=CGPoint(x:cx+sweep,y:lightY)
                    let azure=RpgInventoryStyle.azure
                    let hot=Color(.sRGB,red:46.0/255+(1-46.0/255)*0.55,green:168.0/255+(1-168.0/255)*0.55,blue:1)
                    let light=GraphicsContext.Shading.radialGradient(Gradient(stops:[.init(color:hot,location:0),.init(color:azure.opacity(0.75),location:0.45),.init(color:azure.opacity(0),location:1)]),center:lightCenter,startRadius:0,endRadius:max(currentWidth*1.25,110))
                    context.blendMode = .plusLighter
                    if glow>0.01 {
                        context.drawLayer { blur in
                            blur.addFilter(.blur(radius:6));blur.opacity=glow*0.8
                            blur.stroke(path,with:light,lineWidth:5)
                        }
                    }
                    context.blendMode = .normal
                    context.opacity=min(1,max(0,glow*2.2))
                    context.stroke(path,with:light,lineWidth:1.3)
                }.clipped()
                .onChange(of:alive,initial:true) { _,value in running=value }
                .onChange(of:width) { _,_ in running=true }
                .onChange(of:depth) { _,_ in running=true }
                .onChange(of:center) { _,_ in running=true }
                .onChange(of:shimmer) { _,_ in running=true }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
