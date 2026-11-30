#if DEBUG
import AVFoundation
import CryptoKit
import MetalKit
import SwiftUI
import UIKit

/// The recorded demo's logical screen and native 3× drawable on iPhone 18 Pro.
@MainActor
struct RecordingFrameSource {
    static let size = CGSize(width: 402, height: 874)
    static let scale: CGFloat = 3
    static let width = 1206
    static let height = 2622

    let loop: Double
    let queue: MTLCommandQueue
    let encode: (MTLCommandBuffer, MTLTexture, Double) throws -> Void
    let overlay: (CGContext, Double) -> Void

    static func requireAssets(
        _ prefix: String, fonts: [String], prints: [String] = [], atlases: [String] = []
    ) throws {
        for name in fonts {
            guard let url = Bundle.main.url(forResource: "\(prefix)-\(name)", withExtension: "ttf"),
                  let provider = CGDataProvider(url: url as CFURL), CGFont(provider) != nil else {
                throw FrameRecordingError("Missing or unreadable font \(prefix)-\(name)")
            }
        }
        for (name, ext) in prints.map({ ($0, "webp") }) + atlases.map({ ($0, "png") }) {
            guard let url = Bundle.main.url(forResource: "\(prefix)-\(name)", withExtension: ext),
                  UIImage(contentsOfFile: url.path)?.cgImage != nil else {
                throw FrameRecordingError("Missing or unreadable image \(prefix)-\(name)")
            }
        }
    }
}

struct FrameRecordingError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

@MainActor
struct FrameRecordingView: View {
    let arguments: [String]
    @State private var status = "rendering"

    var body: some View {
        Text(status)
            .accessibilityIdentifier("frame-recording-status")
            .task {
                do {
                    guard let slug = argument("-frameRecording"),
                          let id = argument("-frameRecordingRun"), let run = UUID(uuidString: id),
                          let revision = argument("-frameRecordingSource"),
                          revision.range(of: "^[0-9a-f]{40}$", options: .regularExpression) != nil else {
                        throw FrameRecordingError("Missing recording slug, run identity or source SHA")
                    }
                    let source = try await RecordingFrameSource.make(slug)
                    try await FrameRecording.write(source, slug: slug, run: run, revision: revision)
                    status = "complete"
                } catch {
                    status = "failed: \(error.localizedDescription)"
                }
            }
            .statusBarHidden()
    }

    private func argument(_ name: String) -> String? {
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
}

@MainActor
private enum FrameRecording {
    static let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    static let fps: Int32 = 60
    static let width = RecordingFrameSource.width
    static let height = RecordingFrameSource.height

    struct Evidence: Encodable {
        let tier: String
        let slug: String
        let run: String
        let videoSHA256: String
        let revision: String
        let frameCount: Int
        let timescale: Int32
        let width: Int
        let height: Int
        let first: String
        let boundary: String
        let moving: String
        let replay: String
    }

    static func write(_ source: RecordingFrameSource, slug: String, run: UUID, revision: String) async throws {
        let count = Int((source.loop * Double(fps)).rounded())
        guard (1...1_800).contains(count) else { throw FrameRecordingError("Invalid frame count") }
        let directory = URL.documentsDirectory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stem = "frame-recording-\(run.uuidString)-\(slug)"
        let output = directory.appending(path: stem + ".mp4")
        let partial = directory.appending(path: stem + "-partial.mp4")
        let summary = directory.appending(path: stem + ".json")
        guard [output, partial, summary].allSatisfy({ !FileManager.default.fileExists(atPath: $0.path) }) else {
            throw FrameRecordingError("Recording run identifier already used")
        }
        // A terminated previous test can leave app-owned scratch. Keep that bounded
        // without touching evidence already exported to the host.
        for stale in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        where stale.lastPathComponent.hasPrefix("frame-recording-") &&
              ["-\(slug).json", "-\(slug).mp4", "-\(slug)-partial.mp4"].contains(where: { stale.lastPathComponent.hasSuffix($0) }) {
            try FileManager.default.removeItem(at: stale)
        }
        let writer = try AVAssetWriter(outputURL: partial, fileType: .mp4)
        defer {
            if writer.status == .writing { writer.cancelWriting() }
            try? FileManager.default.removeItem(at: partial)
        }
        let transfer: String
        if #available(iOS 18.0, *) {
            transfer = AVVideoTransferFunction_IEC_sRGB
        } else {
            transfer = AVVideoTransferFunction_ITU_R_709_2
        }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoColorPropertiesKey: [
                AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
                AVVideoTransferFunctionKey: transfer,
                AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
            ],
            AVVideoCompressionPropertiesKey: [
                // 20 Mbit/s, or less for a loop long enough to pass the 22 MB budget (about 17 MB).
                AVVideoAverageBitRateKey: min(20_000_000, Int(136_000_000 / source.loop)),
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoAllowFrameReorderingKey: false,
            ],
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height,
        ])
        guard writer.canAdd(input) else { throw FrameRecordingError("Cannot add video track") }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? FrameRecordingError("Cannot start video writer") }
        writer.startSession(atSourceTime: .zero)
        guard let pool = adaptor.pixelBufferPool else { throw FrameRecordingError("No encoder pixel buffer pool") }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false
        )
        descriptor.usage = .renderTarget
        descriptor.storageMode = .private
        let readbackStride = (width * 4 + 255) / 256 * 256
        guard let texture = source.queue.device.makeTexture(descriptor: descriptor),
              let readback = source.queue.device.makeBuffer(length: readbackStride * height,
                                                            options: .storageModeShared) else {
            throw FrameRecordingError("Cannot allocate full-size Metal output")
        }
        let deadline = ContinuousClock.now + .seconds(540)
        // Render the moving sample again after going through every other state. This
        // catches histories that depend on render order even when the loop seam matches.
        let movingIndex = count / 4
        var first: SHA256.Digest?
        var boundary: SHA256.Digest?
        var moving: SHA256.Digest?
        var replay: SHA256.Digest?
        for step in 0...(count + 1) {
            try Task.checkCancellation()
            guard ContinuousClock.now < deadline else { throw FrameRecordingError("Render deadline expired at step \(step)") }
            let index = step == count + 1 ? movingIndex : step
            let time = index == count ? source.loop : Double(index) / Double(fps)
            guard let command = source.queue.makeCommandBuffer() else {
                throw FrameRecordingError("Cannot allocate Metal command buffer at step \(step)")
            }
            try source.encode(command, texture, time)
            guard let blit = command.makeBlitCommandEncoder() else {
                throw FrameRecordingError("Cannot allocate Metal readback at step \(step)")
            }
            blit.copy(from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
                      sourceSize: MTLSize(width: width, height: height, depth: 1), to: readback,
                      destinationOffset: 0, destinationBytesPerRow: readbackStride,
                      destinationBytesPerImage: readbackStride * height)
            blit.endEncoding()
            let frameDeadline = min(deadline, ContinuousClock.now + .seconds(30))
            command.commit()
            while command.status.rawValue < MTLCommandBufferStatus.completed.rawValue {
                guard ContinuousClock.now < frameDeadline else {
                    throw FrameRecordingError("GPU completion timed out at step \(step)")
                }
                try await Task.sleep(for: .milliseconds(2))
            }
            guard command.status == .completed else {
                throw FrameRecordingError("Metal render failed at step \(step): \(command.error?.localizedDescription ?? "unknown error")")
            }
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing, ContinuousClock.now < frameDeadline else {
                    throw FrameRecordingError("Encoder stalled at step \(step): \(writer.error?.localizedDescription ?? "deadline expired")")
                }
                try await Task.sleep(for: .milliseconds(5))
            }
            try autoreleasepool {
                var buffer: CVPixelBuffer?
                let limit = [kCVPixelBufferPoolAllocationThresholdKey as String: 16] as CFDictionary
                guard CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(nil, pool, limit, &buffer) == kCVReturnSuccess,
                      let buffer else { throw FrameRecordingError("Cannot allocate encoder frame at step \(step)") }
                let digest = try composite(source, time, readback, readbackStride, buffer,
                                           digest: index == 0 || index == movingIndex || step >= count)
                switch step {
                case 0: first = digest
                case movingIndex: moving = digest
                case count: boundary = digest
                case count + 1: replay = digest
                default: break
                }
                guard step < count else { return }
                guard adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(index), timescale: fps)) else {
                    throw FrameRecordingError("Failed to encode frame \(index): \(writer.error?.localizedDescription ?? "unknown error")")
                }
            }
        }
        guard let first, let boundary, let moving, let replay, first == boundary, moving == replay, first != moving else {
            throw FrameRecordingError("Recording failed lossless boundary or out-of-order render checks")
        }
        writer.endSession(atSourceTime: CMTime(value: Int64(count), timescale: fps))
        input.markAsFinished()
        writer.finishWriting {}
        let finishDeadline = min(deadline, ContinuousClock.now + .seconds(30))
        while writer.status == .writing {
            guard ContinuousClock.now < finishDeadline else {
                throw FrameRecordingError("Writer finalization timed out after frame \(count - 1)")
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        guard writer.status == .completed else { throw writer.error ?? FrameRecordingError("Video finalization failed") }
        let evidence = Evidence(tier: RecordingFrameSource.tier, slug: slug, run: run.uuidString,
                                videoSHA256: try hashFile(partial), revision: revision,
                                frameCount: count, timescale: fps, width: width, height: height,
                                first: hexadecimal(first), boundary: hexadecimal(boundary),
                                moving: hexadecimal(moving), replay: hexadecimal(replay))
        try JSONEncoder().encode(evidence).write(to: summary, options: .atomic)
        do {
            try FileManager.default.moveItem(at: partial, to: output)
        } catch {
            try? FileManager.default.removeItem(at: summary)
            throw error
        }
    }

    static func hashFile(_ url: URL) throws -> String {
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let size = try file.seekToEnd()
        guard size > 0, size <= 22_000_000 else {
            throw FrameRecordingError("Finalized video is outside the recording byte budget")
        }
        try file.seek(toOffset: 0)
        var hash = SHA256()
        while let data = try file.read(upToCount: 256 * 1024), !data.isEmpty { hash.update(data: data) }
        return hexadecimal(hash.finalize())
    }

    static func hexadecimal(_ digest: SHA256.Digest) -> String {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    static func composite(
        _ source: RecordingFrameSource, _ time: Double, _ readback: MTLBuffer, _ readbackStride: Int,
        _ buffer: CVPixelBuffer, digest: Bool
    ) throws -> SHA256.Digest? {
        guard CVPixelBufferLockBaseAddress(buffer, []) == kCVReturnSuccess else {
            throw FrameRecordingError("Cannot lock encoder frame")
        }
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        guard let bytes = CVPixelBufferGetBaseAddress(buffer),
              let context = CGContext(data: bytes, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: stride, space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue |
                                                  CGBitmapInfo.byteOrder32Little.rawValue) else {
            throw FrameRecordingError("Cannot create sRGB overlay context")
        }
        for row in 0..<height {
            memcpy(bytes + row * stride, readback.contents() + row * readbackStride, width * 4)
        }
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: RecordingFrameSource.scale, y: -RecordingFrameSource.scale)
        UIGraphicsPushContext(context)
        source.overlay(context, time)
        UIGraphicsPopContext()
        context.flush()
        guard digest else { return nil }
        var hash = SHA256()
        for row in 0..<height {
            hash.update(bufferPointer: UnsafeRawBufferPointer(start: bytes + row * stride, count: width * 4))
        }
        return hash.finalize()
    }
}
#endif
