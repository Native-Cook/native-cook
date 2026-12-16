import SwiftUI
import UIKit

struct ShapeShiftWelcomePage {
    let title: String
    /// One line.
    let subtitle: String
}

/// A three-page welcome whose illustration is one flat shape that morphs between the pages:
/// a circle, a rounded square and a soft star. Swipe, or press Continue.
struct ShapeShiftWelcome: View {
    /// Seconds for one autoplay loop: page 1, a swipe to 2, to 3, and two swipes back.
    static let loop = 9.0

    /// Exactly three pages: one per shape.
    var pages = ShapeShiftWelcome.defaultPages
    var appName = "Plume"
    /// Swipes through the pages and back by itself every `loop` seconds.
    var autoPlay = false
    /// Called when "Get started" is pressed on the last page.
    var onDone: () -> Void = {}

    static let defaultPages = [
        ShapeShiftWelcomePage(title: "Catch every thought", subtitle: "Jot notes the moment they land."),
        ShapeShiftWelcomePage(title: "Turn notes into plans", subtitle: "Check things off as you go."),
        ShapeShiftWelcomePage(title: "Make it yours", subtitle: "Pin, colour and sort your way."),
    ]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var loopStart = Date()
    /// A finger or a button drives the pages; the loop waits.
    @State private var manual = false
    /// The page position under the finger while it drags.
    @State private var drag: Double?
    @State private var dragFrom = 0.0
    @State private var dragging = false
    @State private var spring = ShapeShiftWelcomeSpring()
    /// Changes with every touch; restarts the wait before the loop takes over again.
    @State private var touch = 0
    /// Without autoplay the timeline only runs for a moment after a touch.
    @State private var awake = false
    @State private var haptic = UIImpactFeedbackGenerator(style: .light)

    private typealias M = ShapeShiftWelcomeMetrics

    private var driven: Bool { manual || reduceMotion || !autoPlay }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            TimelineView(.animation(paused: reduceMotion || (!autoPlay && !awake))) { context in
                let position = position(at: context.date)
                let loopTime = driven ? nil : Optional(Self.loopTime(context.date, from: loopStart))
                VStack(spacing: 0) {
                    header
                    ZStack {
                        Canvas { canvas, _ in
                            ShapeShiftWelcomeArt.draw(&canvas, position: position)
                        }
                        .frame(width: M.stage, height: M.stage)
                        .accessibilityHidden(true)
                        if let loopTime {
                            let finger = Self.finger(at: loopTime, width: width)
                            Circle()
                                .fill(Color.black.opacity(0.16))
                                .overlay(Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 1.5))
                                .frame(width: M.finger, height: M.finger)
                                .opacity(finger.opacity)
                                .offset(x: finger.x)
                                .allowsHitTesting(false)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)

                    texts(position)
                    Canvas { canvas, _ in
                        ShapeShiftWelcomeArt.drawDots(&canvas, position: position)
                    }
                    .frame(width: M.dotsWidth, height: M.dot)
                    .padding(.top, 28)
                    .accessibilityHidden(true)
                    button(position)
                }
                .padding(.bottom, max(0, 16 - proxy.safeAreaInsets.bottom) + 8)
            }
            .contentShape(Rectangle())
            .gesture(swipe(width: width))
        }
        .background(M.background.ignoresSafeArea())
        .preferredColorScheme(.light)
        .onAppear {
            loopStart = .now
            haptic.prepare()
        }
        .task(id: touch) { await resume() }
    }

    private var header: some View {
        HStack {
            Text(appName)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(M.ink)
            Spacer()
            Button("Skip") { go(to: M.last) }
                .font(.system(size: 17))
                .foregroundStyle(M.accent)
        }
        .frame(height: 44)
        .padding(.horizontal, 24)
    }

    private func texts(_ position: Double) -> some View {
        ZStack {
            ForEach(0...M.last, id: \.self) { index in
                let shown = min(1, max(0, 1 - abs(position - Double(index)) * 2.5))
                VStack(spacing: 8) {
                    Text(pages[index].title)
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(M.ink)
                        .frame(height: 34)
                    Text(pages[index].subtitle)
                        .font(.system(size: 17))
                        .foregroundStyle(M.mute)
                        .frame(height: 22)
                }
                .lineLimit(1)
                .opacity(shown)
                // 12 pt of travel by the time the text has faded out.
                .offset(x: min(0.4, max(-0.4, Double(index) - position)) * 30)
                .accessibilityElement(children: .combine)
                .accessibilityHidden(shown < 0.5)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 72, alignment: .top)
        .padding(.horizontal, 24)
    }

    private func button(_ position: Double) -> some View {
        let next = min(1, max(0, 1 - (position - 1.2) / 0.25))
        let start = min(1, max(0, (position - 1.55) / 0.25))
        return Button(action: advance) {
            ZStack {
                Text("Continue").opacity(next).offset(y: -8 * (1 - next))
                Text("Get started").opacity(start).offset(y: 8 * (1 - start))
            }
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(M.accent, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(ShapeShiftWelcomePress(still: reduceMotion))
        .accessibilityLabel(position > 1.5 ? "Get started" : "Continue")
        .padding(.top, 32)
        .padding(.horizontal, 24)
    }

    // MARK: Position

    private func position(at date: Date) -> Double {
        if let drag { return drag }
        if driven { return spring.value(at: date) }
        return Self.loopPosition(Self.loopTime(date, from: loopStart))
    }

    /// Wall time since the loop began, wrapped to one period.
    private static func loopTime(_ date: Date, from start: Date) -> Double {
        max(0, date.timeIntervalSince(start)).truncatingRemainder(dividingBy: loop)
    }

    /// The page position (0…2, fractions are mid-morph) at loop time `t`.
    static func loopPosition(_ t: Double) -> Double {
        var position = 0.0
        for swipe in M.swipes where t >= swipe.start {
            let u = min(1, max(0, (t - swipe.start) / M.swipe))
            position = swipe.from + (swipe.to - swipe.from) * ShapeShiftWelcomeArt.inOut(u)
        }
        return position
    }

    /// The ghost finger of the autoplay loop, as an offset from the illustration's centre.
    private static func finger(at t: Double, width: Double) -> (opacity: Double, x: Double) {
        var result = (opacity: 0.0, x: 0.0)
        for swipe in M.swipes {
            let local = t - swipe.start
            guard local >= -M.fingerLead, local <= M.fingerLift else { continue }
            let fadeIn = min(1, max(0, (local + M.fingerLead) / M.fingerFade))
            let fadeOut = min(1, max(0, (M.fingerLift - local) / M.fingerFade))
            let u = ShapeShiftWelcomeArt.inOut(min(1, max(0, local / M.fingerMove)))
            // A swipe forward starts on the right and travels left.
            result = (min(fadeIn, fadeOut), (swipe.to > swipe.from ? 1 : -1) * (0.5 - u) * width * 0.44)
        }
        return result
    }

    // MARK: Touch

    private func touched() {
        manual = true
        awake = true
        touch += 1
    }

    private func go(to page: Int) {
        let now = Date.now
        let from = min(Double(M.last), max(0, position(at: now)))
        if reduceMotion {
            spring = ShapeShiftWelcomeSpring(rest: Double(page))
        } else {
            let speed = drag == nil && driven ? spring.speed(at: now) : 0
            spring = ShapeShiftWelcomeSpring(from: from, to: Double(page), velocity: speed, start: now)
        }
        drag = nil
        touched()
        haptic.impactOccurred()
    }

    private func advance() {
        let page = Int(position(at: .now).rounded())
        if page >= M.last {
            onDone()
            go(to: 0)
        } else {
            go(to: max(0, page) + 1)
        }
    }

    private func swipe(width: Double) -> some Gesture {
        let span = max(1, width * M.dragSpan)
        return DragGesture(minimumDistance: 10)
            .onChanged { value in
                if drag == nil && !dragging {
                    dragFrom = min(Double(M.last), max(0, position(at: .now)))
                    dragging = true
                    touched()
                }
                guard !reduceMotion else { return }
                drag = min(Double(M.last), max(0, dragFrom - value.translation.width / span))
            }
            .onEnded { value in
                let origin = dragFrom.rounded()
                let reach = min(Double(M.last), max(0, dragFrom - value.translation.width / span))
                let speed = -value.velocity.width / span
                let wanted = (reach + speed * 0.2).rounded()
                let target = min(Double(M.last), max(0, min(origin + 1, max(origin - 1, wanted))))
                spring = reduceMotion
                    ? ShapeShiftWelcomeSpring(rest: target)
                    : ShapeShiftWelcomeSpring(from: reach, to: target, velocity: speed, start: .now)
                drag = nil
                dragging = false
                touched()
                if target != origin { haptic.impactOccurred() }
            }
    }

    /// Two seconds after the last touch the pages ease back to the first and the loop restarts.
    private func resume() async {
        guard touch > 0 else { return }
        if !autoPlay || reduceMotion {
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled && !dragging { awake = false }
            return
        }
        try? await Task.sleep(for: .seconds(M.resume))
        guard !Task.isCancelled, !dragging else { return }
        let now = Date.now
        spring = ShapeShiftWelcomeSpring(from: spring.value(at: now), to: 0, velocity: 0, start: now)
        try? await Task.sleep(for: .seconds(M.settle))
        guard !Task.isCancelled, !dragging else { return }
        loopStart = .now
        manual = false
    }
}

// MARK: - Pieces

enum ShapeShiftWelcomeMetrics {
    static let background = Color(hex: 0xF2F2F7)
    static let ink = Color(hex: 0x111114)
    static let mute = Color(.sRGB, red: 60 / 255, green: 60 / 255, blue: 67 / 255, opacity: 0.6)
    static let accent = Color(hex: 0x3478F6)

    static let last = 2
    /// The illustration's canvas; the shape's centre is its middle.
    static let stage = 300.0
    static let dot = 8.0
    static let pill = 24.0
    static let dotGap = 8.0
    static let dotsWidth = pill + dot * 2 + dotGap * 2

    /// Autoplay: each swipe takes `swipe` seconds.
    static let swipes: [(start: Double, from: Double, to: Double)] = [(0.9, 0, 1), (3.0, 1, 2), (5.4, 2, 1), (6.9, 1, 0)]
    static let swipe = 0.9
    /// The ghost finger shows `fingerLead` before a swipe and lifts `fingerLift` into it.
    static let fingerLead = 0.25
    static let fingerMove = 0.7
    static let fingerLift = 0.8
    static let fingerFade = 0.2
    static let finger = 52.0
    /// Seconds without a touch before the loop takes over again, and the settle back to page 1.
    static let resume = 2.0
    static let settle = 0.7
    /// A finger's drag of this share of the screen width turns one page.
    static let dragSpan = 0.7
}

/// A critically damped spring sampled against the timeline's date, so a `Canvas` can read it.
struct ShapeShiftWelcomeSpring {
    var from = 0.0
    var to = 0.0
    /// Pages a second at `start`.
    var velocity = 0.0
    var start = Date.distantPast

    private static let omega = 14.0

    init() {}

    init(rest: Double) {
        from = rest
        to = rest
    }

    init(from: Double, to: Double, velocity: Double, start: Date) {
        self.from = from
        self.to = to
        self.velocity = velocity
        self.start = start
    }

    func value(at date: Date) -> Double {
        let t = min(10, max(0, date.timeIntervalSince(start)))
        let d = from - to
        return to + (d + (velocity + Self.omega * d) * t) * exp(-Self.omega * t)
    }

    func speed(at date: Date) -> Double {
        let t = min(10, max(0, date.timeIntervalSince(start)))
        let d = from - to
        let c = velocity + Self.omega * d
        return (c - Self.omega * (d + c * t)) * exp(-Self.omega * t)
    }
}

struct ShapeShiftWelcomePress: ButtonStyle {
    var still: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !still ? 0.97 : 1)
            .opacity(configuration.isPressed && still ? 0.72 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

enum ShapeShiftWelcomeArt {
    private typealias M = ShapeShiftWelcomeMetrics

    /// Outline points per shape; every shape has the same count, so a morph is a lerp of radii.
    private static let points = 64
    private static let glyph = 48.0
    private static let glyphScale = 2.0

    /// Circle (accent), rounded square (mint), star (peach), as sRGB.
    private static let colors: [(r: Double, g: Double, b: Double)] = [
        (0x34 / 255.0, 0x78 / 255.0, 0xF6 / 255.0),
        (0x3C / 255.0, 0xCF / 255.0, 0xA4 / 255.0),
        (0xFF / 255.0, 0xA4 / 255.0, 0x7E / 255.0),
    ]
    private static let dotGrey = (r: 0xC7 / 255.0, g: 0xC7 / 255.0, b: 0xCC / 255.0)

    private static let radii: [[Double]] = (0...2).map { shape in
        (0..<points).map { k in radius(shape, -Double.pi / 2 + 2 * Double.pi * Double(k) / Double(points)) }
    }

    private static func radius(_ shape: Int, _ angle: Double) -> Double {
        switch shape {
        case 0: return 118
        case 1: return 112 / pow(pow(abs(cos(angle)), 5) + pow(abs(sin(angle)), 5), 1 / 5)
        default: return 112 * (1 + 0.13 * cos(8 * angle))
        }
    }

    private static let pencil: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 30, y: 10))
        path.addLine(to: CGPoint(x: 38, y: 18))
        path.addLine(to: CGPoint(x: 18, y: 38))
        path.addLine(to: CGPoint(x: 9, y: 39))
        path.addLine(to: CGPoint(x: 10, y: 30))
        path.closeSubpath()
        path.move(to: CGPoint(x: 26, y: 14))
        path.addLine(to: CGPoint(x: 34, y: 22))
        return path
    }()

    private static let checklist: Path = {
        var path = Path()
        for y in [14.0, 24.0, 34.0] {
            path.move(to: CGPoint(x: 9, y: y))
            path.addLine(to: CGPoint(x: 12, y: y + 3))
            path.addLine(to: CGPoint(x: 17, y: y - 3))
            path.move(to: CGPoint(x: 23, y: y))
            path.addLine(to: CGPoint(x: 39, y: y))
        }
        return path
    }()

    private static let spark: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 24, y: 6))
        path.addQuadCurve(to: CGPoint(x: 42, y: 24), control: CGPoint(x: 27, y: 21))
        path.addQuadCurve(to: CGPoint(x: 24, y: 42), control: CGPoint(x: 27, y: 27))
        path.addQuadCurve(to: CGPoint(x: 6, y: 24), control: CGPoint(x: 21, y: 27))
        path.addQuadCurve(to: CGPoint(x: 24, y: 6), control: CGPoint(x: 21, y: 21))
        path.closeSubpath()
        return path
    }()

    static func inOut(_ u: Double) -> Double {
        u < 0.5 ? 4 * u * u * u : 1 - pow(-2 * u + 2, 3) / 2
    }

    private static func mix(_ a: (r: Double, g: Double, b: Double), _ b: (r: Double, g: Double, b: Double), _ f: Double) -> Color {
        Color(.sRGB, red: a.r + (b.r - a.r) * f, green: a.g + (b.g - a.g) * f, blue: a.b + (b.b - a.b) * f, opacity: 1)
    }

    /// The shape and its glyphs in the 300 pt stage.
    static func draw(_ canvas: inout GraphicsContext, position: Double) {
        let p = min(Double(M.last), max(0, position))
        let lower = min(M.last - 1, Int(p))
        let f = p - Double(lower)
        let a = radii[lower]
        let b = radii[lower + 1]
        let mid = M.stage / 2
        // A quarter turn per page: every shape looks the same after it, so rests are unturned.
        let turn = p * Double.pi / 2
        let squash = 1 - 0.06 * sin(Double.pi * f)

        func point(_ k: Int) -> CGPoint {
            let i = k % points
            let r = (a[i] + (b[i] - a[i]) * f) * squash
            let angle = -Double.pi / 2 + 2 * Double.pi * Double(i) / Double(points) + turn
            return CGPoint(x: mid + r * cos(angle), y: mid + r * sin(angle))
        }
        func middle(_ p: CGPoint, _ q: CGPoint) -> CGPoint { CGPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2) }

        // Smooth outline: each point is a control, the curve runs through the midpoints.
        var outline = Path()
        var current = point(1)
        outline.move(to: middle(point(0), current))
        for k in 1...points {
            let next = point(k + 1)
            outline.addQuadCurve(to: middle(current, next), control: current)
            current = next
        }
        outline.closeSubpath()
        canvas.fill(outline, with: .color(mix(colors[lower], colors[lower + 1], f)))

        for index in 0...M.last {
            let shown = min(1, max(0, 1 - abs(position - Double(index)) * 2))
            guard shown > 0 else { continue }
            var layer = canvas
            layer.opacity = shown
            layer.translateBy(x: mid, y: mid)
            let scale = (0.8 + 0.2 * shown) * glyphScale
            layer.scaleBy(x: scale, y: scale)
            layer.translateBy(x: -glyph / 2, y: -glyph / 2)
            let path = index == 0 ? pencil : index == 1 ? checklist : spark
            if index == 2 { layer.fill(path, with: .color(.white)) }
            layer.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: index == 2 ? 2 : 3.2, lineCap: .round, lineJoin: .round))
        }
    }

    /// Three dots; the one of the current page is a pill, and the width travels with the position.
    static func drawDots(_ canvas: inout GraphicsContext, position: Double) {
        var x = 0.0
        for index in 0...M.last {
            let on = max(0, 1 - abs(position - Double(index)))
            let width = M.dot + (M.pill - M.dot) * on
            let rect = CGRect(x: x, y: 0, width: width, height: M.dot)
            canvas.fill(Path(roundedRect: rect, cornerRadius: M.dot / 2), with: .color(mix(dotGrey, colors[0], min(1, on))))
            x += width + M.dotGap
        }
    }
}
