import CoreGraphics
@testable import ThreeWhitesKit

/// Side-view skeleton facing right; y grows downwards (image coordinates).
func sidePose(frame: Int, hipY: Double = 400, kneeY: Double = 450, kneeAngle: Double = 178,
              elbowY: Double = 300, shoulderY: Double = 300, elbowAngle: Double = 175,
              shoulderX: Double = 240) -> PoseFrame {
    let hip = CGPoint(x: 250, y: hipY)
    let knee = CGPoint(x: 300, y: kneeY)
    let shinDirection = atan2(knee.y - hip.y, knee.x - hip.x) + (180 - kneeAngle) * .pi / 180
    let ankle = CGPoint(x: knee.x + 90 * cos(shinDirection), y: knee.y + 90 * sin(shinDirection))
    let shoulder = CGPoint(x: shoulderX, y: shoulderY)
    let elbow = CGPoint(x: shoulderX + 60, y: elbowY)
    let forearmDirection = atan2(elbow.y - shoulder.y, elbow.x - shoulder.x) + (180 - elbowAngle) * .pi / 180
    let wrist = CGPoint(x: elbow.x + 55 * cos(forearmDirection), y: elbow.y + 55 * sin(forearmDirection))
    return PoseFrame(frameIndex: frame, joints: [
        .nose: CGPoint(x: shoulderX + 25, y: shoulderY - 70), .leftEar: CGPoint(x: shoulderX, y: shoulderY - 75),
        .leftShoulder: shoulder, .rightShoulder: CGPoint(x: shoulder.x + 6, y: shoulder.y),
        .leftElbow: elbow, .leftWrist: wrist,
        .leftHip: hip, .rightHip: CGPoint(x: hip.x + 5, y: hip.y),
        .leftKnee: knee, .leftAnkle: ankle
    ])
}

/// Same skeleton seen from the front: shoulders far apart horizontally.
func frontPose(frame: Int) -> PoseFrame {
    var joints = sidePose(frame: frame).joints
    joints[.leftShoulder] = CGPoint(x: 200, y: 300)
    joints[.rightShoulder] = CGPoint(x: 320, y: 300)
    return PoseFrame(frameIndex: frame, joints: joints)
}

func squatSignalAndRep() -> (BarSignal, RepPhases) {
    let s = squatRep(doubleBounce: false)
    return (s, RepSegmenter.reps(in: s, lift: .squat)[0])
}

func poseOutcome(_ criterion: IPFCriterion, lift: Lift, signal: BarSignal, rep: RepPhases, poses: [PoseFrame],
                 bar: @escaping (Int) -> CGPoint? = { _ in CGPoint(x: 260, y: 300) }) -> CriterionOutcome? {
    PoseCriteria.evaluate(lift: lift, rep: rep, signal: signal, poses: poses, bar: bar)
        .first { $0.criterion == criterion }?.outcome
}

extension PoseFrame {
    func guessing(_ joints: Set<Joint>) -> PoseFrame {
        PoseFrame(frameIndex: frameIndex, joints: self.joints, guessed: joints)
    }
}
