import Foundation

/// Timeline and curves of the Fab Compose Dialog loop: the same numbers as the React Native and Kotlin versions.
enum FabComposeDialogMotion {
    /// The ghost finger lands on the + button.
    static let tapOpen = 1.3
    /// First letter of the sample, and seconds per letter.
    static let typeStart = 2.1
    static let char = 0.11
    /// The ghost finger lands on Add.
    static let tapAdd = 4.7
    /// The new row starts to slide in.
    static let insert = 4.9
    static let insertFor = 0.5
    /// The list fades out, is put back to five rows at `swap`, and is back by `fadeIn`.
    static let fadeOut = 7.9
    static let swap = 8.2
    static let fadeIn = 8.5

    static let sample = "Call the dentist"
    static let resumeAfter = 2.0

    static func clamp01(_ x: Double) -> Double { min(max(x, 0), 1) }

    /// 0 at `a`, 1 at `b`.
    static func seg(_ t: Double, _ a: Double, _ b: Double) -> Double { clamp01((t - a) / (b - a)) }

    static func easeOut(_ p: Double) -> Double {
        let q = 1 - clamp01(p)
        return 1 - q * q * q
    }

    static func easeInOut(_ p: Double) -> Double {
        let x = clamp01(p)
        return x < 0.5 ? 4 * x * x * x : 1 - pow(-2 * x + 2, 3) / 2
    }

    /// Step response of the morph's spring (stiffness 120, damping 18, mass 1), `tau` seconds after it was released.
    static func spring(_ tau: Double) -> Double {
        guard tau > 0 else { return 0 }
        let decay = 9.0
        let omega = 6.245
        return 1 - exp(-decay * tau) * (cos(omega * tau) + (decay / omega) * sin(omega * tau))
    }

    /// How open the dialog is at loop time `t`.
    static func morph(at t: Double) -> Double {
        if t < tapOpen { return 0 }
        if t < tapAdd { return spring(t - tapOpen) }
        return 1 - spring(t - tapAdd)
    }

    /// How far the new row is in at loop time `t`.
    static func inserted(at t: Double) -> Double {
        t >= swap ? 0 : easeInOut(seg(t, insert, insert + insertFor))
    }

    static func listAlpha(at t: Double) -> Double {
        t < swap ? 1 - easeInOut(seg(t, fadeOut, swap)) : easeInOut(seg(t, swap, fadeIn))
    }

    static func typed(at t: Double) -> Int {
        if t < typeStart || t > tapAdd + 0.8 { return 0 }
        return min(sample.count, Int(floor((t - typeStart) / char)) + 1)
    }

    /// 0…1…0 around a ghost tap that lands at `at`.
    static func press(_ t: Double, at: Double) -> Double {
        t < at ? seg(t, at - 0.1, at) : 1 - seg(t, at, at + 0.16)
    }

    static func ghostAlpha(_ t: Double, at: Double) -> Double {
        t < at ? easeOut(seg(t, at - 0.5, at - 0.2)) : 1 - seg(t, at + 0.1, at + 0.4)
    }

    /// How far the ghost finger still has to travel to a tap that lands at `at` (1 → 0).
    static func ghostTravel(_ t: Double, at: Double) -> Double {
        1 - easeOut(seg(t, at - 0.5, at - 0.1))
    }
}

/// Where things are on this screen.
struct FabComposeDialogLayout {
    static let fab = 56.0
    static let dialogHeight = 188.0
    static let row = 52.0

    var size: CGSize
    var fabCenter: CGPoint
    var center: CGPoint
    var dialogWidth: Double
    var addCenter: CGPoint

    init(size: CGSize, bottomInset: Double) {
        self.size = size
        dialogWidth = min(size.width - 64, 320)
        fabCenter = CGPoint(x: size.width - 20 - 28, y: size.height - max(bottomInset, 16) - 20 - 28)
        center = CGPoint(x: size.width / 2, y: size.height / 2)
        let button = (dialogWidth - 40 - 12) / 2
        addCenter = CGPoint(
            x: center.x + dialogWidth / 2 - 20 - button / 2,
            y: center.y - Self.dialogHeight / 2 + 124 + 22
        )
    }
}

/// Everything one frame draws, as plain values.
struct FabComposeDialogFrame {
    /// 0 the button, 1 the dialog.
    var morph = 0.0
    /// Rows added to the top of the list; the fraction is the row sliding in.
    var added = 0.0
    var listAlpha = 1.0
    var typed = 0
    var cursor = 1.0
    var addPress = 0.0
    var ghost = CGPoint.zero
    var ghostAlpha = 0.0
    var ghostScale = 1.0
}

/// The loop, and what a touch turns it into: three tweens that start where the loop was.
struct FabComposeDialogModel {
    enum Mode { case auto, manual, returning }
    enum Action { case open, cancel, add }

    struct Tween {
        var from = 0.0
        var to = 0.0
        var start = 0.0
    }

    static let maxAdded = 3.0

    var mode = Mode.manual
    /// Wall time of loop time 0.
    var origin = 0.0
    var morph = Tween()
    var added = Tween()
    var fade = Tween(from: 1, to: 1)
    var typeStart = Double.infinity
    var checked: Set<Int> = []
    /// Counters the view watches: touches restart the idle timer, the other two fire haptics.
    var touches = 0
    var opens = 0
    var adds = 0

    private typealias M = FabComposeDialogMotion

    func loopTime(_ now: Double) -> Double {
        let t = (now - origin).truncatingRemainder(dividingBy: FabComposeDialog.loop)
        return t < 0 ? t + FabComposeDialog.loop : t
    }

    func frame(at now: Double, reduced: Bool, layout: FabComposeDialogLayout) -> FabComposeDialogFrame {
        var f = FabComposeDialogFrame()
        if mode == .auto {
            let t = loopTime(now)
            f.morph = M.morph(at: t)
            f.added = M.inserted(at: t)
            f.listAlpha = M.listAlpha(at: t)
            f.typed = M.typed(at: t)
            f.cursor = t.truncatingRemainder(dividingBy: 1) < 0.55 ? 1 : 0
            f.addPress = M.press(t, at: M.tapAdd)
            let second = t > (M.tapOpen + M.tapAdd) / 2
            let tap = second ? M.tapAdd : M.tapOpen
            let target = second ? layout.addCenter : layout.fabCenter
            let travel = M.ghostTravel(t, at: tap)
            f.ghost = CGPoint(x: target.x + travel * 18, y: target.y + travel * 26)
            f.ghostAlpha = M.ghostAlpha(t, at: tap)
            f.ghostScale = 1 - 0.16 * M.press(t, at: tap)
            return f
        }
        let tau = now - morph.start
        let morphed = reduced ? M.clamp01(tau / 0.2) : M.spring(tau)
        f.morph = morph.from + (morph.to - morph.from) * morphed
        f.added = added.from + (added.to - added.from) * M.easeInOut((now - added.start) / (reduced ? 0.2 : M.insertFor))
        f.listAlpha = fade.from + (fade.to - fade.from) * M.easeInOut((now - fade.start) / 0.3)
        let shown = morph.to == 1 || f.morph > 0.02
        if shown, now >= typeStart {
            let letters = reduced ? M.sample.count : Int(floor((now - typeStart) / M.char)) + 1
            f.typed = max(0, min(M.sample.count, letters))
        }
        f.cursor = now.truncatingRemainder(dividingBy: 1) < 0.55 ? 1 : 0
        return f
    }

    /// The loop from its first frame, or the resting screen when nothing plays.
    mutating func start(now: Double, playing: Bool) {
        let kept = (touches, opens, adds)
        self = FabComposeDialogModel()
        (touches, opens, adds) = kept
        mode = playing ? .auto : .manual
        origin = now
    }

    /// A finger is on the screen: the loop stops where it is and the tweens carry on from there.
    mutating func touch(now: Double, reduced: Bool, layout: FabComposeDialogLayout) {
        touches += 1
        if mode == .returning {
            let alpha = frame(at: now, reduced: reduced, layout: layout).listAlpha
            fade = Tween(from: alpha, to: 1, start: now)
            mode = .manual
            return
        }
        guard mode == .auto else { return }
        let t = loopTime(now)
        let f = frame(at: now, reduced: reduced, layout: layout)
        let open = t >= M.tapOpen && t < M.tapAdd
        morph = Tween(from: f.morph, to: open ? 1 : 0, start: now)
        added = Tween(from: f.added, to: t >= M.insert && t < M.swap ? 1 : 0, start: now)
        fade = Tween(from: f.listAlpha, to: 1, start: now)
        typeStart = open ? now - (t - M.typeStart) : .infinity
        mode = .manual
    }

    mutating func act(_ action: Action, now: Double, reduced: Bool, layout: FabComposeDialogLayout) {
        touch(now: now, reduced: reduced, layout: layout)
        let f = frame(at: now, reduced: reduced, layout: layout)
        if action == .open {
            guard morph.to == 0 else { return }
            morph = Tween(from: f.morph, to: 1, start: now)
            typeStart = now + (reduced ? 0 : 0.5)
            opens += 1
            return
        }
        guard morph.to == 1 else { return }
        morph = Tween(from: f.morph, to: 0, start: now)
        // The letters stay while the dialog shrinks; the next opening starts clean.
        guard action == .add else { return }
        if added.to < Self.maxAdded {
            added = Tween(from: f.added, to: added.to + 1, start: now + 0.2)
        }
        adds += 1
    }

    /// Nobody touched it for a while: close and fade the list.
    mutating func beginReturn(now: Double, reduced: Bool, layout: FabComposeDialogLayout) {
        guard mode == .manual else { return }
        let f = frame(at: now, reduced: reduced, layout: layout)
        if morph.to != 0 { morph = Tween(from: f.morph, to: 0, start: now) }
        fade = Tween(from: f.listAlpha, to: 0, start: now)
        mode = .returning
    }

    /// The list is invisible: put it back to five rows and pick the loop up where it fades in.
    mutating func finishReturn(now: Double) {
        guard mode == .returning else { return }
        let kept = (touches, opens, adds)
        self = FabComposeDialogModel()
        (touches, opens, adds) = kept
        mode = .auto
        origin = now - M.swap
    }
}
