import CoreGraphics

public enum Joint: Sendable {
    case nose, leftEar, rightEar
    case leftShoulder, rightShoulder, leftElbow, rightElbow, leftWrist, rightWrist
    case leftHip, rightHip, leftKnee, rightKnee, leftAnkle, rightAnkle
}

/// Body joints in analysis-frame pixels (y grows downwards); only joints detected with enough confidence.
public struct PoseFrame: Sendable {
    public let frameIndex: Int
    public let joints: [Joint: CGPoint]
    /// Joints Vision reported with low confidence, typically legs behind the plate: fine to draw, not to fail a lift on.
    public let guessed: Set<Joint>

    public init(frameIndex: Int, joints: [Joint: CGPoint], guessed: Set<Joint> = []) {
        self.frameIndex = frameIndex
        self.joints = joints
        self.guessed = guessed
    }
}

/// A body part on the side facing the camera; seen from the side the far limb is hidden or guessed.
public enum BodyPart: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable {
    case head, shoulder, elbow, wrist, hip, knee, ankle

    var joints: (left: Joint, right: Joint) {
        switch self {
        case .head: (.leftEar, .rightEar)
        case .shoulder: (.leftShoulder, .rightShoulder)
        case .elbow: (.leftElbow, .rightElbow)
        case .wrist: (.leftWrist, .rightWrist)
        case .hip: (.leftHip, .rightHip)
        case .knee: (.leftKnee, .rightKnee)
        case .ankle: (.leftAnkle, .rightAnkle)
        }
    }
}

extension PoseFrame {
    /// The side facing the camera: the one with more detected joints.
    var nearLeft: Bool {
        let parts = BodyPart.allCases.filter { $0 != .head }
        return parts.filter { joints[$0.joints.left] != nil }.count >= parts.filter { joints[$0.joints.right] != nil }.count
    }

    func point(_ part: BodyPart) -> CGPoint? {
        joint(for: part).flatMap { joints[$0] }
    }

    func isGuessed(_ part: BodyPart) -> Bool {
        joint(for: part).map { guessed.contains($0) } ?? false
    }

    /// The joint that stands for `part`: the near side's, else the far side's.
    private func joint(for part: BodyPart) -> Joint? {
        let preferred = nearLeft ? part.joints.left : part.joints.right
        let other = nearLeft ? part.joints.right : part.joints.left
        return [preferred, other, part == .head ? .nose : nil].compactMap { $0 }.first { joints[$0] != nil }
    }
}
