import Foundation

public enum IPFCriterion: String, CaseIterable, Sendable {
    case benchMotionlessPause, benchNoSinking, benchNoDownwardPress, benchElbowsBelowShoulders, benchLockout
    case squatDepth, squatNoDownwardAscent, squatKneesLocked
    case deadliftNoDownwardBeforeLockout, deadliftKneesLocked, deadliftShouldersBack, deadliftNoThighSupport
}

public enum CriterionOutcome: Equatable, Sendable {
    case passed(note: String?)
    case failed(reason: String)
    case notAssessed(reason: String)
}

public struct CriterionResult: Equatable, Sendable {
    public let criterion: IPFCriterion
    public let outcome: CriterionOutcome

    public init(_ criterion: IPFCriterion, _ outcome: CriterionOutcome) {
        self.criterion = criterion
        self.outcome = outcome
    }
}
