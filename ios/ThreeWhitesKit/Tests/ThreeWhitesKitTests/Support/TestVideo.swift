import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation
@testable import ThreeWhitesKit

enum TestVideoError: Error {
    case writerFailed(String)
}

/// Writes small H.264 test videos. `draw` paints frame `index` into a context whose origin is the top-left corner.
enum TestVideo {
    static func make(size: CGSize, fps: Int, seconds: Double, portrait: Bool,
                     draw: (Int, CGContext) -> Void) async throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height)
        ])
        if portrait { input.transform = CGAffineTransform(rotationAngle: .pi / 2) }
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: Int(size.width),
            kCVPixelBufferHeightKey as String: Int(size.height)
        ])
        writer.add(input)
        guard writer.startWriting() else { throw TestVideoError.writerFailed("\(String(describing: writer.error))") }
        writer.startSession(atSourceTime: .zero)
        for index in 0..<Int(Double(fps) * seconds) {
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(2)) }
            guard let pool = adaptor.pixelBufferPool else { throw TestVideoError.writerFailed("no pool") }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { throw TestVideoError.writerFailed("no buffer") }
            CVPixelBufferLockBaseAddress(buffer, [])
            let context = CGContext(
                data: CVPixelBufferGetBaseAddress(buffer), width: Int(size.width), height: Int(size.height),
                bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
            )!
            context.setFillColor(gray: 0, alpha: 1)
            context.fill(CGRect(origin: .zero, size: size))
            context.translateBy(x: 0, y: size.height)
            context.scaleBy(x: 1, y: -1)
            draw(index, context)
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(index), timescale: CMTimeScale(fps)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        guard writer.status == .completed else { throw TestVideoError.writerFailed("\(String(describing: writer.error))") }
        return url
    }
}

extension TestVideo {
    static let benchPlateRadius = 80.0
    static let benchPlateStart = CGPoint(x: 200, y: 640)
    static var benchSeed: PlateSeed { PlateSeed(frameIndex: 0, center: benchPlateStart, radius: benchPlateRadius) }

    /// A plate moving like a paused bench press: racked, unracked, `reps` reps with a 0.5 s pause, reracked.
    static func benchLikeDisk(reps: Int) async throws -> URL {
        var profile = HeightProfile(fps: 30)
        profile.hold(1)
        profile.move(to: 0.15, in: 0.5)
        profile.hold(1)
        for _ in 0..<reps {
            profile.move(to: -0.26, in: 0.9)
            profile.hold(0.5)
            profile.move(to: 0.15, in: 1.0)
            profile.hold(0.6)
        }
        profile.move(to: 0, in: 0.5)
        profile.hold(1)
        let heights = profile.heights
        let metersPerPixel = 0.45 / (2 * benchPlateRadius)
        return try await make(size: CGSize(width: 540, height: 960), fps: 30, seconds: Double(heights.count) / 30, portrait: false) { index, context in
            context.setFillColor(gray: 0.16, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 540, height: 960))
            let center = CGPoint(x: benchPlateStart.x, y: benchPlateStart.y - heights[min(index, heights.count - 1)] / metersPerPixel)
            SyntheticFrames.drawPlate(context, center: center, radius: benchPlateRadius, shade: 1)
        }
    }

    static func featureless(seconds: Double = 2) async throws -> URL {
        try await make(size: CGSize(width: 540, height: 960), fps: 30, seconds: seconds, portrait: false) { _, context in
            context.setFillColor(gray: 0.3, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 540, height: 960))
        }
    }
}
