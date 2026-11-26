import CoreGraphics
import Foundation
import ThreeWhitesKit

/// One set of an analysed recording, with what the screens need from the whole analysis.
public struct StoredSetAnalysis: Codable, Equatable, Sendable {
    public let set: SetAnalysis
    public let fps: Double
    public let frameSize: CGSize
    public let notes: [AnalysisNote]
    public let trackingConfidence: Double
    public let scaleAdjusted: Bool

    public init(set: SetAnalysis, fps: Double, frameSize: CGSize, notes: [AnalysisNote],
                trackingConfidence: Double, scaleAdjusted: Bool) {
        self.set = set
        self.fps = fps
        self.frameSize = frameSize
        self.notes = notes
        self.trackingConfidence = trackingConfidence
        self.scaleAdjusted = scaleAdjusted
    }

    public static func sets(from result: AnalysisResult) -> [StoredSetAnalysis] {
        result.sets.map {
            StoredSetAnalysis(set: $0, fps: result.fps, frameSize: result.frameSize, notes: result.notes,
                              trackingConfidence: result.trackingConfidence, scaleAdjusted: result.scaleAdjusted)
        }
    }
}
