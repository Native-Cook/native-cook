import SwiftUI
import UIKit

/// The numbers every stack shares: one loop, in seconds, and the island's sizes in points.
private enum IslandRideTrackerTiming {
    static let tapOpen = 1.45
    static let expandAt = 1.5
    static let countAt = 2.0
    /// How long the ride takes once the island is open; the minutes change every `ride / 4`.
    static let ride = 3.6
    static let tapClose = 5.95
    static let collapseAt = 6.0
    static let minimalAt = 6.8
    /// The ride starts over while the minimal circle hides the minutes.
    static let resetAt = 7.25
    static let compactAt = 7.7
    /// After a touch the loop waits this long, then comes back through the minimal circle.
    static let userHold = 2.0
    static let resumeGap = 0.6

    static let minutes = 4
    static let minuteStep = ride / Double(minutes)
    static let rollFor = 0.4
    static let rollSlide = 9.0

    static let springOmega = 14.0
    static let springZeta = 0.72
    static let springDone = 1.2
    static let fadeFor = 0.2
}

private enum IslandRideTrackerMetrics {
    static let pillWidth = 126.0
    static let pillHeight = 37.0
    static let pillTop = 11.0
    static let expandedWidth = 353.0
    static let expandedHeight = 150.0
    static let expandedRadius = 40.0
    static let expandedMargin = 20.0
    static let pad = 20.0
    static let car = 24.0
    static let ghost = 44.0
}

private enum IslandRideTrackerPalette {
    static let accent = Color(red: 0x30 / 255, green: 0xD1 / 255, blue: 0x58 / 255)
    static let page = Color(red: 0xF2 / 255, green: 0xF2 / 255, blue: 0xF7 / 255)
    static let ink = Color(red: 0x11 / 255, green: 0x11 / 255, blue: 0x14 / 255)
    static let mute = Color(red: 0x8E / 255, green: 0x8E / 255, blue: 0x93 / 255)
    static let rule = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.2)
    static let islandFill = Color(red: 0x2C / 255, green: 0x2C / 255, blue: 0x2E / 255)
    static let track = Color(red: 0x3A / 255, green: 0x3A / 255, blue: 0x3C / 255)
    static let avatar = Color(red: 0xE5 / 255, green: 0xE5 / 255, blue: 0xEA / 255)
    static let star = Color(red: 1, green: 0x9F / 255, blue: 0x0A / 255)
}

private enum IslandRideTrackerState {
    case compact, expanded, minimal
}

private enum IslandRideTrackerMath {
    static func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
        min(high, max(low, value))
    }

    static func smooth(_ x: Double) -> Double {
        let k = clamp(x, 0, 1)
        return k * k * (3 - 2 * k)
    }

    /// 0 → 1 along the block's spring `x` seconds after it started; a short fade under reduced motion.
    static func morph(_ x: Double, reduced: Bool) -> Double {
        typealias T = IslandRideTrackerTiming
        if x <= 0 { return 0 }
        if reduced { return smooth(x / T.fadeFor) }
        if x >= T.springDone { return 1 }
        let damped = T.springOmega * (1 - T.springZeta * T.springZeta).squareRoot()
        let decay = T.springZeta * T.springOmega
        return 1 - exp(-decay * x) * (cos(damped * x) + (decay / damped) * sin(damped * x))
    }

    /// The minutes left, as a number that slides from one whole minute to the next.
    static func minutes(ride: Double) -> Double {
        typealias T = IslandRideTrackerTiming
        var value = Double(T.minutes)
        for k in 1..<T.minutes {
            value -= smooth((ride - Double(k) * T.minuteStep) / T.rollFor)
        }
        return value
    }
}

/// One morph: where it started, where it is going and when it left.
private struct IslandRideTrackerMorph {
    var from = 0.0
    var to = 0.0
    var start = Date.distantPast

    func value(at date: Date, reduced: Bool) -> Double {
        from + (to - from) * IslandRideTrackerMath.morph(date.timeIntervalSince(start), reduced: reduced)
    }
}

/// Everything one frame draws, as plain values.
private struct IslandRideTrackerFrame {
    /// 0 is the compact pill, 1 the expanded island; the spring may pass either end.
    var open = 0.0
    /// 1 is the minimal circle.
    var small = 0.0
    /// Seconds of the ride that have played.
    var ride = 0.0
    var ghost = 0.0
    var ghostPress = 0.0
    var ghostClosing = false
    var target = IslandRideTrackerState.compact
}

/// A trip page for an invented ride app and, on top of it, a drawn Dynamic Island that carries the ride
/// as a live activity: compact (car and minutes), expanded (driver, plate, route) and minimal (a
/// circle). Tap the island to expand or collapse it, tap outside to collapse, long press to expand.
struct IslandRideTracker: View {
    static let loop: Double = 9

    /// Plays the ride by itself, in a loop, with a ghost finger where the taps happen.
    var autoPlay = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private typealias T = IslandRideTrackerTiming
    private typealias M = IslandRideTrackerMetrics
    private typealias P = IslandRideTrackerPalette
    private typealias Maths = IslandRideTrackerMath

    @State private var origin = Date()
    /// False while the loop plays, true from a touch until the loop takes over again.
    @State private var byHand = false
    @State private var target = IslandRideTrackerState.compact
    @State private var open = IslandRideTrackerMorph()
    @State private var small = IslandRideTrackerMorph()
    @State private var rideBase = 0.0
    @State private var rideSince: Date?
    /// The ride a resumed loop keeps until the minimal circle hides the minutes.
    @State private var held = -1.0
    @State private var touches = 0
    @State private var touching = false
    /// Keeps the timeline running for a while after a touch when no loop plays.
    @State private var awake = false
    @State private var haptic = UIImpactFeedbackGenerator(style: .light)

    private var looping: Bool { autoPlay && !reduceMotion }

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let screen = CGSize(
                width: proxy.size.width + insets.leading + insets.trailing,
                height: proxy.size.height + insets.top + insets.bottom
            )
            let pillTop = insets.top >= 54 ? M.pillTop : insets.top + 6
            let expandedWidth = min(M.expandedWidth, screen.width - M.expandedMargin * 2)

            ZStack(alignment: .topLeading) {
                IslandRideTrackerPage(top: pillTop + M.pillHeight + 24)
                    .frame(width: screen.width, height: screen.height, alignment: .topLeading)
                    .contentShape(Rectangle())
                    .onTapGesture { act { if target != .compact { go(.compact, at: $0) } } }

                TimelineView(.animation(paused: !(looping || awake))) { timeline in
                    let frame = frame(at: timeline.date)
                    let o = max(frame.open, 0)
                    let lift = Maths.clamp(o, 0, 1)
                    let width = max(M.pillHeight, M.pillWidth + (expandedWidth - M.pillWidth) * o - (M.pillWidth - M.pillHeight) * frame.small)
                    let height = M.pillHeight + (M.expandedHeight - M.pillHeight) * o
                    let radius = M.pillHeight / 2 + (M.expandedRadius - M.pillHeight / 2) * lift
                    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)

                    ZStack(alignment: .topLeading) {
                        Color.black.opacity(0.08 * lift).allowsHitTesting(false)

                        IslandRideTrackerIsland(
                            open: frame.open, small: frame.small, ride: frame.ride,
                            expandedWidth: expandedWidth, reduced: reduceMotion
                        )
                        .frame(width: width, height: height, alignment: .top)
                        .background(Color.black)
                        .clipShape(shape)
                        .shadow(color: .black.opacity(0.16 * lift), radius: 4, x: 0, y: 4)
                        .shadow(color: .black.opacity(0.24 * lift), radius: 20, x: 0, y: 18)
                        .contentShape(shape.inset(by: -8))
                        .gesture(
                            LongPressGesture(minimumDuration: 0.35)
                                .onEnded { _ in
                                    act { now in
                                        guard target != .expanded else { return }
                                        haptic.impactOccurred()
                                        go(.expanded, at: now)
                                    }
                                }
                                .exclusively(before: TapGesture().onEnded {
                                    act { now in
                                        if target == .expanded {
                                            go(.compact, at: now)
                                        } else {
                                            haptic.impactOccurred()
                                            go(.expanded, at: now)
                                        }
                                    }
                                })
                        )
                        .accessibilityElement()
                        .accessibilityLabel("Ride, arriving soon")
                        .accessibilityAddTraits(.isButton)
                        .position(x: screen.width / 2, y: pillTop + height / 2)

                        Circle()
                            .fill(Color(red: 142 / 255, green: 142 / 255, blue: 147 / 255).opacity(0.45))
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 1))
                            .frame(width: M.ghost, height: M.ghost)
                            .scaleEffect(1 - 0.16 * frame.ghostPress)
                            .opacity(frame.ghost)
                            .position(
                                x: screen.width / 2,
                                y: pillTop + (frame.ghostClosing ? M.expandedHeight : M.pillHeight) / 2
                            )
                            .allowsHitTesting(false)
                    }
                    .frame(width: screen.width, height: screen.height, alignment: .topLeading)
                }
            }
            .frame(width: screen.width, height: screen.height, alignment: .topLeading)
            .offset(x: -insets.leading, y: -insets.top)
        }
        .background(P.page.ignoresSafeArea())
        .preferredColorScheme(.light)
        .statusBarHidden()
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !touching else { return }
                    touching = true
                    takeOver(at: Date())
                    touches += 1
                }
                .onEnded { _ in
                    touching = false
                    touches += 1
                }
        )
        .onAppear {
            origin = Date()
            haptic.prepare()
        }
        .onChange(of: reduceMotion) { _, reduced in
            // Reduced motion shows the compact pill, still; without it the loop picks up again.
            if reduced { act { go(.compact, at: $0) } }
            touches += 1
        }
        .task(id: touches) {
            guard touches > 0 else { return }
            do {
                if looping {
                    try await Task.sleep(for: .seconds(T.userHold))
                    if target != .compact {
                        go(.compact, at: Date())
                        try await Task.sleep(for: .seconds(T.resumeGap))
                    }
                    resume(at: Date())
                } else {
                    try await Task.sleep(for: .seconds(T.ride + 2))
                    awake = false
                }
            } catch {}
        }
    }

    // MARK: Clock

    /// The state the loop is heading for at `t` seconds into it.
    private func loopTarget(_ t: Double) -> IslandRideTrackerState {
        if t >= T.expandAt && t < T.collapseAt { return .expanded }
        if t >= T.minimalAt && t < T.compactAt { return .minimal }
        return .compact
    }

    private func frame(at date: Date) -> IslandRideTrackerFrame {
        var frame = IslandRideTrackerFrame()
        guard looping, !byHand else {
            frame.open = open.value(at: date, reduced: reduceMotion)
            frame.small = small.value(at: date, reduced: reduceMotion)
            frame.ride = min(T.ride, rideBase + (rideSince.map { max(0, date.timeIntervalSince($0)) } ?? 0))
            frame.target = target
            return frame
        }
        let elapsed = max(0, date.timeIntervalSince(origin))
        let t = elapsed.truncatingRemainder(dividingBy: Self.loop)
        frame.target = loopTarget(t)
        if t < T.expandAt {
            frame.open = 0
        } else if t < T.collapseAt {
            frame.open = Maths.morph(t - T.expandAt, reduced: false)
        } else {
            frame.open = 1 - Maths.morph(t - T.collapseAt, reduced: false)
        }
        if t < T.minimalAt {
            frame.small = 0
        } else if t < T.compactAt {
            frame.small = Maths.morph(t - T.minimalAt, reduced: false)
        } else {
            frame.small = 1 - Maths.morph(t - T.compactAt, reduced: false)
        }
        if t < T.countAt || t >= T.resetAt {
            frame.ride = 0
        } else if held >= 0 && elapsed < Self.loop {
            frame.ride = held
        } else {
            frame.ride = min(t - T.countAt, T.ride)
        }
        frame.ghostClosing = t > (T.tapOpen + T.tapClose) / 2
        let tap = frame.ghostClosing ? T.tapClose : T.tapOpen
        frame.ghost = Maths.clamp(1 - (abs(t - tap) - 0.2) / 0.25, 0, 1)
        frame.ghostPress = Maths.clamp(1 - abs(t - tap) / 0.14, 0, 1)
        return frame
    }

    // MARK: Touch

    /// A touch takes the island from the loop: the morphs carry on from where the loop had them.
    private func takeOver(at now: Date) {
        awake = true
        guard !byHand else { return }
        let frame = frame(at: now)
        byHand = true
        target = frame.target
        open = IslandRideTrackerMorph(from: frame.open, to: frame.target == .expanded ? 1 : 0, start: now)
        small = IslandRideTrackerMorph(from: frame.small, to: frame.target == .minimal ? 1 : 0, start: now)
        rideBase = frame.ride
        rideSince = frame.target == .expanded ? now : nil
    }

    private func act(_ change: (Date) -> Void) {
        let now = Date()
        takeOver(at: now)
        change(now)
    }

    private func go(_ next: IslandRideTrackerState, at now: Date) {
        let frame = frame(at: now)
        let openNext = next == .expanded ? 1.0 : 0.0
        if openNext != open.to { open = IslandRideTrackerMorph(from: frame.open, to: openNext, start: now) }
        let smallNext = next == .minimal ? 1.0 : 0.0
        if smallNext != small.to { small = IslandRideTrackerMorph(from: frame.small, to: smallNext, start: now) }
        rideBase = frame.ride
        rideSince = next == .expanded ? now : nil
        target = next
    }

    /// The loop comes back at the minimal circle, which hides the minutes while they start over.
    private func resume(at now: Date) {
        held = frame(at: now).ride
        origin = now.addingTimeInterval(-T.minimalAt)
        byHand = false
        target = .compact
        open = IslandRideTrackerMorph()
        small = IslandRideTrackerMorph()
        rideBase = 0
        rideSince = nil
    }
}

// MARK: - Island

/// What the island holds: the three states stacked, each fading in over its own part of the morph.
private struct IslandRideTrackerIsland: View {
    private typealias T = IslandRideTrackerTiming
    private typealias M = IslandRideTrackerMetrics
    private typealias P = IslandRideTrackerPalette
    private typealias Maths = IslandRideTrackerMath

    let open: Double
    let small: Double
    let ride: Double
    let expandedWidth: Double
    let reduced: Bool

    var body: some View {
        let lift = Maths.clamp(open, 0, 1)
        let minutes = Maths.minutes(ride: ride)

        ZStack(alignment: .top) {
            HStack(spacing: 0) {
                Image(systemName: "car.fill")
                    .font(.system(size: 14, weight: .semibold))
                Spacer(minLength: 0)
                IslandRideTrackerRoll(minutes: minutes, size: 14, reduced: reduced)
                Text(" min").font(.system(size: 14, weight: .semibold))
            }
            .foregroundStyle(P.accent)
            .padding(.horizontal, 12)
            .frame(width: M.pillWidth, height: M.pillHeight)
            .opacity(Maths.clamp(1 - open * 3, 0, 1) * Maths.clamp(1 - small * 3, 0, 1))
            .offset(y: reduced ? 0 : lift * 6)

            Image(systemName: "car.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(P.accent)
                .frame(width: M.pillHeight, height: M.pillHeight)
                .opacity(Maths.clamp((small - 0.5) * 2, 0, 1))

            expanded(minutes: minutes)
                .opacity(Maths.clamp((open - 0.5) * 2, 0, 1))
                .offset(y: reduced ? 0 : (lift - 1) * 8)
        }
    }

    private func expanded(minutes: Double) -> some View {
        let routeWidth = expandedWidth - M.pad * 2
        let carX = Maths.smooth(ride / T.ride) * (routeWidth - M.car)

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text("DO")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(P.islandFill, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 0) {
                        Text("Arriving in ").foregroundStyle(.white)
                        IslandRideTrackerRoll(minutes: minutes, size: 17, reduced: reduced)
                            .foregroundStyle(P.accent)
                        Text(" min").foregroundStyle(.white)
                    }
                    .font(.system(size: 17, weight: .semibold))
                    Text("Dana · Grey sedan")
                        .font(.system(size: 13))
                        .foregroundStyle(P.mute)
                }
                Spacer(minLength: 0)
                Text("HPR 4821")
                    .font(.system(size: 13, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(P.islandFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .frame(height: 44)

            ZStack(alignment: .leading) {
                Capsule().fill(P.track).frame(width: routeWidth, height: 4)
                Capsule().fill(P.accent).frame(width: carX + M.car / 2, height: 4)
                Circle().fill(P.accent).frame(width: 8, height: 8)
                RoundedRectangle(cornerRadius: 2).fill(.white).frame(width: 8, height: 8)
                    .offset(x: routeWidth - 8)
                Image(systemName: "car.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: M.car - 4, height: M.car - 4)
                    .background(P.accent, in: Circle())
                    .padding(2)
                    .background(Color.black, in: Circle())
                    .offset(x: carX)
            }
            .frame(width: routeWidth, height: M.car, alignment: .leading)
            .padding(.top, 24)

            HStack {
                Text("Pickup")
                Spacer(minLength: 0)
                Text("Drop-off")
            }
            .font(.system(size: 12))
            .foregroundStyle(P.mute)
            .padding(.top, 4)
        }
        .lineLimit(1)
        .padding(.horizontal, M.pad)
        .padding(.top, M.pad)
        .frame(width: expandedWidth, height: M.expandedHeight, alignment: .top)
    }
}

/// One digit that rolls to the next minute: the old one slides up and fades, the new one follows.
private struct IslandRideTrackerRoll: View {
    let minutes: Double
    let size: Double
    let reduced: Bool

    var body: some View {
        ZStack {
            Text("4").hidden()
            ForEach(1...IslandRideTrackerTiming.minutes, id: \.self) { digit in
                let away = minutes - Double(digit)
                Text("\(digit)")
                    .opacity(IslandRideTrackerMath.clamp(1 - abs(away), 0, 1))
                    .offset(y: reduced ? 0 : away * IslandRideTrackerTiming.rollSlide)
            }
        }
        .font(.system(size: size, weight: .semibold))
        .monospacedDigit()
    }
}

// MARK: - Page

/// The trip page under the island. Nothing on it moves, so it is laid out once.
private struct IslandRideTrackerPage: View {
    private typealias P = IslandRideTrackerPalette

    let top: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Your ride")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(P.ink)
            Text("Hopper · Trip to Alder Street")
                .font(.system(size: 15))
                .foregroundStyle(P.mute)
                .padding(.top, 2)
                .padding(.bottom, 20)

            VStack(spacing: 0) {
                stop("Pickup", "14 Marlow Lane", "9:41") {
                    Circle().fill(P.accent).frame(width: 12, height: 12)
                }
                HStack(spacing: 12) {
                    VStack(spacing: 3) {
                        ForEach(0..<4, id: \.self) { _ in
                            Circle().fill(Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.3))
                                .frame(width: 3, height: 3)
                        }
                    }
                    .frame(width: 12)
                    Rectangle().fill(P.rule).frame(height: 1 / UIScreen.main.scale)
                }
                .frame(height: 24)
                .padding(.vertical, -8)
                stop("Drop-off", "220 Alder Street", "9:52") {
                    RoundedRectangle(cornerRadius: 3).fill(P.ink).frame(width: 12, height: 12)
                }
            }
            .padding(16)
            .modifier(IslandRideTrackerCard())
            .padding(.bottom, 12)

            HStack(spacing: 12) {
                Text("DO")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(P.ink)
                    .frame(width: 44, height: 44)
                    .background(P.avatar, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text("Dana Okafor")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(P.ink)
                    Text("HPR 4821 · Grey sedan")
                        .font(.system(size: 15))
                        .foregroundStyle(P.mute)
                }
                Spacer(minLength: 0)
                HStack(spacing: 4) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(P.star)
                    Text("4.9")
                        .font(.system(size: 15, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(P.ink)
                }
            }
            .padding(16)
            .modifier(IslandRideTrackerCard())
            .padding(.bottom, 16)

            HStack(spacing: 8) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .semibold))
                Text("Share trip")
                    .font(.system(size: 17, weight: .semibold))
            }
            .foregroundStyle(P.ink)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                Color(red: 118 / 255, green: 118 / 255, blue: 128 / 255).opacity(0.12),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
            .accessibilityAddTraits(.isButton)
        }
        .lineLimit(1)
        .padding(.horizontal, 20)
        .padding(.top, top)
    }

    private func stop(_ caption: String, _ place: String, _ time: String, @ViewBuilder mark: () -> some View) -> some View {
        HStack(spacing: 12) {
            mark()
            VStack(alignment: .leading, spacing: 0) {
                Text(caption)
                    .font(.system(size: 13))
                    .foregroundStyle(P.mute)
                Text(place)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(P.ink)
            }
            Spacer(minLength: 0)
            Text(time)
                .font(.system(size: 15))
                .monospacedDigit()
                .foregroundStyle(P.mute)
        }
        .frame(height: 44)
    }
}

/// A white card with the soft two-layer shadow.
private struct IslandRideTrackerCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.04), radius: 1, x: 0, y: 1)
            .shadow(color: .black.opacity(0.06), radius: 12, x: 0, y: 8)
    }
}
