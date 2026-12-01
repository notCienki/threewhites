import CoreGraphics
import Foundation
import Testing
import ThreeWhitesKit
@testable import ThreeWhitesCore

@MainActor
@Suite struct ShareBodyTests {
    init() {
        useSourceCopy()
    }

    private let leg: [BodyPart: BodyPoint] = [
        .shoulder: BodyPoint(x: 0.55, y: 0.3), .hip: BodyPoint(x: 0.5, y: 0.5),
        .knee: BodyPoint(x: 0.6, y: 0.7), .ankle: BodyPoint(x: 0.5, y: 0.85)
    ]

    /// A deadlift whose first rep has its body seen at 2.5 s and 2.6 s of the video; the clip starts at 1 s.
    private func setWithBody() throws -> LiftSet {
        let set = insertSet(try inMemoryContext(), lift: .deadlift, weight: 200, reps: 3)
        let stored = try #require(set.analysis)
        let body = [BodyFrame(time: 2.5, parts: leg), BodyFrame(time: 2.6, parts: leg)]
        let reps = stored.set.reps.enumerated().map { index, rep in
            RepAnalysis(phases: rep.phases, metrics: rep.metrics, verdict: rep.verdict, body: index == 0 ? body : nil)
        }
        set.replaceAnalysis(StoredSetAnalysis(set: SetAnalysis(reps: reps, metrics: stored.set.metrics, timeRange: stored.set.timeRange,
                                                               barPath: stored.set.barPath),
                                              fps: stored.fps, frameSize: stored.frameSize, notes: stored.notes,
                                              trackingConfidence: stored.trackingConfidence, scaleAdjusted: stored.scaleAdjusted))
        return set
    }

    @Test func bodyFollowsTheClip() throws {
        let overlay = try #require(ShareOverlay(set: try setWithBody(), videoDuration: 13, showing: .body))
        #expect(overlay.body.map(\.time) == [1.5, 1.6])
        #expect(try #require(ShareOverlay(set: try setWithBody(), videoDuration: 13)).body.isEmpty)
    }

    @Test func setsWithoutBodyCannotShowIt() throws {
        let set = insertSet(try inMemoryContext(), lift: .deadlift, weight: 200, reps: 3)
        #expect(!ShareOverlay.canShowBody(set))
        #expect(ShareOverlay.canShowBody(try setWithBody()))
    }

    @Test func bodyIsDrawnInsteadOfThePath() throws {
        let overlay = try #require(ShareOverlay(set: try setWithBody(), videoDuration: 13, showing: .body))
        let image = try #require(OverlayPainter(overlay).image(at: 1.55, size: CGSize(width: 540, height: 960)))
        #expect(alpha(of: image, x: 0.6, y: 0.7) > 200)
        #expect(alpha(of: image, x: 0.405, y: 0.55) == 0)
    }

    /// A long title must shrink to stay clear of the lights on the right of the band.
    @Test func titleNeverRunsUnderTheLights() {
        let size = CGSize(width: 1080, height: 1920)
        let long = OverlayPainter.titleFontSize(for: "Martwy ciąg · 200 kg × 3", lights: 3, size: size)
        let short = OverlayPainter.titleFontSize(for: "Wyciskanie", lights: 3, size: size)
        #expect(long < short)
        #expect(OverlayPainter.titleWidth("Martwy ciąg · 200 kg × 3", fontSize: long) <= OverlayPainter.titleSpace(lights: 3, size: size))
    }

    private func alpha(of image: CGImage, x: Double, y: Double) -> Int {
        let width = image.width, height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let px = Int(x * Double(width)), py = Int(y * Double(height))
        return Int(pixels[(py * width + px) * 4 + 3])
    }
}
