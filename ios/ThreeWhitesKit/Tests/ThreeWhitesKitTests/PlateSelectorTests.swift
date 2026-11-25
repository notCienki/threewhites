import CoreGraphics
import Testing
@testable import ThreeWhitesKit

@Suite struct PlateSelectorTests {
    @Test func movingPlateBeatsStaticBackgroundPlate() {
        let (frames, moving) = SyntheticFrames.movingAndStaticDisk()
        let candidates = [candidate(at: SyntheticFrames.staticCenter), candidate(at: moving[0])]
        guard case .found(let seed, let confidence) = PlateSelector.select(candidates: candidates, frames: frames) else {
            Issue.record("moving plate should be found"); return
        }
        #expect(hypot(seed.center.x - moving[0].x, seed.center.y - moving[0].y) < 2)
        #expect(confidence >= 0.6)
    }

    @Test func noCandidatesAsksForTap() {
        #expect(PlateSelector.select(candidates: [], frames: SyntheticFrames.empty()) == .needsTap(frameIndex: 0))
    }

    @Test func onlyStaticPlateAsksForTap() {
        let (frames, _) = SyntheticFrames.movingAndStaticDisk()
        guard case .needsTap = PlateSelector.select(candidates: [candidate(at: SyntheticFrames.staticCenter)], frames: frames) else {
            Issue.record("a plate that never moves is not the barbell"); return
        }
    }

    @Test func tapIsRequestedOnTheFrameWithMostCandidates() {
        let (frames, _) = SyntheticFrames.movingAndStaticDisk()
        let candidates = [candidate(at: SyntheticFrames.staticCenter, frame: 7), candidate(at: CGPoint(x: 100, y: 100), frame: 7)]
        #expect(PlateSelector.select(candidates: candidates, frames: frames) == .needsTap(frameIndex: 7))
    }

    @Test func theSameShapeSeenInManyFramesIsTrackedOnce() {
        let repeated = (0..<5).map { candidate(at: CGPoint(x: 420 + Double($0), y: 250), frame: $0 * 10) }
        let distinct = PlateSelector.distinct(repeated + [candidate(at: CGPoint(x: 200, y: 480))])
        #expect(distinct.count == 2)
    }

    @Test func contourFinderFindsDrawnPlate() throws {
        let found = try ContourCandidateFinder().candidates(in: SyntheticFrames.diskFrame(radius: 80), color: nil)
        #expect(found.contains { abs($0.radius - 80) < 6 && hypot($0.center.x - 270, $0.center.y - 480) < 4 })
    }

    @Test func contourFinderIgnoresShapesAsBigAsTheFrame() throws {
        let found = try ContourCandidateFinder().candidates(in: SyntheticFrames.diskFrame(radius: 400), color: nil)
        #expect(found.allSatisfy { $0.radius < 0.35 * Double(SyntheticFrames.width) })
    }

    @Test func contourFinderIgnoresSmallShapes() throws {
        let found = try ContourCandidateFinder().candidates(in: SyntheticFrames.diskFrame(radius: 8), color: nil)
        #expect(found.isEmpty)
    }
}

@Suite struct PersonMaskTests {
    @Test func coverageCountsMaskedPixelsAroundTheCandidate() {
        let values = (0..<100).flatMap { _ in [UInt8](repeating: 255, count: 50) + [UInt8](repeating: 0, count: 50) }
        let mask = PersonMask(width: 100, height: 100, values: values)
        #expect(abs(mask.coverage(center: CGPoint(x: 100, y: 100), radius: 40, frameWidth: 200, frameHeight: 200) - 0.5) < 0.05)
        #expect(mask.coverage(center: CGPoint(x: 160, y: 100), radius: 30, frameWidth: 200, frameHeight: 200) == 0)
    }
}
