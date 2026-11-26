import Foundation
import ThreeWhitesKit

public struct BestSet {
    public let reps: Int
    public let weightKg: Double
    public let liftSet: LiftSet
}

public struct ProgressPoint: Equatable, Sendable {
    public let day: Date
    public let value: Double
}

public struct LoadVelocityPoint: Equatable, Sendable {
    public let weightKg: Double
    public let velocity: Double

    public init(weightKg: Double, velocity: Double) {
        self.weightKg = weightKg
        self.velocity = velocity
    }
}

/// Statistics for the profile, from saved sets with a weight. Unlike record plates they count every saved set.
@MainActor
public enum ProgressStats {
    static let repRange = 1...10
    static let minTrendPoints = 4

    /// Epley: weight × (1 + reps / 30); a single is its own weight.
    public static func estimatedOneRepMax(weightKg: Double, reps: Int) -> Double? {
        guard repRange.contains(reps) else { return nil }
        return reps == 1 ? weightKg : weightKg * (1 + Double(reps) / 30)
    }

    public static func bestByReps(_ sets: [LiftSet], lift: Lift) -> [BestSet] {
        var best: [Int: BestSet] = [:]
        for set in counted(sets, lift: lift) where repRange.contains(set.reps) {
            guard let weight = set.weightKg, weight > best[set.reps]?.weightKg ?? 0 else { continue }
            best[set.reps] = BestSet(reps: set.reps, weightKg: weight, liftSet: set)
        }
        return best.keys.sorted().compactMap { best[$0] }
    }

    /// The best estimated one-rep max of each training day, oldest first.
    public static func oneRepMaxHistory(_ sets: [LiftSet], lift: Lift, calendar: Calendar = .current) -> [ProgressPoint] {
        var byDay: [Date: Double] = [:]
        for set in counted(sets, lift: lift) {
            guard let weight = set.weightKg, let value = estimatedOneRepMax(weightKg: weight, reps: set.reps) else { continue }
            let day = calendar.startOfDay(for: set.date)
            byDay[day] = max(byDay[day] ?? 0, value)
        }
        return byDay.keys.sorted().map { ProgressPoint(day: $0, value: byDay[$0] ?? 0) }
    }

    /// One point per set: its weight and the first rep's mean velocity.
    public static func loadVelocity(_ sets: [LiftSet], lift: Lift) -> [LoadVelocityPoint] {
        counted(sets, lift: lift).compactMap { set in
            guard let weight = set.weightKg, let first = set.analysis?.set.reps.first else { return nil }
            return LoadVelocityPoint(weightKg: weight, velocity: first.metrics.meanVelocity)
        }
    }

    /// Least-squares line through the points; nil with too few points or a single weight.
    public static func trend(_ points: [LoadVelocityPoint]) -> (slope: Double, intercept: Double)? {
        guard points.count >= minTrendPoints else { return nil }
        let n = Double(points.count)
        let meanX = points.map(\.weightKg).reduce(0, +) / n
        let meanY = points.map(\.velocity).reduce(0, +) / n
        let sxx = points.map { ($0.weightKg - meanX) * ($0.weightKg - meanX) }.reduce(0, +)
        guard sxx > 0 else { return nil }
        let sxy = points.map { ($0.weightKg - meanX) * ($0.velocity - meanY) }.reduce(0, +)
        let slope = sxy / sxx
        return (slope, meanY - slope * meanX)
    }

    private static func counted(_ sets: [LiftSet], lift: Lift) -> [LiftSet] {
        sets.filter { $0.lift == lift && $0.status == .saved && ($0.weightKg ?? 0) > 0 }
    }
}
