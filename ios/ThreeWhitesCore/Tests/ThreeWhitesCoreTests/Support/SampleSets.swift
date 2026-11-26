import Foundation
import SwiftData
import ThreeWhitesKit
@testable import ThreeWhitesCore

let day: TimeInterval = 86_400
let monday = Date(timeIntervalSince1970: 1_795_000_000)

@MainActor
@discardableResult
func insertSet(_ context: ModelContext, lift: Lift = .bench, mode: AnalysisMode = .training, at date: Date = monday,
               weight: Double? = nil, reps: Int? = nil, verdicts: [RepVerdict?]? = nil,
               velocities: [Double] = [0.45, 0.4, 0.33], sticking: Double? = nil, drift: Double = 0.05, spread: Double = 0,
               video: VideoReference = .gallery(assetID: UUID().uuidString)) -> LiftSet {
    let analysis = sampleStored(sampleSet(velocities: velocities, verdicts: verdicts, sticking: sticking, drift: drift, spread: spread))
    let set = LiftSet(date: date, lift: lift, mode: mode, video: video, analysis: analysis, setIndex: 0, setCount: 1)
    context.insert(set)
    if let weight {
        set.weightKg = weight
        set.reps = reps ?? set.reps
        set.status = .saved
    }
    return set
}

var utc: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}
