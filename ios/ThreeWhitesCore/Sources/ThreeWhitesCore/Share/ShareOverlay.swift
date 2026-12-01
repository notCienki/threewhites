import Foundation
import ThreeWhitesDesign
import ThreeWhitesKit

/// What is drawn over a shared video as it plays.
public enum ShareContent: Sendable {
    case path, body
}

/// What a shared video shows: the set with a second either side, the bar path (or the body with its angles)
/// drawn as it happens, and a band with the lift, weight, speed and lights.
@MainActor
public struct ShareOverlay: Equatable {
    static let margin = 1.0

    public let clip: ClosedRange<Double>
    public let title: String
    public let detail: String
    public let lights: LightsMode
    /// Path samples with times counted from the start of the clip.
    public let path: [BarPathSample]
    /// The lifter's body with times counted from the start of the clip; empty when the video shows the bar path.
    public let body: [BodyFrame]
    public let lift: Lift
    public let frameSize: CGSize

    /// Whether any rep of the set has its body, so a video with angles can be made.
    public static func canShowBody(_ set: LiftSet) -> Bool {
        set.analysis?.set.reps.contains { $0.body?.isEmpty == false } ?? false
    }

    public init?(set: LiftSet, videoDuration: Double, showing content: ShareContent = .path) {
        guard let analysis = set.analysis else { return nil }
        let range = analysis.set.timeRange
        let start = max(0, range.lowerBound - Self.margin)
        let end = min(videoDuration, range.upperBound + Self.margin)
        guard end > start else { return nil }
        let clip = start...end
        self.clip = clip
        path = content == .path
            ? analysis.set.barPath.filter { clip.contains($0.time) }.map { BarPathSample(time: $0.time - start, x: $0.x, y: $0.y) }
            : []
        body = content == .body
            ? analysis.set.reps.flatMap { $0.body ?? [] }.filter { clip.contains($0.time) }
                .map { BodyFrame(time: $0.time - start, parts: $0.parts) }
            : []
        lift = set.lift
        frameSize = analysis.frameSize
        let summary = SetSummary(analysis.set, mode: set.mode)
        lights = summary.lights
        let lift = set.lift.displayName, reps = set.reps
        title = set.weightKg.map { "\(lift) · \(TWFormat.set(kg: $0, reps: reps))" } ?? lift
        var parts = [TWFormat.velocity(summary.meanVelocity)]
        if let rpe = set.rpe {
            parts.append("RPE \(rpe.formatted(.number.precision(.fractionLength(0...1))))")
        }
        detail = parts.joined(separator: " · ")
    }
}

extension BodyAngle {
    /// The joint's name on a shared video.
    var shareTitle: String {
        switch self {
        case .knee: String(localized: "Kolano", bundle: CoreStrings.bundle)
        case .hip: String(localized: "Biodro", bundle: CoreStrings.bundle)
        case .torso: String(localized: "Tułów", bundle: CoreStrings.bundle)
        case .elbow: String(localized: "Łokieć", bundle: CoreStrings.bundle)
        }
    }

    var token: TWColorToken {
        switch self {
        case .knee, .elbow: .bodyKnee
        case .hip: .bodyHip
        case .torso: .bodyTorso
        }
    }

    /// The joint the angle is drawn at.
    var vertex: BodyPart {
        switch self {
        case .knee: .knee
        case .hip, .torso: .hip
        case .elbow: .elbow
        }
    }
}
