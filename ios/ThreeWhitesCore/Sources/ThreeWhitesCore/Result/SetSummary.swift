import Foundation
import ThreeWhitesDesign
import ThreeWhitesKit

/// One rep as a line on the result screen.
public struct RepLine: Equatable, Sendable {
    public let number: Int
    public let lights: [LightState]
    public let message: String?
    public let isFailure: Bool
    public let meanVelocity: Double
}

/// What the result screen shows for a set: the set's lights, the headline and one line per rep.
public struct SetSummary: Equatable, Sendable {
    public let lights: LightsMode
    public let passed: Int
    public let judged: Int
    public let meanVelocity: Double
    public let velocityLossPercent: Double
    public let repLines: [RepLine]
    public let isClean: Bool
    private let mode: AnalysisMode

    public init(_ analysis: SetAnalysis, mode: AnalysisMode) {
        self.mode = mode
        let colors = analysis.reps.map { $0.verdict?.color ?? .none }
        passed = colors.filter { $0 == .white }.count
        judged = colors.filter { $0 != .none }.count
        isClean = !colors.contains(.red)
        meanVelocity = analysis.reps.isEmpty ? 0 : analysis.reps.map(\.metrics.meanVelocity).reduce(0, +) / Double(analysis.reps.count)
        velocityLossPercent = analysis.metrics.velocityLossPercent
        repLines = analysis.reps.enumerated().map { index, rep in
            Self.line(number: index + 1, rep: rep, mode: mode)
        }
        if mode == .training {
            lights = .trainingDone
        } else if !isClean {
            lights = .verdict([.red, .red, .red])
        } else if judged > 0 {
            lights = .verdict([.white, .white, .white])
        } else {
            lights = .verdict([.off, .off, .off])
        }
    }

    /// „2 z 3 zaliczone”; nil in training mode.
    public var headline: String? {
        guard mode == .ipf else { return nil }
        guard judged > 0 else { return String(localized: "Bez werdyktu", bundle: CoreStrings.bundle) }
        return String(localized: "\(passed) z \(judged) zaliczone", bundle: CoreStrings.bundle)
    }

    private static func line(number: Int, rep: RepAnalysis, mode: AnalysisMode) -> RepLine {
        guard mode == .ipf, let verdict = rep.verdict else {
            return RepLine(number: number, lights: [], message: nil, isFailure: false, meanVelocity: rep.metrics.meanVelocity)
        }
        let state: LightState = switch verdict.color {
        case .white: .white
        case .red: .red
        case .none: .off
        }
        return RepLine(number: number, lights: Array(repeating: state, count: 3), message: message(for: verdict),
                       isFailure: verdict.color == .red, meanVelocity: rep.metrics.meanVelocity)
    }

    /// The reason a rep failed, else its borderline note, else why something could not be judged.
    private static func message(for verdict: RepVerdict) -> String? {
        let outcomes = verdict.criteria.map(\.outcome)
        let failure = outcomes.lazy.compactMap { if case .failed(let reason) = $0 { reason } else { nil } }.first
        let note = outcomes.lazy.compactMap { if case .passed(let note) = $0 { note } else { nil } }.first
        let unassessed = outcomes.lazy.compactMap { if case .notAssessed(let reason) = $0 { reason } else { nil } }.first
        return failure ?? note ?? unassessed
    }
}
