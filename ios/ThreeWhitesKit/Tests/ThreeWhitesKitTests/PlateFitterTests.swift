import CoreGraphics
import Foundation
import Testing
@testable import ThreeWhitesKit

@Suite struct PlateFitterTests {
    private func distance(_ a: CGPoint, _ b: CGPoint) -> Double { hypot(a.x - b.x, a.y - b.y) }

    @Test func tapNearTheCentreFindsThePlate() throws {
        let seed = try #require(PlateFitter.seed(in: SyntheticFrames.diskFrame(radius: 80), tap: CGPoint(x: 290, y: 470), radiusGuess: 68))
        #expect(distance(seed.center, CGPoint(x: 270, y: 480)) < 3)
        #expect(abs(seed.radius - 80) < 5)
    }

    @Test func tapOnAPlateCutByTheFrameEdge() throws {
        let frame = SyntheticFrames.plates([(CGPoint(x: 40, y: 480), 80)])
        let seed = try #require(PlateFitter.seed(in: frame, tap: CGPoint(x: 50, y: 470), radiusGuess: 95))
        #expect(distance(seed.center, CGPoint(x: 40, y: 480)) < 4)
        #expect(abs(seed.radius - 80) < 6)
    }

    /// A real plate's hub and bolt holes have sharper edges than its rim; the expected size keeps the ring on the rim.
    @Test func sharpHubDoesNotWinOverTheRim() throws {
        var frame = SyntheticFrames.plates([(CGPoint(x: 270, y: 480), 90)])
        frame = frame.withSharpDisk(center: CGPoint(x: 270, y: 480), radius: 18)
        let seed = try #require(PlateFitter.seed(in: frame, tap: CGPoint(x: 280, y: 470), radiusGuess: 80))
        #expect(abs(seed.radius - 90) < 5)
    }

    @Test func tapOnEmptyBackgroundIsNil() {
        #expect(PlateFitter.seed(in: SyntheticFrames.empty()[0], tap: CGPoint(x: 100, y: 100), radiusGuess: 60) == nil)
    }

    @Test func tapPicksTheTappedOfTwoPlates() throws {
        let frame = SyntheticFrames.plates([(CGPoint(x: 150, y: 480), 80), (CGPoint(x: 400, y: 480), 50)])
        let seed = try #require(PlateFitter.seed(in: frame, tap: CGPoint(x: 405, y: 475), radiusGuess: 60))
        #expect(distance(seed.center, CGPoint(x: 400, y: 480)) < 3)
        #expect(abs(seed.radius - 50) < 4)
    }

    @Test func analyzerFitsASeedOnAVideoFrame() async throws {
        let url = try await TestVideo.benchLikeDisk(reps: 1)
        let seed = try #require(try await LiftAnalyzer().seed(forTap: CGPoint(x: 205, y: 645), radiusGuess: 90, frameIndex: 0, in: url))
        #expect(distance(seed.center, TestVideo.benchPlateStart) < 3)
        #expect(abs(seed.radius - TestVideo.benchPlateRadius) < 5)
        #expect(seed.frameIndex == 0)
    }

    /// Filmed close, the plate can be half as big again as the remembered guess; the rim is still what counts.
    @Test func findsTheRimOfAPlateMuchBiggerThanGuessed() throws {
        let image = SyntheticFrames.plates([(center: CGPoint(x: 270, y: 560), radius: 95.0)])
        let seed = try #require(PlateFitter.seed(in: image, tap: CGPoint(x: 276, y: 552), radiusGuess: 65))
        #expect(abs(seed.radius - 95) < 4)
        #expect(distance(seed.center, CGPoint(x: 270, y: 560)) < 4)
    }

    /// The real plates in the side-on deadlifts, tapped at their centre with the app's first guess.
    @Test(.enabled(if: Recordings.regressionRequested), arguments: Recordings.deadlifts)
    func tapOnARealPlateFindsItsRim(_ clip: Recordings.Deadlift) async throws {
        let seed = try #require(try await LiftAnalyzer().seed(forTap: clip.plate.center, radiusGuess: 65,
                                                              frameIndex: clip.plate.frameIndex, in: clip.url))
        #expect(abs(seed.radius - clip.plate.radius) < 0.12 * clip.plate.radius)
        #expect(distance(seed.center, clip.plate.center) < 0.2 * clip.plate.radius)
    }
}

private extension GrayFrame {
    /// Paints a black disk with a white ring, much sharper than the plate's rim.
    func withSharpDisk(center: CGPoint, radius: Double) -> GrayFrame {
        var pixels = self.pixels
        for y in 0..<height {
            for x in 0..<width {
                let d = hypot(Double(x) - center.x, Double(y) - center.y)
                if d < radius { pixels[y * width + x] = 0 } else if d < radius + 3 { pixels[y * width + x] = 255 }
            }
        }
        return GrayFrame(index: index, time: time, width: width, height: height, pixels: pixels)
    }
}
