import Foundation

public enum VerdictColor: String, Codable, Sendable {
    case white, red, none
}

public struct RepVerdict: Equatable, Codable, Sendable {
    public let color: VerdictColor
    public let criteria: [CriterionResult]

    public init(color: VerdictColor, criteria: [CriterionResult]) {
        self.color = color
        self.criteria = criteria
    }

    public var failures: [CriterionResult] {
        criteria.filter { if case .failed = $0.outcome { true } else { false } }
    }

    public var notAssessed: [CriterionResult] {
        criteria.filter { if case .notAssessed = $0.outcome { true } else { false } }
    }
}

public enum IPFJudge {
    static let minTrackingConfidence = 0.5

    /// Red on any failed criterion; white when everything that could be judged passed; no verdict otherwise.
    public static func verdict(_ criteria: [CriterionResult], trackingConfidence: Double) -> RepVerdict {
        let color: VerdictColor
        if trackingConfidence < minTrackingConfidence {
            color = .none
        } else if criteria.contains(where: { if case .failed = $0.outcome { true } else { false } }) {
            color = .red
        } else if criteria.contains(where: { if case .passed = $0.outcome { true } else { false } }) {
            color = .white
        } else {
            color = .none
        }
        return RepVerdict(color: color, criteria: criteria)
    }
}
