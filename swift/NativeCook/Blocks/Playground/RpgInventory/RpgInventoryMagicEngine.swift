import Foundation

/// Native StageFX MT19937 and particle equations. All integration values stay Float,
/// as in MagicCanvasView.mm; the optional seed lets QA compare both engines.
struct RpgInventoryMT19937 {
    private var words: [UInt32]
    private var index = 624
    init(seed: UInt32) {
        words=[UInt32](repeating:0,count:624);words[0]=seed
        for i in 1..<624 { words[i]=1812433253 &* (words[i-1] ^ (words[i-1] >> 30)) &+ UInt32(i) }
    }
    mutating func word() -> UInt32 {
        if index>=624 {
            for i in 0..<624 {
                let y=(words[i]&0x80000000)|(words[(i+1)%624]&0x7fffffff)
                words[i]=words[(i+397)%624] ^ (y>>1) ^ (y&1 != 0 ? 0x9908b0df : 0)
            }
            index=0
        }
        var y=words[index];index += 1
        y ^= y>>11;y ^= (y<<7)&0x9d2c5680;y ^= (y<<15)&0xefc60000;y ^= y>>18
        return y
    }
    mutating func unit() -> Float { min(Float(word())/4294967296,0.9999999403953552) }
}

struct RpgInventoryMagicSpark {
    var x,y,vx,vy,life,age,size,spin: Float
    var kind: Int
}
struct RpgInventoryMagicRing {
    var x,y,age,life,radius: Float
}
struct RpgInventoryMagicOptions: Equatable {
    var width,height: Float
    var originX: Float = 0.5
    var originY: Float = 0.3
    var reach: Float = 180
    var intensity: Float = 0
    var dust: Float = 0
    var sparkle: Float = 1
    var color = SIMD3<Float>(0.28627452,0.76862746,1)
    var calm = false
}

final class RpgInventoryMagicEngine {
    private var random: RpgInventoryMT19937
    private(set) var time: Float = 0
    private(set) var intensity: Float = 0
    private(set) var color: SIMD3<Float>
    private(set) var sparkClock: Float = 0
    private(set) var moteClock: Float = 0
    private(set) var dustClock: Float = 0
    private(set) var sparks: [RpgInventoryMagicSpark] = []
    private(set) var rings: [RpgInventoryMagicRing] = []
    private var seeded = false
    var lastDate: Date?
    var lastBurst = Date.distantPast

    init(color: SIMD3<Float>,seed:UInt32) { self.color=color;random=RpgInventoryMT19937(seed:seed) }
    func burst(x:Float,y:Float,power:Float,calm:Bool) {
        guard !calm else { return }
        for _ in 0..<max(0,Int(46*power)) {
            let a=random.unit()*6.2832
            let v=(90+random.unit()*260)*(0.6+0.4*power)
            sparks.append(.init(x:x,y:y,vx:cos(a)*v,vy:sin(a)*v,life:0.7+random.unit()*0.6,age:0,size:2.5+random.unit()*5,spin:random.unit()*3,kind:random.unit()<0.55 ? 1 : 0))
        }
        rings.append(.init(x:x,y:y,age:0,life:0.62,radius:70*(0.5+0.5*power)))
        rings.append(.init(x:x,y:y,age:-0.09,life:0.7,radius:110*(0.5+0.5*power)))
    }
    func step(dt:Float,options o:RpgInventoryMagicOptions) {
        time += dt
        let k:Float=1-exp(-5*dt)
        color += (o.color-color)*k
        intensity=o.intensity+(intensity-o.intensity)*exp(-(o.intensity>intensity ? 3.6 : 5)*dt)
        let ox=o.width*o.originX,oy=o.height*o.originY
        if !o.calm && intensity>0.02 && o.sparkle>0.01 {
            sparkClock -= dt*intensity*o.sparkle
            while sparkClock<=0 {
                sparkClock += 0.07
                let a=random.unit()*6.2832,d=(0.7+0.3*sqrt(random.unit()))*o.reach*0.85
                sparks.append(.init(x:ox+cos(a)*d,y:oy+sin(a)*d*0.7,vx:0,vy:-6,life:0.6+random.unit()*0.9,age:0,size:2+random.unit()*4.5,spin:random.unit()*3,kind:1))
            }
            moteClock -= dt*intensity*o.sparkle
            while moteClock<=0 {
                moteClock += 0.12
                sparks.append(.init(x:ox+(random.unit()*2-1)*o.reach,y:oy+o.reach*(0.2+random.unit()*0.6),vx:(random.unit()*2-1)*6,vy:-(18+random.unit()*26),life:1.8+random.unit()*1.4,age:0,size:1+random.unit()*1.6,spin:0,kind:0))
            }
        }
        if !o.calm && o.dust>0.01 && o.width>1 && o.height>1 {
            if !seeded {
                seeded=true
                for _ in 0..<Int(o.width*o.height/9000*o.dust) {
                    sparks.append(.init(x:random.unit()*o.width,y:random.unit()*o.height,vx:(random.unit()*2-1)*5,vy:-(3+random.unit()*9),life:4+random.unit()*5,age:random.unit()*3,size:0.4+random.unit()*0.85,spin:random.unit()*6.28,kind:2))
                }
            }
            dustClock -= dt*o.dust*o.width*o.height/400000
            while dustClock<=0 {
                dustClock += 0.1
                sparks.append(.init(x:random.unit()*o.width,y:random.unit()*o.height,vx:(random.unit()*2-1)*5,vy:-(3+random.unit()*9),life:4+random.unit()*5,age:0,size:0.4+random.unit()*0.85,spin:random.unit()*6.28,kind:2))
            }
        }
        for i in sparks.indices {
            sparks[i].age += dt
            sparks[i].x += sparks[i].vx*dt;sparks[i].y += sparks[i].vy*dt
            if sparks[i].kind == 1 && (abs(sparks[i].vx)>20 || abs(sparks[i].vy)>20) {
                let drag=exp(-3.2*dt)
                sparks[i].vx *= drag;sparks[i].vy=sparks[i].vy*drag+40*dt
            }
        }
        sparks.removeAll { $0.age >= $0.life }
        for i in rings.indices { rings[i].age += dt }
        rings.removeAll { $0.age >= $0.life }
    }
    func alive(options o:RpgInventoryMagicOptions) -> Bool {
        let delta=abs(o.color.x-color.x)+abs(o.color.y-color.y)+abs(o.color.z-color.z)
        return delta>0.004 || abs(intensity-o.intensity)>0.003 || !sparks.isEmpty || !rings.isEmpty || (!o.calm && (intensity>0.005 || o.intensity>0 || o.dust>0.01))
    }
}
