import CoreGraphics
import Testing
@testable import ThreeWhitesKit

@Suite struct PlateTrackerTests {
    @Test func followsMovingPlateWithSubpixelAccuracy() throws {
        let (frames, truth) = SyntheticFrames.movingDisk(path: .sine(amplitude: 120, period: 2), radius: 60, fps: 60, seconds: 3)
        let t = try PlateTracker.track(source: ArrayFrameSource(frames: frames), seed: PlateSeed(frameIndex: 0, center: truth[0], radius: 60))
        #expect(t.points.count == frames.count)
        let errors = zip(t.points, truth).map { point, center in point.map { hypot($0.x - center.x, $0.y - center.y) } ?? .infinity }
        #expect(errors.allSatisfy { $0 < 0.5 })
    }

    @Test func staysOnTheSeededPlateNextToAnIdenticalOne() throws {
        let (frames, truth) = SyntheticFrames.twinDisks(offset: 22, radius: 60, fps: 60, seconds: 2)
        let t = try PlateTracker.track(source: ArrayFrameSource(frames: frames), seed: PlateSeed(frameIndex: 0, center: truth[0], radius: 60))
        #expect(t.points.compactMap { $0 }.count == frames.count)
        #expect(t.points.compactMap { $0 }.allSatisfy { abs($0.x - truth[0].x) < 6 })
    }

    @Test func tracksBackwardsFromTheSeed() throws {
        let (frames, truth) = SyntheticFrames.movingDisk(path: .linear(speed: 40), radius: 60, fps: 60, seconds: 4)
        let t = try PlateTracker.track(source: ArrayFrameSource(frames: frames), seed: PlateSeed(frameIndex: 180, center: truth[180], radius: 60))
        let first = try #require(t.points[0])
        #expect(hypot(first.x - truth[0].x, first.y - truth[0].y) < 0.5)
    }

    @Test func recoversAfterShortOcclusion() throws {
        let (frames, truth) = SyntheticFrames.movingDisk(path: .linear(speed: 30), radius: 60, fps: 60, seconds: 2, occluded: 40..<48)
        let t = try PlateTracker.track(source: ArrayFrameSource(frames: frames), seed: PlateSeed(frameIndex: 0, center: truth[0], radius: 60))
        #expect(t.points[44] == nil)
        let after = try #require(t.points[80])
        #expect(hypot(after.x - truth[80].x, after.y - truth[80].y) < 0.5)
    }

    @Test func trajectoryCarriesScaleInputs() throws {
        let (frames, truth) = SyntheticFrames.movingDisk(path: .linear(speed: 30), radius: 60, fps: 60, seconds: 0.5)
        let t = try PlateTracker.track(source: ArrayFrameSource(frames: frames), seed: PlateSeed(frameIndex: 0, center: truth[0], radius: 60))
        #expect(t.plateRadiusPx == 60)
        #expect(t.frameWidth == 540)
        #expect(abs(t.fps - 60) < 0.01)
    }

    @Test func lookAlikePlateNextToTheBarDoesNotCaptureTheTrackerDuringOcclusion() throws {
        let (frames, truth) = SyntheticFrames.occludedNextToLookAlike(offset: 90, hidden: 20..<60)
        let trajectory = try PlateTracker.track(source: ArrayFrameSource(frames: frames),
                                                seed: PlateSeed(frameIndex: 0, center: truth[0], radius: 40))
        let afterwards = (70..<frames.count).compactMap { index in trajectory.points[index].map { abs($0.x - truth[index].x) } }
        #expect(!afterwards.isEmpty)
        #expect(afterwards.allSatisfy { $0 < 3 })
    }

    /// In a deadlift the bar rolls in the hands, so the lettering turns while the plate rises.
    @Test func followsAPlateThatTurnsWhileItRises() throws {
        let (frames, truth) = SyntheticFrames.spinningDisk()
        let t = try PlateTracker.track(source: ArrayFrameSource(frames: frames), seed: PlateSeed(frameIndex: 0, center: truth[0], radius: 85))
        let errors = zip(t.points, truth).map { point, center in point.map { hypot($0.x - center.x, $0.y - center.y) } ?? .infinity }
        #expect(errors.allSatisfy { $0 < 2 })
    }
}
