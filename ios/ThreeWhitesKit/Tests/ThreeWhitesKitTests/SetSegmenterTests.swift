import Testing
@testable import ThreeWhitesKit

@Suite struct SetSegmenterTests {
    @Test func longRestSplitsSets() {
        let signal = twoSetsSignal(restSeconds: 30)
        let sets = SetSegmenter.sets(RepSegmenter.reps(in: signal, lift: .bench), in: signal)
        #expect(sets.map(\.count) == [3, 2])
    }

    @Test func shortRestInTheRackAlsoSplitsSets() {
        let signal = twoSetsSignal(restSeconds: 4)
        #expect(SetSegmenter.sets(RepSegmenter.reps(in: signal, lift: .bench), in: signal).count == 2)
    }

    @Test func normalRepRhythmStaysOneSet() {
        let signal = syntheticBenchSet(reps: 5, rom: 0.4, pause: 0.3)
        #expect(SetSegmenter.sets(RepSegmenter.reps(in: signal, lift: .bench), in: signal).count == 1)
    }

    @Test func noRepsMeansNoSets() {
        #expect(SetSegmenter.sets([], in: syntheticBenchSet(reps: 1, rom: 0.4, pause: 0.3)).isEmpty)
    }

    @Test func fixture6737SeparatesTheOtherLifter() {
        let signal = TrajectoryCleaner.signal(from: Fixture.load("bench-6737"))
        let sets = SetSegmenter.sets(RepSegmenter.reps(in: signal, lift: .bench), in: signal)
        #expect(sets.count == 2)
        #expect(sets.first?.count == 2)
    }
}
