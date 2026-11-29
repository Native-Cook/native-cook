import Foundation

struct RebuildFundFrame {
    var prog = 0.18, night = 0.0, fund = 0.0, hit = 0.0, swap = 0.0
    var on = [Double](repeating: 0, count: 25)
    var orbs = [Double](repeating: -1, count: 7)
    var t = 0.0, cloud = 0.0, rain = 1.0
    var hx = 560.0, hy = 1360.0, hs = 0.27, ha = 0.0, roll = 0.0
}

/// The reference's pure loop, plus independent environmental and interactive gift clocks.
final class RebuildFundMotion {
    enum Mode { case auto, live, still }
    static let gifts = [0.7, 1.4, 2.1, 2.8, 3.5, 4.2, 4.9]
    static let groups = [[11,12,13],[1,3],[21,22,19],[15,16,18],[8,9,10,0],[2,4,6,7],[14,20,23,24]]
    static let panes: [[Double]] = [[410,600,483,659,1],[410,668,483,775,0],[490,560,552,659,1],[490,668,552,775,0],[572,560,648,659,1],[572,668,648,775,0],[655,600,768,659,1],[655,668,768,775,0],[168,650,232,812,2],[240,650,303,812,2],[310,650,348,812,2],[168,830,232,1018,0],[240,830,303,1018,0],[310,830,348,1018,0],[410,836,770,862,0],[410,868,515,1055,0],[520,878,578,1058,0],[582,868,688,1052,0],[692,868,742,1055,0],[875,800,935,842,0],[945,800,1010,842,0],[875,850,935,1000,0],[945,850,1010,1000,0],[5,842,32,1020,0],[38,842,64,1020,0]]
    static let none = 1e9, step = 0.82/7, edge = 1.4*asin(0.02)/Double.pi
    private(set) var mode = Mode.auto
    private(set) var held = true
    private(set) var out = RebuildFundMotion.frame(0)
    private var last: Double?, start: Double?
    private(set) var clock = 0.0
    private var t0 = 0.0, launch = [Double](repeating: none,count: 7)
    private var user = [Bool](repeating: false,count: 7), burstSeen = [Bool](repeating: false,count: 7)
    private var sched = 0, night = 0.0, swap = 0.0, back = none, from = RebuildFundFrame()
    private var fundSeen = false, touches = 0, idle = 0.0, watching = false
    var onLaunch: (() -> Void)?, onBurst: (() -> Void)?, onFunded: (() -> Void)?
    static func seg(_ t: Double,_ a: Double,_ b: Double) -> Double { min(1,max(0,(t-a)/(b-a))) }
    static func io(_ x: Double) -> Double { x < 0.5 ? 2*x*x : 1-pow(-2*x+2,2)/2 }
    static func oc(_ x: Double) -> Double { 1-pow(1-x,3) }
    static func smooth(_ x: Double) -> Double { x*x*(3-2*x) }
    /// Linear swap position; each copy owns one half, leaving both invisible at the midpoint.
    static func swapOut(_ x: Double) -> Double { x < 0.5 ? 1-smooth(min(1,max(0,2*x))) : 0 }
    static func swapIn(_ x: Double) -> Double { x > 0.5 ? smooth(min(1,max(0,2*x-1))) : 0 }
    static func swapAt(_ t: Double) -> Double { seg(t,5.4+edge-0.12,5.4+edge+0.12)*(1-seg(t,6.8-edge-0.12,6.8-edge+0.12)) }
    static func flick(_ a: Double) -> Double { a < 0 ? 0 : a > 1 ? 1 : (a < 0.33 ? 1 : a < 0.55 ? 0.3 : 1)*a }
    static func hit(_ age: Double) -> Double { let a=age+0.05; return a > 0 && a < 0.6 ? exp(-a*5) : 0 }
    static func nightAt(_ t: Double) -> Double { t < 0.2 ? 0 : t < 5.4 ? io(seg(t,0.2,5.4)) : t < 6.8 ? 1 : 1-io(seg(t,6.8,7.8)) }
    static func people(_ t: Double,_ f: inout RebuildFundFrame) {
        let k=seg(t,0,7.4), kk=1-pow(1-k,1.35), phase=t*Double.pi/0.55
        f.hs=0.27-kk*0.15; f.hx=560-kk*30+sin(phase)*5*f.hs
        f.hy=1360-kk*270-abs(sin(phase))*10*f.hs; f.roll=sin(phase)*0.018
        f.ha=t < 0.4 ? seg(t,0,0.4) : t < 6.6 ? 1 : 1-seg(t,6.6,7.3)
    }
    static func frame(_ time: Double) -> RebuildFundFrame {
        let t=time.truncatingRemainder(dividingBy: 8), rev=t >= 6.8 ? 1-io(seg(t,6.8,7.8)) : 1
        var f=RebuildFundFrame(); f.on[5]=1; f.on[17]=1; f.t=t; f.cloud=t
        for g in 0..<7 {
            let age=t-gifts[g]
            f.prog += step*oc(seg(age,0,0.45)); f.hit=max(f.hit,hit(age))
            f.orbs[g]=age >= 0 && age < 1 ? age : -1
            for (k,i) in groups[g].enumerated() { f.on[i]=flick((age-0.45-Double(k)*0.12)/0.25)*rev }
        }
        f.prog=t >= 6.8 ? 0.18+0.82*rev : min(1,f.prog); f.night=nightAt(t)
        f.fund=t > 5.4 && t < 6.8 ? sin(seg(t,5.4,6.8)*Double.pi) : 0
        f.swap=swapAt(t)
        people(t,&f); return f
    }
    private func resetGifts() {
        launch=Array(repeating: Self.none,count: 7); user=Array(repeating: false,count: 7)
        burstSeen=user; back=Self.none; fundSeen=false; sched=0
    }
    func reduced(_ enabled: Bool) {
        if enabled && mode != .still {
            mode = .still; clock=0; t0=0; night=0; swap=0; resetGifts(); watching=false
            out=giftFrame(true)
        } else if !enabled && mode == .still { mode = .auto; start=nil; last=nil }
    }
    private func takeOver(_ t: Double) {
        mode = .live; clock=0; t0=t; resetGifts()
        for g in 0..<7 where Self.gifts[g] <= t { launch[g]=Self.gifts[g]-t; burstSeen[g]=true }
        fundSeen=t >= 5.4; night=Self.nightAt(t)
        swap=Self.swapAt(t)
        if t >= 6.8 { back=6.8-t; from=Self.frame(6.8) }
    }
    private func nextGroup() -> Int? { launch.firstIndex(where: { $0 >= Self.none }) }
    private func lastLaunch() -> Double { launch.contains(where: { $0 >= Self.none }) ? Self.none : launch.max()! }
    func down(pill: Bool) {
        guard !held else { return }
        idle=0
        if mode == .auto { takeOver(start == nil ? 0 : ((last ?? start!)-start!).truncatingRemainder(dividingBy: 8)) }
        if mode != .still { touches += 1 }
        guard pill, back >= Self.none else { return }
        if let g=nextGroup() { launch[g]=clock; user[g]=true; watching=true; onLaunch?() }
        else if mode == .still && clock-lastLaunch() >= 1.9 { back=clock; from=out; watching=false }
    }
    func up() { guard !held else { return }; touches=max(0,touches-1); idle=0 }
    private func giftFrame(_ still: Bool) -> RebuildFundFrame {
        var f=RebuildFundFrame(); f.on[5]=1; f.on[17]=1
        for g in 0..<7 {
            let age=clock-launch[g]
            f.prog += Self.step*Self.oc(Self.seg(age,0,0.45))
            if !still { f.hit=max(f.hit,Self.hit(age)); f.orbs[g]=age >= 0 && age < 1 ? age : -1 }
            for (k,i) in Self.groups[g].enumerated() { f.on[i]=still ? Self.seg(age,0,0.3) : Self.flick((age-0.45-Double(k)*0.12)/0.25) }
        }
        let last=lastLaunch(), s=clock-last-0.5
        f.prog=min(1,f.prog); f.night=night; f.fund=last < Self.none && s > 0 && s < 1.4 ? sin(Double.pi*s/1.4) : 0
        f.swap=swap
        if still { f.rain=0 }
        else { let env=t0+clock; f.t=env.truncatingRemainder(dividingBy: 8); f.cloud=env; Self.people(f.t,&f) }
        return f
    }
    /// Releasing resets the timestamp: the next step advances no clock, including Reduce Motion.
    func release() { held=false; last=nil }
    /// Every clock holds at the first frame until the native scene gate releases it.
    func advance(_ now: Double, autoPlay: Bool) {
        let dt=last.map { min(0.05,max(0,now-$0)) } ?? 0; last=now
        if held { start=nil; out=mode == .still ? giftFrame(true) : Self.frame(0); return }
        if mode == .auto {
            if autoPlay { if start == nil { start=now }; out=Self.frame(now-start!); return }
            takeOver(0)
        }
        let still=mode == .still; clock += dt
        if still {
            while sched < 7 && clock >= Self.gifts[sched] {
                if let g=nextGroup() { launch[g]=Self.gifts[sched] }; sched += 1
            }
        }
        var f=giftFrame(still); let lastGift=lastLaunch(), since=clock-lastGift
        if lastGift < Self.none && since >= 0.5 && !fundSeen {
            fundSeen=true; if watching { onFunded?(); watching=false }
        }
        for g in 0..<7 where !still && user[g] && !burstSeen[g] && clock-launch[g] >= 0.45 { burstSeen[g]=true; onBurst?() }
        night=still ? Self.nightAt(min(clock,5.4)) : night+((f.prog-0.18)/0.82-night)*(1-exp(-dt/0.3))
        let target=lastGift < Self.none && since >= 0.5-0.12+Self.edge && back >= Self.none ? 1.0 : 0.0
        swap=target > swap ? min(target,swap+dt/0.24) : max(target,swap-dt/0.24)
        f.night=night; f.swap=swap
        if back < Self.none {
            let k=1-Self.io(Self.seg(clock-back,0,1))
            f.prog=0.18+(from.prog-0.18)*k; night=from.night*k; f.night=night; f.fund=from.fund*k; f.hit=0
            f.on=from.on.enumerated().map { $0.offset == 5 || $0.offset == 17 ? 1 : $0.element*k }; f.orbs=Array(repeating: -1,count: 7)
            if clock-back >= 1 {
                resetGifts(); night=0; if still { clock=0; swap=0 }
                f.prog=0.18; f.night=0; f.fund=0; f.on=giftFrame(still).on
                if !still && autoPlay && touches == 0 && idle >= 2 { mode = .auto; start=now; out=Self.frame(0); return }
            }
        }
        out=f; if still { return }
        if touches > 0 { idle=0; return }; idle += dt
        guard autoPlay, idle >= 2, back >= Self.none else { return }
        if lastGift < Self.none && since < 1.9 { return }
        if launch.allSatisfy({ $0 >= Self.none }) { mode = .auto; start=now; out=Self.frame(0); return }
        back=clock; from=f
    }
}

/// RN rfp-gate semantics, in seconds. Native readiness arms this only after the opening draw completes.
struct RebuildFundGate {
    enum Phase { case poster, revealing, shown }
    private(set) var phase = Phase.poster
    var armed = false
    private(set) var onTime = 0, sceneIn = 0.0
    static let timeout = 1.8
    private var startedAt: Double?
    private var last: Double?
    private var revealStartedAt = 0.0
    private(set) var inputStarted = false

    mutating func start(_ now: Double) {
        if startedAt == nil { startedAt = now }
    }

    mutating func requestInput() { inputStarted = true }

    func deadlinePassed(_ now: Double) -> Bool {
        startedAt.map { now - $0 >= Self.timeout } ?? false
    }

    mutating func step(_ now: Double) -> Bool {
        let start = startedAt ?? now
        startedAt = start
        let dt = last.map { now - $0 } ?? -1
        last = now
        if phase == .poster {
            onTime = armed && (0...0.05).contains(dt) ? onTime + 1 : 0
            if armed && (onTime >= 3 || inputStarted || now - start >= Self.timeout) {
                phase = .revealing
                revealStartedAt = now
            }
            return phase != .poster
        }
        sceneIn=min(1,max(0,(now-revealStartedAt)/0.2))
        if phase == .revealing && sceneIn >= 1 { phase = .shown }
        return true
    }
}
