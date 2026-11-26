import AVFoundation
import CoreImage
import CoreText
import Foundation
import ThreeWhitesDesign
import ThreeWhitesKit

public enum ShareVideoError: Error {
    case noVideo, exportFailed
}

/// Renders the set's clip with the bar path drawn as it happens and a band with the result.
/// Every frame gets its overlay drawn with Core Graphics, so the result is the same on the phone and in tests.
@MainActor
public enum ShareVideoRenderer {
    public static func render(source: URL, overlay: ShareOverlay, to output: URL) async throws {
        let asset = AVURLAsset(url: source)
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else { throw ShareVideoError.noVideo }
        let clip = CMTimeRange(start: CMTime(seconds: overlay.clip.lowerBound, preferredTimescale: 600),
                               end: CMTime(seconds: overlay.clip.upperBound, preferredTimescale: 600))
        let composition = AVMutableComposition()
        guard let video = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw ShareVideoError.exportFailed }
        try video.insertTimeRange(clip, of: videoTrack, at: .zero)
        video.preferredTransform = try await videoTrack.load(.preferredTransform)
        if let audioTrack = try await asset.loadTracks(withMediaType: .audio).first,
           let audio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) {
            try? audio.insertTimeRange(clip, of: audioTrack, at: .zero)
        }

        guard let clipAsset = composition.copy() as? AVComposition else { throw ShareVideoError.exportFailed }
        let painter = OverlayPainter(overlay)
        let videoComposition = try await AVVideoComposition.videoComposition(with: clipAsset) { request in
            let frame = request.sourceImage
            guard let drawn = painter.image(at: request.compositionTime.seconds, size: frame.extent.size) else {
                request.finish(with: frame, context: nil)
                return
            }
            request.finish(with: CIImage(cgImage: drawn).composited(over: frame), context: nil)
        }
        guard let export = AVAssetExportSession(asset: clipAsset, presetName: AVAssetExportPresetHighestQuality) else {
            throw ShareVideoError.exportFailed
        }
        export.videoComposition = videoComposition
        try? FileManager.default.removeItem(at: output)
        try await export.export(to: output, as: .mp4)
    }
}

/// Draws one frame's overlay: the path up to this moment, the plate marker, the result band.
struct OverlayPainter: Sendable {
    static let pathWidth = 0.007
    static let bandHeight = 0.15

    let path: [BarPathSample]
    let title: String
    let detail: String
    let lights: [LightState]

    @MainActor
    init(_ overlay: ShareOverlay) {
        path = overlay.path
        title = overlay.title
        detail = overlay.detail
        lights = LightsView.finalStates(for: overlay.lights)
    }

    func image(at time: Double, size: CGSize) -> CGImage? {
        let width = Int(size.width), height = Int(size.height)
        guard width > 0, height > 0,
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // Top-left origin, like the path's normalised coordinates.
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        drawPath(in: context, size: size, until: time)
        drawBand(in: context, size: size)
        return context.makeImage()
    }

    private func drawPath(in context: CGContext, size: CGSize, until time: Double) {
        let played = path.filter { $0.time <= time }
        guard var points = Optional(played.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }), !points.isEmpty else { return }
        if let last = played.last, let next = path.first(where: { $0.time > time }), next.time > last.time {
            let t = (time - last.time) / (next.time - last.time)
            points.append(CGPoint(x: (last.x + (next.x - last.x) * t) * size.width, y: (last.y + (next.y - last.y) * t) * size.height))
        }
        let line = max(2, min(size.width, size.height) * Self.pathWidth)
        context.setStrokeColor(CGColor(gray: 1, alpha: 1))
        context.setLineWidth(line)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        context.addLines(between: points)
        context.strokePath()
        if let current = points.last {
            let radius = line * 1.8
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fillEllipse(in: CGRect(x: current.x - radius, y: current.y - radius, width: 2 * radius, height: 2 * radius))
        }
    }

    private func drawBand(in context: CGContext, size: CGSize) {
        let height = size.height * Self.bandHeight
        let top = size.height - height
        context.setFillColor(CGColor(red: 0.07, green: 0.063, blue: 0.047, alpha: 0.72))
        context.fill(CGRect(x: 0, y: top, width: size.width, height: height))
        let inset = height * 0.22
        drawText(title, in: context, size: height * 0.26, emphasized: true, at: CGPoint(x: inset, y: top + height * 0.42), opacity: 1)
        drawText(detail, in: context, size: height * 0.2, emphasized: false, at: CGPoint(x: inset, y: top + height * 0.76), opacity: 0.85)
        let mark = "THREEWHITES"
        let markWidth = textWidth(mark, size: height * 0.13, emphasized: true)
        drawText(mark, in: context, size: height * 0.13, emphasized: true,
                 at: CGPoint(x: size.width - inset - markWidth, y: top + height * 0.78), opacity: 0.7)
        let light = height * 0.17
        for (index, state) in lights.enumerated() {
            let x = size.width - inset - light - Double(lights.count - 1 - index) * light * 1.55
            context.setFillColor(color(state))
            context.fillEllipse(in: CGRect(x: x, y: top + height * 0.24, width: light, height: light))
        }
    }

    private func color(_ state: LightState) -> CGColor {
        switch state {
        case .white: CGColor(gray: 1, alpha: 1)
        case .red: CGColor(red: 0.784, green: 0.196, blue: 0.247, alpha: 1)
        case .off: CGColor(gray: 1, alpha: 0.18)
        }
    }

    private func line(_ string: String, size: Double, emphasized: Bool, opacity: Double = 1) -> CTLine {
        let font = CTFontCreateUIFontForLanguage(emphasized ? .emphasizedSystem : .system, size, nil)
            ?? CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: opacity)
        ]
        return CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes))
    }

    private func textWidth(_ string: String, size: Double, emphasized: Bool) -> Double {
        CTLineGetTypographicBounds(line(string, size: size, emphasized: emphasized), nil, nil, nil)
    }

    /// Draws text with its baseline at `point` in the flipped (top-left) context.
    private func drawText(_ string: String, in context: CGContext, size: Double, emphasized: Bool, at point: CGPoint, opacity: Double) {
        context.saveGState()
        context.translateBy(x: point.x, y: point.y)
        context.scaleBy(x: 1, y: -1)
        context.textPosition = .zero
        CTLineDraw(line(string, size: size, emphasized: emphasized, opacity: opacity), context)
        context.restoreGState()
    }
}
