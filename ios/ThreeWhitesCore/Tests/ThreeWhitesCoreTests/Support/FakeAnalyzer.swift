import CoreGraphics
import Foundation
import ThreeWhitesKit
@testable import ThreeWhitesCore

/// Returns programmed outcomes in order and records how it was called.
final class FakeAnalyzer: SetAnalyzing, @unchecked Sendable {
    private let lock = NSLock()
    private var outcomes: [Result<AnalysisOutcome, Error>]
    private var calls: [(options: AnalysisOptions, seed: PlateSeed?)] = []
    var tapSeed: PlateSeed?
    var progressValue: Double?
    var delay: Duration = .zero

    init(_ outcomes: [Result<AnalysisOutcome, Error>]) {
        self.outcomes = outcomes
    }

    var recordedCalls: [(options: AnalysisOptions, seed: PlateSeed?)] { lock.withLock { calls } }

    func analyze(_ url: URL, options: AnalysisOptions, seed: PlateSeed?,
                 progress: @Sendable (Double) -> Void) async throws -> AnalysisOutcome {
        let next = lock.withLock { () -> Result<AnalysisOutcome, Error> in
            calls.append((options, seed))
            return outcomes.isEmpty ? .failure(CancellationError()) : outcomes.removeFirst()
        }
        if let progressValue { progress(progressValue) }
        if delay > .zero { try await Task.sleep(for: delay) }
        return try next.get()
    }

    func seed(forTap tap: CGPoint, radiusGuess: Double, frameIndex: Int, in url: URL) async throws -> PlateSeed? {
        tapSeed
    }

    func image(at frameIndex: Int, in url: URL) async throws -> CGImage {
        tinyImage()
    }
}

struct FakeError: Error {}

func tinyImage() -> CGImage {
    let context = CGContext(data: nil, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    return context.makeImage()!
}

func done(_ sets: [SetAnalysis], notes: [AnalysisNote] = []) -> Result<AnalysisOutcome, Error> {
    .success(.done(sampleResult(sets: sets, notes: notes)))
}
