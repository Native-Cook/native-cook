#if DEBUG
import MetalKit
import SwiftUI
import UIKit

@MainActor
extension RecordingFrameSource {
    static let tier = "free"

    static func make(_ slug: String) async throws -> Self {
        guard let device = MTLCreateSystemDefaultDevice() else { throw FrameRecordingError("Metal unavailable") }
        switch slug {
        case "portrait-bend-gallery":
            try requireAssets("PortraitBendGallery", fonts: [
                "DMSerifDisplay-Regular", "InstrumentSerif-Italic", "Inter-Medium", "Inter-SemiBold",
            ], prints: ["ines", "mara", "lou", "noor"])
            let renderer = PortraitBendGalleryRenderer(device)
            let base = PortraitBendGalleryDrawing.copy(size, scale).cgImage!
            let captions = (0..<4).map { PortraitBendGalleryDrawing.copy(size, scale, $0).cgImage! }
            return Self(loop: PortraitBendGallery.loop, queue: renderer.queue,
                        encode: { command, target, time in
                renderer.encode(command, target, size, scale, PortraitBendGalleryMotion.loopFrame(time))
            }, overlay: { context, time in
                let (baseAlpha, captionAlphas) = PortraitBendGalleryMotion.alphas(
                    PortraitBendGalleryMotion.loopFrame(time)
                )
                let bounds = CGRect(origin: .zero, size: size)
                context.saveGState()
                context.translateBy(x: 0, y: size.height)
                context.scaleBy(x: 1, y: -1)
                context.setAlpha(baseAlpha)
                context.draw(base, in: bounds)
                for (caption, alpha) in zip(captions, captionAlphas) where alpha > 0 {
                    context.setAlpha(alpha)
                    context.draw(caption, in: bounds)
                }
                context.restoreGState()
            })
        case "photo-vortex-morph":
            return try await PhotoVortexMorph.recordingSource(device: device)
        case "pinch-density-grid":
            return try await PinchDensityGrid.recordingSource(device: device)
        case "workout-stack-list":
            return try WorkoutStackList.recordingSource(device: device)
        default:
            throw FrameRecordingError("Unsupported frame recording: \(slug)")
        }
    }
}

// MARK: - SwiftUI Canvas blocks

/// The blocks below draw each frame with a SwiftUI Canvas inside a `TimelineView`. Their recording
/// renders the same drawing for each loop time with `ImageRenderer` and lays it over a cleared
/// texture. A block whose motion is stepped frame by frame (springs) is stepped at exactly 60 fps
/// through two loops first, so the recorded loop is the one the block settles into, and each frame
/// is kept; the frame at the loop's end is its first frame again.
@MainActor
private enum CanvasRecording {
    static let size = RecordingFrameSource.size
    static let scale = RecordingFrameSource.scale
    static let fps = 60.0

    /// The safe area the live block lays out against (the island and the home indicator).
    static var insets: UIEdgeInsets {
        let window = UIApplication.shared.connectedScenes
            .compactMap { ($0 as? UIWindowScene)?.keyWindow }
            .first
        return window?.safeAreaInsets ?? UIEdgeInsets(top: 62, left: 0, bottom: 34, right: 0)
    }

    static func frames(_ loop: Double) -> Int { Int((loop * fps).rounded()) }

    /// The stored frame for loop time `time`, wrapping the loop's end onto its start.
    static func index(_ time: Double, _ count: Int) -> Int { Int((time * fps).rounded()) % count }

    /// Steps a frame-stepped block through two loops at 60 fps, then keeps one loop of frames.
    static func settle<Frame>(_ loop: Double, _ step: (Date) -> Frame) -> [Frame] {
        let count = frames(loop)
        var kept: [Frame] = []
        kept.reserveCapacity(count)
        for k in 1..<(3 * count) {
            let frame = step(Date(timeIntervalSinceReferenceDate: Double(k) / fps))
            if k >= 2 * count { kept.append(frame) }
        }
        return kept
    }

    /// Downloads every photo before the first frame, so no frame shows a placeholder.
    static func load(_ addresses: [String], _ fetch: @escaping @Sendable (String) async -> UIImage?) async throws -> [UIImage] {
        var images = [UIImage?](repeating: nil, count: addresses.count)
        await withTaskGroup(of: (Int, UIImage?).self) { group in
            for (index, address) in addresses.enumerated() {
                group.addTask { (index, await fetch(address)) }
            }
            for await (index, image) in group { images[index] = image }
        }
        return try images.enumerated().map { index, image in
            guard let image else { throw FrameRecordingError("Could not load photo \(addresses[index])") }
            return image
        }
    }

    static func source<Content: View>(
        _ device: MTLDevice, loop: Double, content: @escaping (Double) -> Content
    ) throws -> RecordingFrameSource {
        guard let queue = device.makeCommandQueue() else { throw FrameRecordingError("Cannot create Metal queue") }
        return RecordingFrameSource(loop: loop, queue: queue, encode: { command, texture, _ in
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = texture
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
            pass.colorAttachments[0].storeAction = .store
            guard let encoder = command.makeRenderCommandEncoder(descriptor: pass) else {
                throw FrameRecordingError("Cannot create clear encoder")
            }
            encoder.endEncoding()
        }, overlay: { context, time in
            let renderer = ImageRenderer(content: content(time)
                .frame(width: size.width, height: size.height)
                .environment(\.displayScale, scale))
            renderer.scale = scale
            renderer.isOpaque = true
            guard let image = renderer.cgImage else { return }
            context.saveGState()
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: 1, y: -1)
            context.interpolationQuality = .none
            context.draw(image, in: CGRect(origin: .zero, size: size))
            context.restoreGState()
        })
    }
}

@MainActor
fileprivate extension PhotoVortexMorph {
    static func recordingSource(device: MTLDevice) async throws -> RecordingFrameSource {
        typealias M = PhotoVortexMorphMetrics
        let size = CanvasRecording.size
        let insets = CanvasRecording.insets
        let photos = PhotoVortexMorphPhotoSource.samples
        let images = try await CanvasRecording.load(photos.map(\.uri)) { await PhotoVortexMorphPhotos.load($0) }
        let engine = PhotoVortexMorphEngine()
        engine.resetPhotos(count: photos.count)
        for (index, image) in images.enumerated() { engine.photoArrived(image, at: index) }
        let settings = PhotoVortexMorphSettings(count: photos.count, autoPlay: true, reducedMotion: false)
        let frames = CanvasRecording.settle(M.loop) {
            engine.step(to: $0, width: size.width, height: size.height, settings: settings)
        }
        let copies = PhotoVortexMorphCopies()
        copies.synchronous = true
        let labels = PhotoVortexMorphInk()
        return try CanvasRecording.source(device, loop: M.loop) { time in
            let frame = frames[CanvasRecording.index(time, frames.count)]
            return Canvas(rendersAsynchronously: false) { context, _ in
                PhotoVortexMorphPainter(
                    frame: frame, background: M.paper, top: insets.top, bottom: insets.bottom,
                    reducedMotion: false, copies: copies, labels: labels, scale: CanvasRecording.scale
                ).draw(in: &context)
            }
        }
    }
}

@MainActor
fileprivate extension PinchDensityGrid {
    static func recordingSource(device: MTLDevice) async throws -> RecordingFrameSource {
        typealias M = PinchDensityGridMetrics
        let size = CanvasRecording.size
        let insets = CanvasRecording.insets
        let plates = PinchDensityGridPlate.samples
        let thumbs = try await CanvasRecording.load(plates.map { PinchDensityGridPlate.uri($0.id, width: M.thumbWidth) }) {
            await PinchDensityGridPhotos.load($0)
        }
        let sharp = try await CanvasRecording.load(plates.map { PinchDensityGridPlate.uri($0.id, width: M.sharpWidth) }) {
            await PinchDensityGridPhotos.load($0, cached: false)
        }
        let engine = PinchDensityGridEngine()
        engine.sharpSource = { sharp.indices.contains($0) ? sharp[$0] : nil }
        engine.reset(plates: plates)
        for (index, image) in thumbs.enumerated() { engine.thumbArrived(image, at: index) }
        let stage = PinchDensityGridStage(
            width: size.width, height: size.height, top: insets.top + M.header, bottom: insets.bottom + 28
        )
        let settings = PinchDensityGridSettings(plates: plates, autoPlay: true, reducedMotion: false)
        let scenes = CanvasRecording.settle(M.loop) { engine.step(to: $0, stage: stage, settings: settings) }
        let copies = PinchDensityGridCopies()
        copies.synchronous = true
        let labels = PinchDensityGridInk()
        return try CanvasRecording.source(device, loop: M.loop) { time in
            let scene = scenes[CanvasRecording.index(time, scenes.count)]
            return Canvas(rendersAsynchronously: false) { context, _ in
                PinchDensityGridPainter(
                    scene: scene, plates: plates, background: M.paper, ink: M.ink,
                    insetTop: insets.top, insetBottom: insets.bottom, copies: copies, labels: labels,
                    scale: CanvasRecording.scale
                ).draw(in: &context)
            }
        }
    }
}

@MainActor
fileprivate extension WorkoutStackList {
    static func recordingSource(device: MTLDevice) throws -> RecordingFrameSource {
        _ = WorkoutStackListAssets.registered
        WorkoutStackListAssets.copies.synchronous = true
        let count = CanvasRecording.frames(loop)
        return try CanvasRecording.source(device, loop: loop) { time in
            let index = CanvasRecording.index(time, count)
            let scene = WorkoutStackListModel.sample(milliseconds: Double(index) / CanvasRecording.fps * 1_000)
            return ZStack(alignment: .topLeading) {
                layers(scene: scene, size: CanvasRecording.size, reduceMotion: false, reduceTransparency: false)
            }
            .environment(\.colorScheme, .dark)
        }
    }
}
#endif
