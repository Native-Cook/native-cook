import SwiftUI
import UIKit

/// The menu an open block pulls in from the right edge: the same search as the gallery, and the
/// tree of the block's parent with its own category open and the block itself marked.
struct BlockMenuPanel: View {
    let current: Block
    let onOpen: (Block) -> Void
    let onHome: () -> Void
    let onClose: () -> Void

    @State private var query = ""
    @State private var expanded: Set<String>
    @FocusState private var searching: Bool

    private let category: GalleryCatalog.Category?
    private let group: GalleryCatalog.Group?

    init(current: Block, onOpen: @escaping (Block) -> Void, onHome: @escaping () -> Void,
         onClose: @escaping () -> Void) {
        self.current = current
        self.onOpen = onOpen
        self.onHome = onHome
        self.onClose = onClose
        let category = GalleryCatalog.category(of: current)
        self.category = category
        self.group = category.flatMap { GalleryCatalog.group(id: $0.parent) }
        _expanded = State(initialValue: Set([category?.id].compactMap { $0 }))
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 8)
            GallerySearchField(text: $query, focused: $searching)
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 4)

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if trimmedQuery.isEmpty {
                            tree
                        } else {
                            results
                        }
                    }
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.immediately)
                // Rows fade out under the search field instead of being cut by it.
                .mask(VStack(spacing: 0) {
                    LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: 14)
                    Color.black
                })
                .onAppear { proxy.scrollTo(current.slug, anchor: .center) }
            }

            footer
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Block menu")
        .accessibilityAction(.escape, onClose)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                GalleryOverline(text: "Jump to")
                Text(group?.name ?? "Blocks")
                    .font(.system(size: 26, weight: .bold))
                    .tracking(-0.5)
                    .foregroundStyle(GalleryColors.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .background(alignment: .leading) {
                        GalleryTitleGlow().scaleEffect(0.75, anchor: .leading).offset(x: -20, y: 2)
                    }
                    .accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 0)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(GalleryColors.ink)
                    .frame(width: 32, height: 32)
                    .background(GalleryColors.fill, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close menu")
        }
    }

    private var tree: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(group?.categories ?? []) { category in
                let open = expanded.contains(category.id)
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        withAnimation(.easeOut(duration: 0.22)) {
                            if open { expanded.remove(category.id) } else { expanded.insert(category.id) }
                        }
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(category.name)
                                .font(GalleryType.sectionTitle)
                                .foregroundStyle(GalleryColors.ink)
                            Text("\(category.blocks.count)")
                                .font(.system(size: 15))
                                .monospacedDigit()
                                .foregroundStyle(GalleryColors.secondary)
                            Spacer(minLength: 8)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(GalleryColors.secondary)
                                .rotationEffect(.degrees(open ? 90 : 0))
                        }
                        .padding(.horizontal, 20)
                        .frame(minHeight: 40)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(category.name), \(blockCount(category.blocks.count))")
                    .accessibilityValue(open ? "Expanded" : "Collapsed")

                    if open {
                        GalleryGroupedList {
                            ForEach(Array(category.blocks.enumerated()), id: \.element.id) { index, block in
                                if index > 0 { GalleryRowSeparator() }
                                GalleryBlockRow(block: block, current: block.slug == current.slug) {
                                    choose(block)
                                }
                                .id(block.slug)
                            }
                        }
                        .padding(.horizontal, 16)
                        .transition(.opacity)
                    }
                }
            }
        }
    }

    private var results: some View {
        let found = GalleryCatalog.search(trimmedQuery)
        return VStack(alignment: .leading, spacing: 8) {
            GalleryOverline(text: found.isEmpty ? "No results" : blockCount(found.count))
                .padding(.horizontal, 20)
                .padding(.top, 6)
            if !found.isEmpty {
                GalleryGroupedList {
                    ForEach(Array(found.enumerated()), id: \.element.id) { index, block in
                        if index > 0 { GalleryRowSeparator() }
                        GalleryBlockRow(block: block, caption: block.category,
                                        current: block.slug == current.slug) { choose(block) }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Rectangle().fill(GalleryColors.hairline).frame(height: 1)
            Button(action: onHome) {
                HStack(spacing: 10) {
                    Image(systemName: "square.grid.2x2")
                        .font(.system(size: 15, weight: .medium))
                    Text("All blocks")
                        .font(.system(size: 16, weight: .semibold))
                    Spacer()
                    Text(blockCount(blockRegistry.count))
                        .font(GalleryType.secondary)
                        .foregroundStyle(GalleryColors.secondary)
                }
                .foregroundStyle(GalleryColors.ink)
                .padding(.horizontal, 20)
                .frame(height: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(GalleryPressStyle())
            .accessibilityLabel("Back to all blocks")
        }
    }

    private func choose(_ block: Block) {
        searching = false
        if block.slug == current.slug { onClose() } else { onOpen(block) }
    }
}

/// The small grip on the right edge of an open block: the panel's way in for a tap or VoiceOver.
struct BlockMenuHandle: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // Mid grey with a light rim reads on a white block and on a black one alike.
            Capsule()
                .fill(Color(white: 0.5, opacity: 0.55))
                .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
                .frame(width: 4, height: 40)
                .frame(width: 20, height: 88, alignment: .trailing)
                .padding(.trailing, 3)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Block menu")
        .accessibilityHint("Opens the list of blocks")
    }
}

/// A pan on the window that begins only for a drag starting in the right edge strip and moving
/// left, so every other touch stays with the block. It reports how far the finger has come.
struct RightEdgePan: UIViewRepresentable {
    var strip: CGFloat = 20
    let onChange: (CGFloat) -> Void
    let onEnd: (CGFloat, CGFloat) -> Void

    func makeUIView(context: Context) -> Host { Host(strip: strip, onChange: onChange, onEnd: onEnd) }
    func updateUIView(_ view: Host, context: Context) {
        view.onChange = onChange
        view.onEnd = onEnd
    }
    static func dismantleUIView(_ view: Host, coordinator: ()) { view.detach() }

    final class Host: UIView, UIGestureRecognizerDelegate {
        let strip: CGFloat
        var onChange: (CGFloat) -> Void
        var onEnd: (CGFloat, CGFloat) -> Void
        private lazy var pan: UIPanGestureRecognizer = {
            let g = UIPanGestureRecognizer(target: self, action: #selector(moved(_:)))
            g.delaysTouchesBegan = false
            g.delaysTouchesEnded = false
            g.delegate = self
            return g
        }()

        init(strip: CGFloat, onChange: @escaping (CGFloat) -> Void, onEnd: @escaping (CGFloat, CGFloat) -> Void) {
            self.strip = strip
            self.onChange = onChange
            self.onEnd = onEnd
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }
        required init?(coder: NSCoder) { fatalError() }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            pan.view?.removeGestureRecognizer(pan)
            window?.addGestureRecognizer(pan)
        }
        func detach() { pan.view?.removeGestureRecognizer(pan) }

        /// Where the finger came down. The pan's own translation only starts once it has moved past
        /// its slop, which would put the start of every drag about 10 pt to the left of the truth.
        private var downX: CGFloat = 0

        @objc private func moved(_ g: UIPanGestureRecognizer) {
            guard let view = g.view else { return }
            let dx = min(0, g.location(in: view).x - downX)
            switch g.state {
            case .changed: onChange(dx)
            case .ended: onEnd(dx, g.velocity(in: view).x)
            case .cancelled, .failed: onEnd(0, 0)
            default: break
            }
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            if g === pan, let view = g.view { downX = touch.location(in: view).x }
            return true
        }
        override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard g === pan, let view = g.view else { return super.gestureRecognizerShouldBegin(g) }
            let t = pan.translation(in: view)
            return downX > view.bounds.width - strip && t.x < 0 && abs(t.x) > abs(t.y)
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
    }
}
