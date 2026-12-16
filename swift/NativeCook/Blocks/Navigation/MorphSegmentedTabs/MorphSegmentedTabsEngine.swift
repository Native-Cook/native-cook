import SwiftUI
import UIKit

/// Everything the page shows for one range.
struct MorphSegmentedTabsRange {
    let label: String
    let caption: String
    let steps: String
    let distance: String
    let energy: String
    let axis: [String]
    /// Bar heights as fractions of the chart, seven to twelve of them.
    let bars: [Double]

    static let all: [MorphSegmentedTabsRange] = [
        .init(label: "Day", caption: "Today", steps: "8,412", distance: "6.1", energy: "412", axis: ["12 AM", "9 PM"],
              bars: [0.08, 0.05, 0.24, 0.62, 0.46, 0.88, 0.7, 0.3]),
        .init(label: "Week", caption: "This week", steps: "54,930", distance: "41.8", energy: "2,940", axis: ["Mon", "Sun"],
              bars: [0.62, 0.8, 0.45, 0.9, 0.7, 0.96, 0.55]),
        .init(label: "Month", caption: "This month", steps: "241,806", distance: "184.2", energy: "12,680", axis: ["1 Dec", "30 Dec"],
              bars: [0.7, 0.52, 0.84, 0.6, 0.94, 0.66, 0.78, 0.48, 0.88, 0.72]),
        .init(label: "Year", caption: "This year", steps: "2,914,370", distance: "2,216", energy: "151,200", axis: ["Jan", "Dec"],
              bars: [0.5, 0.46, 0.6, 0.68, 0.8, 0.9, 0.96, 0.86, 0.74, 0.62, 0.54, 0.7]),
    ]
}

/// One frame of the simulation, as plain values for the views.
struct MorphSegmentedTabsFrame {
    var from = 0
    var to = 0
    /// Seconds since the selection changed.
    var since = 9.0
    /// The thumb's edges, measured from the track's inner left.
    var edgeL = 0.0
    var edgeR = 0.0
    var heights: [Double] = []
    var widths: [Double] = []
    var clock = 0.0
    var auto = false
}

enum MorphSegmentedTabsMotion {
    static let maxBars = 12
    /// The ghost finger's taps: loop time and the segment it picks.
    static let taps: [(at: Double, to: Int)] = [(1.6, 1), (3.2, 2), (4.8, 3), (6.4, 0)]
    static let resume = 2.0
    static let leadFor = 0.22
    static let trailK = 200.0
    static let trailC = 20.0
    static let barK = 210.0
    static let barC = 21.0
    static let barStagger = 0.025
    static let squash = 0.16
    static let step = 0.004
    static let rollFor = 0.3
    static let rollStagger = 0.03
    static let dragSlop = 6.0

    static func clamp01(_ t: Double) -> Double { min(1, max(0, t)) }

    static func easeOut(_ t: Double) -> Double {
        let u = 1 - clamp01(t)
        return 1 - u * u * u
    }

    static func easeInOut(_ t: Double) -> Double {
        let u = clamp01(t)
        return u < 0.5 ? 4 * u * u * u : 1 - pow(-2 * u + 2, 3) / 2
    }

    static func height(_ range: Int, _ bar: Int) -> Double {
        let bars = MorphSegmentedTabsRange.all[range].bars
        return bar < bars.count ? bars[bar] : 0
    }

    static func width(_ range: Int, _ bar: Int) -> Double {
        bar < MorphSegmentedTabsRange.all[range].bars.count ? 1 : 0
    }
}

/// The simulation: the loop's taps or the finger go in, a frame of plain values comes out.
/// It is stepped from the timeline's date and never observed, so it causes no view updates itself.
final class MorphSegmentedTabsEngine {
    private typealias M = MorphSegmentedTabsMotion

    var onSelect: ((Int) -> Void)?
    private let haptic = UISelectionFeedbackGenerator()
    private var last: Date?
    private var now = 0.0
    private var clock = 0.0
    private var auto = false
    private var autoOn: Bool?
    private var lastTouch = -100.0
    private var sel = 0
    private var prevSel = 0
    private var changeAt = -100.0
    private var segment = 0.0
    private var edgeL = 0.0
    private var edgeR = 0.0
    private var velL = 0.0
    private var velR = 0.0
    /// Which edge is on the ease-out: 1 the right one, -1 the left one, 0 neither.
    private var lead = 0
    private var leadFrom = 0.0
    private var leadAt = 0.0
    private var dragging = false
    private var fingerX = 0.0
    private var dragDir = 1
    private var downX = 0.0
    private var touching = false
    private var heights = (0..<MorphSegmentedTabsMotion.maxBars).map { MorphSegmentedTabsMotion.height(0, $0) }
    private var widths = (0..<MorphSegmentedTabsMotion.maxBars).map { MorphSegmentedTabsMotion.width(0, $0) }
    private var heightV = [Double](repeating: 0, count: MorphSegmentedTabsMotion.maxBars)
    private var widthV = [Double](repeating: 0, count: MorphSegmentedTabsMotion.maxBars)

    private func change(_ to: Int, byHand: Bool) {
        guard to != sel else { return }
        let right = Double(to) * segment > edgeL
        lead = right ? 1 : -1
        leadFrom = right ? edgeR : edgeL
        leadAt = now
        prevSel = sel
        sel = to
        changeAt = now
        if byHand { haptic.selectionChanged() }
        if let onSelect {
            DispatchQueue.main.async { onSelect(to) }
        }
    }

    /// A paused timeline leaves a gap before the first frame after a touch: skip it.
    private func wake() {
        let date = Date()
        if let last, date.timeIntervalSince(last) > 0.1 { self.last = date }
    }

    private func segmentAt(_ x: Double) -> Int {
        guard segment > 0 else { return 0 }
        return min(MorphSegmentedTabsRange.all.count - 1, max(0, Int((x / segment).rounded(.down))))
    }

    /// The finger at `x`, measured from the track's inner left.
    func touch(x: Double, start: Double) {
        if !touching {
            touching = true
            wake()
            haptic.prepare()
            auto = false
            downX = start
            change(segmentAt(start), byHand: true)
        }
        lastTouch = now
        if !dragging {
            guard abs(x - downX) >= M.dragSlop else { return }
            dragging = true
            dragDir = x > downX ? 1 : -1
        } else if abs(x - fingerX) > 0.5 {
            dragDir = x > fingerX ? 1 : -1
        }
        fingerX = x
        let to = segmentAt(x)
        if to != sel {
            change(to, byHand: true)
            // The finger keeps the thumb: no ease-out towards the segment.
            lead = 0
        }
    }

    func release() {
        lastTouch = now
        touching = false
        if dragging {
            dragging = false
            lead = 0
        }
    }

    func step(to date: Date, segment width: Double, autoPlay: Bool, reduced: Bool) -> MorphSegmentedTabsFrame {
        // The clock follows wall time; only the spring sub-steps are short.
        let dt = min(1, max(0, date.timeIntervalSince(last ?? date)))
        last = date
        let t0 = now
        now += dt
        if autoOn != autoPlay {
            autoOn = autoPlay
            auto = autoPlay
            clock = 0
        }
        if width != segment {
            segment = width
            edgeL = Double(sel) * width
            edgeR = edgeL + width
        }

        if !auto {
            if autoPlay, !touching, now - lastTouch > M.resume {
                auto = true
                clock = 0
                change(0, byHand: false)
            }
        } else if !reduced {
            let c0 = clock
            var c1 = c0 + dt
            for tap in M.taps where c0 < tap.at && c1 >= tap.at { change(tap.to, byHand: false) }
            if c1 >= MorphSegmentedTabs.loop { c1 -= MorphSegmentedTabs.loop }
            clock = c1
        }

        var targetL = Double(sel) * width
        if dragging { targetL = min(Double(MorphSegmentedTabsRange.all.count - 1) * width, max(0, fingerX - width / 2)) }
        let targetR = targetL + width
        let elapsed = now - changeAt

        if reduced {
            edgeL = targetL
            edgeR = targetR
            velL = 0
            velR = 0
            for i in 0..<M.maxBars {
                heights[i] = M.height(sel, i)
                widths[i] = M.width(sel, i)
                heightV[i] = 0
                widthV[i] = 0
            }
        } else if dt > 0 {
            let n = max(1, Int((dt / M.step).rounded(.up)))
            let h = dt / Double(n)
            let side = dragging ? dragDir : lead
            let follow = 1 - exp(-h * 45)
            for j in 0..<n {
                let e = dragging ? 0 : M.easeOut((t0 + h * Double(j + 1) - leadAt) / M.leadFor)
                if side > 0 {
                    edgeR = dragging ? edgeR + (targetR - edgeR) * follow : leadFrom + (targetR - leadFrom) * e
                    velR = 0
                } else {
                    velR += (M.trailK * (targetR - edgeR) - M.trailC * velR) * h
                    edgeR += velR * h
                }
                if side < 0 {
                    edgeL = dragging ? edgeL + (targetL - edgeL) * follow : leadFrom + (targetL - leadFrom) * e
                    velL = 0
                } else {
                    velL += (M.trailK * (targetL - edgeL) - M.trailC * velL) * h
                    edgeL += velL * h
                }
                for i in 0..<M.maxBars {
                    let range = elapsed >= Double(i) * M.barStagger ? sel : prevSel
                    heightV[i] += (M.barK * (M.height(range, i) - heights[i]) - M.barC * heightV[i]) * h
                    heights[i] += heightV[i] * h
                    widthV[i] += (M.barK * (M.width(range, i) - widths[i]) - M.barC * widthV[i]) * h
                    widths[i] += widthV[i] * h
                    if heights[i] < 0 {
                        heights[i] = 0
                        heightV[i] = 0
                    }
                    if widths[i] < 0 {
                        widths[i] = 0
                        widthV[i] = 0
                    }
                }
            }
        }

        return MorphSegmentedTabsFrame(
            from: prevSel, to: sel, since: reduced ? 9 : elapsed, edgeL: edgeL, edgeR: edgeR,
            heights: heights, widths: widths, clock: clock, auto: auto && !reduced
        )
    }
}
