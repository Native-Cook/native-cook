import Foundation

/// The timeline of one loop and the curves every frame is derived from.
enum IslandDownloadPillMotion {
    // One loop, in seconds: rest, a ghost tap on the second file, the dot flies into the island,
    // the compact ring fills, a ghost tap expands the island for a moment, the ring becomes a
    // tick, the island shrinks, and the row's tick fades back to the download arrow.
    static let loop = 9.0
    static let tapAt = 1.4
    static let flight = 0.55
    static let fill = 3.2
    static let expandAt = 3.15
    static let hold = 1.25
    static let collapseFor = 0.45
    // Seconds after 100 %.
    static let morphFor = 0.3
    static let tickAt = 0.2
    static let pulseAt = 0.45
    static let pulseFor = 0.4
    static let shrinkAt = 1.15
    static let shrinkFor = 0.45
    static let resetAt = 7.6
    static let resetFor = 0.5
    static let cancelFor = 0.35
    // After a touch the loop waits this long (and for a running download), then starts from rest.
    static let idle = 2.0
    static let returnFor = 0.7
    static let autoRow = 1
    // The readouts step this many times a second and roll for part of each step.
    static let rate = 10.0
    static let roll = 0.6
    static let never = 1e12

    static func clamp01(_ value: Double) -> Double { min(1, max(0, value)) }

    static func easeOut(_ value: Double) -> Double {
        let x = clamp01(value)
        return 1 - (1 - x) * (1 - x) * (1 - x)
    }

    static func easeInOut(_ value: Double) -> Double {
        let x = clamp01(value)
        return x < 0.5 ? 4 * x * x * x : 1 - pow(2 - 2 * x, 3) / 2
    }

    /// A spring from 0 to 1 as a function of the seconds since it was released (4 % overshoot).
    static func spring(_ seconds: Double) -> Double {
        if seconds <= 0 { return 0 }
        if seconds >= 1.2 { return 1 }
        let zeta = 0.72
        let omega = 16.0
        let damped = omega * (1 - zeta * zeta).squareRoot()
        return 1 - exp(-zeta * omega * seconds) * (cos(damped * seconds) + (zeta * omega / damped) * sin(damped * seconds))
    }

    /// The download's progress, 0…1, a little uneven like a real transfer.
    static func progress(_ seconds: Double) -> Double {
        let x = clamp01(seconds / fill)
        return x - 0.035 * sin(4 * Double.pi * x)
    }

    /// A readout's value one step ago and now, and how far the roll between them has come.
    static func sample(_ dl: Double, total: Int) -> IslandDownloadPillSample {
        let n = (dl * rate).rounded(.down)
        return IslandDownloadPillSample(
            prev: Int((progress((n - 1) / rate) * Double(total)).rounded()),
            cur: Int((progress(n / rate) * Double(total)).rounded()),
            k: easeOut((dl * rate - n) / roll)
        )
    }
}

struct IslandDownloadPillSample {
    var prev: Int
    var cur: Int
    var k: Double

    /// Where a digit's strip stands, in digits; it always rolls forwards.
    func rolled(_ place: Int) -> Double {
        let from = (prev / place) % 10
        let to = (cur / place) % 10
        return Double(from) + Double((to - from + 10) % 10) * k
    }

    /// 0…1: whether a leading digit is shown yet.
    func shown(_ place: Int) -> Double {
        if prev >= place { return 1 }
        return cur >= place ? k : 0
    }
}

enum IslandDownloadPillMode { case auto, user }

/// The times of the taps. In `auto` they follow from `origin`; a touch writes them down.
struct IslandDownloadPillState: Equatable {
    var mode = IslandDownloadPillMode.user
    var origin = 0.0
    var startAt = IslandDownloadPillMotion.never
    var expandAt = IslandDownloadPillMotion.never
    var cancelAt = IslandDownloadPillMotion.never
    var resetAt = IslandDownloadPillMotion.never
    var row = IslandDownloadPillMotion.autoRow
    var prevRow = -1
    var prevAt = 0.0

    /// The same moment with the loop stopped: what has happened stays, what was scripted is dropped.
    func taken(at now: Double) -> IslandDownloadPillState {
        guard mode == .auto else { return self }
        typealias M = IslandDownloadPillMotion
        let t = (now - origin).truncatingRemainder(dividingBy: M.loop)
        let base = now - t
        var next = IslandDownloadPillState()
        next.startAt = t >= M.tapAt ? base + M.tapAt : M.never
        next.expandAt = t >= M.expandAt ? base + M.expandAt : M.never
        next.resetAt = t >= M.resetAt ? base + M.resetAt : M.never
        return next
    }
}

/// Everything one frame draws, as plain values.
struct IslandDownloadPillMoment {
    var now: Double
    /// Seconds since the download's tap, since the cancel, of downloading, and since 100 %.
    var sd: Double
    var sc: Double
    var dl: Double
    var dd: Double
    var p: Double
    /// 0 the resting pill, 1 the compact island; and 0…1 the expanded one. Springs may pass 1.
    var compact: Double
    var expanded: Double
    var row: Int
    var prevRow: Int
    var prevAt: Double
    var resetAt: Double
    /// Seconds into the loop while it plays by itself, otherwise -1.
    var ghost: Double

    init(now: Double, state: IslandDownloadPillState, reduced: Bool) {
        typealias M = IslandDownloadPillMotion
        var s = state
        var ghost = -1.0
        var now = now
        if reduced {
            // The clock stands still, part of the way through a download.
            s = IslandDownloadPillState()
            now = 100
            s.startAt = now - M.flight - M.fill * 0.62
        } else if state.mode == .auto {
            let t = max(0, now - state.origin).truncatingRemainder(dividingBy: M.loop)
            let base = now - t
            s.startAt = base + M.tapAt
            s.expandAt = base + M.expandAt
            s.resetAt = base + M.resetAt
            s.cancelAt = M.never
            s.row = M.autoRow
            s.prevRow = -1
            ghost = t
        }
        self.now = now
        sd = now - s.startAt
        sc = now - s.cancelAt
        dl = sd - M.flight - max(sc, 0)
        dd = dl - M.fill
        let se = now - s.expandAt
        let kept = 1 - M.easeInOut(sc / M.cancelFor)
        p = M.progress(dl)
        compact = M.spring(sd - M.flight) * (1 - M.easeInOut((dd - M.shrinkAt) / M.shrinkFor)) * kept
        expanded = M.spring(se) * (1 - M.easeInOut((se - M.hold) / M.collapseFor)) * (1 - M.easeInOut(dd / 0.3)) * kept
        row = s.row
        prevRow = s.prevRow
        prevAt = s.prevAt
        resetAt = s.resetAt
        self.ghost = ghost
    }

    /// One row's button: how far it is downloading, downloaded, and the progress.
    func button(_ index: Int) -> (active: Double, done: Double, p: Double) {
        typealias M = IslandDownloadPillMotion
        let fading = prevRow == index ? 1 - M.easeInOut((now - prevAt) / 0.3) : 0
        guard row == index else { return (0, fading, 0) }
        let active = M.easeOut(sd / 0.2) * (1 - M.easeOut(dd / 0.25)) * (1 - M.easeOut(sc / M.cancelFor))
        let done = M.spring(dd) * (1 - M.easeInOut((now - resetAt) / M.resetFor))
        return (active, max(done, fading), p)
    }

    /// The ghost finger of one tap: it fades in, glides to the target, presses and fades out.
    static func finger(_ t: Double, tap: Double) -> (alpha: Double, k: Double, press: Double) {
        typealias M = IslandDownloadPillMotion
        return (
            M.easeOut((t - (tap - 0.55)) / 0.2) * (1 - M.easeOut((t - (tap + 0.15)) / 0.25)),
            M.easeInOut((t - (tap - 0.55)) / 0.45),
            sin(Double.pi * M.clamp01((t - (tap - 0.1)) / 0.28))
        )
    }
}
