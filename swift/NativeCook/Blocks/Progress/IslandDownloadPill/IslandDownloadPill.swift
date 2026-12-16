import SwiftUI
import UIKit

struct IslandDownloadPillFile: Equatable {
    var name: String
    /// Size in megabytes; the island counts up to it.
    var mb: Double
    /// The size as the list writes it.
    var size: String
    var kind: String
    /// Written on the type tile.
    var tag: String
    var tint: Color

    static let samples = [
        IslandDownloadPillFile(name: "Brand Guidelines.pdf", mb: 12.8, size: "12.8 MB", kind: "Document", tag: "PDF", tint: Color(hex: 0xff453a)),
        IslandDownloadPillFile(name: "Harbour Walk.mov", mb: 48, size: "48 MB", kind: "Video", tag: "MOV", tint: Color(hex: 0x8e5cf6)),
        IslandDownloadPillFile(name: "Q3 Forecast.csv", mb: 2.1, size: "2.1 MB", kind: "Spreadsheet", tag: "CSV", tint: Color(hex: 0x30b65a)),
        IslandDownloadPillFile(name: "Studio Session.wav", mb: 86.5, size: "86.5 MB", kind: "Audio", tag: "WAV", tint: Color(hex: 0xff9f0a)),
        IslandDownloadPillFile(name: "Site Photos.zip", mb: 31, size: "31 MB", kind: "Archive", tag: "ZIP", tint: Color(hex: 0x5e7a96)),
    ]
}

private typealias M = IslandDownloadPillMotion

private enum Palette {
    static let page = Color(hex: 0xf2f2f7)
    static let ink = Color.black
    static let mute = Color.rgba(60, 60, 67, 0.6)
    static let rule = Color.rgba(60, 60, 67, 0.29)
    static let accent = Color(hex: 0x007aff)
    static let accentDark = Color(hex: 0x0a84ff)
    static let green = Color(hex: 0x34c759)
    static let greenDark = Color(hex: 0x30d158)
    static let greenInk = Color(hex: 0x248a3d)
    static let islandMute = Color.rgba(235, 235, 245, 0.6)
}

private enum Metrics {
    static let restWidth = 126.0
    static let restHeight = 37.0
    static let compactWidth = 216.0
    static let expandedHeight = 110.0
    static let expandedRadius = 36.0
    static let expandedMargin = 20.0
    static let islandTop = 11.0
    static let side = 16.0
    static let row = 64.0
    static let button = 30.0
    /// From the island's top edge to the top of the list.
    static let listOffset = 164.0
    static let ringBox = 22.0
    static let ghost = 44.0
    static let dot = 10.0
    static let large = CGSize(width: 9.6, height: 20)
    static let small = CGSize(width: 8.2, height: 18)
}

/// A downloads list under a drawn Dynamic Island. A file's download button sends a dot up into
/// the island, which widens to a ring and a rolling percent; a tap on the island expands it to the
/// file, the megabytes, a bar and a cancel button. At 100 % the ring becomes a tick and the row's
/// button turns green.
struct IslandDownloadPill: View {
    static let loop = IslandDownloadPillMotion.loop

    /// Plays one download by itself, in a loop, with a ghost finger.
    var autoPlay = false
    var files = IslandDownloadPillFile.samples
    /// Called when a download reaches 100 %.
    var onDownloaded: ((IslandDownloadPillFile) -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @State private var state = IslandDownloadPillState()
    /// Changes on every touch, which restarts the wait before the loop comes back.
    @State private var touches = 0
    @State private var touching = false
    /// Reduced motion's one movement: the island's contents fade in.
    @State private var introShown = false

    private static var clock: Double { Date.now.timeIntervalSinceReferenceDate }

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let screen = CGSize(
                width: proxy.size.width + insets.leading + insets.trailing,
                height: proxy.size.height + insets.top + insets.bottom
            )
            let top = insets.top >= 54 ? Metrics.islandTop : insets.top + 6

            // Every frame is drawn from the timeline's date and the times of the taps.
            TimelineView(.animation(paused: reduceMotion)) { timeline in
                let moment = IslandDownloadPillMoment(
                    now: timeline.date.timeIntervalSinceReferenceDate, state: state, reduced: reduceMotion
                )
                ZStack(alignment: .topLeading) {
                    page(moment, top: top)
                    dot(moment, top: top, width: screen.width)
                    island(moment, top: top, width: screen.width)
                    ghost(moment, top: top, width: screen.width)
                }
                .frame(width: screen.width, height: screen.height, alignment: .topLeading)
            }
            .frame(width: screen.width, height: screen.height, alignment: .topLeading)
            .offset(x: -insets.leading, y: -insets.top)
        }
        .background(Palette.page.ignoresSafeArea())
        .preferredColorScheme(.light)
        .statusBarHidden()
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !touching else { return }
                    touching = true
                    touched()
                }
                .onEnded { _ in touching = false }
        )
        .onAppear {
            if autoPlay, !reduceMotion {
                var next = IslandDownloadPillState()
                next.mode = .auto
                next.origin = Self.clock
                state = next
            }
            withAnimation(.easeOut(duration: 0.4)) { introShown = true }
        }
        .task(id: touches) { await comeBack() }
    }

    // MARK: Taps

    /// Any touch stops the loop where it is.
    private func touched() {
        guard !reduceMotion else { return }
        state = state.taken(at: Self.clock)
        touches += 1
    }

    private func download(_ index: Int) {
        guard !reduceMotion else { return }
        let now = Self.clock
        var next = state.taken(at: now)
        let sd = now - next.startAt
        let sc = now - next.cancelAt
        // One download at a time, and the island has to be back at rest.
        if sd >= 0, sc < 0, sd < M.flight + M.fill + M.shrinkAt + M.shrinkFor { return }
        if sc >= 0, sc < M.cancelFor { return }
        if sd >= 0, sc < 0, now < next.resetAt {
            next.prevRow = next.row
            next.prevAt = now
        }
        next.row = index
        next.startAt = now
        next.expandAt = M.never
        next.cancelAt = M.never
        next.resetAt = M.never
        state = next
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        Task {
            try? await Task.sleep(for: .seconds(M.flight + M.fill))
            guard state.startAt == now, state.cancelAt == M.never, state.mode == .user else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            if files.indices.contains(index) { onDownloaded?(files[index]) }
        }
    }

    /// While a download runs, a tap on the island expands it, and a tap on the open island closes it.
    private func toggleIsland() {
        guard !reduceMotion else { return }
        let now = Self.clock
        var next = state.taken(at: now)
        let dl = now - next.startAt - M.flight
        guard dl >= 0, dl < M.fill, now < next.cancelAt else { return }
        let se = now - next.expandAt
        if se >= 0, se < M.hold {
            next.expandAt = now - M.hold
        } else if se < 0 || se > M.hold + M.collapseFor {
            next.expandAt = now
        } else {
            return
        }
        state = next
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func cancel() {
        guard !reduceMotion else { return }
        let now = Self.clock
        var next = state.taken(at: now)
        let dl = now - next.startAt - M.flight
        let se = now - next.expandAt
        guard dl >= 0, dl < M.fill, now < next.cancelAt else { return }
        guard se >= 0.15, se <= M.hold else { return toggleIsland() }
        next.cancelAt = now
        state = next
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    /// Two seconds after the last touch, and once a running download has finished, a downloaded
    /// row fades back to its arrow and the loop starts again from rest.
    private func comeBack() async {
        guard autoPlay, touches > 0, !reduceMotion else { return }
        try? await Task.sleep(for: .seconds(M.idle))
        while !Task.isCancelled {
            let now = Self.clock
            let sd = now - state.startAt
            let sc = now - state.cancelAt
            let busy = sd >= 0 && sc < 0 && sd < M.flight + M.fill + M.shrinkAt + M.shrinkFor + 0.3
            let cancelling = sc >= 0 && sc < M.cancelFor + 0.2
            if !busy, !cancelling {
                if sd >= 0, sc < 0, now < state.resetAt { state.resetAt = now }
                break
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
        try? await Task.sleep(for: .seconds(M.returnFor))
        guard !Task.isCancelled else { return }
        var next = IslandDownloadPillState()
        next.mode = .auto
        next.origin = Self.clock
        state = next
    }

    // MARK: The page

    private func page(_ moment: IslandDownloadPillMoment, top: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .padding(.trailing, 5)
                Text("Shelf")
                Spacer(minLength: 0)
                Text("Select")
            }
            .font(.system(size: 17))
            .tracking(-0.4)
            .foregroundStyle(Palette.accent)
            .frame(height: 22)

            Text("Downloads")
                .font(.system(size: 34, weight: .bold))
                .tracking(0.4)
                .foregroundStyle(Palette.ink)
                .frame(height: 41)
                .padding(.top, 10)
            Text("\(files.count) files · 180 MB")
                .font(.system(size: 15))
                .foregroundStyle(Palette.mute)
                .frame(height: 20)
                .padding(.top, 2)

            VStack(spacing: 0) {
                ForEach(Array(files.enumerated()), id: \.offset) { index, file in
                    row(file, index: index, state: moment.button(index))
                }
            }
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white))
            .shadow(color: .black.opacity(0.04), radius: 1, y: 1)
            .shadow(color: .black.opacity(0.05), radius: 12, y: 8)
            .padding(.top, 20)

            Text("Downloaded files are kept on this device and open without a connection.")
                .font(.system(size: 13))
                .lineSpacing(2)
                .foregroundStyle(Palette.mute)
                .padding(.horizontal, 16)
                .padding(.top, 8)
        }
        .padding(.horizontal, Metrics.side)
        .padding(.top, top + 49)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.page)
    }

    private func row(_ file: IslandDownloadPillFile, index: Int, state: (active: Double, done: Double, p: Double)) -> some View {
        let done = M.clamp01(state.done)
        return HStack(spacing: 12) {
            Text(file.tag)
                .font(.system(size: 11, weight: .bold))
                .tracking(0.2)
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(file.tint))
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(file.name)
                        .font(.system(size: 17))
                        .tracking(-0.4)
                        .foregroundStyle(Palette.ink)
                        .frame(height: 22)
                    // The size gives way to "Downloaded" with a short slide.
                    ZStack(alignment: .leading) {
                        Text("\(file.size) · \(file.kind)")
                            .foregroundStyle(Palette.mute)
                            .opacity(1 - done)
                            .offset(y: -4 * done)
                        Text("Downloaded")
                            .foregroundStyle(Palette.greenInk)
                            .opacity(done)
                            .offset(y: 4 * (1 - done))
                    }
                    .font(.system(size: 13))
                    .frame(height: 18, alignment: .leading)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                IslandDownloadPillButton(active: state.active, done: state.done, p: state.p)
                    .frame(width: Metrics.button + 20, height: Metrics.button + 20)
                    .contentShape(Rectangle())
                    .onTapGesture { download(index) }
                    .padding(-10)
                    .accessibilityElement()
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel("Download \(file.name)")
            }
            .padding(.trailing, 16)
            .frame(maxHeight: .infinity)
            .overlay(alignment: .top) {
                if index > 0 { Rectangle().fill(Palette.rule).frame(height: 1 / displayScale) }
            }
        }
        .padding(.leading, 16)
        .frame(height: Metrics.row)
    }

    // MARK: The island

    private func islandWidth(_ moment: IslandDownloadPillMoment, expandedWidth: Double) -> Double {
        let narrow = Metrics.restWidth + (Metrics.compactWidth - Metrics.restWidth) * moment.compact
        return narrow + (expandedWidth - narrow) * moment.expanded
    }

    private func island(_ moment: IslandDownloadPillMoment, top: Double, width: Double) -> some View {
        let expandedWidth = width - Metrics.expandedMargin * 2
        let w = islandWidth(moment, expandedWidth: expandedWidth)
        let h = Metrics.restHeight + (Metrics.expandedHeight - Metrics.restHeight) * max(moment.expanded, 0)
        let open = M.clamp01(moment.expanded)
        let radius = Metrics.restHeight / 2 + (Metrics.expandedRadius - Metrics.restHeight / 2) * open
        let pulse = 1 + 0.07 * sin(Double.pi * M.clamp01((moment.dd - M.pulseAt) / M.pulseFor))
        let intro = reduceMotion ? (introShown ? 1.0 : 0.0) : 1.0
        let file = files.indices.contains(moment.row) ? files[moment.row] : files[0]
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

        return ZStack(alignment: .topLeading) {
            Color.black
                .frame(width: w, height: h)
            compact(moment, width: w)
                .opacity(M.clamp01(moment.compact * 2 - 1) * M.clamp01(1 - moment.expanded * 3) * intro)
                .allowsHitTesting(false)
            expanded(moment, file: file, width: expandedWidth)
                .offset(x: (w - expandedWidth) / 2)
                .opacity(M.clamp01(moment.expanded * 2 - 1))
                .allowsHitTesting(moment.expanded > 0.5)
        }
        .frame(width: w, height: h, alignment: .topLeading)
        .clipShape(shape)
        .contentShape(shape)
        .onTapGesture { toggleIsland() }
        .shadow(color: .black.opacity(0.14 * open), radius: 4, y: 4)
        .shadow(color: .black.opacity(0.22 * open), radius: 20, y: 18)
        .scaleEffect(pulse)
        .offset(x: (width - w) / 2, y: top)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Downloading \(file.name)")
    }

    /// The compact island: the ring at the left of the camera, the percent at its right.
    private func compact(_ moment: IslandDownloadPillMoment, width: Double) -> some View {
        let value = M.sample(moment.dl, total: 100)
        let font = Font.system(size: 15, weight: .semibold)
        return ZStack(alignment: .topLeading) {
            IslandDownloadPillRing(p: moment.p, dd: moment.dd)
                .offset(x: 9, y: (Metrics.restHeight - Metrics.ringBox) / 2)
            HStack(spacing: 0) {
                IslandDownloadPillDigit(position: value.rolled(100), shown: value.shown(100), size: Metrics.large, font: font, colour: .white)
                IslandDownloadPillDigit(position: value.rolled(10), shown: value.shown(10), size: Metrics.large, font: font, colour: .white)
                IslandDownloadPillDigit(position: value.rolled(1), shown: 1, size: Metrics.large, font: font, colour: .white)
                Text("%")
                    .font(font)
                    .foregroundStyle(.white)
                    .padding(.leading, 1)
            }
            .frame(width: width - 11, height: Metrics.restHeight, alignment: .trailing)
        }
        .frame(width: width, height: Metrics.restHeight, alignment: .topLeading)
    }

    /// The expanded island: the file, the megabytes so far, a bar and the cancel button.
    private func expanded(_ moment: IslandDownloadPillMoment, file: IslandDownloadPillFile, width: Double) -> some View {
        let value = M.sample(moment.dl, total: Int((file.mb * 10).rounded()))
        let font = Font.system(size: 13)
        let missing = 2 - value.shown(1000) - value.shown(100)
        return HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                Text(file.name)
                    .font(.system(size: 17, weight: .semibold))
                    .tracking(-0.4)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .frame(height: 22)
                // "12.4 MB of 48 MB": the digits roll, and the line stays flush left.
                HStack(spacing: 0) {
                    IslandDownloadPillDigit(position: value.rolled(1000), shown: value.shown(1000), size: Metrics.small, font: font, colour: Palette.islandMute)
                    IslandDownloadPillDigit(position: value.rolled(100), shown: value.shown(100), size: Metrics.small, font: font, colour: Palette.islandMute)
                    IslandDownloadPillDigit(position: value.rolled(10), shown: 1, size: Metrics.small, font: font, colour: Palette.islandMute)
                    Text(".")
                    IslandDownloadPillDigit(position: value.rolled(1), shown: 1, size: Metrics.small, font: font, colour: Palette.islandMute)
                    Text(" MB of \(file.size)")
                }
                .font(font)
                .foregroundStyle(Palette.islandMute)
                .frame(height: 18)
                .offset(x: -Metrics.small.width * missing)
                .padding(.top, 2)
                GeometryReader { bar in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.2))
                        Capsule().fill(Palette.accentDark).frame(width: bar.size.width * moment.p)
                    }
                }
                .frame(height: 4)
                .padding(.top, 12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.white.opacity(0.16)))
                .contentShape(Circle().inset(by: -8))
                .onTapGesture { cancel() }
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel("Cancel download")
        }
        .padding(.horizontal, 20)
        .frame(width: width, height: Metrics.expandedHeight)
    }

    // MARK: The dot and the ghost finger

    private func buttonCentre(_ row: Int, top: Double, width: Double) -> CGPoint {
        CGPoint(
            x: width - Metrics.side - 16 - Metrics.button / 2,
            y: top + Metrics.listOffset + Metrics.row * (Double(row) + 0.5)
        )
    }

    /// The dot leaves the row's button and bends in to the island along a quadratic curve.
    private func dot(_ moment: IslandDownloadPillMoment, top: Double, width: Double) -> some View {
        let from = buttonCentre(moment.row, top: top, width: width)
        let to = CGPoint(x: width / 2, y: top + Metrics.restHeight / 2)
        let f = M.easeInOut(moment.sd / M.flight)
        let u = 1 - f
        let x = u * u * from.x + 2 * u * f * from.x + f * f * to.x
        let y = u * u * from.y + 2 * u * f * (to.y + 36) + f * f * to.y
        let flying = moment.sd > 0 && moment.sd < M.flight
        let alpha = flying ? M.clamp01(moment.sd / 0.06) * (1 - M.clamp01((f - 0.94) / 0.06)) : 0
        return Circle()
            .fill(Palette.accent)
            .frame(width: Metrics.dot, height: Metrics.dot)
            .scaleEffect(1 - 0.4 * f)
            .opacity(alpha)
            .offset(x: x - Metrics.dot / 2, y: y - Metrics.dot / 2)
            .allowsHitTesting(false)
    }

    private func ghost(_ moment: IslandDownloadPillMoment, top: Double, width: Double) -> some View {
        let t = moment.ghost
        let first = t < (M.tapAt + M.expandAt) / 2
        let finger = IslandDownloadPillMoment.finger(t, tap: first ? M.tapAt : M.expandAt)
        let to = first ? buttonCentre(M.autoRow, top: top, width: width) : CGPoint(x: width / 2, y: top + Metrics.restHeight / 2)
        let from = CGPoint(x: to.x + (first ? 28 : 52), y: to.y + (first ? 72 : 104))
        let x = from.x + (to.x - from.x) * finger.k
        let y = from.y + (to.y - from.y) * finger.k
        return Circle()
            .fill(Color.rgba(120, 120, 128, 0.32))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.5))
            .frame(width: Metrics.ghost, height: Metrics.ghost)
            .scaleEffect(1 - 0.16 * finger.press)
            .opacity(t < 0 ? 0 : finger.alpha)
            .offset(x: x - Metrics.ghost / 2, y: y - Metrics.ghost / 2)
            .allowsHitTesting(false)
    }
}

/// The island's ring. At 100 % its tail chases its head round until the stroke is gone, while
/// the same stroke is drawn again as a tick.
private struct IslandDownloadPillRing: View {
    var p: Double
    var dd: Double

    var body: some View {
        let morph = M.easeInOut(dd / M.morphFor)
        let drawn = M.easeOut((dd - M.tickAt) / M.morphFor)
        let line = StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.24 * (1 - morph)), lineWidth: 3)
                .frame(width: 17, height: 17)
            Circle()
                .trim(from: 0, to: p * (1 - morph))
                .stroke(Palette.accentDark, style: line)
                .frame(width: 17, height: 17)
                .rotationEffect(.degrees(-90 + 360 * morph))
            IslandDownloadPillTick()
                .trim(from: 0, to: drawn)
                .stroke(Palette.greenDark, style: line)
        }
        .frame(width: Metrics.ringBox, height: Metrics.ringBox)
    }
}

private struct IslandDownloadPillTick: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 22
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 6 * s, y: rect.minY + 11.4 * s))
        path.addLine(to: CGPoint(x: rect.minX + 9.6 * s, y: rect.minY + 15 * s))
        path.addLine(to: CGPoint(x: rect.minX + 16.2 * s, y: rect.minY + 7.4 * s))
        return path
    }
}

/// One rolling digit of a readout: the numeral and the next one, behind a one-line window.
private struct IslandDownloadPillDigit: View {
    var position: Double
    var shown: Double
    var size: CGSize
    var font: Font
    var colour: Color

    var body: some View {
        let base = position.rounded(.down)
        let digit = Int(base) % 10
        VStack(spacing: 0) {
            Text("\(digit)").frame(width: size.width, height: size.height)
            Text("\((digit + 1) % 10)").frame(width: size.width, height: size.height)
        }
        .font(font)
        .monospacedDigit()
        .foregroundStyle(colour)
        .offset(y: -(position - base) * size.height)
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipped()
        .opacity(shown)
    }
}

/// A row's round button: the download arrow, a small ring with a stop square, or a green tick.
private struct IslandDownloadPillButton: View {
    var active: Double
    var done: Double
    var p: Double

    var body: some View {
        ZStack {
            ZStack {
                Circle().fill(Palette.accent.opacity(0.12))
                Image(systemName: "arrow.down")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.accent)
            }
            .opacity(1 - M.clamp01(max(active, done)))
            ZStack {
                Circle()
                    .stroke(Palette.accent.opacity(0.18), lineWidth: 2.5)
                    .frame(width: 24, height: 24)
                Circle()
                    .trim(from: 0, to: p)
                    .stroke(Palette.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .frame(width: 24, height: 24)
                    .rotationEffect(.degrees(-90))
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Palette.accent)
                    .frame(width: 8, height: 8)
            }
            .opacity(active)
            ZStack {
                Circle().fill(Palette.green)
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
            }
            .scaleEffect(0.6 + 0.4 * done)
            .opacity(M.clamp01(done * 1.5))
        }
        .frame(width: Metrics.button, height: Metrics.button)
    }
}
