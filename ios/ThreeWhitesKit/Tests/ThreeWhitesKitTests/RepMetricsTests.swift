import Testing
@testable import ThreeWhitesKit

@Suite struct RepMetricsTests {
    @Test func fixture6739MatchesPrototype() {
        let m = measureFirst("bench-6739")
        #expect(abs(m.rangeMeters - 0.41) <= 0.01)
        #expect(abs(m.meanVelocity - 0.35) <= 0.02)
        #expect(m.pauseSeconds < 0.2)
    }

    @Test func fixture6742HasStickingPointLowInTheRange() {
        let m = measureFirst("bench-6742")
        #expect(abs(m.meanVelocity - 0.21) <= 0.02)
        #expect(abs((m.stickingPoint?.heightAboveTurnMeters ?? 0) - 0.14) <= 0.02)
    }

    /// The body is shown at the moment of the sticking point, so it has to say when that was.
    @Test func stickingPointKnowsItsFrame() {
        let signal = TrajectoryCleaner.signal(from: Fixture.load("bench-6742"))
        let rep = reps("bench-6742")[0]
        let frame = RepMetrics.measure(rep, in: signal, lift: .bench).stickingPoint?.frameIndex
        #expect(frame.map { (rep.pauseEnd...rep.end).contains($0) } == true)
    }

    /// Ten reps confirmed by the owner; every concentric phase lasts about a second.
    @Test func fixture6765VelocityDropsAcrossTheSet() {
        let set = measureSet("bench-6765")
        #expect(set.reps.count == 10)
        #expect(set.reps[0].meanVelocity > 0.45)
        #expect(set.reps.allSatisfy { $0.concentricSeconds < 1.5 })
        #expect(set.velocityLossPercent > 30 && set.velocityLossPercent < 55)
    }

    @Test func singleRepHasNoVelocityLoss() {
        #expect(measureSet("bench-6739").velocityLossPercent == 0)
    }

    @Test func normalDecelerationIsNotAStickingPoint() {
        let signal = syntheticBenchSet(reps: 1, rom: 0.4, pause: 0.6)
        let rep = RepSegmenter.reps(in: signal, lift: .bench)[0]
        #expect(RepMetrics.measure(rep, in: signal, lift: .bench).stickingPoint == nil)
    }

    @Test func deadliftRangeAndVelocity() {
        let signal = syntheticDeadliftSet(reps: 1, rom: 0.55)
        let rep = RepSegmenter.reps(in: signal, lift: .deadlift)[0]
        let m = RepMetrics.measure(rep, in: signal, lift: .deadlift)
        #expect(abs(m.rangeMeters - 0.55) < 0.02)
        #expect(m.meanVelocity > 0.4 && m.meanVelocity < 0.7)
        #expect(m.pauseSeconds == 0)
    }

    @Test func smallerPlateIsRecalibrated() {
        let c = ScaleCalibrator.calibrated(metersPerPixel: 0.0028, measuredRange: 0.33, typicalRange: 0.41)
        #expect(c.adjusted)
        #expect(abs(c.metersPerPixel - 0.0028 * 0.41 / 0.33) < 1e-12)
    }

    @Test func normalRangeKeepsScale() {
        let c = ScaleCalibrator.calibrated(metersPerPixel: 0.0028, measuredRange: 0.40, typicalRange: 0.41)
        #expect(!c.adjusted)
        #expect(c.metersPerPixel == 0.0028)
    }

    @Test func unknownTypicalRangeKeepsScale() {
        #expect(!ScaleCalibrator.calibrated(metersPerPixel: 0.0028, measuredRange: 0.2, typicalRange: nil).adjusted)
    }

    /// A bench rep whose bar moves `meters` sideways during the press and stays there.
    private func benchWithDrift(_ meters: Double) -> (BarSignal, RepPhases) {
        var p = HeightProfile()
        p.hold(1)
        p.move(to: 0.15, in: 0.5)
        p.hold(1)
        p.glide(to: -0.26, in: 0.8)
        p.hold(0.5)
        let pressStart = p.heights.count
        p.move(to: 0.15, in: 1.0)
        let pressEnd = p.heights.count
        p.hold(1)
        p.move(to: 0, in: 0.5)
        p.hold(1)
        let xs = p.heights.indices.map { index in
            100 + meters / syntheticMetersPerPixel * min(1, max(0, Double(index - pressStart) / Double(pressEnd - pressStart)))
        }
        let signal = TrajectoryCleaner.signal(from: trajectory(fps: 60, ys: p.heights.map { 500 - $0 / syntheticMetersPerPixel }, xs: xs))
        return (signal, RepSegmenter.reps(in: signal, lift: .bench)[0])
    }

    @Test func horizontalDriftIsMeasured() {
        let (signal, rep) = benchWithDrift(0.05)
        let drift = RepMetrics.measure(rep, in: signal, lift: .bench).horizontalDriftMeters
        #expect(abs(drift - 0.05) < 0.005)
    }

    @Test func straightBarPathHasNoDrift() {
        let (signal, rep) = benchWithDrift(0)
        #expect(RepMetrics.measure(rep, in: signal, lift: .bench).horizontalDriftMeters < 0.005)
    }

    /// Bench reps whose bar moves sideways in proportion to how high it is in the press, by `drifts` metres at the top.
    private func benchSet(drifts: [Double]) -> (BarSignal, [RepPhases]) {
        var p = HeightProfile()
        p.hold(1)
        p.move(to: 0.15, in: 0.5)
        p.hold(1)
        var pressRanges: [(Range<Int>, Double)] = []
        for drift in drifts {
            p.glide(to: -0.26, in: 0.8)
            p.hold(0.5)
            let start = p.heights.count
            p.move(to: 0.15, in: 1.0)
            pressRanges.append((start..<p.heights.count, drift))
            p.hold(0.8)
        }
        p.move(to: 0, in: 0.5)
        p.hold(1)
        let xs = p.heights.indices.map { index -> Double in
            guard let (_, drift) = pressRanges.first(where: { $0.0.contains(index) || $0.0.upperBound == index }) else { return 100 }
            let fraction = (p.heights[index] + 0.26) / 0.41
            return 100 + drift / syntheticMetersPerPixel * min(1, max(0, fraction))
        }
        let signal = TrajectoryCleaner.signal(from: trajectory(fps: 60, ys: p.heights.map { 500 - $0 / syntheticMetersPerPixel }, xs: xs))
        return (signal, RepSegmenter.reps(in: signal, lift: .bench))
    }

    @Test func identicalRepsHaveNoSpread() {
        let (signal, reps) = benchSet(drifts: [0.03, 0.03])
        #expect(reps.count == 2)
        #expect(RepMetrics.pathSpread(reps, in: signal, lift: .bench) < 0.003)
    }

    @Test func repsThatDriftDifferentlySpread() {
        let (signal, reps) = benchSet(drifts: [0, 0.06])
        #expect(abs(RepMetrics.pathSpread(reps, in: signal, lift: .bench) - 0.0165) < 0.004)
    }

    @Test func singleRepHasNoSpread() {
        let (signal, reps) = benchSet(drifts: [0.05])
        #expect(RepMetrics.pathSpread(reps, in: signal, lift: .bench) == 0)
    }
}
