#if DEBUG
import MetalKit
import UIKit

@MainActor
extension RecordingFrameSource {
    static let tier = "free"

    static func make(_ slug: String) throws -> Self {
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
        default:
            throw FrameRecordingError("Unsupported frame recording: \(slug)")
        }
    }
}
#endif
