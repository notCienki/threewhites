import Testing
@testable import ThreeWhitesKit

@Suite struct BarPathCriteriaTests {
    init() {
        useSourceCopy()
    }

    @Test func shortPauseFails() {
        guard case .failed(let reason) = outcome(.benchMotionlessPause, in: criteria(benchRep(pause: 0.1), lift: .bench)) else {
            Issue.record("0.1 s pause must fail"); return
        }
        #expect(reason.hasPrefix("Pauza za krótka: 0,"))
    }

    @Test func borderlinePauseIsWhiteWithNote() {
        #expect(outcome(.benchMotionlessPause, in: criteria(benchRep(pause: 0.3), lift: .bench)) == .passed(note: "Pauza na granicy"))
    }

    @Test func clearPausePasses() {
        #expect(outcome(.benchMotionlessPause, in: criteria(benchRep(pause: 0.7), lift: .bench)) == .passed(note: nil))
    }

    @Test func downwardMovementWhilePressingFails() {
        #expect(outcome(.benchNoDownwardPress, in: criteria(benchRep(pause: 0.7, dipCm: 2), lift: .bench))
                == .failed(reason: "Gryf opadł o 2 cm w trakcie wyciskania"))
    }

    @Test func steadyPressPasses() {
        #expect(outcome(.benchNoDownwardPress, in: criteria(benchRep(pause: 0.7), lift: .bench)) == .passed(note: nil))
    }

    @Test func sinkingAfterStopFails() {
        #expect(isFailed(outcome(.benchNoSinking, in: criteria(benchRep(pause: 0.7, sinkCm: 3), lift: .bench))))
        #expect(outcome(.benchNoSinking, in: criteria(benchRep(pause: 0.7), lift: .bench)) == .passed(note: nil))
    }

    @Test func stickingPointIsNotDownwardMovement() {
        #expect(outcome(.benchNoDownwardPress, in: fixtureCriteria("bench-6742")) == .passed(note: nil))
    }

    @Test func missedAttemptFailsOnDownwardMovement() {
        #expect(isFailed(outcome(.benchNoDownwardPress, in: fixtureCriteria("bench-6771"))))
    }

    @Test func squatDoubleBounceFails() {
        #expect(isFailed(outcome(.squatNoDownwardAscent, in: criteria(squatRep(doubleBounce: true), lift: .squat))))
        #expect(outcome(.squatNoDownwardAscent, in: criteria(squatRep(doubleBounce: false), lift: .squat)) == .passed(note: nil))
    }

    @Test func deadliftSettlingAtTheTopIsAllowed() {
        #expect(outcome(.deadliftNoDownwardBeforeLockout, in: criteria(deadliftRep(downCm: 1.5, atTop: true), lift: .deadlift))
                == .passed(note: nil))
    }

    @Test func deadliftHitchFails() {
        #expect(isFailed(outcome(.deadliftNoDownwardBeforeLockout, in: criteria(deadliftRep(downCm: 3, atTop: false), lift: .deadlift))))
    }

    @Test func eachLiftGetsItsOwnCriteria() {
        #expect(Set(criteria(benchRep(pause: 0.7), lift: .bench).map(\.criterion)) == [.benchMotionlessPause, .benchNoSinking, .benchNoDownwardPress])
        #expect(criteria(squatRep(doubleBounce: false), lift: .squat).map(\.criterion) == [.squatNoDownwardAscent])
    }

    @Test func settlingAfterLockoutIsNotADownwardPress() {
        #expect(!isFailed(outcome(.benchNoDownwardPress, in: criteria(benchRepWithDriftAfterLockout(), lift: .bench))))
    }

    @Test func slowDriftWellAboveLockoutIsNotADownwardPress() {
        let signal = benchRepWithDriftAfterLockout(driftTo: 0.185, in: 1.5)
        #expect(!isFailed(outcome(.benchNoDownwardPress, in: criteria(signal, lift: .bench))))
    }

    @Test func fixture6878HasNoFalseDownwardPress() {
        let set = firstSet("bench-6878")
        let failed = set.reps.filter { isFailed(outcome(.benchNoDownwardPress, in: BarPathCriteria.evaluate($0, in: set.signal, lift: .bench))) }
        #expect(failed.isEmpty)
    }
}
