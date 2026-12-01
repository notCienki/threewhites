import CoreGraphics
import Foundation
import Vision

/// Finds the lifter's body joints in selected frames with Vision.
public enum PoseExtractor {
    static let minJointConfidence: Float = 0.3
    /// Behind the plate Vision still places the legs, with low confidence; such joints are kept as guesses.
    static let minGuessConfidence: Float = 0.1
    /// A leg near the plate is easily misplaced even at middling confidence; only a sure one may fail a lift.
    static let minSeenLegConfidence: Float = 0.5
    private static let legs: Set<Joint> = [.leftHip, .rightHip, .leftKnee, .rightKnee, .leftAnkle, .rightAnkle]

    enum JointReading { case seen, guessed }

    static func reading(_ joint: Joint, confidence: Float) -> JointReading? {
        guard legs.contains(joint) else { return confidence >= minJointConfidence ? .seen : nil }
        if confidence >= minSeenLegConfidence { return .seen }
        return confidence >= minGuessConfidence ? .guessed : nil
    }
    static let horizontalWeight = 0.1
    static let maxContactDistance = 60.0
    static let maxShoulderAboveBarOnBench = 40.0
    static let maxBarReachOfBodyHeight = 0.2

    /// Poses of the lifter in `frames`, in analysis-frame pixels; frames where nobody is found are skipped.
    public static func poses(reader: VideoFrameReader, frames: [Int], lift: Lift,
                             nearBar: (Int) -> CGPoint?) throws -> [PoseFrame] {
        var result: [PoseFrame] = []
        try reader.readOriented(frames: frames) { frame in
            let request = VNDetectHumanBodyPoseRequest()
            try VNImageRequestHandler(cvPixelBuffer: frame.buffer, orientation: frame.orientation).perform([request])
            let people = try (request.results ?? []).map {
                try pose(of: $0, frameIndex: frame.index, width: reader.info.width, height: reader.info.height)
            }
            if let lifter = lifter(among: people, bar: nearBar(frame.index), lift: lift) { result.append(lifter) }
        }
        return result
    }

    /// The person whose hands (bench) or shoulders (squat) are at the height of the bar, or whom it crosses (deadlift);
    /// nobody when the bar is unknown, since a bystander must never be judged. Seen from the side the bar is
    /// horizontal and tracked at the plate, so only the vertical distance says who holds it.
    static func lifter(among people: [PoseFrame], bar: CGPoint?, lift: Lift) -> PoseFrame? {
        guard let bar else { return nil }
        if lift == .deadlift { return deadlifter(among: people, bar: bar) }
        let contact: [Joint] = lift == .squat ? [.leftShoulder, .rightShoulder] : [.leftWrist, .rightWrist]
        return people
            .filter { distance($0, to: bar, using: contact) <= maxContactDistance }
            .filter { lift != .bench || !isStandingOver(bar, $0) }
            .min { distance($0, to: bar, using: contact) < distance($1, to: bar, using: contact) }
    }

    /// From the side the plate hides the hands, so the deadlifter is the person the bar crosses: below the head,
    /// no further than a fraction of their height in front of the body or below the ankles Vision finds (on the floor
    /// the plate centre is lower than them). The tallest one is nearest the camera.
    private static func deadlifter(among people: [PoseFrame], bar: CGPoint) -> PoseFrame? {
        people
            .compactMap { person -> (PoseFrame, CGRect)? in
                let points = Array(person.joints.values)
                guard let minX = points.map(\.x).min(), let maxX = points.map(\.x).max(),
                      let minY = points.map(\.y).min(), let maxY = points.map(\.y).max() else { return nil }
                return (person, CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY))
            }
            .filter { _, body in
                let reach = maxBarReachOfBodyHeight * body.height
                return (body.minY...body.maxY + reach).contains(bar.y) && (body.minX - reach...body.maxX + reach).contains(bar.x)
            }
            .max { $0.1.height < $1.1.height }?.0
    }

    /// A bench presser lies under the bar; someone whose shoulders are well above it is standing next to it.
    private static func isStandingOver(_ bar: CGPoint, _ pose: PoseFrame) -> Bool {
        [Joint.leftShoulder, .rightShoulder].compactMap { pose.joints[$0] }.contains { $0.y < bar.y - maxShoulderAboveBarOnBench }
    }

    private static func distance(_ pose: PoseFrame, to bar: CGPoint, using contact: [Joint]) -> Double {
        contact.compactMap { pose.joints[$0] }.map { abs($0.y - bar.y) + horizontalWeight * abs($0.x - bar.x) }.min() ?? .infinity
    }

    private static let names: [(VNHumanBodyPoseObservation.JointName, Joint)] = [
        (.nose, .nose), (.leftEar, .leftEar), (.rightEar, .rightEar),
        (.leftShoulder, .leftShoulder), (.rightShoulder, .rightShoulder),
        (.leftElbow, .leftElbow), (.rightElbow, .rightElbow), (.leftWrist, .leftWrist), (.rightWrist, .rightWrist),
        (.leftHip, .leftHip), (.rightHip, .rightHip), (.leftKnee, .leftKnee), (.rightKnee, .rightKnee),
        (.leftAnkle, .leftAnkle), (.rightAnkle, .rightAnkle)
    ]

    private static func pose(of observation: VNHumanBodyPoseObservation, frameIndex: Int, width: Int, height: Int) throws -> PoseFrame {
        let points = try observation.recognizedPoints(.all)
        var joints: [Joint: CGPoint] = [:]
        var guessed: Set<Joint> = []
        for (name, joint) in names {
            guard let point = points[name], let reading = reading(joint, confidence: point.confidence) else { continue }
            joints[joint] = CGPoint(x: point.location.x * Double(width), y: (1 - point.location.y) * Double(height))
            if reading == .guessed { guessed.insert(joint) }
        }
        return PoseFrame(frameIndex: frameIndex, joints: joints, guessed: guessed)
    }
}
