import Testing
@testable import ThreeWhitesDesign

@Suite struct VelocityZoneTests {
    private let thresholds = VelocityThresholds.defaultBench

    @Test func classifiesByThresholds() {
        #expect(zone(for: 0.52, thresholds) == .fast)
        #expect(zone(for: 0.29, thresholds) == .heavy)
        #expect(zone(for: 0.18, thresholds) == .nearFailure)
    }

    @Test func thresholdValuesBelongToFasterZone() {
        #expect(zone(for: 0.30, thresholds) == .fast)
        #expect(zone(for: 0.20, thresholds) == .heavy)
    }

    @Test func zonesMapToDataColors() {
        #expect(VelocityZone.fast.color == .zoneFast)
        #expect(VelocityZone.heavy.color == .zoneHeavy)
        #expect(VelocityZone.nearFailure.color == .zoneNearFailure)
    }
}
