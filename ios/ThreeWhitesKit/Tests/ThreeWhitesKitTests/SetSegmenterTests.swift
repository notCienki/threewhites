import Testing
@testable import ThreeWhitesKit

@Suite struct SetSegmenterTests {
    @Test func longRestSplitsSets() {
        let signal = twoSetsSignal(restSeconds: 30)
        let sets = SetSegmenter.sets(RepSegmenter.reps(in: signal, lift: .bench), in: signal, lift: .bench)
        #expect(sets.map(\.count) == [3, 2])
    }

    @Test func shortRestInTheRackAlsoSplitsSets() {
        let signal = twoSetsSignal(restSeconds: 4)
        #expect(SetSegmenter.sets(RepSegmenter.reps(in: signal, lift: .bench), in: signal, lift: .bench).count == 2)
    }

    @Test func normalRepRhythmStaysOneSet() {
        let signal = syntheticBenchSet(reps: 5, rom: 0.4, pause: 0.3)
        #expect(SetSegmenter.sets(RepSegmenter.reps(in: signal, lift: .bench), in: signal, lift: .bench).count == 1)
    }

    @Test func noRepsMeansNoSets() {
        #expect(SetSegmenter.sets([], in: syntheticBenchSet(reps: 1, rom: 0.4, pause: 0.3), lift: .bench).isEmpty)
    }

    @Test func fixture6737SeparatesTheOtherLifter() {
        let signal = TrajectoryCleaner.signal(from: Fixture.load("bench-6737"))
        let sets = SetSegmenter.sets(RepSegmenter.reps(in: signal, lift: .bench), in: signal, lift: .bench)
        #expect(sets.count == 2)
        #expect(sets.first?.count == 2)
    }

    private func setSizes(_ lift: Lift, build: (inout HeightProfile) -> Void) -> [Int] {
        var profile = HeightProfile()
        build(&profile)
        let signal = profile.signal
        return SetSegmenter.sets(RepSegmenter.reps(in: signal, lift: lift), in: signal, lift: lift).map(\.count)
    }

    @Test func deadliftResetsOnTheFloorStayOneSet() {
        #expect(setSizes(.deadlift) { p in
            p.hold(1.5)
            for _ in 0..<3 { p.move(to: 0.55, in: 1.0); p.hold(0.6); p.move(to: 0, in: 0.8); p.hold(4) }
        } == [3])
    }

    @Test func benchFilmedFromLockoutWithBreathsStaysOneSet() {
        #expect(setSizes(.bench) { p in
            p.hold(1.5)
            for _ in 0..<3 { p.move(to: -0.41, in: 0.9); p.hold(0.5); p.move(to: 0, in: 1.0); p.hold(4) }
        } == [3])
    }

    @Test func squatAfterWalkoutWithBreathsStaysOneSet() {
        #expect(setSizes(.squat) { p in
            p.hold(1.5)
            for _ in 0..<3 { p.move(to: -0.6, in: 1.2); p.move(to: 0, in: 1.2); p.hold(4) }
        } == [3])
    }
}
