import Foundation
import SwiftData
import ThreeWhitesKit

/// One analysed set: a draft until the lifter saves it with the weight.
@Model
public final class LiftSet {
    public var id: UUID
    public var date: Date
    var liftRaw: String
    var modeRaw: String
    public var weightKg: Double?
    public var detectedReps: Int
    public var reps: Int
    var statusRaw: String
    var videoKind: String
    var videoValue: String
    @Attribute(.externalStorage) var analysisData: Data
    public var setIndex: Int
    public var setCount: Int
    public var plateDiameterMeters: Double
    /// Rate of perceived exertion, 6–10 in half steps, when the lifter gave one.
    public var rpe: Double?
    public var note: String?
    /// Decoded once: lists and the result screen read the analysis many times.
    @Transient @ObservationIgnored private var decoded: StoredSetAnalysis?

    public init(date: Date, lift: Lift, mode: AnalysisMode, video: VideoReference, analysis: StoredSetAnalysis,
                setIndex: Int, setCount: Int, plateDiameterMeters: Double = 0.45) {
        id = UUID()
        self.date = date
        liftRaw = lift.rawValue
        modeRaw = mode.rawValue
        weightKg = nil
        detectedReps = analysis.set.reps.count
        reps = analysis.set.reps.count
        statusRaw = SetStatus.draft.rawValue
        videoKind = video.storage.kind
        videoValue = video.storage.value
        analysisData = (try? JSONEncoder().encode(analysis)) ?? Data()
        self.setIndex = setIndex
        self.setCount = setCount
        self.plateDiameterMeters = plateDiameterMeters
    }

    public var lift: Lift { Lift(rawValue: liftRaw) ?? .bench }
    public var mode: AnalysisMode { AnalysisMode(rawValue: modeRaw) ?? .training }

    public var status: SetStatus {
        get { SetStatus(rawValue: statusRaw) ?? .draft }
        set { statusRaw = newValue.rawValue }
    }

    public var video: VideoReference {
        get { VideoReference(kind: videoKind, value: videoValue) }
        set { (videoKind, videoValue) = newValue.storage }
    }

    /// Stores a corrected analysis (for example with a rep removed).
    public func replaceAnalysis(_ analysis: StoredSetAnalysis) {
        analysisData = (try? JSONEncoder().encode(analysis)) ?? analysisData
        decoded = analysis
    }

    /// `nil` only if the stored data is damaged; screens then show the set without its details.
    public var analysis: StoredSetAnalysis? {
        if let decoded { return decoded }
        let value = try? JSONDecoder().decode(StoredSetAnalysis.self, from: analysisData)
        decoded = value
        return value
    }
}
