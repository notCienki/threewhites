import CoreGraphics
import Foundation
import ThreeWhitesKit

/// The analysis engine as the app uses it; a protocol so the session can be tested without video.
public protocol SetAnalyzing: Sendable {
    func analyze(_ url: URL, options: AnalysisOptions, seed: PlateSeed?,
                 progress: @Sendable (Double) -> Void) async throws -> AnalysisOutcome
    func seed(forTap tap: CGPoint, radiusGuess: Double, frameIndex: Int, in url: URL) async throws -> PlateSeed?
    func image(at frameIndex: Int, in url: URL) async throws -> CGImage
}

extension LiftAnalyzer: SetAnalyzing {}
