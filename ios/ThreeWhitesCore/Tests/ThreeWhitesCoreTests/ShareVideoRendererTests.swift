import AVFoundation
import CoreGraphics
import ImageIO
import Foundation
import Testing
@testable import ThreeWhitesCore

@MainActor
@Suite(.serialized) struct ShareVideoRendererTests {
    init() {
        useSourceCopy()
    }

    private func render(portrait: Bool) async throws -> (url: URL, overlay: ShareOverlay) {
        let source = try await TestMovie.make(portrait: portrait)
        let context = try inMemoryContext()
        let overlay = try #require(ShareOverlay(set: insertSet(context, weight: 120, reps: 3), videoDuration: 13))
        let output = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        try await ShareVideoRenderer.render(source: source, overlay: overlay, to: output)
        return (output, overlay)
    }

    @Test func videoIsTheClipOfTheSet() async throws {
        let (url, overlay) = try await render(portrait: false)
        let duration = try await AVURLAsset(url: url).load(.duration).seconds
        #expect(abs(duration - (overlay.clip.upperBound - overlay.clip.lowerBound)) < 0.2)
    }

    @Test func portraitRecordingStaysPortrait() async throws {
        let (url, _) = try await render(portrait: true)
        let track = try #require(try await AVURLAsset(url: url).loadTracks(withMediaType: .video).first)
        let (size, transform) = try await track.load(.naturalSize, .preferredTransform)
        let shown = CGRect(origin: .zero, size: size).applying(transform).size
        #expect(abs(shown.width) == 240)
        #expect(abs(shown.height) == 320)
    }

    @Test func barPathIsDrawnOnTheVideo() async throws {
        let (url, _) = try await render(portrait: false)
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let image = try await generator.image(at: CMTime(seconds: 4, preferredTimescale: 600)).image
        if let dump = ProcessInfo.processInfo.environment["SHARE_FRAME"],
           let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: dump) as CFURL, "public.png" as CFString, 1, nil) {
            CGImageDestinationAddImage(destination, image, nil)
            CGImageDestinationFinalize(destination)
        }
        // The sample path runs from (0.40, 0.60) to (0.41, 0.50); its middle must be brighter than the grey video.
        #expect(brightness(of: image, x: 0.405, y: 0.55) > brightness(of: image, x: 0.1, y: 0.1) + 60)
    }

    private func brightness(of image: CGImage, x: Double, y: Double) -> Double {
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let px = Int(x * Double(width)), py = Int(y * Double(height))
        var best = 0.0
        for dy in -3...3 {
            for dx in -3...3 {
                let i = ((py + dy) * width + (px + dx)) * 4
                guard i >= 0, i + 2 < pixels.count else { continue }
                best = max(best, (Double(pixels[i]) + Double(pixels[i + 1]) + Double(pixels[i + 2])) / 3)
            }
        }
        return best
    }
}
