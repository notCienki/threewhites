import Testing
@testable import ThreeWhitesKit

@Suite struct RepSegmenterTests {
    @Test func threeBenchRepsFromSyntheticSet() {
        #expect(RepSegmenter.reps(in: syntheticBenchSet(reps: 3, rom: 0.41, pause: 0.6), lift: .bench).count == 3)
    }

    @Test func benchPauseIsMeasuredAtTheBottom() {
        let rep = RepSegmenter.reps(in: syntheticBenchSet(reps: 1, rom: 0.41, pause: 0.6), lift: .bench)[0]
        let pause = Double(rep.pauseEnd - rep.pauseStart + 1) / 60
        #expect(pause >= 0.6 && pause < 0.8)
    }

    @Test func squatUsesTheSameDescendFirstPattern() {
        #expect(RepSegmenter.reps(in: syntheticBenchSet(reps: 2, rom: 0.6, pause: 0.1), lift: .squat).count == 2)
    }

    @Test func deadliftRepsStartFromTheFloor() {
        let signal = syntheticDeadliftSet(reps: 2, rom: 0.55)
        let found = RepSegmenter.reps(in: signal, lift: .deadlift)
        #expect(found.count == 2)
        #expect(found.allSatisfy { (signal.height[$0.turn] ?? 0) > 0.5 })
        #expect(found.allSatisfy { $0.start < $0.turn && $0.turn <= $0.end })
    }

    /// Between deadlift reps the bar rests on the floor; the rep is the pull, not the rest before it.
    @Test func deadliftRepStartsAtLiftOff() {
        let signal = syntheticDeadliftsFromRest(reps: 3, rom: 0.6, pull: 1.0)
        let metrics = RepSegmenter.reps(in: signal, lift: .deadlift).map { RepMetrics.measure($0, in: signal, lift: .deadlift) }
        #expect(metrics.count == 3)
        #expect(metrics.allSatisfy { $0.concentricSeconds < 1.2 })
        #expect(metrics.allSatisfy { abs($0.meanVelocity - 0.6) < 0.12 })
    }

    /// Every deadlift goes from the floor to lockout; a short pick-up after the set is not a rep.
    @Test func shortPickUpIsNotADeadliftRep() {
        let signal = syntheticDeadliftsFromRest(reps: 2, rom: 0.6, pull: 1.0, bump: 0.17)
        #expect(RepSegmenter.reps(in: signal, lift: .deadlift).count == 2)
    }

    @Test func grindingRepEndsAtTheTopNotAtTheSlowdown() {
        let signal = syntheticBenchSet(reps: 1, rom: 0.41, pause: 0.1, stallAtFraction: 0.33)
        let rep = RepSegmenter.reps(in: signal, lift: .bench)[0]
        #expect((signal.height[rep.end] ?? 0) > (signal.height[rep.turn] ?? 0) + 0.39)
    }

    @Test func benchWithHooksAboveLockoutStillCounts() {
        var p = HeightProfile()
        p.hold(1)
        p.move(to: -0.05, in: 0.5)
        p.hold(0.5)
        p.move(to: -0.46, in: 0.9)
        p.hold(0.5)
        p.move(to: -0.05, in: 1.0)
        p.hold(0.6)
        p.move(to: 0, in: 0.5)
        p.hold(1)
        #expect(RepSegmenter.reps(in: p.signal, lift: .bench).count == 1)
    }

    @Test func rerackBetweenSetsIsNotARep() {
        #expect(RepSegmenter.reps(in: twoSetsSignal(restSeconds: 2), lift: .bench).count == 5)
    }

    @Test func smallMovementsAreNotReps() {
        #expect(RepSegmenter.reps(in: syntheticBenchSet(reps: 2, rom: 0.1, pause: 0.3), lift: .bench).isEmpty)
    }

    @Test func fixture6739IsOneRep() {
        #expect(reps("bench-6739").count == 1)
    }

    @Test func fixture6765IsASetOfAtLeastEight() {
        #expect(reps("bench-6765").count >= 8)
    }

    @Test func peaksRespectProminence() {
        let x: [Double] = [0, 1, 0.9, 1.05, 0, 0.3, 0.1]
        #expect(RepSegmenter.peaks(x, minProminence: 0.5, minDistance: 1) == [3])
    }

    @Test func repEndsWhenTheBarStopsAtLockoutNotAtALaterDrift() {
        let signal = benchRepWithDriftAfterLockout()
        let rep = RepSegmenter.reps(in: signal, lift: .bench)[0]
        let lockoutFrame = Int((1 + 0.5 + 1 + 0.8 + 0.5 + 1.0) * 60)
        #expect(abs(rep.end - lockoutFrame) < Int(0.2 * 60))
    }
}
