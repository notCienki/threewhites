import CoreGraphics
import CoreVideo
import Testing
@testable import ThreeWhitesKit

@Suite struct VideoFrameReaderTests {
    @Test func readsEveryFrameWithItsTime() async throws {
        let url = try await TestVideo.make(size: CGSize(width: 1080, height: 1920), fps: 60, seconds: 1, portrait: false) { _, _ in }
        let reader = try await VideoFrameReader(url: url)
        #expect(reader.info.fps == 60)
        #expect(reader.info.width == 540)
        #expect(reader.info.height == 960)
        var count = 0
        try reader.read { frame in
            #expect(frame.index == count)
            #expect(abs(frame.time - Double(frame.index) / 60) < 0.002)
            #expect(frame.pixels.count == 540 * 960)
            count += 1
        }
        #expect(count == 60)
    }

    @Test func thirtyFramesPerSecondIsReported() async throws {
        let url = try await TestVideo.make(size: CGSize(width: 1280, height: 720), fps: 30, seconds: 0.5, portrait: false) { _, _ in }
        let reader = try await VideoFrameReader(url: url)
        #expect(reader.info.fps == 30)
        #expect(reader.info.height == 304)
    }

    @Test func portraitRotationIsApplied() async throws {
        let url = try await TestVideo.make(size: CGSize(width: 1920, height: 1080), fps: 30, seconds: 0.5, portrait: true) { _, _ in }
        let reader = try await VideoFrameReader(url: url)
        #expect(reader.info.width == 540)
        #expect(reader.info.height == 960)
    }

    @Test func brightSquareLandsWhereItWasDrawn() async throws {
        let url = try await TestVideo.make(size: CGSize(width: 1080, height: 1920), fps: 30, seconds: 0.2, portrait: false) { _, context in
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 200, height: 200))
        }
        let reader = try await VideoFrameReader(url: url)
        let frame = try #require(try reader.frames(in: 0..<1).first)
        #expect(frame.pixels[10 * frame.width + 10] > 200)
        #expect(frame.pixels[800 * frame.width + 400] < 50)
    }

    @Test func rotatedSquareStaysTopLeftOfTheDisplayedImage() async throws {
        let url = try await TestVideo.make(size: CGSize(width: 1920, height: 1080), fps: 30, seconds: 0.2, portrait: true) { _, context in
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 880, width: 200, height: 200))
        }
        let reader = try await VideoFrameReader(url: url)
        let frame = try #require(try reader.frames(in: 0..<1).first)
        #expect(frame.pixels[10 * frame.width + 10] > 200)
    }

    @Test func colorImageMatchesAnalysisSize() async throws {
        let url = try await TestVideo.make(size: CGSize(width: 1080, height: 1920), fps: 30, seconds: 0.5, portrait: false) { _, _ in }
        let image = try await VideoFrameReader(url: url).color(at: 5)
        #expect(image.width == 540)
    }
}

@Suite struct OrientedFrameTests {
    @Test func onlyTheRequestedFramesArePassed() async throws {
        let url = try await TestVideo.make(size: CGSize(width: 1080, height: 1920), fps: 60, seconds: 1, portrait: false) { _, _ in }
        var indices: [Int] = []
        try await VideoFrameReader(url: url).readOriented(frames: [40, 3, 10, 11]) { indices.append($0.index) }
        #expect(indices == [3, 10, 11, 40])
    }

    @Test func rotatedVideoCarriesItsOrientation() async throws {
        let url = try await TestVideo.make(size: CGSize(width: 1920, height: 1080), fps: 30, seconds: 0.5, portrait: true) { _, _ in }
        var frames: [OrientedFrame] = []
        try await VideoFrameReader(url: url).readOriented(frames: [2]) { frames.append($0) }
        let frame = try #require(frames.first)
        #expect(frame.orientation == .right)
        #expect(CVPixelBufferGetWidth(frame.buffer) > CVPixelBufferGetHeight(frame.buffer))
    }
}

@Suite struct VideoFrameRangeTests {
    @Test func rangeReadReturnsRequestedFramesWithTheirIndices() async throws {
        let url = try await TestVideo.make(size: CGSize(width: 1080, height: 1920), fps: 60, seconds: 1, portrait: false) { _, _ in }
        let frames = try await VideoFrameReader(url: url).frames(in: 30..<40)
        #expect(frames.map(\.index) == Array(30..<40))
        #expect(abs(frames[0].time - 0.5) < 0.002)
    }
}
