import SwiftUI

/// Every block in this app, arranged as the website's tree: a row of parent chips, then each child
/// category as a section of rows. A section opens its category on its own screen, a row opens the
/// block, and typing in the field searches everything.
struct GalleryScreen: View {
    let onOpen: (Block) -> Void

    @State private var path: [GalleryCatalog.Category] = []
    @State private var query = ""
    /// The chosen parent, or nil for All.
    @State private var parent: String?
    @FocusState private var searching: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var chips

    private static let homeRows = 4

    var body: some View {
        NavigationStack(path: $path) {
            home
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: GalleryCatalog.Category.self) { category in
                    GalleryCategoryScreen(category: category, onOpen: onOpen)
                }
        }
        .tint(GalleryColors.ink)
    }

    // MARK: Home

    private var home: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.horizontal, 20)
                    .padding(.top, 12)

                GallerySearchField(text: $query, focused: $searching)
                    .padding(.horizontal, 16)
                    .padding(.top, 16)

                if blockRegistry.isEmpty {
                    empty.padding(.horizontal, 20).padding(.top, 32)
                } else if trimmedQuery.isEmpty {
                    chipRow.padding(.top, 14)
                    sections
                        .id(parent ?? "all")
                        .transition(sectionTransition)
                } else {
                    results.padding(.top, 20)
                }
            }
            .padding(.bottom, 40)
        }
        .scrollDismissesKeyboard(.immediately)
        .background(GalleryColors.background.ignoresSafeArea())
    }

    private var trimmedQuery: String { query.trimmingCharacters(in: .whitespaces) }

    private var sectionTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Native Cook")
                .font(GalleryType.largeTitle)
                .tracking(-0.8)
                .foregroundStyle(GalleryColors.ink)
                .background(alignment: .leading) { GalleryTitleGlow().offset(x: -24, y: 4) }
                .accessibilityAddTraits(.isHeader)
            Text("\(galleryTier) · SwiftUI · \(blockCount(blockRegistry.count))")
                .font(GalleryType.caption)
                .foregroundStyle(GalleryColors.secondary)
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("No blocks yet")
                .font(GalleryType.sectionTitle)
                .foregroundStyle(GalleryColors.ink)
            Text("Add the first one from the repository root, then build again:")
                .font(.system(size: 15))
                .foregroundStyle(GalleryColors.secondary)
            Text("npm run new -- <category> <slug>")
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(GalleryColors.ink)
                .padding(.top, 4)
        }
    }

    // MARK: Chips

    private var chipRow: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip(id: nil, title: "All", count: blockRegistry.count)
                    ForEach(GalleryCatalog.groups) { group in
                        chip(id: group.id, title: group.name, count: group.count)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 2)
                .padding(.bottom, 8)
            }
            .onChange(of: parent) { _, id in
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo(id ?? "all", anchor: .center) }
            }
        }
    }

    private func chip(id: String?, title: String, count: Int) -> some View {
        let selected = parent == id
        return Button {
            guard parent != id else { return }
            withAnimation(.easeOut(duration: reduceMotion ? 0.15 : 0.22)) { parent = id }
        } label: {
            Text(title)
                .font(.system(size: 15, weight: selected ? .semibold : .medium))
                .foregroundStyle(selected ? GalleryColors.onInk : GalleryColors.ink)
                .padding(.horizontal, 16)
                .frame(height: 36)
                .background {
                    if selected {
                        Capsule().fill(GalleryColors.ink).matchedGeometryEffect(id: "chip", in: chips)
                    } else {
                        Capsule().strokeBorder(GalleryColors.hairline, lineWidth: 1)
                    }
                }
                .overlay(alignment: .bottom) {
                    if selected {
                        Capsule()
                            .fill(GalleryGradient.horizontal)
                            .frame(height: 2)
                            .padding(.horizontal, 12)
                            .offset(y: 6)
                            .matchedGeometryEffect(id: "underline", in: chips)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .id(id ?? "all")
        .accessibilityLabel("\(title), \(blockCount(count))")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // MARK: Sections

    private var shownGroups: [GalleryCatalog.Group] {
        guard let parent else { return GalleryCatalog.groups }
        return GalleryCatalog.groups.filter { $0.id == parent }
    }

    private var sections: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(shownGroups) { group in
                if parent == nil {
                    GalleryOverline(text: group.name)
                        .padding(.horizontal, 20)
                        .padding(.top, 28)
                }
                ForEach(group.categories) { category in
                    section(category)
                        .padding(.top, parent == nil ? 10 : 22)
                }
            }
        }
    }

    private func section(_ category: GalleryCatalog.Category) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink(value: category) {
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
                }
                .padding(.horizontal, 20)
                .frame(minHeight: 32)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(category.name), \(blockCount(category.blocks.count))")
            .accessibilityHint("Opens the category")

            GalleryGroupedList {
                let shown = category.blocks.prefix(Self.homeRows)
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, block in
                    if index > 0 { GalleryRowSeparator() }
                    GalleryBlockRow(block: block) { onOpen(block) }
                }
                if category.blocks.count > Self.homeRows {
                    GalleryRowSeparator()
                    NavigationLink(value: category) {
                        HStack {
                            Text("See all \(category.blocks.count)")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(GalleryColors.ink)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(GalleryColors.secondary)
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 46)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(GalleryPressStyle())
                    .accessibilityLabel("See all \(category.blocks.count) \(category.name)")
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: Search

    private var results: some View {
        let found = GalleryCatalog.search(trimmedQuery)
        return VStack(alignment: .leading, spacing: 8) {
            GalleryOverline(text: found.isEmpty ? "No results" : blockCount(found.count))
                .padding(.horizontal, 20)
            if found.isEmpty {
                Text("Nothing matches “\(trimmedQuery)”. Try a shorter word.")
                    .font(.system(size: 15))
                    .foregroundStyle(GalleryColors.secondary)
                    .padding(.horizontal, 20)
            } else {
                GalleryGroupedList {
                    ForEach(Array(found.enumerated()), id: \.element.id) { index, block in
                        if index > 0 { GalleryRowSeparator() }
                        GalleryBlockRow(block: block, caption: block.category) { onOpen(block) }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

/// One child category with all its blocks.
struct GalleryCategoryScreen: View {
    let category: GalleryCatalog.Category
    let onOpen: (Block) -> Void

    @State private var titleAway = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    GalleryOverline(text: category.parentName)
                    Text(category.name)
                        .font(GalleryType.largeTitle)
                        .tracking(-0.8)
                        .foregroundStyle(GalleryColors.ink)
                        .background(alignment: .leading) { GalleryTitleGlow().offset(x: -24, y: 4) }
                        .accessibilityAddTraits(.isHeader)
                        .background(GeometryReader { geo in
                            Color.clear.onChange(of: geo.frame(in: .named("category")).maxY < 0) { _, away in
                                withAnimation(.easeOut(duration: 0.18)) { titleAway = away }
                            }
                        })
                    Text(blockCount(category.blocks.count))
                        .font(GalleryType.caption)
                        .foregroundStyle(GalleryColors.secondary)
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)

                GalleryGroupedList {
                    ForEach(Array(category.blocks.enumerated()), id: \.element.id) { index, block in
                        if index > 0 { GalleryRowSeparator() }
                        GalleryBlockRow(block: block) { onOpen(block) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 20)
            }
            .padding(.bottom, 40)
        }
        .coordinateSpace(name: "category")
        .background(GalleryColors.background.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(category.name)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(GalleryColors.ink)
                    .opacity(titleAway ? 1 : 0)
                    .accessibilityHidden(!titleAway)
            }
        }
    }
}

// MARK: Shared pieces

struct GalleryOverline: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(GalleryType.overline)
            .tracking(0.6)
            .foregroundStyle(GalleryColors.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// An inset grouped surface: rounded, white (near-black in the dark), with a hairline edge.
struct GalleryGroupedList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(spacing: 0) { content }
            .background(GalleryColors.surface, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(GalleryColors.hairline, lineWidth: 1))
    }
}

struct GalleryRowSeparator: View {
    var inset: CGFloat = 16

    var body: some View {
        Rectangle()
            .fill(GalleryColors.hairline)
            .frame(height: 1)
            .padding(.leading, inset)
            .accessibilityHidden(true)
    }
}

/// A block's row: its name, one line of its spec and a chevron. The current block (in the panel)
/// gets a quiet fill and the gradient as a bar at its leading edge.
struct GalleryBlockRow: View {
    let block: Block
    var caption: String? = nil
    var current = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(block.name)
                        .font(GalleryType.row)
                        .foregroundStyle(GalleryColors.ink)
                        .lineLimit(1)
                    let line = caption.map { "\($0) · \(block.spec)" } ?? block.spec
                    if !line.isEmpty {
                        Text(line)
                            .font(GalleryType.secondary)
                            .foregroundStyle(GalleryColors.secondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(GalleryColors.secondary.opacity(current ? 0 : 0.8))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .frame(minHeight: 58)
            .background(current ? GalleryColors.fill : .clear)
            .overlay(alignment: .leading) {
                if current {
                    Capsule()
                        .fill(GalleryGradient.vertical)
                        .frame(width: 3)
                        .padding(.vertical, 12)
                        .padding(.leading, 6)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(GalleryPressStyle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(block.name)
        .accessibilityValue(current ? "Open now" : "")
        .accessibilityAddTraits(current ? [.isButton, .isSelected] : .isButton)
    }
}

struct GalleryPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? GalleryColors.surfacePressed : .clear)
    }
}

struct GallerySearchField: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(GalleryColors.secondary)
                .accessibilityHidden(true)
            TextField("", text: $text, prompt: Text("Search blocks").foregroundStyle(GalleryColors.secondary))
                .font(.system(size: 16))
                .foregroundStyle(GalleryColors.ink)
                .focused(focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityLabel("Search blocks")
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(GalleryColors.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(GalleryColors.fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .tint(GalleryColors.ink)
    }
}

func blockCount(_ n: Int) -> String { "\(n) \(n == 1 ? "block" : "blocks")" }

#Preview {
    GalleryScreen { _ in }
}
