import Testing
@testable import ThreeWhitesKit

@Suite struct FixtureTests {
    init() {
        useSourceCopy()
    }

    @Test func fixtureLoadsWithFrameRateAndScale() {
        let trajectory = Fixture.load("bench-6739")
        #expect(trajectory.fps == 60)
        #expect(trajectory.frameWidth == 540)
        #expect(trajectory.plateRadiusPx == 80)
        #expect(trajectory.points.count == 2606)
    }

    @Test func lostFramesAreNil() {
        #expect(Fixture.load("bench-6739").points.contains { $0 == nil })
    }

    @Test func liftNamesLiveInKit() {
        #expect(Lift.squat.displayName == "Przysiad")
        #expect(Lift.bench.displayName == "Wyciskanie")
        #expect(Lift.deadlift.displayName == "Martwy ciąg")
    }
}
