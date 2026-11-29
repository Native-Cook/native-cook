import Foundation

// #65 / ds-motion.ts: clocks are separate so grabbing the door never resets her pose.
struct DoorwaySplashFrame {
    var th = 0.0, dustT = 0.0, gx = 515.0, gy = 1000.0, gs = 0.34, ga = 0.0
    var roll = 0.0, swing = 0.0, breath = 1.0, stir = 0.0
    var flareP = 1.0, flareS = 0.0, flareX = 0.0, ring = 0.0, sw = 0.0, titleMul = 1.0
    var lens = 1.0, dust = 1.0
    var xf: Double { DoorwaySplashMotion.freeX(th) }
    var o: Double { min(1, max(0, (714 - xf) / 408)) }
    var open: Double { min(1, th / 1.4) }
}

final class DoorwaySplashMotion {
    static let loop = 6.0
    private static let resumeGapNanos: UInt64 = 1_000_000_000
    static func seg(_ t: Double, _ a: Double, _ b: Double) -> Double { min(1, max(0, (t-a)/(b-a))) }
    static func io(_ x: Double) -> Double { x < 0.5 ? 2*x*x : 1-pow(-2*x+2, 2)/2 }
    static func oc(_ x: Double) -> Double { 1-pow(1-x, 3) }
    static func smooth(_ x: Double) -> Double { x*x*(3-2*x) }
    static func freeX(_ th: Double) -> Double { 512 + (-206+408*cos(th))*1500/(1500+408*sin(th)) }
    static func curve(_ x: Double) -> Double { 1.4*oc(x)+0.06*sin(x * .pi)*x }
    static func theta(_ t: Double) -> Double {
        if t < 0.4 { return 0 }; if t < 1.9 { return curve(seg(t,0.4,1.9)) }
        if t < 5 { return 1.4 }; if t < 5.8 { return 1.4*(1-io(seg(t,5,5.8))) }; return 0
    }
    static func frame(_ t: Double, _ th: Double? = nil, still: Bool = false) -> DoorwaySplashFrame {
        var f = DoorwaySplashFrame(); f.th = th ?? theta(t); f.dustT = t; f.ring = t * .pi/6
        var k = 0.0
        if t >= 0.9 && t < 3.2 { k = io(seg(t,0.9,3.2))*0.75 }
        else if t >= 3.2 && t < 4.9 { k = 0.75+0.25*seg(t,3.2,4.9) }
        else if t >= 4.9 && t < 5.6 { k = 1+1.4*pow(seg(t,4.9,5.6),1.6) }
        f.gx = 515+25*k; f.gy = 1000+290*k; f.gs = 0.34+0.44*k
        f.ga = t < 0.75 ? 0 : t < 1.1 ? seg(t,0.75,1.1) : t < 5.25 ? 1 : t < 5.6 ? 1-seg(t,5.25,5.6) : 0
        if !still && t > 0.9 && t < 5.6 {
            let ph = max(0,t-0.9) * .pi/1.15
            f.gx += sin(ph)*6*f.gs; f.gy -= abs(sin(ph))*16*f.gs
            f.roll = sin(ph)*0.021; f.swing = sin(ph+0.6)*0.045
        }
        f.breath = still || t < 3.2 || t > 4.9 ? 1 : 1+0.14*sin((t-3.2)/1.7 * .pi*4)
        f.stir = still || t < 1.5 ? 0 : t < 4.9 ? min(1,(t-1.5)/1.2) : max(0,1-(t-4.9)/0.6)
        f.flareS = still ? 0 : smooth(seg(t,3.35,3.45))*(1-smooth(seg(t,4.55,4.65)))
        f.flareP = 1-f.flareS; f.flareX = seg(t,3.4,4.6)
        f.sw = seg(t,1.6,3); f.titleMul = t < 5.4 ? 1 : 1-seg(t,5.4,5.9)
        if still { f.lens = 0; f.dust = 0; f.ring = 0; f.dustT = 0 }
        return f
    }
    static func still(_ open: Bool) -> DoorwaySplashFrame { frame(open ? 3.2 : 0, open ? 1.4 : 0, still: true) }
    enum Mode { case auto, live, still }
    enum Driver { case follow, tween, drag, spring, hold }
    var mode = Mode.auto, driver = Driver.hold
    var t = 0.0, pt = 0.0, th = 0.0, velocity = 0.0, clock = 0.0, ring = 0.0
    var ringOff = 0.0, dustOff = 0.0, idle = 0.0
    private var lastFrameNanos: UInt64?
    var playing = false, fresh = false, touching = false, armed = true
    var tw0 = 0.0, tw1 = 0.0, twDur = 1.0, twAge = 0.0, twOpen = false, target = 0.0, edge0 = 714.0
    var fade = 0.0, fadeOpen = true, fadeWait = 0.4
    var onThud: (() -> Void)?, onStep: (() -> Void)?
    var out = DoorwaySplashFrame()
    func reduced(_ enabled: Bool) {
        if enabled && mode != .still { mode = .still; fade = 0; fadeOpen = true; fadeWait = 0.4 }
        else if !enabled && mode == .still { mode = .auto; t = 0; lastFrameNanos = nil; ringOff = 0; dustOff = 0 }
    }
    func takeOver() {
        guard mode == .auto else { return }; mode = .live; pt = t; th = Self.theta(t)
        playing = t >= 0.4 && t < 5.9; driver = t >= 0.4 && t < 1.9 ? .follow : .hold
        clock = t+dustOff; ring = t * .pi/6+ringOff; velocity = 0; fresh = true; armed = th < 1.39
    }
    func tween(_ to: Double, _ duration: Double, _ opening: Bool = false) {
        driver = .tween; tw0 = th; tw1 = to; twDur = max(0.05,duration); twAge = 0; twOpen = opening
    }
    var opening: Bool {
        if driver == .follow { return true }; if driver == .tween { return tw1 > tw0 }
        if driver == .spring { return target > 0 }; return th > 0.7
    }
    func openDoor() {
        if !(playing && pt > 0.75 && pt < 5.6) {
            var a = 0.0, b = 1.0
            for _ in 0..<24 { let m = (a+b)/2; if Self.curve(m) < th { a = m } else { b = m } }
            pt = th <= 0 ? 0.4 : 0.4+1.5*a; playing = true
            if pt < 1.9 && abs(Self.theta(pt)-th) < 0.02 { driver = .follow; return }
        }
        tween(1.4,1.5*(1-th/1.4),true)
    }
    func tap() {
        if mode == .still { fadeOpen.toggle(); fadeWait = 0; return }
        takeOver(); let first = fresh; fresh = false; idle = 0
        if !first && opening { tween(0,0.8*th/1.4) } else { openDoor() }
    }
    func down() { touching = true; idle = 0; takeOver() }
    func up() { touching = false; idle = 0 }
    func dragStart() {
        guard mode == .live else { return }; fresh = false; driver = .drag; edge0 = Self.freeX(th); velocity = 0
    }
    func drag(_ dx: Double) {
        guard driver == .drag else { return }
        let lo = Self.freeX(1.4), x = edge0+dx/(568.0/1024)
        let q = min(714,max(lo,x)); var a = 0.0, b = Double.pi/2
        for _ in 0..<28 { let m = (a+b)/2; if Self.freeX(m) > q { a = m } else { b = m } }
        th = (a+b)/2
        if x > 714 { th -= 0.08*(1-exp(-(x-714)/120)) }
        if x < lo { th += 0.08*(1-exp(-(lo-x)/120)) }
    }
    func release(_ vx: Double) {
        guard driver == .drag else { return }
        velocity = -vx/((714-Self.freeX(1.4))*568/1024)*1.4
        let open = vx < -300 || (vx <= 300 && th > 0.7)
        driver = .spring; target = open ? 1.4 : 0
        if open && !(playing && pt > 0.75 && pt < 5.6) { pt = 0.75; playing = true }
    }
    func advance(_ frameTimeNanos: UInt64, autoPlay: Bool) {
        let previous = min(lastFrameNanos ?? frameTimeNanos, frameTimeNanos)
        let gapNanos = frameTimeNanos - previous
        let elapsed = Double(frameTimeNanos)/1e9 - Double(previous)/1e9
        let dt = min(0.1, elapsed)
        lastFrameNanos = frameTimeNanos
        if mode == .still {
            if fadeWait > 0 { fadeWait = max(0,fadeWait-dt) }
            else { fade = min(1,max(0,fade+(fadeOpen ? dt/0.4 : -dt/0.4))) }
            out = Self.still(false); return
        }
        if mode == .auto {
            // Skip long gaps in autoplay. Interaction and still fades use the capped step.
            if autoPlay && gapNanos <= Self.resumeGapNanos {
                let loopElapsed = gapNanos == Self.resumeGapNanos ? 1 : elapsed
                t = (t+loopElapsed).truncatingRemainder(dividingBy: Self.loop)
            }
            out = Self.frame(t); out.ring += ringOff; out.dustT += dustOff; return
        }
        clock += dt; ring += dt * .pi/6
        let shut = !opening && pt > 0.4 && Self.frame(pt).gy <= 1064
        if playing && !shut {
            let before = pt; pt = min(5.9,pt+dt)
            for n in 1..<5 { let s = 0.9+Double(n)*1.15; if s < 5.6 && before < s && pt >= s { onStep?() } }
            if pt >= 5.9 { playing = false }
        }
        let before = th
        switch driver {
        case .follow: th = pt >= 1.9 ? 1.4 : Self.theta(pt); if pt >= 1.9 { driver = .hold }
        case .tween:
            twAge += dt; let x = Self.seg(twAge,0,twDur)
            th = tw0+(tw1-tw0)*(twOpen ? Self.oc(x) : Self.io(x)); if x >= 1 { driver = .hold }
        case .spring:
            let w = 2 * Double.pi/0.45, h = min(dt,1.0/30)
            velocity += (-w*w*(th-target)-1.6*w*velocity)*h; th += velocity*h
            if abs(th-target) < 0.0005 && abs(velocity) < 0.01 { th = target; velocity = 0; driver = .hold }
        default: break
        }
        if armed && before < 1.399 && th >= 1.399 { onThud?(); armed = false }; if th < 0.7 { armed = true }
        if shut && th <= 0.0005 && driver == .hold { pt = 0; playing = false }
        if !touching { idle += dt }
        if autoPlay && !touching && idle >= 2 && !playing {
            if th > 0.0005 && driver == .hold { tween(0,0.8*th/1.4) }
            else if th <= 0.0005 && driver == .hold {
                mode = .auto; t = 0; th = 0; ringOff = ring; dustOff = clock
                out = Self.frame(0); out.ring = ring; out.dustT = clock; return
            }
        }
        out = Self.frame(pt,th); out.dustT = clock; out.ring = ring
    }
}
