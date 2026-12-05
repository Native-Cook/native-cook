import Foundation

struct RpgInventoryLiquidBubble {
    var x,y,speed,radius,phase,age: Float
}
struct RpgInventoryLiquidGlint { var x,y,age:Float }
struct RpgInventoryLiquidPop { var x,y,age,radius:Float }

/// Literal Float state and integration from StageFX PotionCanvasView.mm. The
/// neighbour springs use the same 1/240 s substeps, including pendulum edge kicks.
final class RpgInventoryLiquidEngine {
    private var random:RpgInventoryMT19937
    private(set) var tilt:Float=0
    private(set) var tiltSpeed:Float=0
    private(set) var heights=[Float](repeating:0,count:36)
    private(set) var speeds=[Float](repeating:0,count:36)
    private(set) var level:Float
    private(set) var glow:Float
    private(set) var aura:Float
    private(set) var time:Float=0
    private(set) var bubbles:[RpgInventoryLiquidBubble]=[]
    private(set) var glints:[RpgInventoryLiquidGlint]=[]
    private(set) var pops:[RpgInventoryLiquidPop]=[]
    private var lastVelocity:Float=0
    private(set) var bubbleClock:Float=0
    private(set) var glintClock:Float
    var lastDate:Date?
    var lastImpulse=Date.distantPast
    private var accumulator:Double=0
    init(seed:UInt32,level:Float=0.6,glow:Float=0.6,aura:Float=0,glintClock:Float?=nil) {
        random=RpgInventoryMT19937(seed:seed);self.level=level;self.glow=glow;self.aura=aura
        self.glintClock=glintClock ?? 0.4+Float(UInt32.random(in:0..<1000))/400
    }
    func slosh(_ force:Float) {
        tiltSpeed += force
        let phase=(random.unit()*2-1)*Float(Double.pi)
        for i in 0..<36 {
            let u=Float(i)/35
            speeds[i] += force*46*(sin(u*Float(Double.pi)*2+phase)*0.7+sin(u*Float(Double.pi)*3-phase)*0.3)
        }
    }
    func step(dt:Float,velocity:Float=0,level targetLevel:Float=0.6,glow targetGlow:Float=0.6,aura targetAura:Float=0,animating:Bool=false) {
        time += dt
        level=targetLevel+(level-targetLevel)*exp(-3.2*dt)
        glow=targetGlow+(glow-targetGlow)*exp(-5*dt)
        aura=targetAura+(aura-targetAura)*exp(-4*dt)
        let acceleration=max(-40000,min(40000,(velocity-lastVelocity)/dt));lastVelocity=velocity
        let omega:Float=2*Float(Double.pi)*1.45,damping:Float=0.11
        tiltSpeed += (-omega*omega*tilt-2*damping*omega*tiltSpeed+acceleration*0.0021)*dt
        tilt=max(-0.62,min(0.62,tilt+tiltSpeed*dt))
        let edgeKick=tiltSpeed*18*dt
        speeds[0] -= edgeKick*30;speeds[35] += edgeKick*30
        let substeps=max(1,Int(ceil(dt/(1/240))))
        let h=dt/Float(substeps)
        var next=[Float](repeating:0,count:36)
        for _ in 0..<substeps {
            for i in 0..<36 {
                let left=heights[max(i-1,0)],right=heights[min(i+1,35)]
                let force:Float=900*(left+right-2*heights[i])-26*heights[i]-3.2*speeds[i]
                speeds[i] += force*h;next[i]=max(-60,min(60,heights[i]+speeds[i]*h))
            }
            heights=next
        }
        if animating {
            bubbleClock -= dt
            if bubbleClock<=0 && bubbles.count<14 {
                bubbleClock=0.22+random.unit()*0.5
                bubbles.append(.init(x:random.unit()*2-1,y:0,speed:50+random.unit()*70,radius:4+random.unit()*9,phase:random.unit()*6.28,age:0))
            }
            glintClock -= dt
            if glintClock<=0 {
                glintClock=2.2+random.unit()*3
                glints.append(.init(x:0.22+random.unit()*0.3,y:0.2+random.unit()*0.4,age:0))
            }
        }
        for i in bubbles.indices {
            bubbles[i].y += bubbles[i].speed*dt;bubbles[i].speed += 30*dt;bubbles[i].age += dt
        }
        for i in pops.indices { pops[i].age += dt/0.28 }
        pops.removeAll { $0.age>=1 }
        for i in glints.indices { glints[i].age += dt }
        glints.removeAll { $0.age>0.9 }
    }
    /// The native view requests 60 Hz. A 120 Hz SwiftUI timeline must not integrate
    /// its damped springs twice as often, so presentation consumes fixed 60 Hz ticks.
    func advance(date:Date,velocity:Float,level:Float,glow:Float,aura:Float,animating:Bool,calm:Bool) {
        if calm { self.level=level;self.glow=glow;self.aura=aura;tilt=0;tiltSpeed=0;heights=[Float](repeating:0,count:36);speeds=heights;bubbles=[];pops=[];glints=[];lastDate=date;return }
        let elapsed=date.timeIntervalSince(lastDate ?? date.addingTimeInterval(-1/60));lastDate=date
        accumulator += max(0,min(1/24,elapsed))
        while accumulator+0.0000001>=1/60 {
            step(dt:Float(1)/60,velocity:velocity,level:level,glow:glow,aura:aura,animating:animating)
            accumulator -= 1/60
        }
    }
    /// Bubble crossings are handled during drawLiquid in the reference, after the
    /// step and before the glass passes. Return image-space bead centres and radii.
    func drawingBubbles(meta:SIMD4<Float>) -> [Float] {
        let left=meta.x*640,right=meta.y*640,span=right-left,center=(left+right)/2
        let floor=meta.w*768,base=(meta.w+(meta.z-meta.w)*level)*768,depth=max(floor-base,40)
        let x0=max(left-span*0.25,1),width=min(right+span*0.25,639)-x0
        var result:[Float]=[]
        for i in bubbles.indices {
            let b=bubbles[i],rise=max(0,min(1,b.y/depth))
            let r=b.radius*min(1,b.age/0.2)*(0.8+0.35*rise)
            let x=center+b.x*span*0.3+sin(time*2.6+b.phase)*(2+7*rise),y=floor-b.y
            let surface=base+(x-center)*tan(tilt)
            if y<surface+r {
                bubbles[i].speed = -1
                pops.append(.init(x:x,y:surface+2,age:0,radius:max(r,3)))
                let column=Int(((x-x0)/width*35).rounded())
                if column>=0 && column<36 { speeds[column] -= 10+r*2.2 }
            } else if r>=0.5 { result += [x,y,r] }
        }
        bubbles.removeAll { $0.speed<0 }
        return result
    }
    var drawingPops:[Float] { pops.flatMap { [$0.x,$0.y,$0.age,$0.radius] } }
    func alive(level target:Float,glow targetGlow:Float,aura targetAura:Float,animating:Bool) -> Bool {
        let energy=abs(tilt)+abs(tiltSpeed)*0.2+zip(heights,speeds).reduce(Float(0)) { $0+abs($1.0)*0.05+abs($1.1)*0.01 }
        return animating || abs(level-target)>0.001 || abs(glow-targetGlow)>0.002 || abs(aura-targetAura)>0.002 || energy>0.02 || !bubbles.isEmpty || !glints.isEmpty || !pops.isEmpty
    }
    func pause() { lastDate=nil;accumulator=0 }
}
