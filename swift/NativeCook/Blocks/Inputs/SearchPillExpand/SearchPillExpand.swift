import SwiftUI
import UIKit

struct SearchPillExpandPerson: Identifiable {
    let name: String
    let status: String
    let tint: UInt32
    let ink: UInt32
    var id: String { name }

    var initials: String {
        String(name.split(separator: " ").compactMap(\.first).prefix(2)).uppercased()
    }
}

let searchPillExpandPeople: [SearchPillExpandPerson] = [
    .init(name: "Daniel Reyes", status: "Out of office until Monday", tint: 0xE3ECFF, ink: 0x3B63C9),
    .init(name: "Emma Okafor", status: "At the studio", tint: 0xFFE8D9, ink: 0xC2622B),
    .init(name: "Jonas Weller", status: "Typing less, calling more", tint: 0xE2F4E8, ink: 0x2F8A52),
    .init(name: "Marcus Bell", status: "Available", tint: 0xEDE7FF, ink: 0x6B4FD1),
    .init(name: "Maya Lindqvist", status: "On a call", tint: 0xFFE3EA, ink: 0xC6436A),
    .init(name: "Priya Nair", status: "Back at 3 pm", tint: 0xFFF1CF, ink: 0xA97A12),
    .init(name: "Sofia Brandt", status: "Travelling this week", tint: 0xDDF3F5, ink: 0x1F8591),
    .init(name: "Tom Hartley", status: "Do not disturb", tint: 0xECECF0, ink: 0x5C5C66),
]

/// The numbers of the loop and the layout, shared by the engine and the view.
enum SearchPillExpandMetrics {
    // One loop, in seconds: rest, a ghost tap on search, the pill opens, "ma" is typed and the
    // list filters, the clear button empties the field, Cancel closes the pill, rest.
    static let autoQuery = "ma"
    static let tOpen = 0.9
    static let tKey1 = 2.2
    static let tKey2 = 2.8
    static let tClear = 5.5
    static let tCancel = 6.9
    // After a touch the loop waits this long, closes the search and starts again.
    static let userHold = 2.0
    static let resume = 0.9

    // The morph's spring (response 0.5 s, damping 0.82) in closed form.
    static let springZW = 0.82 * (2 * Double.pi / 0.5)
    static let springWD = (2 * Double.pi / 0.5) * (1 - 0.82 * 0.82).squareRoot()
    static let springEnd = 1.2
    static let filterFor = 0.35
    static let hasFor = 0.18
    static let fadeFor = 0.22

    static let margin = 16.0
    static let headerTop = 8.0
    static let headerRow = 44.0
    static let button = 40.0
    static let cancelWidth = 58.0
    static let cancelGap = 12.0
    static let listTop = 92.0
    static let listShift = 28.0
    static let rowHeight = 64.0
    static let ghost = 44.0

    static let page: UInt32 = 0xF2F2F7
    static let fill: UInt32 = 0xE4E4E9
    static let ink: UInt32 = 0x1C1C1E
    static let mute: UInt32 = 0x8E8E93
    static let accent: UInt32 = 0x5856D6

    static func clamp01(_ x: Double) -> Double { min(1, max(0, x)) }
    static func lerp(_ a: Double, _ b: Double, _ k: Double) -> Double { a + (b - a) * k }
    static func ease(_ x: Double) -> Double {
        let k = clamp01(x)
        return k * k * (3 - 2 * k)
    }

    static func springStep(_ s: Double) -> Double {
        if s <= 0 { return 0 }
        if s >= springEnd { return 1 }
        return 1 - exp(-springZW * s) * (cos(springWD * s) + (springZW / springWD) * sin(springWD * s))
    }

    /// When a row leaves in the loop: 0 never, 1 with the first letter, 2 with the second.
    static func dropStep(_ name: String) -> Int {
        let lower = name.lowercased()
        if !lower.contains(autoQuery.prefix(1)) { return 1 }
        return lower.contains(autoQuery) ? 0 : 2
    }

    static func autoOpen(_ t: Double) -> Double {
        if t < tOpen { return 0 }
        return t < tCancel ? springStep(t - tOpen) : 1 - springStep(t - tCancel)
    }

    static func autoVis(_ drop: Int, _ t: Double) -> Double {
        if drop == 0 { return 1 }
        let at = drop == 1 ? tKey1 : tKey2
        if t < at { return 1 }
        return t < tClear ? 1 - ease((t - at) / filterFor) : ease((t - tClear) / filterFor)
    }

    static func autoHas(_ t: Double) -> Double {
        if t < tKey1 { return 0 }
        return t < tClear ? clamp01((t - tKey1) / hasFor) : 1 - clamp01((t - tClear) / hasFor)
    }

    static func autoLength(_ t: Double) -> Int {
        if t < tKey1 || t >= tClear { return 0 }
        return t < tKey2 ? 1 : 2
    }

    /// The caret is lit for half a second after a key, then blinks once a second.
    static func autoCaret(_ t: Double) -> Double {
        guard t > tOpen + 0.35, t < tCancel else { return 0 }
        let key = t >= tClear ? tClear : t >= tKey2 ? tKey2 : t >= tKey1 ? tKey1 : tOpen
        let phase = (t - key).truncatingRemainder(dividingBy: 1)
        if phase < 0.5 { return 1 }
        if phase < 0.58 { return 1 - (phase - 0.5) / 0.08 }
        return phase < 0.92 ? 0 : (phase - 0.92) / 0.08
    }

    /// How visible the ghost finger is around a tap at `at`.
    static func tapFade(_ t: Double, _ at: Double) -> Double {
        let d = t - at
        if d < -0.4 || d > 0.4 { return 0 }
        if d < -0.12 { return (d + 0.4) / 0.28 }
        return d < 0.12 ? 1 : 1 - (d - 0.12) / 0.28
    }

    static func matches(_ name: String, _ query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        return needle.isEmpty || name.lowercased().contains(needle)
    }

    static func mix(_ a: UInt32, _ b: UInt32, _ k: Double) -> Color {
        func channel(_ shift: UInt32) -> Double {
            lerp(Double((a >> shift) & 0xFF), Double((b >> shift) & 0xFF), clamp01(k)) / 255
        }
        return Color(.sRGB, red: channel(16), green: channel(8), blue: channel(0), opacity: 1)
    }
}

/// Everything one frame draws, as plain values.
struct SearchPillExpandFrame {
    var open = 0.0
    var vis: [Double] = []
    var has = 0.0
    /// Letters of the loop's query on screen; -1 while the finger owns the field.
    var length = -1
    /// Letters the names colour: the query, kept while the colour fades after a clear.
    var markLength = 0
    var caret = 0.0
    /// The ghost finger: which control it taps (0 search, 1 clear, 2 Cancel), how visible, how pressed.
    var ghostTarget = 0
    var ghostFade = 0.0
    var ghostPress = 0.0
    var ghostSlide = 0.0
}

/// The loop clock and, for a real touch, the tweens the finger started.
struct SearchPillExpandEngine {
    private typealias M = SearchPillExpandMetrics

    struct Tween {
        var from = 0.0
        var to = 0.0
        var start = Date.distantPast
    }

    var auto = false
    var origin = Date.now
    var isOpen = false
    /// True while a tween the finger started is still moving.
    var busy = false
    var drops: [Int]
    private var open = Tween()
    private var has = Tween()
    private var rowsFrom: [Double]
    private var rowsTo: [Double]
    private var rowsStart = Date.distantPast

    init(people: [SearchPillExpandPerson]) {
        drops = people.map { M.dropStep($0.name) }
        rowsFrom = people.map { _ in 1 }
        rowsTo = rowsFrom
    }

    func loopTime(at date: Date) -> Double {
        let t = date.timeIntervalSince(origin).truncatingRemainder(dividingBy: SearchPillExpand.loop)
        return t < 0 ? t + SearchPillExpand.loop : t
    }

    func frame(at date: Date, reduced: Bool) -> SearchPillExpandFrame {
        var f = SearchPillExpandFrame()
        if auto {
            let t = loopTime(at: date)
            f.open = M.autoOpen(t)
            f.vis = drops.map { M.autoVis($0, t) }
            f.has = M.autoHas(t)
            f.length = M.autoLength(t)
            f.markLength = t < M.tKey1 ? 0 : t < M.tKey2 ? 1 : 2
            f.caret = M.autoCaret(t)
            let at = t < (M.tOpen + M.tClear) / 2 ? M.tOpen : t < (M.tClear + M.tCancel) / 2 ? M.tClear : M.tCancel
            f.ghostTarget = at == M.tOpen ? 0 : at == M.tClear ? 1 : 2
            f.ghostFade = M.tapFade(t, at)
            f.ghostPress = max(0, 1 - abs(t - at) / 0.14)
            f.ghostSlide = t < at ? (1 - f.ghostFade) * 10 : 0
        } else {
            let since = date.timeIntervalSince(open.start)
            f.open = M.lerp(open.from, open.to, reduced ? M.ease(since / M.fadeFor) : M.springStep(since))
            let k = M.ease(date.timeIntervalSince(rowsStart) / M.filterFor)
            f.vis = zip(rowsFrom, rowsTo).map { M.lerp($0, $1, k) }
            f.has = M.lerp(has.from, has.to, M.clamp01(date.timeIntervalSince(has.start) / M.hasFor))
        }
        return f
    }

    /// Hands the screen to the finger, keeping every value where the loop had it. Returns the
    /// letters the loop had typed.
    mutating func takeOver(at date: Date) -> String {
        let t = loopTime(at: date)
        let f = frame(at: date, reduced: false)
        auto = false
        isOpen = t >= M.tOpen && t < M.tCancel
        open = Tween(from: f.open, to: isOpen ? 1 : 0, start: .distantPast)
        has = Tween(from: f.has, to: f.length > 0 ? 1 : 0, start: .distantPast)
        rowsFrom = f.vis
        rowsTo = f.vis.map { $0 > 0.5 ? 1 : 0 }
        rowsStart = .distantPast
        return String(M.autoQuery.prefix(max(f.length, 0)))
    }

    mutating func filter(_ query: String, people: [SearchPillExpandPerson], at date: Date, reduced: Bool) {
        let f = frame(at: date, reduced: reduced)
        rowsFrom = f.vis
        rowsTo = people.map { M.matches($0.name, query) ? 1 : 0 }
        rowsStart = date
        has = Tween(from: f.has, to: query.isEmpty ? 0 : 1, start: date)
        busy = true
    }

    mutating func setOpen(_ value: Bool, at date: Date, reduced: Bool) {
        open = Tween(from: frame(at: date, reduced: reduced).open, to: value ? 1 : 0, start: date)
        isOpen = value
        busy = true
    }

    /// Starts the loop from the resting screen.
    mutating func restart(at date: Date) {
        auto = true
        origin = date
        isOpen = false
    }
}

/// A contacts page whose round search button grows into a search pill: its left edge springs to
/// the margin, Cancel slides in at the right, the title folds away and the list moves up. Typing
/// filters the rows and colours the letters that match.
struct SearchPillExpand: View {
    /// Seconds of one autoPlay loop.
    static let loop: Double = 9

    /// Plays the search by itself, in a loop: open, type, clear, cancel.
    var autoPlay = false
    var people = searchPillExpandPeople

    private typealias M = SearchPillExpandMetrics

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var engine = SearchPillExpandEngine(people: searchPillExpandPeople)
    @State private var typed = ""
    /// The coloured letters keep the last query while they fade out.
    @State private var shown = ""
    @State private var idle: Task<Void, Never>?
    @State private var busyUntil = Date.distantPast
    @State private var haptic = UIImpactFeedbackGenerator(style: .light)
    @FocusState private var focused: Bool

    private var loops: Bool { autoPlay && !reduceMotion }

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            TimelineView(.animation(paused: !engine.auto && !engine.busy)) { timeline in
                screen(engine.frame(at: timeline.date, reduced: reduceMotion), width: width)
            }
            .frame(width: width, height: proxy.size.height, alignment: .topLeading)
        }
        .background(Color(hex: M.page).ignoresSafeArea())
        .ignoresSafeArea(.keyboard)
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in touched() })
        .onChange(of: typed) { _, text in
            if !text.isEmpty { shown = text }
            guard !engine.auto else { return }
            engine.filter(text, people: people, at: .now, reduced: reduceMotion)
            settle()
        }
        .onChange(of: loops, initial: true) { _, on in
            idle?.cancel()
            engine = SearchPillExpandEngine(people: people)
            typed = ""
            focused = false
            if on { engine.restart(at: .now) }
        }
        .onDisappear { idle?.cancel() }
    }

    // MARK: Drawing

    private func screen(_ f: SearchPillExpandFrame, width: Double) -> some View {
        let p = f.open
        // Reduced motion: the pill is laid out open and fades over the round button.
        let g = reduceMotion ? 1 : p
        let left = M.lerp(width - M.margin - M.button, M.margin, g)
        let openRight = width - M.margin - M.cancelWidth - M.cancelGap
        let pillWidth = max(M.button, M.lerp(width - M.margin, openRight, g) - left)
        let pillTop = M.headerTop + (M.headerRow - M.button) / 2
        let query = f.length >= 0 ? String(M.autoQuery.prefix(f.length)) : typed
        let marked = f.length >= 0 ? String(M.autoQuery.prefix(f.markLength)) : query.isEmpty ? shown : query
        let live = !engine.auto && engine.isOpen
        let fieldAlpha = reduceMotion ? 1 : M.clamp01((p - 0.55) / 0.45)
        let total = f.vis.reduce(0, +)
        let ghostX = f.ghostTarget == 0
            ? width - M.margin - M.button / 2
            : f.ghostTarget == 1 ? openRight - 19 : width - M.margin - M.cancelWidth / 2

        return ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 2) {
                Text("People")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(height: M.headerRow)
                Text("\(people.count) contacts in Linea")
                    .font(.system(size: 15))
                    .foregroundStyle(Color(hex: M.mute))
            }
            .opacity(1 - M.clamp01(p * 2.2))
            .offset(x: M.margin, y: M.headerTop + (reduceMotion ? 0 : -14 * p))
            .allowsHitTesting(false)

            list(f, marked: marked, total: total)
                .frame(width: width - M.margin * 2, alignment: .topLeading)
                .offset(x: M.margin, y: M.listTop - M.listShift * p)

            if reduceMotion {
                Circle()
                    .fill(Color(hex: M.fill))
                    .frame(width: M.button, height: M.button)
                    .overlay {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color(hex: M.ink))
                    }
                    .opacity(1 - M.clamp01(p))
                    .offset(x: width - M.margin - M.button, y: pillTop)
                    .allowsHitTesting(false)
            }

            pill(f, width: pillWidth, query: query, live: live, fieldAlpha: fieldAlpha)
                .opacity(reduceMotion ? M.clamp01(p) : 1)
                .offset(x: left, y: pillTop)

            Text("Cancel")
                .font(.system(size: 17))
                .foregroundStyle(Color(hex: M.accent))
                .fixedSize()
                .frame(width: M.cancelWidth, height: M.button, alignment: .trailing)
                .contentShape(Rectangle())
                .onTapGesture { cancel() }
                .accessibilityAddTraits(.isButton)
                .allowsHitTesting(engine.auto || engine.isOpen)
                .opacity(M.clamp01((p - 0.35) / 0.65))
                .offset(x: width - M.margin - M.cancelWidth + (reduceMotion ? 0 : (1 - p) * 28), y: pillTop)

            Circle()
                .fill(Color(hex: 0x3C3C43, opacity: 0.2))
                .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                .frame(width: M.ghost, height: M.ghost)
                .scaleEffect(1.1 - 0.25 * f.ghostPress)
                .opacity(f.ghostFade)
                .offset(x: ghostX - M.ghost / 2, y: pillTop + M.button / 2 - M.ghost / 2 + f.ghostSlide)
                .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func pill(_ f: SearchPillExpandFrame, width: Double, query: String, live: Bool, fieldAlpha: Double) -> some View {
        let p = M.clamp01(f.open)
        let fieldWidth = max(0, width - 38 - 34)
        return ZStack(alignment: .topLeading) {
            Capsule().fill(Color(hex: M.fill))

            Image(systemName: "magnifyingglass")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(M.mix(M.ink, M.mute, reduceMotion ? 1 : p))
                .scaleEffect(M.lerp(1, 0.88, p))
                .frame(width: M.button, height: M.button)

            // The field the loop draws: no keyboard comes up in a recording.
            HStack(spacing: 0) {
                Text(query)
                    .foregroundStyle(Color(hex: M.ink))
                RoundedRectangle(cornerRadius: 1)
                    .fill(Color(hex: M.accent))
                    .frame(width: 2, height: 22)
                    .padding(.trailing, 1)
                    .opacity(f.caret)
                if query.isEmpty {
                    Text("Search").foregroundStyle(Color(hex: M.mute))
                }
            }
            .font(.system(size: 17))
            .lineLimit(1)
            .fixedSize()
            .frame(width: fieldWidth, height: M.button, alignment: .leading)
            .opacity(live ? 0 : fieldAlpha)
            .offset(x: 38)
            .allowsHitTesting(false)

            TextField("Search", text: $typed)
                .font(.system(size: 17))
                .foregroundStyle(Color(hex: M.ink))
                .tint(Color(hex: M.accent))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($focused)
                .frame(width: fieldWidth, height: M.button, alignment: .leading)
                .opacity(live ? fieldAlpha : 0)
                .offset(x: 38)
                .allowsHitTesting(live)
                .accessibilityHidden(!live)

            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 17))
                .foregroundStyle(Color(hex: 0xAEAEB2))
                .frame(width: 34, height: M.button)
                .contentShape(Rectangle())
                .onTapGesture { clear() }
                .accessibilityLabel("Clear text")
                .accessibilityAddTraits(.isButton)
                .allowsHitTesting(!query.isEmpty)
                .scaleEffect(M.lerp(0.6, 1, f.has))
                .opacity(f.has)
                .offset(x: width - 36)
        }
        .frame(width: width, height: M.button, alignment: .topLeading)
        .clipShape(Capsule())
        .contentShape(Capsule())
        .onTapGesture { search() }
        .accessibilityLabel("Search")
    }

    private func list(_ f: SearchPillExpandFrame, marked: String, total: Double) -> some View {
        var above: [Double] = []
        var sum = 0.0
        for v in f.vis {
            above.append(sum)
            sum += v
        }
        return ZStack(alignment: .topLeading) {
            Text("No one matches “\(marked.trimmingCharacters(in: .whitespaces))”")
                .font(.system(size: 15))
                .foregroundStyle(Color(hex: M.mute))
                .frame(maxWidth: .infinity, alignment: .center)
                .opacity(1 - M.clamp01(total * 2))
                .offset(y: 24)

            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.white)
                .shadow(color: .black.opacity(0.04), radius: 1, y: 1)
                .shadow(color: .black.opacity(0.05), radius: 12, y: 8)
                .frame(height: M.rowHeight * total)
                .opacity(M.clamp01(total * 4))

            ForEach(Array(people.enumerated()), id: \.element.id) { index, person in
                if index < f.vis.count {
                    row(person, marked: marked, has: f.has, rule: M.clamp01(above[index]))
                        .frame(height: M.rowHeight * f.vis[index], alignment: .top)
                        .clipped()
                        .opacity(f.vis[index])
                        .offset(y: M.rowHeight * above[index])
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func row(_ person: SearchPillExpandPerson, marked: String, has: Double, rule: Double) -> some View {
        HStack(spacing: 12) {
            Circle()
                .fill(Color(hex: person.tint))
                .frame(width: 40, height: 40)
                .overlay {
                    Text(person.initials)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color(hex: person.ink))
                }
            VStack(alignment: .leading, spacing: 1) {
                name(person.name, marked: marked, has: has)
                    .font(.system(size: 17, weight: .medium))
                    .lineLimit(1)
                Text(person.status)
                    .font(.system(size: 14))
                    .foregroundStyle(Color(hex: M.mute))
                    .lineLimit(1)
            }
            .padding(.trailing, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .overlay(alignment: .top) {
                // The first row left in the list has no rule over it.
                Rectangle()
                    .fill(Color(hex: 0x3C3C43, opacity: 0.29))
                    .frame(height: 0.5)
                    .opacity(rule)
            }
        }
        .padding(.leading, 16)
        .frame(height: M.rowHeight)
        .accessibilityElement(children: .combine)
    }

    /// The name with the letters the query matches mixed towards the accent.
    private func name(_ name: String, marked: String, has: Double) -> Text {
        let ink = Color(hex: M.ink)
        let needle = marked.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty, let range = name.range(of: needle, options: .caseInsensitive) else {
            return Text(name).foregroundColor(ink)
        }
        return Text(name[..<range.lowerBound]).foregroundColor(ink)
            + Text(name[range]).foregroundColor(M.mix(M.ink, M.accent, has))
            + Text(name[range.upperBound...]).foregroundColor(ink)
    }

    // MARK: Touch

    /// Called on every touch: the loop stops, and comes back once the screen has been left alone.
    private func touched() {
        if engine.auto {
            typed = engine.takeOver(at: .now)
        }
        idle?.cancel()
        guard loops else { return }
        idle = Task { @MainActor in
            try? await Task.sleep(for: .seconds(M.userHold))
            guard !Task.isCancelled else { return }
            rest()
            try? await Task.sleep(for: .seconds(M.resume))
            guard !Task.isCancelled else { return }
            engine.restart(at: .now)
        }
    }

    /// Lets the timeline pause again once the finger's tweens have finished.
    private func settle() {
        busyUntil = Date.now.addingTimeInterval(M.springEnd + 0.1)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(M.springEnd + 0.15))
            if !engine.auto, Date.now >= busyUntil { engine.busy = false }
        }
    }

    private func rest() {
        focused = false
        typed = ""
        engine.filter("", people: people, at: .now, reduced: reduceMotion)
        engine.setOpen(false, at: .now, reduced: reduceMotion)
        settle()
    }

    private func search() {
        touched()
        if !engine.isOpen { haptic.impactOccurred() }
        engine.setOpen(true, at: .now, reduced: reduceMotion)
        focused = true
        settle()
    }

    private func cancel() {
        touched()
        rest()
    }

    private func clear() {
        touched()
        typed = ""
    }
}

#Preview {
    SearchPillExpand(autoPlay: true)
}
