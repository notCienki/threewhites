import Foundation
import ThreeWhitesKit

public struct LiftEntry: Equatable, Sendable {
    public let lift: Lift
    public let weightKg: Double
    public let reps: Int
    public let date: Date
    public let meetName: String?

    public init(lift: Lift, weightKg: Double, reps: Int, date: Date, meetName: String? = nil) {
        self.lift = lift
        self.weightKg = weightKg
        self.reps = reps
        self.date = date
        self.meetName = meetName
    }
}

public struct RecordPlate: Identifiable, Equatable, Sendable {
    public let lift: Lift
    public let weightKg: Double
    public let reps: Int
    public let date: Date
    public let meetName: String?
    public let engravingTop: String
    public let engravingBottom: String

    public var id: String { "\(lift.rawValue)-\(reps)-\(weightKg)-\(date.timeIntervalSince1970)" }
}

public enum RecordBook {
    public static let plateReps: Set<Int> = [1, 2, 3, 5]

    public static func plates(from history: [LiftEntry], timeZone: TimeZone = .current) -> [RecordPlate] {
        var best: [Key: Double] = [:]
        var plates: [RecordPlate] = []
        for entry in history.sorted(by: { $0.date < $1.date }) where isEligible(entry) {
            let key = Key(lift: entry.lift, reps: entry.reps)
            guard entry.weightKg > best[key, default: 0] else { continue }
            best[key] = entry.weightKg
            plates.append(plate(for: entry, timeZone: timeZone))
        }
        return plates
    }

    private struct Key: Hashable {
        let lift: Lift
        let reps: Int
    }

    private static func isEligible(_ entry: LiftEntry) -> Bool {
        plateReps.contains(entry.reps) && entry.weightKg.isFinite && entry.weightKg > 0
    }

    private static func plate(for entry: LiftEntry, timeZone: TimeZone) -> RecordPlate {
        let caption = entry.meetName ?? String(localized: "Rekord", bundle: DesignStrings.bundle)
        return RecordPlate(
            lift: entry.lift,
            weightKg: entry.weightKg,
            reps: entry.reps,
            date: entry.date,
            meetName: entry.meetName,
            engravingTop: TWFormat.upper("\(entry.lift.displayName) · \(TWFormat.set(kg: entry.weightKg, reps: entry.reps))"),
            engravingBottom: TWFormat.upper("\(TWFormat.engravingDate(entry.date, timeZone: timeZone)) · \(caption)")
        )
    }
}
