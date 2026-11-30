import CoreText
import SwiftUI
import UIKit

/// Forty photos on a sheet of paper that morph between five layouts, each card travelling on its
/// own spring, a little after its neighbour and tumbling on the way: a spinning vortex, a drift
/// through depth, a single stack, a strip of slivers and a grid edge to edge. A tap moves on to the
/// next layout; a drag spins the vortex, turns the drift, pulls the stack or the grid, and slides
/// the strip open card by card.
struct PhotoVortexMorph: View {
    /// The photos, forty of them for the 5 by 8 grid; the last one tops the stack.
    var photos: [PhotoVortexMorphPhotoSource] = PhotoVortexMorphPhotoSource.samples
    /// Cycles vortex, drift, stack, strip and grid by itself, with holds, every 14.4 s.
    var autoPlay = false
    /// The paper the photos lie on.
    var background: UInt32 = PhotoVortexMorphMetrics.paper
    /// Called with the layout's index whenever a tap moves to the next one.
    var onLayoutChange: ((Int) -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    // The cards' motion lives in a plain object stepped once a frame, like the RN frame callback.
    @State private var engine = PhotoVortexMorphEngine()
    // Each photo at the few sizes the cards are drawn at, made once and kept.
    @State private var copies = PhotoVortexMorphCopies()
    // Every label as a picture, set once.
    @State private var labels = PhotoVortexMorphInk()

    var body: some View {
        // The block draws under the system bars and keeps its labels clear of them itself.
        GeometryReader { geo in
            let insets = geo.safeAreaInsets
            let size = CGSize(
                width: geo.size.width + insets.leading + insets.trailing,
                height: geo.size.height + insets.top + insets.bottom
            )
            stage(size: size, insets: insets)
                .frame(width: size.width, height: size.height)
                .offset(x: -insets.leading, y: -insets.top)
        }
        .task(id: photos.count) { await loadPhotos() }
    }

    private var settings: PhotoVortexMorphSettings {
        PhotoVortexMorphSettings(
            count: photos.count,
            autoPlay: autoPlay && !reduceMotion,
            reducedMotion: reduceMotion,
            onLayoutChange: onLayoutChange
        )
    }

    private func stage(size: CGSize, insets: EdgeInsets) -> some View {
        let settings = settings
        return TimelineView(.animation) { timeline in
            let frame = engine.step(to: timeline.date, width: size.width, height: size.height, settings: settings)
            Canvas(rendersAsynchronously: false) { context, _ in
                PhotoVortexMorphPainter(frame: frame, background: background, top: insets.top, bottom: insets.bottom, reducedMotion: reduceMotion, copies: copies, labels: labels, scale: displayScale)
                    .draw(in: &context)
            }
        }
        .frame(width: size.width, height: size.height)
        .background(Color(hex: background))
        .clipped()
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { engine.touchMoved($0, settings: settings) }
                .onEnded { engine.touchEnded($0, settings: settings) }
        )
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Photo vortex")
        .accessibilityHint("Tap to morph the photos into the next layout; drag to spin, turn or slide them")
    }

    // Each photo arrives on its own; until then its card shows the card tone.
    private func loadPhotos() async {
        engine.resetPhotos(count: photos.count)
        await withTaskGroup(of: (Int, UIImage?).self) { group in
            for (index, photo) in photos.enumerated() {
                group.addTask { (index, await PhotoVortexMorphPhotos.load(photo.uri)) }
            }
            for await (index, image) in group {
                if let image { engine.photoArrived(image, at: index) }
            }
        }
    }
}

/// Draws one frame into a Canvas, the way the RN version records it into a Skia picture.
struct PhotoVortexMorphPainter {
    let frame: PhotoVortexMorphFrame
    let background: UInt32
    let top: Double
    let bottom: Double
    let reducedMotion: Bool
    let copies: PhotoVortexMorphCopies
    let labels: PhotoVortexMorphInk
    /// Pixels per point.
    let scale: Double

    private typealias M = PhotoVortexMorphMetrics

    // Helvetica Neue, as the Skia fonts were matched on iOS.
    private static let labelFont = "HelveticaNeue-Medium"
    private static let titleFont = "HelveticaNeue-Medium"
    private static let lineFont = "HelveticaNeue"

    func draw(in context: inout GraphicsContext) {
        let width = frame.width
        let height = frame.height
        let n = frame.count
        context.fill(Path(CGRect(x: 0, y: 0, width: width, height: height)), with: .color(Color(hex: background)))
        guard frame.state.count == n * M.k * 2 else { return }

        if frame.settled {
            // A ring of overlapping cards has a seam where the last card meets the first. It is drawn
            // twice, the seam on opposite sides, and each copy shows only the half away from its seam.
            let far = hypot(width, height)
            let turn = CGAffineTransform(translationX: width / 2, y: height / 2).rotated(by: frame.spin)
            for side in [-1.0, 1.0] {
                var half = context
                // The half-plane on one side of the line through the middle across card 0's spoke.
                half.clip(to: Path(CGRect(x: side < 0 ? -far : 0, y: -far, width: far, height: far * 2)).applying(turn))
                let start = side < 0 ? 0 : n / 2
                // The half is drawn into a layer that is clipped once, instead of clipping each of
                // its forty turned cards, which held the ring to about 15 fps.
                half.drawLayer { layer in
                    for k in 0..<n {
                        drawCard(in: &layer, (start + k) % n, exact: true)
                    }
                }
            }
        } else {
            let state = frame.state
            let order = (0..<n).sorted { state[$0 * M.k + M.layer] < state[$1 * M.k + M.layer] }
            for i in order { drawCard(in: &context, i) }
        }

        drawLabels(in: &context)
    }

    /// A photo cropped to fill its card, faded in once it arrives.
    ///
    /// The card's pose is the React Native version's perspective matrix about the card's middle; a
    /// GraphicsContext takes affine transforms only, so it is drawn with that matrix's linear part,
    /// which is exact for a flat card and within a few percent for the slightly tipped ones.
    /// `exact` draws the photo cut to the card instead of clipping it to the card, for the ring at
    /// rest, whose cards are all turned (a turned clip is costly to draw).
    private func drawCard(in context: inout GraphicsContext, _ i: Int, exact: Bool = false) {
        let s = frame.state
        let o = i * M.k
        let w = s[o + M.w]
        let h = s[o + M.h]
        guard w >= 0.5, h >= 0.5 else { return }
        let roll = s[o + M.roll]
        let yaw = s[o + M.yaw]
        let pitch = s[o + M.pitch]
        let cY = cos(yaw), sY = sin(yaw)
        let cP = cos(pitch), sP = sin(pitch)
        let cR = cos(roll), sR = sin(roll)
        var card = context
        let affine = CGAffineTransform(
            a: cY * cR + sY * sP * sR,
            b: cP * sR,
            c: -cY * sR + sY * sP * cR,
            d: cP * cR,
            tx: s[o + M.x],
            ty: s[o + M.y]
        )
        card.concatenate(affine)
        let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
        card.opacity = frame.alpha
        card.fill(Path(rect), with: .color(Color(hex: M.cardTone)))
        guard frame.photos.indices.contains(i), let loaded = frame.photos[i] else { return }
        let shown = M.clamp((frame.elapsed - loaded.at) / M.imageFade, 0, 1)
        guard shown > 0 else { return }
        let iw = loaded.image.size.width
        let ih = loaded.image.size.height
        let fit = max(w / iw, h / ih)
        card.opacity = frame.alpha * shown
        // Only the middle of a photo ever shows on a card, so the renderer is given just that part
        // (the card's own, or what the widest and the tallest card shape show), at its size on screen.
        var part = CGRect(x: 0, y: 0, width: 1, height: 1)
        if exact {
            let keepW = min(1, w / (iw * fit))
            let keepH = min(1, h / (ih * fit))
            part = CGRect(x: (1 - keepW) / 2, y: (1 - keepH) / 2, width: keepW, height: keepH)
        } else {
            card.clip(to: Path(rect))
        }
        if !exact, aspects.contains(w / h) {
            let keepW = min(1, ih * aspects.upperBound / iw)
            let keepH = min(1, iw / aspects.lowerBound / ih)
            part = CGRect(x: (1 - keepW) / 2, y: (1 - keepH) / 2, width: keepW, height: keepH)
        }
        let copy = copies.image(
            loaded.image,
            part: part,
            width: iw * fit * hypot(affine.a, affine.b) * scale,
            height: ih * fit * hypot(affine.c, affine.d) * scale
        )
        card.draw(
            Image(uiImage: copy.image).interpolation(.medium),
            in: CGRect(
                x: -iw * fit / 2 + copy.part.minX * iw * fit,
                y: -ih * fit / 2 + copy.part.minY * ih * fit,
                width: copy.part.width * iw * fit,
                height: copy.part.height * ih * fit
            )
        )
    }

    /// Every shape (width over height) a card takes in the five layouts, with room for a spring's overshoot.
    private var aspects: ClosedRange<Double> {
        let tile = (frame.width - M.gridGap * Double(M.gridCols - 1)) / Double(M.gridCols)
        let row = (frame.height - M.gridGap * Double(M.gridRows - 1)) / Double(M.gridRows)
        let shapes = [M.ringCardW / M.ringCardH, M.driftCardW / M.driftCardH, M.stackW / M.stackH, M.stripW / M.stripH, row > 0 ? tile / row : 1]
        return (shapes.min()! * 0.94)...(shapes.max()! * 1.06)
    }

    // MARK: Labels

    /// The labels, in white set to difference, so they read dark on the paper and light on photos.
    private func drawLabels(in context: inout GraphicsContext) {
        var ink = context
        ink.blendMode = .difference
        let width = frame.width
        let topLine = top + 22
        let label = PhotoVortexMorphSkiaText.font(Self.labelFont, 11)
        drawTracked("KINETIC ARCHIVE", in: &ink, x: 20, y: topLine, alpha: 1)
        let fresh = frame.fresh
        let base = frame.height - bottom - 26
        if frame.layout != frame.previous && fresh < 1 {
            drawCaption(in: &ink, index: frame.previous, shown: 1 - fresh, rise: -fresh * M.captionRise, top: topLine, base: base)
        }
        drawCaption(in: &ink, index: frame.layout, shown: fresh, rise: (1 - fresh) * M.captionRise, top: topLine, base: base)
        let hint = "TAP TO MORPH"
        let hintWidth = PhotoVortexMorphSkiaText.tracked(hint, label, tracking: 1.2).width
        drawTracked(hint, in: &ink, x: width - 20 - hintWidth, y: base, alpha: 0.5)
    }

    /// The layout's number in the top corner and its name and line at the bottom, `rise` pt low.
    private func drawCaption(in context: inout GraphicsContext, index: Int, shown: Double, rise: Double, top: Double, base: Double) {
        guard shown > 0.01 else { return }
        let count = String(format: "%02d / %02d", index + 1, M.layouts)
        let label = PhotoVortexMorphSkiaText.font(Self.labelFont, 11)
        let countWidth = PhotoVortexMorphSkiaText.tracked(count, label, tracking: 1.2).width
        drawTracked(count, in: &context, x: frame.width - 20 - countWidth, y: top + rise * 0.5, alpha: shown)
        drawText(M.names[index], font: Self.titleFont, size: 30, in: &context, x: 18, baseline: base - 22 + rise, alpha: shown)
        drawText(M.lines[index], font: Self.lineFont, size: 13, in: &context, x: 20, baseline: base + rise, alpha: shown * 0.62)
    }

    private func drawTracked(_ text: String, in context: inout GraphicsContext, x: Double, y: Double, alpha: Double) {
        let run = PhotoVortexMorphSkiaText.tracked(text, PhotoVortexMorphSkiaText.font(Self.labelFont, 11), tracking: 1.2)
        for (letter, at) in zip(run.letters, run.at) where letter != " " {
            drawText(letter, font: Self.labelFont, size: 11, in: &context, x: x + at, baseline: y, alpha: alpha)
        }
    }

    /// Text whose baseline starts at (`x`, `baseline`).
    private func drawText(_ string: String, font: String, size: CGFloat, in context: inout GraphicsContext, x: Double, baseline: Double, alpha: Double) {
        var layer = context
        layer.opacity = alpha
        let t = layer.transform
        let label = labels.label(string, font: font, size: size, color: .white, scale: scale, zoom: hypot(t.a, t.b), in: layer)
        layer.draw(Image(uiImage: label.image), in: CGRect(x: x, y: baseline - label.ascent, width: label.size.width, height: label.size.height))
    }
}

/// Text measured and spaced the way the RN version's Skia fonts do it, so tracked labels line up.
///
/// Skia's `measureText` returns the ink bounds of the glyphs, rounded out to whole points and
/// padded by one on each side, not their advance; the RN code steps from letter to letter by that
/// width plus its tracking.
enum PhotoVortexMorphSkiaText {
    private static let fonts = NSCache<NSString, CTFont>()

    static func font(_ name: String, _ size: CGFloat) -> CTFont {
        let key = "\(name)-\(size)" as NSString
        if let hit = fonts.object(forKey: key) { return hit }
        let font = CTFontCreateWithName(name as CFString, size, nil)
        fonts.setObject(font, forKey: key)
        return font
    }

    private nonisolated(unsafe) static var widths: [String: Double] = [:]

    static func width(_ text: String, _ font: CTFont) -> Double {
        let key = "\(CTFontCopyPostScriptName(font))|\(CTFontGetSize(font))|\(text)"
        if let hit = widths[key] { return hit }
        let measured = measure(text, font)
        widths[key] = measured
        return measured
    }

    private static func measure(_ text: String, _ font: CTFont) -> Double {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
        let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        guard ink.width > 0 else { return 0 }
        return Double(ceil(ink.maxX) - floor(ink.minX)) + 2
    }

    /// A letter's step; a lone space has no ink, so it is taken from between two letters.
    static func advance(_ letter: String, _ font: CTFont) -> Double {
        if letter != " " { return width(letter, font) }
        return width("a a", font) - width("aa", font)
    }

    /// Each letter of `text` and where it starts, `tracking` pt apart, and the whole run's width.
    static func tracked(_ text: String, _ font: CTFont, tracking: Double) -> (letters: [String], at: [Double], width: Double) {
        var letters: [String] = []
        var at: [Double] = []
        var x = 0.0
        for letter in text {
            letters.append(String(letter))
            at.append(x)
            x += advance(String(letter), font) + tracking
        }
        return (letters, at, x - tracking)
    }
}

/// A photo drawn smaller than its pixels is resampled by SwiftUI's renderer to the exact size on
/// screen, and the cards change size every frame while they move, so every photo was resampled and
/// sent to the GPU again on every frame (on the simulator 40 of them took 60 to 80 ms). The cards
/// instead draw a copy made ahead, the largest of a ladder of sizes a quarter octave apart that is
/// not larger than the card. The renderer keeps a copy it only enlarges, so a copy is resampled
/// once, and enlarging it by at most 19 % looks the same.
final class PhotoVortexMorphCopies {
    private static let step = pow(2.0, 0.25)
    private static let queue = DispatchQueue(label: "PhotoVortexMorph.copies", qos: .userInitiated)

    private struct Key: Hashable {
        let source: ObjectIdentifier
        let box: [Int]
    }

    private final class Ladder {
        weak var source: UIImage?
        let cut: UIImage
        let part: CGRect
        var sizes: [Int: UIImage] = [:]
        var making: Set<Int> = []

        init(source: UIImage, cut: UIImage, part: CGRect) {
            self.source = source
            self.cut = cut
            self.part = part
        }
    }

    private var ladders: [Key: Ladder] = [:]
    /// Makes a missing copy on the spot instead of off the main thread, so every frame is drawn
    /// from its final copies (a stepped recording renders each frame once, complete).
    var synchronous = false

    /// `source`, or a copy of it no larger than `width` by `height` pixels.
    func image(_ source: UIImage, width: Double, height: Double) -> UIImage {
        image(source, part: CGRect(x: 0, y: 0, width: 1, height: 1), width: width, height: height).image
    }

    /// A copy of the `part` (a unit rectangle) of `source`, for the whole of `source` drawn `width` by
    /// `height` pixels, and the part of `source` it holds (the asked part rounded out to pixels).
    func image(_ source: UIImage, part: CGRect, width: Double, height: Double) -> (image: UIImage, part: CGRect) {
        let whole = CGRect(x: 0, y: 0, width: 1, height: 1)
        guard let cg = source.cgImage, width > 0, height > 0 else { return (source, whole) }
        let w = Double(cg.width)
        let h = Double(cg.height)
        let box = CGRect(x: floor(part.minX * w), y: floor(part.minY * h), width: 0, height: 0)
            .union(CGRect(x: ceil(part.maxX * w), y: ceil(part.maxY * h), width: 0, height: 0))
            .intersection(CGRect(x: 0, y: 0, width: w, height: h))
        guard !box.isEmpty else { return (source, whole) }
        let key = Key(source: ObjectIdentifier(source), box: [Int(box.minX), Int(box.minY), Int(box.width), Int(box.height)])
        let ladder: Ladder
        if let hit = ladders[key], hit.source === source {
            ladder = hit
        } else {
            // A photo that was let go of takes its copies with it.
            ladders = ladders.filter { $0.value.source != nil }
            let all = box.size == CGSize(width: w, height: h)
            let cut = all ? source : cg.cropping(to: box).map { UIImage(cgImage: $0, scale: source.scale, orientation: source.imageOrientation) } ?? source
            ladder = Ladder(source: source, cut: cut, part: all || cut === source ? whole : CGRect(x: box.minX / w, y: box.minY / h, width: box.width / w, height: box.height / h))
            ladders[key] = ladder
        }
        let fill = min(width / w, height / h)
        guard fill < 1 else { return (ladder.cut, ladder.part) }
        let level = Int(ceil(log(1 / fill) / log(Self.step) - 1e-9))
        if let hit = ladder.sizes[level] { return (hit, ladder.part) }
        if synchronous, let cut = ladder.cut.cgImage, let made = Self.shrink(cut, by: pow(Self.step, -Double(level))) {
            let copy = UIImage(cgImage: made, scale: source.scale, orientation: source.imageOrientation)
            ladder.sizes[level] = copy
            return (copy, ladder.part)
        }
        if !ladder.making.contains(level), let cut = ladder.cut.cgImage {
            // Made off the main thread; until it is ready the next larger copy is drawn (or the
            // photo itself), which the renderer resamples as before.
            ladder.making.insert(level)
            let scale = source.scale
            let orientation = source.imageOrientation
            Self.queue.async {
                let made = Self.shrink(cut, by: pow(Self.step, -Double(level))).map { UIImage(cgImage: $0, scale: scale, orientation: orientation) }
                DispatchQueue.main.async {
                    ladder.making.remove(level)
                    if let made { ladder.sizes[level] = made }
                }
            }
        }
        let larger = ladder.sizes.keys.filter { $0 < level }.max()
        return (larger.flatMap { ladder.sizes[$0] } ?? ladder.cut, ladder.part)
    }

    private static func shrink(_ image: CGImage, by factor: Double) -> CGImage? {
        let w = max(1, Int(Double(image.width) * factor))
        let h = max(1, Int(Double(image.height) * factor))
        let space = image.colorSpace ?? CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: info) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return context.makeImage()
    }
}

/// The labels drawn as pictures. A Canvas sets every string it draws again on every frame, and
/// while accessibility is on (it is whenever the simulator is driven or recorded by a tool) each one
/// is also registered as an accessibility label, at a cost that grows with the number drawn: the
/// letter-by-letter labels took 10 ms a frame. Each label is set once, by SwiftUI as before, at the
/// pixel density it is drawn at (a ladder 1/16 octave apart if it were ever drawn enlarged).
final class PhotoVortexMorphInk {
    struct Label {
        let image: UIImage
        let size: CGSize
        let ascent: Double
    }

    private struct Key: Hashable {
        let string: String
        let font: String
        let size: CGFloat
        let color: Color
        let scale: Double
        let zoom: Int
    }

    private var labels: [Key: Label] = [:]

    /// `string` set for drawing at `scale` pixels per point, enlarged `zoom` times.
    func label(_ string: String, font: String, size: CGFloat, color: Color, scale: Double, zoom: Double, in context: GraphicsContext) -> Label {
        let step = Int(floor(log2(max(zoom, 0.01)) * 16 + 1e-6))
        let key = Key(string: string, font: font, size: size, color: color, scale: scale, zoom: step)
        if let hit = labels[key] { return hit }
        let text = Text(string).font(.custom(font, fixedSize: size)).foregroundColor(color)
        let resolved = context.resolve(text)
        let bounds = resolved.measure(in: CGSize(width: 10_000, height: 10_000))
        let ascent = resolved.firstBaseline(in: bounds)
        let image = MainActor.assumeIsolated { () -> UIImage in
            let renderer = ImageRenderer(content: text.frame(width: bounds.width, height: bounds.height, alignment: .topLeading))
            renderer.scale = scale * pow(2, Double(step) / 16)
            renderer.isOpaque = false
            return renderer.uiImage ?? UIImage()
        }
        let label = Label(image: image, size: bounds, ascent: ascent)
        labels[key] = label
        return label
    }
}
