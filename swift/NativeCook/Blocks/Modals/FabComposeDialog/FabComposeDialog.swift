import SwiftUI

/// "Today" in an invented reminders app, Tally. The round + button is the dialog: one shape travels to the
/// centre while its size, corner radius and colour follow one spring, and travels back when it closes.
struct FabComposeDialog: View {
    /// Seconds in one autoPlay loop.
    static let loop = 9.0

    /// Plays the loop until a finger takes over; it resumes 2 s after the last touch.
    var autoPlay = false
    /// Add was pressed with this title.
    var onAdd: (String) -> Void = { _ in }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var model = FabComposeDialogModel()
    /// Nothing moves any more: the timeline can stop.
    @State private var settled = true

    private var playing: Bool { autoPlay && !reduceMotion }
    private static var now: Double { Date().timeIntervalSinceReferenceDate }

    var body: some View {
        // The outer reader knows the safe area, the inner one the whole screen.
        GeometryReader { outer in
            let insets = outer.safeAreaInsets
            GeometryReader { geo in
                let layout = FabComposeDialogLayout(size: geo.size, bottomInset: insets.bottom)
                TimelineView(.animation(paused: !playing && settled)) { context in
                    let frame = model.frame(
                        at: context.date.timeIntervalSinceReferenceDate, reduced: reduceMotion, layout: layout
                    )
                    FabComposeDialogScene(
                        frame: frame,
                        layout: layout,
                        topInset: insets.top,
                        reduced: reduceMotion,
                        checked: model.checked,
                        act: { model.act($0, now: Self.now, reduced: reduceMotion, layout: layout) },
                        toggle: { index in
                            model.touch(now: Self.now, reduced: reduceMotion, layout: layout)
                            model.checked.formSymmetricDifference([index])
                        }
                    )
                }
                .simultaneousGesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { _ in model.touch(now: Self.now, reduced: reduceMotion, layout: layout) }
                        .onEnded { _ in model.touch(now: Self.now, reduced: reduceMotion, layout: layout) }
                )
                .task(id: model.touches) {
                    guard model.touches > 0 else { return }
                    settled = false
                    guard playing else {
                        try? await Task.sleep(for: .seconds(1.5))
                        if !Task.isCancelled { settled = true }
                        return
                    }
                    try? await Task.sleep(for: .seconds(FabComposeDialogMotion.resumeAfter))
                    if Task.isCancelled { return }
                    model.beginReturn(now: Self.now, reduced: reduceMotion, layout: layout)
                    try? await Task.sleep(for: .seconds(0.7))
                    if Task.isCancelled { return }
                    model.finishReturn(now: Self.now)
                }
            }
            .ignoresSafeArea()
        }
        .background(Color(hex: 0xF2F2F7).ignoresSafeArea())
        .sensoryFeedback(.impact(weight: .light), trigger: model.opens)
        .sensoryFeedback(.success, trigger: model.adds)
        .onChange(of: model.adds) { onAdd(FabComposeDialogMotion.sample) }
        .onAppear { model.start(now: Self.now, playing: playing) }
        .onChange(of: playing) { model.start(now: Self.now, playing: playing) }
    }
}

private enum FabComposeDialogPalette {
    static let accent = Color(hex: 0x5856D6)
    static let secondary = Color.rgba(60, 60, 67, 0.6)
    static let tertiary = Color.rgba(60, 60, 67, 0.3)
    static let hairline = Color.rgba(60, 60, 67, 0.29)
    static let fill = Color.rgba(118, 118, 128, 0.12)

    /// The shape's colour on its way from the accent to white.
    static func shape(_ m: Double) -> Color {
        let x = min(max(m, 0), 1)
        return Color(.sRGB, red: (88 + 167 * x) / 255, green: (86 + 169 * x) / 255, blue: (214 + 41 * x) / 255)
    }
}

private struct FabComposeDialogReminder {
    var title: String
    var time: String

    static let all = [
        FabComposeDialogReminder(title: "Water the ferns", time: "8:00"),
        FabComposeDialogReminder(title: "Send the March invoice", time: "9:30"),
        FabComposeDialogReminder(title: "Pick up dry cleaning", time: "12:15"),
        FabComposeDialogReminder(title: "Book the train tickets", time: "3:00"),
        FabComposeDialogReminder(title: "Renew library card", time: "6:45"),
    ]
}

/// One frame of the screen, drawn from plain values.
private struct FabComposeDialogScene: View {
    var frame: FabComposeDialogFrame
    var layout: FabComposeDialogLayout
    var topInset: Double
    var reduced: Bool
    var checked: Set<Int>
    var act: (FabComposeDialogModel.Action) -> Void
    var toggle: (Int) -> Void

    private typealias P = FabComposeDialogPalette
    private typealias L = FabComposeDialogLayout

    var body: some View {
        let open = frame.morph > 0.5
        let dim = min(max(frame.morph, 0), 1)
        ZStack(alignment: .topLeading) {
            page
                .scaleEffect(reduced ? 1 : 1 - 0.04 * dim)

            Color.black.opacity(0.3 * dim)
                .contentShape(Rectangle())
                .onTapGesture { act(.cancel) }
                .allowsHitTesting(open)
                .accessibilityLabel("Close")

            if reduced {
                // Reduced motion: the button stays where it is and the dialog fades over the page.
                Circle()
                    .fill(P.accent)
                    .modifier(FabComposeDialogShadow())
                    .overlay { plus }
                    .frame(width: L.fab, height: L.fab)
                    .position(layout.fabCenter)
            }

            shape(open: open)

            if !open {
                Color.clear
                    .frame(width: L.fab, height: L.fab)
                    .contentShape(Circle())
                    .onTapGesture { act(.open) }
                    .accessibilityLabel("New reminder")
                    .accessibilityAddTraits(.isButton)
                    .position(layout.fabCenter)
            }

            Circle()
                .fill(Color.rgba(60, 60, 67, 0.22))
                .overlay { Circle().strokeBorder(Color.white.opacity(0.7), lineWidth: 1) }
                .frame(width: 44, height: 44)
                .scaleEffect(frame.ghostScale)
                .opacity(frame.ghostAlpha)
                .position(frame.ghost)
                .allowsHitTesting(false)
        }
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
    }

    private var plus: some View {
        Image(systemName: "plus")
            .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(.white)
    }

    // MARK: Page

    private var page: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Wednesday, December 16")
                .font(.system(size: 15))
                .foregroundStyle(P.secondary)
                .padding(.leading, 4)
            Text("Today")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(.black)
                .padding(.leading, 4)
                .padding(.top, 2)
            list
                .padding(.top, 16)
        }
        .padding(.horizontal, 16)
        .padding(.top, topInset + 28)
        .frame(width: layout.size.width, height: layout.size.height, alignment: .topLeading)
    }

    private var list: some View {
        let count = Double(FabComposeDialogReminder.all.count)
        return ZStack(alignment: .top) {
            // Rows Add puts on top: above the card until their turn, then pushed down by the next.
            ForEach(1...Int(FabComposeDialogModel.maxAdded), id: \.self) { slot in
                row(title: FabComposeDialogMotion.sample, time: "Today", done: false, separator: true)
                    .opacity(min(max(frame.added - Double(slot - 1), 0), 1))
                    .offset(y: (frame.added - Double(slot)) * L.row)
            }
            VStack(spacing: 0) {
                ForEach(Array(FabComposeDialogReminder.all.enumerated()), id: \.offset) { index, reminder in
                    row(
                        title: reminder.title, time: reminder.time, done: checked.contains(index),
                        separator: index < FabComposeDialogReminder.all.count - 1
                    )
                    .contentShape(Rectangle())
                    .onTapGesture { toggle(index) }
                    .accessibilityAddTraits(.isButton)
                }
            }
            .offset(y: frame.added * L.row)
        }
        .frame(height: (count + frame.added) * L.row, alignment: .top)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .opacity(frame.listAlpha)
    }

    private func row(title: String, time: String, done: Bool, separator: Bool) -> some View {
        HStack(spacing: 12) {
            ZStack {
                if done {
                    Circle().fill(P.accent)
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                } else {
                    Circle().strokeBorder(Color(hex: 0xC7C7CC), lineWidth: 1.5)
                }
            }
            .frame(width: 24, height: 24)
            Text(title)
                .font(.system(size: 17))
                .foregroundStyle(done ? P.secondary : .black)
                .lineLimit(1)
            Spacer(minLength: 0)
            Text(time)
                .font(.system(size: 15))
                .monospacedDigit()
                .foregroundStyle(P.secondary)
        }
        .padding(.horizontal, 16)
        .frame(height: L.row)
        .frame(maxWidth: .infinity)
        .overlay(alignment: .bottom) {
            if separator {
                P.hairline.frame(height: 1 / 3).padding(.leading, 52)
            }
        }
    }

    // MARK: The travelling shape

    private func shape(open: Bool) -> some View {
        // Reduced motion keeps it a dialog and only fades it.
        let m = reduced ? 1 : frame.morph
        let w = L.fab + (layout.dialogWidth - L.fab) * m
        let h = L.fab + (L.dialogHeight - L.fab) * m
        let radius = 28 + (22 - 28) * m
        let outline = RoundedRectangle(cornerRadius: max(radius, 0), style: .continuous)
        return ZStack {
            outline
                .fill(P.shape(m))
                .modifier(FabComposeDialogShadow())
            ZStack {
                plus
                    .rotationEffect(.degrees(45 * frame.morph))
                    .opacity(reduced ? 0 : 1 - min(max(frame.morph / 0.4, 0), 1))
                dialog
                    .frame(width: layout.dialogWidth, height: L.dialogHeight)
                    // Last 40 % of the morph.
                    .opacity(reduced ? 1 : min(max((m - 0.6) / 0.4, 0), 1))
            }
            .frame(width: max(w, 0), height: max(h, 0), alignment: .center)
            .clipShape(outline)
            .allowsHitTesting(open)
        }
        .frame(width: max(w, 0), height: max(h, 0), alignment: .center)
        .opacity(reduced ? min(max(frame.morph, 0), 1) : 1)
        .position(
            x: layout.fabCenter.x + (layout.center.x - layout.fabCenter.x) * m,
            y: layout.fabCenter.y + (layout.center.y - layout.fabCenter.y) * m
        )
    }

    private var dialog: some View {
        VStack(spacing: 0) {
            Text("New reminder")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.black)
                .frame(height: 22)
                .padding(.top, 20)
            HStack(spacing: 1) {
                Text(String(FabComposeDialogMotion.sample.prefix(frame.typed)))
                    .font(.system(size: 17))
                    .foregroundStyle(.black)
                    .lineLimit(1)
                RoundedRectangle(cornerRadius: 1)
                    .fill(P.accent)
                    .frame(width: 2, height: 22)
                    .opacity(frame.cursor)
                Spacer(minLength: 0)
            }
            .overlay(alignment: .leading) {
                Text("Title")
                    .font(.system(size: 17))
                    .foregroundStyle(P.tertiary)
                    .opacity(frame.typed > 0 ? 0 : 1)
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .background(P.fill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.top, 16)
            HStack(spacing: 12) {
                Button { act(.cancel) } label: {
                    Text("Cancel")
                        .font(.system(size: 17))
                        .foregroundStyle(P.accent)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(P.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                Button { act(.add) } label: {
                    Text("Add")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(P.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .opacity(1 - 0.35 * frame.addPress)
                }
            }
            .buttonStyle(FabComposeDialogPressStyle())
            .frame(height: 44)
            .padding(.top, 22)
            .padding(.bottom, 20)
        }
        .padding(.horizontal, 20)
    }
}

/// Two soft layers: a tight contact shadow and a wide ambient one.
private struct FabComposeDialogShadow: ViewModifier {
    func body(content: Content) -> some View {
        content
            .shadow(color: .black.opacity(0.10), radius: 3, y: 2)
            .shadow(color: .black.opacity(0.18), radius: 16, y: 12)
    }
}

private struct FabComposeDialogPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

#Preview {
    FabComposeDialog(autoPlay: true)
}
