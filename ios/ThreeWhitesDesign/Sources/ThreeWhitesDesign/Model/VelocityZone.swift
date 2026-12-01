public enum VelocityZone: Sendable {
    case fast, heavy, nearFailure

    public var color: TWColorToken {
        switch self {
        case .fast: .zoneFast
        case .heavy: .zoneHeavy
        case .nearFailure: .zoneNearFailure
        }
    }
}

public struct VelocityThresholds: Equatable, Sendable {
    public var heavyBelow: Double
    public var nearFailureBelow: Double

    public init(heavyBelow: Double, nearFailureBelow: Double) {
        self.heavyBelow = heavyBelow
        self.nearFailureBelow = nearFailureBelow
    }

    public static let defaultBench = VelocityThresholds(heavyBelow: 0.30, nearFailureBelow: 0.20)
    /// Squats and deadlifts fail at a higher bar speed than the bench press (minimal velocity threshold).
    public static let defaultSquat = VelocityThresholds(heavyBelow: 0.45, nearFailureBelow: 0.33)
    public static let defaultDeadlift = VelocityThresholds(heavyBelow: 0.35, nearFailureBelow: 0.25)
}

public func zone(for metersPerSecond: Double, _ thresholds: VelocityThresholds) -> VelocityZone {
    if metersPerSecond < thresholds.nearFailureBelow { return .nearFailure }
    if metersPerSecond < thresholds.heavyBelow { return .heavy }
    return .fast
}
