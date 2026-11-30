import SwiftUI

/// The gallery, and over it the block that is open, and over that the block menu a swipe from the
/// right edge pulls in.
struct RootView: View {
    // `-block <slug>` on the command line opens that block at launch, without a tap.
    @State private var open: Block? = blockRegistry.first {
        $0.slug == UserDefaults.standard.string(forKey: "block")
    }
    // `-recording 1` as well: the RecordBlocks tests pass it, so a demo that does not hide the
    // status bar itself is recorded without the clock and the battery. A recording also shows no
    // menu handle and takes no edge swipe: the video holds the block alone.
    private let recording = UserDefaults.standard.bool(forKey: "recording")
    // While the RecordBlocks tests take the sound too, the block opens only after the sync flash
    // (RecordingSound.swift), on a black screen once the launch transition is over, so the flash is
    // a clean cut in the video and never inside a loop the site keeps.
    @State private var syncing = RecordingSound.log != nil

    /// How far the block menu is in: 0 closed, 1 open.
    @State private var menu: CGFloat = 0
    @State private var width: CGFloat = 393
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let slide = Animation.easeInOut(duration: 0.3)
    private var settle: Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.34, dampingFraction: 0.9)
    }
    private var panelWidth: CGFloat { min(width * 0.82, 360) }
    private var menuEnabled: Bool { !recording && !syncing && open != nil }

    var body: some View {
        ZStack {
            GalleryScreen { block in
                dismissKeyboard()
                withAnimation(slide) { open = block }
            }
            .allowsHitTesting(open == nil)
            .accessibilityHidden(open != nil)

            if syncing {
                Color.black
                    .ignoresSafeArea()
                    .zIndex(2)
                    .onAppear { RecordingSound.flash { syncing = false } }
            } else if let block = open {
                DemoScreen(block: block) {
                    withAnimation(slide) { open = nil }
                }
                .id(block.slug)
                .transition(.move(edge: .trailing))
                .zIndex(1)
                .allowsHitTesting(menu == 0)
                .accessibilityHidden(menu > 0)
                .accessibilityAction(named: "Block menu") { showMenu(true) }
            }

            if menuEnabled, let block = open {
                menuLayer(block)
                    .zIndex(3)
            }
        }
        .background(GalleryColors.background.ignoresSafeArea())
        .background(GeometryReader { geo in
            Color.clear
                .onAppear { width = geo.size.width }
                .onChange(of: geo.size.width) { _, w in width = w }
        })
        // Only while recording: a modifier here, even .statusBarHidden(false), overrides the block's
        // own choice (a block may hide the clock under a banner that covers it).
        .modifier(RecordingStatusBar(hidden: recording && open != nil, active: recording))
    }

    @ViewBuilder
    private func menuLayer(_ block: Block) -> some View {
        ZStack(alignment: .trailing) {
            if menu == 0 {
                BlockMenuHandle { showMenu(true) }
                    .transition(.opacity)
            } else {
                GalleryColors.scrim
                    .opacity(Double(menu))
                    .ignoresSafeArea()
                    .onTapGesture { showMenu(false) }
                    .gesture(closeDrag)
                    .accessibilityHidden(true)

                BlockMenuPanel(
                    current: block,
                    onOpen: { replace(with: $0) },
                    onHome: {
                        showMenu(false)
                        withAnimation(slide) { open = nil }
                    },
                    onClose: { showMenu(false) }
                )
                .id(block.slug)
                .frame(width: panelWidth)
                .background {
                    let shape = UnevenRoundedRectangle(topLeadingRadius: 28, bottomLeadingRadius: 28, style: .continuous)
                    shape
                        .fill(GalleryColors.background)
                        .overlay(shape.strokeBorder(GalleryColors.hairline, lineWidth: 1))
                        .shadow(color: .black.opacity(0.2 * Double(menu)), radius: 28, x: -6)
                        .ignoresSafeArea()
                }
                // Most blocks ask for a dark screen, which would turn the panel dark with them: it
                // follows the system's own appearance instead, like the gallery.
                .environment(\.colorScheme, systemScheme)
                .offset(x: (1 - menu) * (panelWidth + 30))
                .simultaneousGesture(closeDrag)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .background(
            RightEdgePan(
                onChange: { dx in
                    guard open != nil else { return }
                    menu = min(1, max(0, -dx / panelWidth))
                },
                onEnd: { dx, vx in
                    let progress = -dx / panelWidth
                    showMenu(vx < -400 || (progress > 0.35 && vx < 300))
                }
            )
            .allowsHitTesting(false)
        )
    }

    private var closeDrag: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { drag in
                let dx = drag.translation.width
                guard dx > 0, abs(dx) > abs(drag.translation.height) else { return }
                menu = max(0, 1 - dx / panelWidth)
            }
            .onEnded { drag in
                let dx = drag.translation.width
                let fling = drag.predictedEndTranslation.width - dx
                showMenu(!(dx > panelWidth * 0.3 || fling > 120) || abs(dx) < abs(drag.translation.height))
            }
    }

    /// The appearance chosen in Settings, which a block's preferredColorScheme does not change.
    private var systemScheme: ColorScheme {
        let screen = UIApplication.shared.connectedScenes.lazy.compactMap { ($0 as? UIWindowScene)?.screen }.first
        return screen?.traitCollection.userInterfaceStyle == .dark ? .dark : .light
    }

    private func showMenu(_ show: Bool) {
        if !show { dismissKeyboard() }
        withAnimation(settle) { menu = show ? 1 : 0 }
    }

    /// The panel's choice takes the open block's place: no slide, no screen left behind.
    private func replace(with block: Block) {
        dismissKeyboard()
        var now = Transaction()
        now.disablesAnimations = true
        withTransaction(now) { open = block }
        withAnimation(settle) { menu = 0 }
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

#Preview {
    RootView()
}

private struct RecordingStatusBar: ViewModifier {
    let hidden: Bool
    let active: Bool
    func body(content: Content) -> some View {
        if active { content.statusBarHidden(hidden) } else { content }
    }
}
