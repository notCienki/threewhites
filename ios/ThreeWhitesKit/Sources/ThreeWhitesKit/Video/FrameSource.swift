import Foundation

/// Anything that can stream frames by index: a video file or frames held in memory.
public protocol FrameSource {
    var frameCount: Int { get }
    var fps: Double { get }
    func read(range: Range<Int>?, _ body: (GrayFrame) throws -> Void) throws
}

extension VideoFrameReader: FrameSource {
    public var frameCount: Int { info.frameCount }
    public var fps: Double { info.fps }
}
