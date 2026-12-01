import CoreGraphics
import Testing
@testable import ThreeWhitesKit

@Suite struct PoseCriteriaTests {
    init() {
        useSourceCopy()
    }

    @Test func sideViewIsRecognised() {
        #expect(PoseCriteria.isSideView(sidePose(frame: 0)))
        #expect(!PoseCriteria.isSideView(frontPose(frame: 0)))
    }

    @Test func squatBelowParallelPasses() {
        let (s, rep) = squatSignalAndRep()
        let poses = [sidePose(frame: rep.turn, hipY: 470, kneeY: 450)]
        #expect(poseOutcome(.squatDepth, lift: .squat, signal: s, rep: rep, poses: poses) == .passed(note: nil))
    }

    @Test func squatJustBelowParallelIsBorderline() {
        let (s, rep) = squatSignalAndRep()
        let poses = [sidePose(frame: rep.turn, hipY: 452, kneeY: 450)]
        #expect(poseOutcome(.squatDepth, lift: .squat, signal: s, rep: rep, poses: poses) == .passed(note: "Głębokość na granicy"))
    }

    @Test func squatAboveParallelFails() {
        let (s, rep) = squatSignalAndRep()
        let poses = [sidePose(frame: rep.turn, hipY: 420, kneeY: 450)]
        guard case .failed(let reason) = poseOutcome(.squatDepth, lift: .squat, signal: s, rep: rep, poses: poses) else {
            Issue.record("shallow squat must fail"); return
        }
        #expect(reason.hasPrefix("Za płytko o "))
    }

    @Test func frontViewIsNotAssessed() {
        let (s, rep) = squatSignalAndRep()
        #expect(poseOutcome(.squatDepth, lift: .squat, signal: s, rep: rep, poses: [frontPose(frame: rep.turn)])
                == .notAssessed(reason: "Kamera nie z boku"))
    }

    @Test func missingPoseIsNotAssessed() {
        let (s, rep) = squatSignalAndRep()
        #expect(poseOutcome(.squatDepth, lift: .squat, signal: s, rep: rep, poses: []) == .notAssessed(reason: "Nie widać sylwetki"))
    }

    @Test func kneesMustLockAtStartAndFinish() {
        let (s, rep) = squatSignalAndRep()
        let locked = [sidePose(frame: rep.start), sidePose(frame: rep.turn, hipY: 470), sidePose(frame: rep.end)]
        #expect(poseOutcome(.squatKneesLocked, lift: .squat, signal: s, rep: rep, poses: locked) == .passed(note: nil))
        let bent = [sidePose(frame: rep.start), sidePose(frame: rep.turn, hipY: 470), sidePose(frame: rep.end, kneeAngle: 150)]
        #expect(isFailed(poseOutcome(.squatKneesLocked, lift: .squat, signal: s, rep: rep, poses: bent)))
    }

    /// Two-dimensional pose places the hip a few degrees off, so a knee just short of straight is not a fault.
    @Test func kneesNearlyStraightAreBorderline() {
        let (s, rep) = squatSignalAndRep()
        let poses = [sidePose(frame: rep.start), sidePose(frame: rep.turn, hipY: 470), sidePose(frame: rep.end, kneeAngle: 160)]
        #expect(poseOutcome(.squatKneesLocked, lift: .squat, signal: s, rep: rep, poses: poses) == .passed(note: "Wyprost kolan na granicy"))
    }

    /// At a deadlift lockout the bar sits at the hips, so seen from the side the plate covers them.
    @Test func hipHiddenByThePlateIsNamed() {
        let s = deadliftRep(downCm: 0, atTop: true)
        let rep = RepSegmenter.reps(in: s, lift: .deadlift)[0]
        var joints = sidePose(frame: PoseCriteria.lockoutFrame(rep, in: s)).joints
        joints[.leftHip] = nil
        joints[.rightHip] = nil
        let poses = [PoseFrame(frameIndex: PoseCriteria.lockoutFrame(rep, in: s), joints: joints)]
        #expect(poseOutcome(.deadliftKneesLocked, lift: .deadlift, signal: s, rep: rep, poses: poses,
                            bar: { _ in CGPoint(x: 260, y: 400) }) == .notAssessed(reason: "Biodro zasłonięte przez talerz"))
    }

    /// Vision loses a joint in one frame and finds it in the next; a neighbouring frame still judges the rep.
    @Test func aJointMissingInOneFrameIsTakenFromTheNext() {
        let (s, rep) = squatSignalAndRep()
        var joints = sidePose(frame: rep.turn, hipY: 470).joints
        joints[.leftKnee] = nil
        let poses = [PoseFrame(frameIndex: rep.turn, joints: joints), sidePose(frame: rep.turn + 2, hipY: 470)]
        #expect(poseOutcome(.squatDepth, lift: .squat, signal: s, rep: rep, poses: poses) == .passed(note: nil))
    }

    /// One noisy frame at the top must not decide the lockout.
    @Test func kneeLockoutTakesTheMedianAroundTheTop() {
        let (s, rep) = squatSignalAndRep()
        let top = PoseCriteria.lockoutFrame(rep, in: s)
        let poses = [sidePose(frame: rep.start), sidePose(frame: top - 2, kneeAngle: 178),
                     sidePose(frame: top, kneeAngle: 140), sidePose(frame: top + 2, kneeAngle: 177)]
        #expect(poseOutcome(.squatKneesLocked, lift: .squat, signal: s, rep: rep, poses: poses) == .passed(note: nil))
    }

    /// Behind the plate Vision only guesses the legs: a guess may show a lockout but never fail one.
    @Test func guessedLegsCannotFailTheLockout() {
        let (s, rep) = squatSignalAndRep()
        let top = PoseCriteria.lockoutFrame(rep, in: s)
        let guessed: Set<Joint> = [.leftHip, .leftKnee, .leftAnkle]
        let bent = [sidePose(frame: rep.start), sidePose(frame: top, kneeAngle: 140).guessing(guessed)]
        #expect(poseOutcome(.squatKneesLocked, lift: .squat, signal: s, rep: rep, poses: bent)
                == .notAssessed(reason: "Nogi zasłonięte przez talerz"))
        let straight = [sidePose(frame: rep.start), sidePose(frame: top, kneeAngle: 178).guessing(guessed)]
        #expect(poseOutcome(.squatKneesLocked, lift: .squat, signal: s, rep: rep, poses: straight) == .passed(note: nil))
    }

    @Test func guessedLegsCannotFailTheDepth() {
        let (s, rep) = squatSignalAndRep()
        let poses = [sidePose(frame: rep.turn, hipY: 420, kneeY: 450).guessing([.leftHip])]
        #expect(poseOutcome(.squatDepth, lift: .squat, signal: s, rep: rep, poses: poses)
                == .notAssessed(reason: "Nogi zasłonięte przez talerz"))
    }

    @Test func seenLegsStillFailTheLockout() {
        let (s, rep) = squatSignalAndRep()
        let top = PoseCriteria.lockoutFrame(rep, in: s)
        let poses = [sidePose(frame: rep.start), sidePose(frame: top, kneeAngle: 140)]
        #expect(isFailed(poseOutcome(.squatKneesLocked, lift: .squat, signal: s, rep: rep, poses: poses)))
    }

    @Test func benchElbowsMustReachShoulderLevel() {
        let s = benchRep(pause: 0.7)
        let rep = RepSegmenter.reps(in: s, lift: .bench)[0]
        let deep = [sidePose(frame: rep.turn, elbowY: 310, shoulderY: 300)]
        #expect(poseOutcome(.benchElbowsBelowShoulders, lift: .bench, signal: s, rep: rep, poses: deep) == .passed(note: nil))
        let shallow = [sidePose(frame: rep.turn, elbowY: 280, shoulderY: 300)]
        #expect(isFailed(poseOutcome(.benchElbowsBelowShoulders, lift: .bench, signal: s, rep: rep, poses: shallow)))
    }

    @Test func benchLockoutNeedsStraightElbows() {
        let s = benchRep(pause: 0.7)
        let rep = RepSegmenter.reps(in: s, lift: .bench)[0]
        #expect(poseOutcome(.benchLockout, lift: .bench, signal: s, rep: rep, poses: [sidePose(frame: rep.end)]) == .passed(note: nil))
        #expect(isFailed(poseOutcome(.benchLockout, lift: .bench, signal: s, rep: rep, poses: [sidePose(frame: rep.end, elbowAngle: 140)])))
    }

    @Test func deadliftShouldersBehindTheBar() {
        let s = deadliftRep(downCm: 0, atTop: true)
        let rep = RepSegmenter.reps(in: s, lift: .deadlift)[0]
        let behind = [sidePose(frame: rep.end, shoulderX: 240)]
        #expect(poseOutcome(.deadliftShouldersBack, lift: .deadlift, signal: s, rep: rep, poses: behind) == .passed(note: nil))
        let ahead = [sidePose(frame: rep.end, shoulderX: 290)]
        #expect(isFailed(poseOutcome(.deadliftShouldersBack, lift: .deadlift, signal: s, rep: rep, poses: ahead)))
    }

    private func stalledDeadlift() -> (BarSignal, RepPhases) {
        var p = HeightProfile()
        p.hold(1.5)
        p.move(to: 0.3, in: 0.6)
        p.hold(0.4)
        p.move(to: 0.55, in: 0.6)
        p.hold(1)
        p.move(to: 0, in: 0.8)
        p.hold(1)
        let s = p.signal
        return (s, RepSegmenter.reps(in: s, lift: .deadlift)[0])
    }

    @Test func deadliftHitchedOnTheThighsFails() {
        let (s, rep) = stalledDeadlift()
        let rebend = Int(2.3 * 60)...Int(2.5 * 60)
        let poses = (rep.start...rep.end).map { sidePose(frame: $0, kneeAngle: rebend.contains($0) ? 150 : 175) }
        #expect(isFailed(poseOutcome(.deadliftNoThighSupport, lift: .deadlift, signal: s, rep: rep, poses: poses,
                                     bar: { _ in CGPoint(x: 260, y: 425) })))
    }

    @Test func slowDeadliftGrindIsNotThighSupport() {
        let (s, rep) = stalledDeadlift()
        let poses = (rep.start...rep.end).map { sidePose(frame: $0, kneeAngle: 175) }
        #expect(poseOutcome(.deadliftNoThighSupport, lift: .deadlift, signal: s, rep: rep, poses: poses,
                            bar: { _ in CGPoint(x: 260, y: 425) }) == .passed(note: nil))
    }

    @Test func benchLockoutIsJudgedWhereTheBarTopsOut() {
        var p = HeightProfile()
        p.hold(1)
        p.move(to: 0.15, in: 0.5)
        p.hold(1)
        p.glide(to: -0.26, in: 0.8)
        p.hold(0.5)
        p.move(to: 0.15, in: 1.0)
        p.glide(to: 0.165, in: 0.4)
        p.hold(1)
        p.move(to: 0, in: 0.5)
        p.hold(1)
        let s = p.signal
        let rep = RepSegmenter.reps(in: s, lift: .bench)[0]
        let poses = [sidePose(frame: rep.end, elbowAngle: 155)] + (rep.end + 12...rep.end + 40).map { sidePose(frame: $0) }
        #expect(poseOutcome(.benchLockout, lift: .bench, signal: s, rep: rep, poses: poses) == .passed(note: nil))
    }
}
