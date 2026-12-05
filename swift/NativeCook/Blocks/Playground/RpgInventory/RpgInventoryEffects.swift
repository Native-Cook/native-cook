import SwiftUI

struct RpgInventoryMeter: View, Animatable {
    var value: Double
    var calm: Bool
    var animatableData: Double { get { value } set { value = newValue } }
    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval:1/60,paused:calm)) { clock in
                Rectangle().fill(.white).colorEffect(ShaderLibrary.rpgInventoryMeter(.float2(g.size),.float(calm ? 0 : clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:16)),.float(value)))
            }
        }.shadow(color:RpgInventoryStyle.azure.opacity(0.2),radius:6)
        .accessibilityLabel("Experience \(Int(value*100)) percent")
    }
}
struct RpgInventorySeal: View {
    var calm: Bool
    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval:1/60,paused:calm)) { clock in
                Rectangle().fill(.white).colorEffect(ShaderLibrary.rpgInventorySeal(.float2(g.size),.float(calm ? 0 : clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:16))))
            }
        }.allowsHitTesting(false)
    }
}
struct RpgInventorySheen: View {
    var calm: Bool
    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval:1/60,paused:calm)) { clock in
                Rectangle().fill(.white).colorEffect(ShaderLibrary.rpgInventorySheen(.float2(g.size),.float(calm ? 0 : clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:16))))
            }
        }.allowsHitTesting(false)
    }
}
struct RpgInventoryAtmosphere: View {
    var calm: Bool
    var burst: Date
    var point: CGPoint
    var body: some View {
        TimelineView(.animation(minimumInterval:1/30,paused:calm)) { clock in
            let t = calm ? 0 : clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:16)
            let age = clock.date.timeIntervalSince(burst)
            Canvas { context,size in
                for i in 0..<44 {
                    let seed = Double(i)*12.9898
                    let u = sin(seed)*43758.5453, v = sin(seed+21)*12515.125
                    let x = (u-floor(u))*size.width+sin(t * .pi/8+Double(i))*5
                    let y = (v-floor(v))*size.height+sin(t * .pi/8+Double(i)*2)*14
                    let r = 0.7+Double(i%3)*0.6
                    let alpha = 0.08+0.19*(0.5+0.5*sin(t * .pi/4+Double(i)))
                    context.fill(Path(ellipseIn:CGRect(x:x,y:y,width:r*2,height:r*2)),with:.color(RpgInventoryStyle.color("8FD0FF").opacity(alpha)))
                }
                if !calm && age >= 0 && age < 0.8 {
                    let e = 1-pow(1-age/0.8,3), center = point
                    context.blendMode = .plusLighter
                    context.stroke(Path(ellipseIn:CGRect(x:center.x-e*34,y:center.y-e*34,width:e*68,height:e*68)),with:.color(RpgInventoryStyle.color("8FD8FF").opacity((1-e)*0.9)),lineWidth:2)
                    for i in 0..<18 {
                        let a = Double(i) * .pi/9, r = 15+e*55
                        let p = CGPoint(x:center.x+cos(a)*r,y:center.y+sin(a)*r)
                        context.fill(Path(ellipseIn:CGRect(x:p.x,y:p.y,width:2,height:2)),with:.color(.white.opacity(1-e)))
                    }
                }
            }
        }.allowsHitTesting(false)
    }
}
// Original MagicCanvasView bloom, twelve breathing wedges and lens stars.
struct RpgInventoryRays: View {
    var tint: Color
    var calm: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval:1/30,paused:calm)) { clock in
            let t = calm ? 0 : clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:16)
            Canvas { c,s in
                let o = CGPoint(x:s.width/2,y:200), reach:CGFloat=170
                c.blendMode = .plusLighter
                c.fill(Path(ellipseIn:CGRect(x:o.x-reach,y:o.y-reach,width:reach*2,height:reach*2)),with:.radialGradient(Gradient(stops:[.init(color:tint.opacity(0.5),location:0),.init(color:tint.opacity(0.28),location:0.35),.init(color:.clear,location:1)]),center:o,startRadius:0,endRadius:reach))
                c.drawLayer { rays in
                    rays.addFilter(.blur(radius:4))
                    for i in 0..<12 {
                        let k=Double(i), a=k*0.5236+t*0.06*(i%2 == 0 ? -1.0 : 1.0)
                        let spread=0.035+0.025*sin(t*0.9+k*1.7)
                        let length=reach*(1+0.4*sin(t*0.6+k*2.3))
                        var wedge=Path();wedge.move(to:o)
                        wedge.addLine(to:CGPoint(x:o.x+cos(a-spread)*length,y:o.y+sin(a-spread)*length))
                        wedge.addLine(to:CGPoint(x:o.x+cos(a+spread)*length,y:o.y+sin(a+spread)*length));wedge.closeSubpath()
                        rays.fill(wedge,with:.radialGradient(Gradient(colors:[tint.opacity(0.5*(0.45+0.35*sin(t*1.3+k*0.9))),.clear]),center:o,startRadius:0,endRadius:reach*1.5))
                    }
                }
                for i in 0..<22 {
                    let seed=Double(i)*1.731, age=(t*0.65+seed).truncatingRemainder(dividingBy:1.5)/1.5
                    let a=seed*4, d=reach*(0.7+0.3*abs(sin(seed)))*0.85
                    let center=CGPoint(x:o.x+cos(a)*d,y:o.y+sin(a)*d*0.7)
                    let r=(2+abs(sin(seed))*4.5)*sin(age * .pi)
                    RpgInventorySpark.draw(&c,center:center,radius:max(0,r),tint:tint,alpha:sin(age * .pi))
                }
            }
        }.allowsHitTesting(false)
    }
}
struct RpgInventorySpark {
    static func draw(_ c:inout GraphicsContext,center:CGPoint,radius:CGFloat,tint:Color,alpha:Double) {
        guard radius>0.1 else { return }
        c.fill(Path(ellipseIn:CGRect(x:center.x-radius*2.6,y:center.y-radius*2.6,width:radius*5.2,height:radius*5.2)),with:.radialGradient(Gradient(colors:[tint.opacity(0.45*alpha),.clear]),center:center,startRadius:0,endRadius:radius*2.6))
        var star=Path();let r=radius
        star.move(to:CGPoint(x:center.x,y:center.y-r*2.1))
        star.addQuadCurve(to:CGPoint(x:center.x+r*1.5,y:center.y),control:center)
        star.addQuadCurve(to:CGPoint(x:center.x,y:center.y+r*2.1),control:center)
        star.addQuadCurve(to:CGPoint(x:center.x-r*1.5,y:center.y),control:center)
        star.addQuadCurve(to:CGPoint(x:center.x,y:center.y-r*2.1),control:center)
        c.fill(star,with:.color(.white.opacity(alpha)))
    }
}

struct RpgInventoryHaze: View {
    var calm: Bool
    var body: some View {
        GeometryReader { g in
            TimelineView(.animation(minimumInterval:1/30,paused:calm)) { clock in
                Rectangle().fill(.white).colorEffect(ShaderLibrary.rpgInventoryHaze(.float2(g.size),.float(calm ? 0 : clock.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:16))))
            }
        }.allowsHitTesting(false)
    }
}

struct RpgInventoryReveal: ViewModifier {
    var entered: Bool
    var delay: Double
    var y: CGFloat
    var scale: CGFloat
    var calm: Bool
    func body(content: Content) -> some View {
        content.opacity(entered || calm ? 1 : 0.25)
            .scaleEffect(entered || calm ? 1 : scale)
            .offset(y:entered || calm ? 0 : y)
            .animation(calm ? nil : .spring(response:0.34,dampingFraction:0.88).delay(entered ? delay : 0),value:entered)
    }
}
