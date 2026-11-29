import Foundation

/// Numeric port of the approved cbe5634a6 motion and readiness gate. Time is in milliseconds.
final class PortraitBendGalleryMotion {
    private static let resumeGapNanos: UInt64 = 1_000_000_000
    static func milliseconds(_ nanos: UInt64) -> Double { Double(nanos)/1e9*1000 }
    struct Scene { var rot = 0.0, speed = 0.0, shift = 0.0, zoom = 0.0 }
    struct Frame { var a = Scene(), b: Scene?; var mix = 0.0, flash = 0.0, dust = 0.0, grain = 0.0, pill = 0.0 }
    struct Fade { var from: Scene, to: Scene; var at: Double }
    static let names = ["Inès, in rust", "Mara, champagne", "Lou, in tulle", "Noor, velvet"]
    static let numbers = [7, 12, 19, 23]
    static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    static func seg(_ x: Double, _ a: Double, _ b: Double) -> Double { clamp((x-a)/(b-a)) }
    static func mod(_ x: Double, _ n: Double = 4) -> Double { x-n*floor(x/n) }
    static func back(_ x: Double) -> Double { x <= 0 ? 0 : x >= 1 ? 1 : 1+2.1*pow(x-1,3)+1.1*pow(x-1,2) }
    static func ease(_ x: Double) -> Double { x < 0.5 ? 2*x*x : 1-pow(-2*x+2,2)/2 }
    static func rot(_ t: Double) -> Double { [0.9,2.9,4.9,6.9].reduce(0) { $0+back(seg(t,$1,$1+0.85)) } }
    static func speed(_ t: Double) -> Double { (rot(t)-rot(max(0,t-0.01)))/0.01 }
    static func loopFrame(_ t: Double, _ T: Double? = nil) -> Frame {
        let t = mod(t,8), T = mod(T ?? t,8), length = 0.505, end = exp(-6*0.505)
        var f = Frame(); f.a.rot = rot(t); f.a.speed = speed(t); f.dust = T; f.grain = mod(T*7,1)
        for a in [0.9,2.9,4.9,6.9] { let x = t-a-0.85*0.7; if x > 0 && x < length { f.flash = max(f.flash,(exp(-6*x)-end)/(1-end)) } }
        return f
    }
    static func stillFrame(_ time: Double) -> Frame {
        let t = mod(time,8); var n = 0.0, mix = 0.0
        for (i,a) in [0.9,2.9,4.9,6.9].enumerated() where t >= a { n = Double(i+1); mix = seg(t,a,a+0.3) }
        var f = Frame(); let fading = n > 0 && mix < 1
        f.a.shift = fading ? n-1 : mod(n)
        if fading { f.b = Scene(shift:n); f.mix = mix }; return f
    }
    static func caption(_ s: Scene) -> (Int,Double) { let n = floor(s.rot+0.5); return (Int(mod(n+s.shift)),1-clamp(abs(s.rot-n)*2.2)) }
    static func alphas(_ f: Frame) -> (Double,[Double]) {
        let za = f.a.zoom, zb = f.b?.zoom ?? za
        let ui = f.b == nil ? 1-za : (1-f.mix)*(1-za)+f.mix*(1-zb)
        var caps = [Double](repeating:0,count:4); let (ka,aa) = caption(f.a)
        if let b = f.b {
            let (kb,ab) = caption(b)
            if ka == kb { caps[ka] = aa*(1-f.mix)*(1-za)+ab*f.mix*(1-zb) }
            else { caps[ka] = aa*(1-clamp(f.mix/0.4))*(1-za); caps[kb] = ab*clamp((f.mix-0.6)/0.4)*(1-zb) }
        } else { caps[ka] = aa*ui }; return (ui <= 0.001 ? 0 : ui,caps)
    }
    var hold = true, started = false, armed = false
    var phase = 0, onTime = 0, reveal = 0.0, gateLast = -1.0
    private(set) var gateStart = -1.0
    private(set) var inputStarted = false
    func startGate(_ time: Double) { if gateStart < 0 { gateStart = time } }
    func beginInput(_ time: Double) {
        if hold { now = time; reanchorClock(UInt64((time*1e6).rounded())); hold = false; inputStarted = true }
    }
    private var lastFrameNanos: UInt64?
    func reanchorClock(_ frameTimeNanos: UInt64) { lastFrameNanos = frameTimeNanos }
    var now = 0.0, mode = 0, t = 0.0, T = 0.0
    var pos = 0.0, vel = 0.0, rv = 0.0, down = false, downAt = 0.0, grab = 0.0, lastTouch = 0.0
    var spring = false, target = 0.0, home = false, h0 = 0.0, h1 = 0.0, hAt = 0.0, hDur = 0.0
    var open = false, zFrom = 0.0, zAt = -1e9, seen = 0.0, tickAt = -1e9, ticks = 0, taps = 0, pill = 0.0
    var rmTouched = false, rmScene = Scene(), fade: Fade?, next: Scene?, out = Frame()
    func zoom() -> Double { zFrom+((open ? 1.0 : 0)-zFrom)*Self.ease(Self.seg(now,zAt,zAt+400)) }
    func setOpen(_ value: Bool) { if open != value { zFrom = zoom(); open = value; zAt = now; taps += 1 } }
    func setStill(_ on: Bool) {
        if on == (mode == 2) { return }; mode = on ? 2 : 0; t = 0; down = false; spring = false; home = false
        open = false; zFrom = 0; zAt = -1e9; rmTouched = false; rmScene = Scene(); fade = nil; next = nil
    }
    func fadeTo(_ scene: Scene) {
        if let f = fade, now-f.at < 300 { next = scene; rmScene = scene; return }
        fade = Fade(from:fade?.to ?? rmScene,to:scene,at:now); rmScene = scene
    }
    func tick() { if now-tickAt >= 100 { ticks += 1; tickAt = now } }
    func takeOver() {
        if mode == 0 { pos = Self.rot(t); vel = Self.speed(t); rv = vel; mode = 1; seen = floor(pos+0.5) }; home = false
    }
    func touchDown() {
        if hold { return }; down = true; downAt = now; lastTouch = now
        if mode == 2 {
            if !rmTouched { let f = Self.stillFrame(t); rmScene = f.b ?? f.a; fade = f.b.map { Fade(from:f.a,to:$0,at:now-f.mix*300) }; rmTouched = true }; return
        }; takeOver(); spring = false; grab = pos
    }
    func drag(_ dx: Double) { if hold { return }; lastTouch = now; if mode == 1 && !open { pos = grab-dx/246 } }
    func touchUp(_ vx: Double, _ dx: Double, _ moved: Bool) {
        if hold { return }; down = false; lastTouch = now
        if mode == 2 { if moved && !open && abs(dx) > 40 { var s = rmScene; s.shift += dx < 0 ? 1 : -1; fadeTo(s); tick() }; return }
        if mode != 1 { return }; vel = moved && !open ? -vx/246 : 0; target = floor(pos+vel*0.3+0.5); spring = true
    }
    func tap(_ x: Double, _ y: Double, _ pill: Bool) {
        if hold { return }; let centre = x >= 83.5 && x <= 309.5 && y >= 150 && y <= 661
        if mode == 2 {
            var s = rmScene
            if s.zoom > 0.5 { s.zoom = 0 } else if centre || pill { s.zoom = 1 } else { return }; fadeTo(s); taps += 1; return
        }
        if open { setOpen(false) } else if centre || pill { setOpen(true); target = floor(pos+0.5); spring = true }
    }
    func openGallery() { if hold { return }; touchDown(); tap(-1,-1,true); touchUp(0,0,false) }
    func adjust(_ d: Double) {
        if hold { return }; lastTouch = now
        if mode == 2 { touchDown(); down = false; var s = rmScene; s.shift += d; fadeTo(s); tick(); return }
        takeOver(); target = (spring ? target : floor(pos+0.5))+d; spring = true
    }
    func stepTouch(_ dt: Double) {
        let prev = pos
        if !down {
            if spring {
                let n = max(1,Int(ceil(dt*240))), h = dt/Double(n), w = 2*Double.pi/0.55
                for _ in 0..<n { vel += (-w*w*(pos-target)-2*0.75*w*vel)*h; pos += vel*h }
                if abs(pos-target)<1e-4 && abs(vel)<1e-3 { pos = target; vel = 0; spring = false }
            } else if home {
                let u = Self.seg(now,hAt,hAt+hDur*1000); pos = h0+(h1-h0)*Self.back(u)
                if u >= 1 { home = false; mode = 0; t = 0; pos = 0; rv = 0; return }
            }
        }
        let r = floor(pos+0.5); if r != seen { if down || spring { tick() }; seen = r }
        let inst = dt > 0 ? (pos-prev)/dt : 0; rv = down ? rv*0.5+inst*0.5 : inst
        if !down && !spring && !home && now-lastTouch >= 2000 {
            if open { setOpen(false); taps -= 1 }
            else if zoom() <= 0 {
                let to = 4*floor(pos/4+0.5)
                if abs(to-pos)<1e-6 { mode = 0; t = 0; pos = 0; rv = 0 }
                else { home = true; h0 = pos; h1 = to; hAt = now; hDur = 0.85+0.3*max(0,abs(to-pos)-1) }
            }
        }
    }
    func stepStill(_ loopElapsed: Double, _ autoPlay: Bool) -> Frame {
        if !rmTouched { if autoPlay { t = Self.mod(t+loopElapsed,8) }; return Self.stillFrame(t) }
        if let f = fade, now-f.at >= 300 { fade = next.map { Fade(from:f.to,to:$0,at:now) }; next = nil }
        if !down && fade == nil && now-lastTouch >= 2000 {
            if rmScene.zoom > 0 { var s = rmScene; s.zoom = 0; fadeTo(s) }
            else if Self.mod(rmScene.shift) != 0 { fadeTo(Scene()) }
            else { rmTouched = false; t = 0; rmScene = Scene(); return Self.stillFrame(0) }
        }
        return Frame(a:fade?.from ?? rmScene,b:fade?.to,mix:fade.map { Self.seg(now,$0.at,$0.at+300) } ?? 0)
    }
    func step(_ frameTimeNanos: UInt64, autoPlay: Bool) {
        let previous = started ? min(lastFrameNanos ?? frameTimeNanos,frameTimeNanos) : frameTimeNanos
        lastFrameNanos = frameTimeNanos; started = true
        let time = Self.milliseconds(frameTimeNanos)
        if hold { now = time; out = mode == 2 ? Self.stillFrame(0) : Self.loopFrame(0); out.pill = pill }
        else {
            let elapsed = (time-Self.milliseconds(previous))/1000, dt = min(0.05, elapsed)
            // Compare integer timestamps before rounding can move the 1 s boundary.
            let gapNanos = frameTimeNanos - previous
            let loopElapsed = gapNanos < Self.resumeGapNanos ? elapsed : gapNanos == Self.resumeGapNanos ? 1 : 0
            now = time
            if mode == 2 { out = stepStill(loopElapsed,autoPlay && phase == 2) }
            else {
                if mode == 1 { T = Self.mod(T+dt,8); stepTouch(dt) }
                else if autoPlay && phase == 2 { T = Self.mod(T+loopElapsed,8) }
                if mode == 0 { if autoPlay && phase == 2 { t = Self.mod(t+loopElapsed,8) }; out = Self.loopFrame(t,T) }
                else { out = Frame(a:Scene(rot:pos,speed:rv,zoom:zoom()),dust:T,grain:Self.mod(T*7,1)) }
            }; out.pill = pill
        }
        startGate(time)
        let gap = gateLast < 0 ? -1 : time-gateLast; gateLast = time
        if phase == 0 {
            if armed { onTime = gap >= 0 && gap <= 50 ? onTime+1 : 0; if onTime >= 3 || inputStarted || time-gateStart >= 1800 { phase = 1 } }; reveal = 0
        } else if phase == 1 {
            let k = reveal+min(max(gap,0),1000/60)/1000/0.2; reveal = k >= 1-1e-6 ? 1 : k
            if reveal == 1 { phase = 2 }
        }
        if phase == 2 { hold = false }
    }
}
