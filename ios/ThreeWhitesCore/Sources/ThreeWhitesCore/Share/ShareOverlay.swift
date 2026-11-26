import Foundation
import ThreeWhitesDesign
import ThreeWhitesKit

/// What a shared video shows: the set with a second either side, the bar path drawn as it happens,
/// and a band with the lift, weight, speed and lights.
@MainActor
public struct ShareOverlay: Equatable {
    static let margin = 1.0

    public let clip: ClosedRange<Double>
    public let title: String
    public let detail: String
    public let lights: LightsMode
    /// Path samples with times counted from the start of the clip.
    public let path: [BarPathSample]

    public init?(set: LiftSet, videoDuration: Double) {
        guard let analysis = set.analysis else { return nil }
        let range = analysis.set.timeRange
        let start = max(0, range.lowerBound - Self.margin)
        let end = min(videoDuration, range.upperBound + Self.margin)
        guard end > start else { return nil }
        let clip = start...end
        self.clip = clip
        path = analysis.set.barPath
            .filter { clip.contains($0.time) }
            .map { BarPathSample(time: $0.time - start, x: $0.x, y: $0.y) }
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
