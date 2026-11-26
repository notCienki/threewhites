import Foundation
import ThreeWhitesDesign
import ThreeWhitesKit

/// Calm, factual notes on how a set compares with the lifter's own history. Only clear differences are mentioned,
/// and only once there are enough earlier sets of the same lift to know what is usual.
@MainActor
public enum TechniqueInsights {
    static let minHistory = 3
    static let stickingDifference = 0.03
    static let driftDifference = 0.03
    static let velocityDifference = 0.05
    static let similarWeightKg = 2.5
    static let minSimilarSets = 2
    static let scatteredPath = 0.02

    public static func sentences(for set: LiftSet, history: [LiftSet]) -> [String] {
        guard let analysis = set.analysis?.set else { return [] }
        var sentences: [String] = []
        let earlier = history.filter {
            $0.id != set.id && $0.lift == set.lift && $0.status == .saved && $0.date < set.date && $0.analysis != nil
        }
        if earlier.count >= minHistory {
            sentences += [sticking(analysis, earlier), drift(analysis, earlier), velocity(set, analysis, earlier)].compactMap { $0 }
        }
        if analysis.reps.count > 1, analysis.metrics.pathSpreadMeters >= scatteredPath {
            sentences.append(String(localized: "Tor gryfu rozjeżdżał się między powtórzeniami (rozrzut \(TWFormat.centimeters(analysis.metrics.pathSpreadMeters))).",
                                    bundle: .module))
        }
        return sentences
    }

    private static func sticking(_ analysis: SetAnalysis, _ earlier: [LiftSet]) -> String? {
        let past = earlier.compactMap { $0.analysis.flatMap { stickingHeight($0.set) } }
        guard let now = stickingHeight(analysis), past.count >= minHistory else { return nil }
        let usual = median(past)
        guard abs(now - usual) >= stickingDifference else { return nil }
        let (current, typical) = (TWFormat.centimeters(now), TWFormat.centimeters(usual))
        return now > usual
            ? String(localized: "Zacięcie wyżej niż zwykle: \(current) nad dołem (zwykle \(typical)).", bundle: .module)
            : String(localized: "Zacięcie niżej niż zwykle: \(current) nad dołem (zwykle \(typical)).", bundle: .module)
    }

    private static func drift(_ analysis: SetAnalysis, _ earlier: [LiftSet]) -> String? {
        let usual = median(earlier.compactMap { $0.analysis.map { maxDrift($0.set) } })
        let now = maxDrift(analysis)
        guard abs(now - usual) >= driftDifference else { return nil }
        let (current, typical) = (TWFormat.centimeters(now), TWFormat.centimeters(usual))
        return now > usual
            ? String(localized: "Gryf jechał w poziomie więcej niż zwykle: \(current) (zwykle \(typical)).", bundle: .module)
            : String(localized: "Gryf jechał w poziomie mniej niż zwykle: \(current) (zwykle \(typical)).", bundle: .module)
    }

    private static func velocity(_ set: LiftSet, _ analysis: SetAnalysis, _ earlier: [LiftSet]) -> String? {
        guard let weight = set.weightKg, let now = analysis.reps.first?.metrics.meanVelocity else { return nil }
        let similar = earlier.filter { abs(($0.weightKg ?? -1000) - weight) <= similarWeightKg }
            .compactMap { $0.analysis?.set.reps.first?.metrics.meanVelocity }
        guard similar.count >= minSimilarSets else { return nil }
        let usual = median(similar)
        guard abs(now - usual) >= velocityDifference else { return nil }
        let (current, typical) = (TWFormat.velocity(now), TWFormat.velocity(usual))
        return now > usual
            ? String(localized: "Szybciej niż zwykle przy tym ciężarze: \(current) (zwykle \(typical)).", bundle: .module)
            : String(localized: "Wolniej niż zwykle przy tym ciężarze: \(current) (zwykle \(typical)).", bundle: .module)
    }

    private static func stickingHeight(_ analysis: SetAnalysis) -> Double? {
        let heights = analysis.reps.compactMap { $0.metrics.stickingPoint?.heightAboveTurnMeters }
        return heights.isEmpty ? nil : median(heights)
    }

    private static func maxDrift(_ analysis: SetAnalysis) -> Double {
        analysis.reps.map(\.metrics.horizontalDriftMeters).max() ?? 0
    }

    private static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        return sorted.isEmpty ? 0 : sorted[sorted.count / 2]
    }
}
