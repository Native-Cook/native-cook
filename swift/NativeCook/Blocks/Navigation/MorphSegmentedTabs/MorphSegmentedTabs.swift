import SwiftUI

/// Morph Segmented Tabs — the activity page of "Stride", an invented fitness app. The segmented
/// control's thumb stretches like rubber between ranges: the edge that faces the new segment gets
/// there first on an ease-out, the other edge follows on a spring. The chart's bars and the figures
/// follow the selection.
struct MorphSegmentedTabs: View {
    /// Seconds for one autoPlay loop: Day rest, then Week, Month, Year and back to Day.
    static let loop = 8.0

    /// Plays the loop with a ghost finger until a touch takes over.
    var autoPlay = false
    /// Called with the range's index when the selection changes.
    var onSelect: ((Int) -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var engine = MorphSegmentedTabsEngine()
    /// Counts touches: redraws a paused timeline and restarts the idle timer.
    @State private var touches = 0
    @State private var awake = true

    private typealias M = MorphSegmentedTabsMotion

    private static let page = Color(red: 0.949, green: 0.949, blue: 0.969)
    private static let track = Color(red: 0.894, green: 0.894, blue: 0.918)
    private static let note = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.6)
    private static let hairline = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.18)
    private static let accent = Color(red: 1, green: 0.353, blue: 0.122)

    private static let margin = 16.0
    private static let trackHeight = 36.0
    private static let trackPad = 2.0
    private static let cardPad = 20.0
    private static let chartHeight = 150.0
    private static let barGap = 6.0
    private static let ghost = 44.0

    var body: some View {
        let _ = touches
        GeometryReader { proxy in
            let inner = max(0, proxy.size.width - Self.margin * 2)
            let segment = (inner - Self.trackPad * 2) / Double(MorphSegmentedTabsRange.all.count)
            TimelineView(.animation(paused: reduceMotion || (!autoPlay && !awake))) { timeline in
                let frame = engine.step(to: timeline.date, segment: segment, autoPlay: autoPlay, reduced: reduceMotion)
                content(frame, inner: inner, segment: segment)
                    .padding(.horizontal, Self.margin)
                    .padding(.top, 8)
            }
        }
        .background(Self.page.ignoresSafeArea())
        .onAppear { engine.onSelect = onSelect }
        .task(id: touches) {
            // Without autoPlay nothing moves a few seconds after the last touch: stop the timeline.
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { awake = false }
        }
    }

    private func content(_ frame: MorphSegmentedTabsFrame, inner: Double, segment: Double) -> some View {
        let from = MorphSegmentedTabsRange.all[frame.from]
        let to = MorphSegmentedTabsRange.all[frame.to]
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Activity")
                    .font(.system(size: 34, weight: .bold))
                    .tracking(0.4)
                    .foregroundStyle(.black)
                Spacer()
                Text("MR")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Self.accent)
                    .frame(width: 36, height: 36)
                    .background(Self.accent.opacity(0.14), in: Circle())
            }
            .frame(height: 44)
            .padding(.bottom, 16)

            control(frame, inner: inner, segment: segment)

            VStack(alignment: .leading, spacing: 0) {
                MorphSegmentedTabsSwap(from: from.caption, to: to.caption, since: frame.since, size: 15, color: Self.note)
                MorphSegmentedTabsRoll(from: from.steps, to: to.steps, since: frame.since, size: 34, unit: "steps", unitSize: 17, unitColor: Self.note)
                chart(frame, width: inner - Self.cardPad * 2)
                    .padding(.top, 20)
                HStack(spacing: 0) {
                    MorphSegmentedTabsSwap(from: from.axis[0], to: to.axis[0], since: frame.since, size: 12, color: Self.note)
                    MorphSegmentedTabsSwap(from: from.axis[1], to: to.axis[1], since: frame.since, size: 12, color: Self.note, trailing: true)
                }
                .padding(.top, 8)
            }
            .padding(Self.cardPad)
            .modifier(MorphSegmentedTabsCard(radius: 20))
            .padding(.top, 16)

            HStack(spacing: 12) {
                tile("Distance", from: from.distance, to: to.distance, unit: "km", since: frame.since)
                tile("Energy", from: from.energy, to: to.energy, unit: "kcal", since: frame.since)
            }
            .padding(.top, 12)

            VStack(spacing: 0) {
                row("Daily goal", "10,000 steps")
                Self.hairline.frame(height: 1 / 3).padding(.leading, 16)
                row("Current streak", "12 days")
            }
            .modifier(MorphSegmentedTabsCard(radius: 16))
            .padding(.top, 12)
        }
    }

    private func control(_ frame: MorphSegmentedTabsFrame, inner: Double, segment: Double) -> some View {
        let size = max(segment * 0.5, frame.edgeR - frame.edgeL)
        let squash = 1 - M.squash * M.clamp01(size / max(1, segment) - 1)
        let finger = ghost(frame, segment: segment)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Self.track)
                .frame(width: inner, height: Self.trackHeight)
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(.white)
                .shadow(color: .black.opacity(0.06), radius: 0.5, y: 1)
                .shadow(color: .black.opacity(0.12), radius: 4, y: 3)
                .frame(width: size, height: Self.trackHeight - Self.trackPad * 2)
                .scaleEffect(x: 1, y: squash)
                .offset(x: Self.trackPad + frame.edgeL, y: Self.trackPad)
            HStack(spacing: 0) {
                ForEach(0..<MorphSegmentedTabsRange.all.count, id: \.self) { index in
                    let low = Double(index) * segment
                    let cover = M.clamp01((min(frame.edgeR, low + segment) - max(frame.edgeL, low)) / max(1, segment))
                    ZStack {
                        Text(MorphSegmentedTabsRange.all[index].label)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.8))
                            .opacity(1 - cover)
                        Text(MorphSegmentedTabsRange.all[index].label)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.black)
                            .opacity(cover)
                    }
                    .frame(width: segment, height: Self.trackHeight)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(MorphSegmentedTabsRange.all[index].label)
                    .accessibilityAddTraits(index == frame.to ? [.isButton, .isSelected] : .isButton)
                }
            }
            .offset(x: Self.trackPad)
            Circle()
                .fill(Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.22))
                .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1))
                .frame(width: Self.ghost, height: Self.ghost)
                .scaleEffect(finger.scale)
                .opacity(finger.opacity)
                .offset(x: finger.x - Self.ghost / 2, y: (Self.trackHeight - Self.ghost) / 2 + finger.y)
                .allowsHitTesting(false)
        }
        .frame(width: inner, height: Self.trackHeight, alignment: .topLeading)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    engine.touch(x: value.location.x - Self.trackPad, start: value.startLocation.x - Self.trackPad)
                    awake = true
                    touches += 1
                }
                .onEnded { _ in
                    engine.release()
                    touches += 1
                }
        )
    }

    private func ghost(_ frame: MorphSegmentedTabsFrame, segment: Double) -> (x: Double, y: Double, scale: Double, opacity: Double) {
        var result = (x: 0.0, y: 0.0, scale: 1.0, opacity: 0.0)
        guard frame.auto else { return result }
        for tap in M.taps {
            let a = frame.clock - tap.at
            if a < -0.5 || a > 0.4 { continue }
            result.x = Self.trackPad + (Double(tap.to) + 0.5) * segment
            if a < 0 {
                result.opacity = M.easeOut((a + 0.5) / 0.25)
                result.y = 14 * (1 - M.easeOut((a + 0.5) / 0.4))
            } else {
                let lift = M.clamp01((a - 0.1) / 0.3)
                result.opacity = 1 - lift
                result.scale = a < 0.1 ? 1 - 0.2 * (a / 0.1) : 0.8 + 0.2 * lift
            }
        }
        return result
    }

    private func chart(_ frame: MorphSegmentedTabsFrame, width: Double) -> some View {
        let heights = frame.heights
        let widths = frame.widths
        let height = Self.chartHeight
        let gap = Self.barGap
        return Canvas { context, _ in
            for y in [0, height / 2, height] {
                context.fill(Path(CGRect(x: 0, y: y, width: width, height: 1 / 3)), with: .color(Self.hairline))
            }
            let total = widths.reduce(0, +)
            guard total > 0.01 else { return }
            let slot = (width + gap) / total
            var x = 0.0
            var bars = Path()
            for i in 0..<widths.count {
                let share = widths[i]
                let bw = max(0, slot - gap) * share
                if bw > 0.3 {
                    let bh = max(4 * min(1, share), heights[i] * height)
                    let radius = min(5, bw / 2, bh / 2)
                    bars.addRoundedRect(in: CGRect(x: x, y: height - bh, width: bw, height: bh), cornerSize: CGSize(width: radius, height: radius))
                }
                x += slot * share
            }
            context.fill(bars, with: .color(Self.accent))
        }
        .frame(width: width, height: height + 1)
        .accessibilityHidden(true)
    }

    private func tile(_ label: String, from: String, to: String, unit: String, since: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 13))
                .foregroundStyle(Self.note)
            MorphSegmentedTabsRoll(from: from, to: to, since: since, size: 22, unit: unit, unitSize: 15, unitColor: Self.note)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(MorphSegmentedTabsCard(radius: 16))
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.black)
            Spacer()
            Text(value).foregroundStyle(Self.note)
        }
        .font(.system(size: 17))
        .padding(.horizontal, 16)
        .frame(height: 48)
    }
}

/// A white card with a soft two-layer shadow.
struct MorphSegmentedTabsCard: ViewModifier {
    let radius: Double

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(.white)
                    .shadow(color: .black.opacity(0.04), radius: 1, y: 1)
                    .shadow(color: .black.opacity(0.06), radius: 12, y: 8)
            )
    }
}

/// A figure whose digits roll one by one from `from` to `to`, with its unit sliding along.
struct MorphSegmentedTabsRoll: View {
    let from: String
    let to: String
    let since: Double
    let size: Double
    let unit: String
    let unitSize: Double
    let unitColor: Color

    private typealias M = MorphSegmentedTabsMotion

    private struct Glyph: Identifiable {
        let id: Int
        let ch: Character
        let x: Double
        let w: Double
    }

    /// Advance of a digit and of a comma or point, as fractions of the font size.
    private func set(_ text: String) -> (glyphs: [Glyph], width: Double) {
        var glyphs: [Glyph] = []
        var x = 0.0
        for (index, ch) in text.enumerated() {
            let w = (ch.isNumber ? 0.64 : 0.3) * size
            glyphs.append(Glyph(id: index, ch: ch, x: x, w: w))
            x += w
        }
        return (glyphs, x)
    }

    var body: some View {
        let line = (size * 1.2).rounded()
        let unitLine = (unitSize * 1.3).rounded()
        let a = set(from)
        let b = set(to)
        let rise = line * 0.5
        let slide = M.easeInOut(since / M.rollFor)
        let unitTop = line / 2 + size * 0.35 - (unitLine / 2 + unitSize * 0.35)
        ZStack(alignment: .topLeading) {
            ForEach(a.glyphs) { glyph in
                if !(glyph.id < b.glyphs.count && b.glyphs[glyph.id].ch == glyph.ch && b.glyphs[glyph.id].x == glyph.x) {
                    let e = M.easeOut((since - Double(glyph.id) * M.rollStagger) / M.rollFor)
                    face(glyph, line: line).opacity(1 - e).offset(x: glyph.x - 6, y: -e * rise)
                }
            }
            ForEach(b.glyphs) { glyph in
                let kept = glyph.id < a.glyphs.count && a.glyphs[glyph.id].ch == glyph.ch && a.glyphs[glyph.id].x == glyph.x
                let e = kept ? 1 : M.easeOut((since - Double(glyph.id) * M.rollStagger) / M.rollFor)
                face(glyph, line: line).opacity(e).offset(x: glyph.x - 6, y: (1 - e) * rise)
            }
            Text(unit)
                .font(.system(size: unitSize, weight: .medium))
                .foregroundStyle(unitColor)
                .fixedSize()
                .frame(height: unitLine)
                .offset(x: a.width + (b.width - a.width) * slide + size * 0.2, y: unitTop)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: line, alignment: .topLeading)
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(to) \(unit)")
    }

    private func face(_ glyph: Glyph, line: Double) -> some View {
        Text(String(glyph.ch))
            .font(.system(size: size, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(.black)
            .fixedSize()
            .frame(width: glyph.w + 12, height: line)
    }
}

/// A short text that crossfades with a small slide when it changes.
struct MorphSegmentedTabsSwap: View {
    let from: String
    let to: String
    let since: Double
    let size: Double
    let color: Color
    var trailing = false

    var body: some View {
        let same = from == to
        let e = same ? 1 : MorphSegmentedTabsMotion.easeOut(since / MorphSegmentedTabsMotion.rollFor)
        ZStack(alignment: trailing ? .topTrailing : .topLeading) {
            Text(from).opacity(same ? 0 : 1 - e).offset(y: -6 * e).accessibilityHidden(true)
            Text(to).opacity(e).offset(y: 6 * (1 - e))
        }
        .font(.system(size: size))
        .foregroundStyle(color)
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: trailing ? .topTrailing : .topLeading)
    }
}
