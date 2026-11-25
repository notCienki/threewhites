import Foundation
import ThreeWhitesKit
import ThreeWhitesDesign
import ThreeWhitesKit

public enum Samples {
    public static let date = Date(timeIntervalSince1970: 1_805_544_000)
    public static let velocities = [0.52, 0.46, 0.39, 0.29, 0.18]
    public static let plate = RecordBook.plates(from: [LiftEntry(lift: .bench, weightKg: 120, reps: 1, date: date)])[0]
    public static let setRecord = RecordBook.plates(from: [LiftEntry(lift: .bench, weightKg: 100, reps: 5, date: date)])[0]
    public static let rack = RecordBook.plates(from:
        progression(.squat, from: 180, step: 5, count: 6)
            + progression(.bench, from: 110, step: 2.5, count: 4)
            + [LiftEntry(lift: .bench, weightKg: 100, reps: 5, date: date)]
            + progression(.deadlift, from: 220, step: 5, count: 8)
    )

    private static func progression(_ lift: Lift, from start: Double, step: Double, count: Int) -> [LiftEntry] {
        (0..<count).map { month in
            let weight = start + Double(month) * step
            let day = date.addingTimeInterval(Double(month) * 30 * 86_400)
            return LiftEntry(lift: lift, weightKg: weight, reps: 1, date: day)
        }
    }
}
