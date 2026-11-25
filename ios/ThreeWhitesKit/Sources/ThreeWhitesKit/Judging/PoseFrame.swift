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

    public init(frameIndex: Int, joints: [Joint: CGPoint]) {
        self.frameIndex = frameIndex
        self.joints = joints
    }
}
