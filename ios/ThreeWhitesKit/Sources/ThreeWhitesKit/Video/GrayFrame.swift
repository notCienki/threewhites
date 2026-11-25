import Foundation

/// Luminance of one video frame, upright and scaled to the analysis width.
public struct GrayFrame: Sendable {
    public let index: Int
    public let time: Double
    public let width: Int
    public let height: Int
    public let pixels: [UInt8]

    public init(index: Int, time: Double, width: Int, height: Int, pixels: [UInt8]) {
        self.index = index
        self.time = time
        self.width = width
        self.height = height
        self.pixels = pixels
    }
}

public struct VideoInfo: Sendable {
    public let fps: Double
    public let frameCount: Int
    public let width: Int
    public let height: Int
}
