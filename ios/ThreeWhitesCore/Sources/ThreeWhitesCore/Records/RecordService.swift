import Foundation
import ThreeWhitesDesign
import ThreeWhitesKit

/// Record plates derived from the saved history (brand spec 5.4): a plate stays when a better set comes later,
/// and disappears when the set that earned it is corrected or deleted.
@MainActor
public enum RecordService {
    public static func plates(from sets: [LiftSet]) -> [RecordPlate] {
        RecordBook.plates(from: sets.filter { $0.status == .saved }.compactMap(entry))
    }

    /// The plate `set` earns when saved now with its current weight and reps.
    public static func newPlate(saving set: LiftSet, among saved: [LiftSet]) -> RecordPlate? {
        guard let entry = entry(for: set) else { return nil }
        let others = saved.filter { $0.id != set.id && $0.status == .saved }.compactMap(Self.entry)
        return RecordBook.plates(from: others + [entry]).first { matches($0, set) }
    }

    public static func hasPlate(_ set: LiftSet, among saved: [LiftSet]) -> Bool {
        plates(from: saved).contains { matches($0, set) }
    }

    /// A set counts with a weight; in IPF mode only when no rep was red.
    private static func entry(for set: LiftSet) -> LiftEntry? {
        guard let weight = set.weightKg else { return nil }
        if set.mode == .ipf {
            guard let analysis = set.analysis, SetSummary(analysis.set, mode: .ipf).isClean else { return nil }
        }
        return LiftEntry(lift: set.lift, weightKg: weight, reps: set.reps, date: set.date)
    }

    private static func matches(_ plate: RecordPlate, _ set: LiftSet) -> Bool {
        plate.lift == set.lift && plate.reps == set.reps && plate.weightKg == set.weightKg && plate.date == set.date
    }
}
