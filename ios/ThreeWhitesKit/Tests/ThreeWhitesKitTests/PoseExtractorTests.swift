import CoreGraphics
import Testing
@testable import ThreeWhitesKit

@Suite struct PoseExtractorTests {
    private func shifted(_ pose: PoseFrame, by dx: Double) -> PoseFrame {
        PoseFrame(frameIndex: pose.frameIndex, joints: pose.joints.mapValues { CGPoint(x: $0.x + dx, y: $0.y) })
    }

    @Test func benchLifterIsThePersonHoldingTheBar() {
        let lifter = sidePose(frame: 0)
        let spotter = shifted(lifter, by: -200)
        let bar = lifter.joints[.leftWrist]
        let chosen = PoseExtractor.lifter(among: [spotter, lifter], bar: bar, lift: .bench)
        #expect(chosen?.joints[.leftWrist] == bar)
    }

    @Test func spotterStandingNearThePlateIsNotTheLifter() {
        let lifter = PoseFrame(frameIndex: 0, joints: [.leftWrist: CGPoint(x: 270, y: 640), .leftHip: CGPoint(x: 400, y: 700)])
        let spotter = PoseFrame(frameIndex: 0, joints: [.leftWrist: CGPoint(x: 150, y: 520), .nose: CGPoint(x: 300, y: 330)])
        let chosen = PoseExtractor.lifter(among: [spotter, lifter], bar: CGPoint(x: 110, y: 646), lift: .bench)
        #expect(chosen?.joints[.leftHip] != nil)
    }

    @Test func squatLifterIsThePersonWithTheBarOnTheShoulders() {
        let lifter = sidePose(frame: 0)
        let other = PoseFrame(frameIndex: 0, joints: [.leftWrist: CGPoint(x: 245, y: 305), .leftHip: CGPoint(x: 600, y: 400)])
        let chosen = PoseExtractor.lifter(among: [other, lifter], bar: CGPoint(x: 245, y: 305), lift: .squat)
        #expect(chosen?.joints.count == lifter.joints.count)
    }

    @Test func withoutTheBarNobodyIsJudged() {
        #expect(PoseExtractor.lifter(among: [sidePose(frame: 0)], bar: nil, lift: .bench) == nil)
    }

    @Test func nobodyAtTheHeightOfTheBarMeansNoLifter() {
        let spotter = PoseFrame(frameIndex: 0, joints: [.leftWrist: CGPoint(x: 150, y: 520)])
        #expect(PoseExtractor.lifter(among: [spotter], bar: CGPoint(x: 110, y: 646), lift: .bench) == nil)
    }

    @Test func standingSpotterWithHandsAtTheBarIsNotABenchLifter() {
        let spotter = PoseFrame(frameIndex: 0, joints: [.leftWrist: CGPoint(x: 270, y: 505), .leftShoulder: CGPoint(x: 250, y: 352)])
        #expect(PoseExtractor.lifter(among: [spotter], bar: CGPoint(x: 87, y: 493), lift: .bench) == nil)
    }

    /// Seen from the side the plate covers the hands, so a deadlifter is found by the bar lying across the body.
    @Test func deadlifterWithHandsBehindThePlateIsTheLifter() {
        var joints = sidePose(frame: 0).joints
        joints[.leftWrist] = nil
        let lifter = PoseFrame(frameIndex: 0, joints: joints)
        let chosen = PoseExtractor.lifter(among: [lifter], bar: CGPoint(x: 280, y: 410), lift: .deadlift)
        #expect(chosen?.joints[.leftKnee] != nil)
    }

    /// On the floor the plate centre sits lower than the ankles Vision finds.
    @Test func deadlifterSetUpOverTheBarOnTheFloorIsTheLifter() {
        let lifter = sidePose(frame: 0)
        let ankle = try! #require(lifter.joints[.leftAnkle])
        let chosen = PoseExtractor.lifter(among: [lifter], bar: CGPoint(x: ankle.x, y: ankle.y + 25), lift: .deadlift)
        #expect(chosen != nil)
    }

    @Test func bystanderBesideTheBarIsNotADeadlifter() {
        let bystander = shifted(sidePose(frame: 0), by: -200)
        #expect(PoseExtractor.lifter(among: [bystander], bar: CGPoint(x: 280, y: 410), lift: .deadlift) == nil)
    }

    @Test func deadlifterIsTheBodyTheBarCrossesNotTheOneBehind() {
        let lifter = sidePose(frame: 0)
        let behind = PoseFrame(frameIndex: 0, joints: [.nose: CGPoint(x: 270, y: 380), .leftWrist: CGPoint(x: 285, y: 412),
                                                       .leftAnkle: CGPoint(x: 275, y: 440)])
        let chosen = PoseExtractor.lifter(among: [behind, lifter], bar: CGPoint(x: 280, y: 410), lift: .deadlift)
        #expect(chosen?.joints.count == lifter.joints.count)
    }

    /// Legs hidden behind the plate come back with low confidence; they are kept, marked as guessed.
    @Test func legsAreKeptAsGuessesWhenVisionIsUnsure() {
        #expect(PoseExtractor.reading(.leftKnee, confidence: 0.5) == .seen)
        #expect(PoseExtractor.reading(.leftKnee, confidence: 0.15) == .guessed)
        #expect(PoseExtractor.reading(.leftKnee, confidence: 0.05) == nil)
        #expect(PoseExtractor.reading(.leftWrist, confidence: 0.15) == nil)
    }

    @Test func nobodyMeansNoPose() {
        #expect(PoseExtractor.lifter(among: [], bar: CGPoint(x: 1, y: 1), lift: .deadlift) == nil)
    }

    /// In 6739 the lifter lies half hidden behind the plate and only the spotter is visible to Vision.
    @Test(.enabled(if: Recordings.available)) func spotterInARealBenchIsNeverTakenForTheLifter() async throws {
        let fixture = Fixture.load("bench-6739")
        let rep = reps("bench-6739")[0]
        let frames = [rep.start, rep.turn, rep.end]
        let reader = try await VideoFrameReader(url: Recordings.bench6739)
        let bar: (Int) -> CGPoint? = { index in fixture.points[index].map { CGPoint(x: $0.x, y: $0.y) } }
        let poses = try PoseExtractor.poses(reader: reader, frames: frames, lift: .bench, nearBar: bar)
        for pose in poses {
            let barY = bar(pose.frameIndex)?.y ?? 0
            #expect([Joint.leftWrist, .rightWrist].contains { pose.joints[$0].map { abs($0.y - barY) < 60 } ?? false })
        }
    }
}
