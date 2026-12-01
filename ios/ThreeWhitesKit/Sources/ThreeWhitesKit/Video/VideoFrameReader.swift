import Accelerate
import AVFoundation
import CoreGraphics
import ImageIO

/// A decoded frame as stored in the file, with the orientation that makes it upright (for Vision requests).
public struct OrientedFrame {
    public let index: Int
    public let buffer: CVPixelBuffer
    public let orientation: CGImagePropertyOrientation
}

public enum VideoReadError: Error {
    case noVideoTrack
    case unreadable
}

/// Decodes a video file into upright, scaled luminance frames, streaming so that memory stays bounded.
public final class VideoFrameReader {
    public let info: VideoInfo
    private let asset: AVURLAsset
    private let track: AVAssetTrack
    private let rotation: Rotation

    public init(url: URL, targetWidth: Int = 540) async throws {
        asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw VideoReadError.noVideoTrack }
        self.track = track
        let (naturalSize, transform, fps, timeRange) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate, .timeRange)
        rotation = Rotation(transform)
        let displayWidth = rotation.swapsAxes ? naturalSize.height : naturalSize.width
        let displayHeight = rotation.swapsAxes ? naturalSize.width : naturalSize.height
        let height = Int((displayHeight * Double(targetWidth) / displayWidth / 2).rounded()) * 2
        let roundedFps = (Double(fps) * 100).rounded() / 100
        info = VideoInfo(fps: roundedFps, frameCount: Int((timeRange.duration.seconds * roundedFps).rounded()),
                         width: targetWidth, height: height)
    }

    /// Calls `body` for every frame (or every frame in `range`) in presentation order.
    public func read(range: Range<Int>? = nil, _ body: (GrayFrame) throws -> Void) throws {
        let reader = try AVAssetReader(asset: asset)
        if let range {
            let start = Double(max(0, range.lowerBound)) / info.fps
            reader.timeRange = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 6000),
                                           duration: CMTime(seconds: Double(range.count + 1) / info.fps, preferredTimescale: 6000))
        }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? VideoReadError.unreadable }
        defer { reader.cancelReading() }
        var lastIndex = -1
        while let sample = output.copyNextSampleBuffer() {
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            let index = Int((time * info.fps).rounded())
            if index <= lastIndex { continue }
            if let range, !range.contains(index) { continue }
            lastIndex = index
            try body(GrayFrame(index: index, time: time, width: info.width, height: info.height, pixels: luminance(of: buffer)))
        }
        if reader.status == .failed { throw reader.error ?? VideoReadError.unreadable }
    }

    public func frames(in range: Range<Int>) throws -> [GrayFrame] {
        var frames: [GrayFrame] = []
        try read(range: range) { frames.append($0) }
        return frames
    }

    /// Calls `body` for each of `frames` in order, decoding the video once instead of seeking to every frame.
    public func readOriented(frames: [Int], _ body: (OrientedFrame) throws -> Void) throws {
        let wanted = Set(frames)
        guard let first = wanted.min(), let last = wanted.max() else { return }
        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = CMTimeRange(start: CMTime(seconds: Double(max(0, first)) / info.fps, preferredTimescale: 6000),
                                       duration: CMTime(seconds: Double(last - first + 2) / info.fps, preferredTimescale: 6000))
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? VideoReadError.unreadable }
        defer { reader.cancelReading() }
        var lastIndex = -1
        while let sample = output.copyNextSampleBuffer() {
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            let index = Int((CMSampleBufferGetPresentationTimeStamp(sample).seconds * info.fps).rounded())
            guard index > lastIndex else { continue }
            lastIndex = index
            if wanted.contains(index) { try body(OrientedFrame(index: index, buffer: buffer, orientation: rotation.orientation)) }
            if index >= last { break }
        }
        if reader.status == .failed { throw reader.error ?? VideoReadError.unreadable }
    }

    /// Upright colour frame at analysis size (for Vision requests).
    nonisolated(nonsending) public func color(at index: Int) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = CGSize(width: info.width, height: info.height)
        let time = CMTime(seconds: Double(index) / info.fps, preferredTimescale: 600)
        return try await generator.image(at: time).image
    }

    private func luminance(of buffer: CVPixelBuffer) -> [UInt8] {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        var source = vImage_Buffer(
            data: CVPixelBufferGetBaseAddressOfPlane(buffer, 0),
            height: vImagePixelCount(CVPixelBufferGetHeightOfPlane(buffer, 0)),
            width: vImagePixelCount(CVPixelBufferGetWidthOfPlane(buffer, 0)),
            rowBytes: CVPixelBufferGetBytesPerRowOfPlane(buffer, 0)
        )
        let scaledWidth = rotation.swapsAxes ? info.height : info.width
        let scaledHeight = rotation.swapsAxes ? info.width : info.height
        var scaled = [UInt8](repeating: 0, count: scaledWidth * scaledHeight)
        var result = [UInt8](repeating: 0, count: info.width * info.height)
        scaled.withUnsafeMutableBytes { scaledBytes in
            var scaledBuffer = vImage_Buffer(data: scaledBytes.baseAddress, height: vImagePixelCount(scaledHeight),
                                             width: vImagePixelCount(scaledWidth), rowBytes: scaledWidth)
            vImageScale_Planar8(&source, &scaledBuffer, nil, vImage_Flags(kvImageHighQualityResampling))
            result.withUnsafeMutableBytes { resultBytes in
                var upright = vImage_Buffer(data: resultBytes.baseAddress, height: vImagePixelCount(info.height),
                                            width: vImagePixelCount(info.width), rowBytes: info.width)
                vImageRotate90_Planar8(&scaledBuffer, &upright, rotation.vImageConstant, 0, vImage_Flags(kvImageNoFlags))
            }
        }
        return result
    }
}

private enum Rotation: Sendable {
    case none, clockwise90, upsideDown, clockwise270

    init(_ transform: CGAffineTransform) {
        switch Int((atan2(transform.b, transform.a) * 180 / .pi).rounded()) {
        case 90: self = .clockwise90
        case 180, -180: self = .upsideDown
        case -90: self = .clockwise270
        default: self = .none
        }
    }

    var swapsAxes: Bool { self == .clockwise90 || self == .clockwise270 }

    var orientation: CGImagePropertyOrientation {
        switch self {
        case .none: .up
        case .clockwise90: .right
        case .upsideDown: .down
        case .clockwise270: .left
        }
    }

    var vImageConstant: UInt8 {
        switch self {
        case .none: UInt8(kRotate0DegreesClockwise)
        case .clockwise90: UInt8(kRotate90DegreesClockwise)
        case .upsideDown: UInt8(kRotate180DegreesClockwise)
        case .clockwise270: UInt8(kRotate270DegreesClockwise)
        }
    }
}
