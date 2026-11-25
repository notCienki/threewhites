import Testing
@testable import ThreeWhitesKit

@Suite struct TrajectoryCleanerTests {
    @Test func smoothingPreservesSecondOrderPolynomial() {
        let x = (0..<50).map { Double($0 * $0) }
        let smoothed = SavitzkyGolay.smooth(x, window: 7, order: 2)
        #expect(zip(x, smoothed).allSatisfy { abs($0 - $1) < 1e-6 })
    }

    @Test func derivativeOfLineIsItsSlope() {
        let x = (0..<30).map { 3.0 * Double($0) }
        let derivative = SavitzkyGolay.derivative(x, window: 5, order: 2, dt: 0.5)
        #expect(derivative.allSatisfy { abs($0 - 6) < 1e-9 })
    }

    @Test func constantSpeedGivesConstantVelocity() {
        let signal = TrajectoryCleaner.signal(from: linearTrajectory(speed: 0.5))
        let rising = signal.velocity.suffix(90).compactMap { $0 }
        #expect(rising.count == 90)
        #expect(rising.allSatisfy { abs($0 - 0.5) < 0.01 })
    }

    @Test func heightIsMeasuredUpFromStart() {
        let signal = TrajectoryCleaner.signal(from: linearTrajectory(speed: 0.5, seconds: 3))
        let last = signal.height.last.flatMap { $0 } ?? 0
        let first = signal.height.first.flatMap { $0 } ?? 1
        #expect(abs(last - 1.0) < 0.02)
        #expect(abs(first) < 0.001)
    }

    @Test func shortTrackerGlitchIsRemovedAndFilled() {
        let signal = TrajectoryCleaner.signal(from: glitchTrajectory())
        #expect(signal.height.allSatisfy { $0 != nil })
        #expect(signal.velocity.compactMap { $0 }.allSatisfy { abs($0) < 0.05 })
    }

    @Test func gapUpToFourTenthsIsFilled() {
        #expect(TrajectoryCleaner.signal(from: gapTrajectory(seconds: 0.3)).height.allSatisfy { $0 != nil })
    }

    @Test func longerGapStaysEmpty() {
        #expect(TrajectoryCleaner.signal(from: gapTrajectory(seconds: 0.6)).height.contains { $0 == nil })
    }

    @Test func impossibleSpeedIsDiscarded() {
        let signal = TrajectoryCleaner.signal(from: linearTrajectory(speed: 3))
        #expect(signal.velocity.suffix(60).allSatisfy { $0 == nil })
    }

    @Test func scaleComesFromPlateDiameter() {
        #expect(abs(TrajectoryCleaner.signal(from: Fixture.load("bench-6739")).metersPerPixel - 0.0028125) < 1e-9)
    }
}
