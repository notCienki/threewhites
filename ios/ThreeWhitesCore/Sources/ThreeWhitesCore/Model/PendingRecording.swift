import Foundation
import SwiftData
import ThreeWhitesKit

/// A recording waiting to be analysed; it survives the app being closed mid-analysis.
@Model
public final class PendingRecording {
    public var id: UUID
    public var createdAt: Date
    var liftRaw: String
    var modeRaw: String
    var videoKind: String
    var videoValue: String
    public var plateDiameterMeters: Double

    public init(createdAt: Date, lift: Lift, mode: AnalysisMode, video: VideoReference, plateDiameterMeters: Double) {
        id = UUID()
        self.createdAt = createdAt
        liftRaw = lift.rawValue
        modeRaw = mode.rawValue
        videoKind = video.storage.kind
        videoValue = video.storage.value
        self.plateDiameterMeters = plateDiameterMeters
    }

    public var lift: Lift { Lift(rawValue: liftRaw) ?? .bench }
    public var mode: AnalysisMode { AnalysisMode(rawValue: modeRaw) ?? .training }

    public var video: VideoReference {
        get { VideoReference(kind: videoKind, value: videoValue) }
        set { (videoKind, videoValue) = newValue.storage }
    }
}
