import Foundation
import ThreeWhitesKit
import Testing
import ThreeWhitesKit
@testable import ThreeWhitesDesign

@Suite struct RecordBookTests {
    init() {
        useSourceCopy()
    }

    private let warsaw = TimeZone(identifier: "Europe/Warsaw")!

    private func entry(_ lift: Lift, _ kg: Double, _ reps: Int, _ day: String, meet: String? = nil) -> LiftEntry {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = warsaw
        formatter.formatOptions = [.withFullDate]
        let date = formatter.date(from: day)!.addingTimeInterval(12 * 3600)
        return LiftEntry(lift: lift, weightKg: kg, reps: reps, date: date, meetName: meet)
    }

    private func plates(_ history: [LiftEntry]) -> [RecordPlate] {
        RecordBook.plates(from: history, timeZone: warsaw)
    }

    @Test func earnedPlatesAreNeverRemoved() {
        let result = plates([entry(.bench, 120, 1, "2027-03-14"), entry(.bench, 120, 5, "2027-06-02")])
        #expect(result.map { "\($0.weightKg)x\($0.reps)" } == ["120.0x1", "120.0x5"])
    }

    @Test func equalWeightIsNotARecord() {
        #expect(plates([entry(.bench, 120, 1, "2027-03-14"), entry(.bench, 120, 1, "2027-04-01")]).count == 1)
    }

    @Test func heavierWeightEarnsAnotherPlate() {
        #expect(plates([entry(.bench, 120, 1, "2027-03-14"), entry(.bench, 122.5, 1, "2027-04-01")]).count == 2)
    }

    @Test func onlyOneTwoThreeAndFiveRepsEarnPlates() {
        #expect(plates([entry(.squat, 150, 4, "2027-01-01"), entry(.squat, 140, 8, "2027-01-02")]).isEmpty)
        #expect(plates([1, 2, 3, 5].map { entry(.squat, 100, $0, "2027-01-01") }).count == 4)
    }

    @Test func recordsAreTrackedPerLift() {
        #expect(plates([entry(.squat, 200, 1, "2027-01-01"), entry(.bench, 120, 1, "2027-01-02")]).count == 2)
    }

    @Test func unsortedHistoryIsProcessedChronologically() {
        let result = plates([entry(.bench, 125, 1, "2027-05-01"), entry(.bench, 120, 1, "2027-03-14")])
        #expect(result.map(\.weightKg) == [120, 125])
    }

    @Test func engravingShowsLiftWeightRepsAndDate() {
        let plate = plates([entry(.deadlift, 322.5, 5, "2027-03-14")])[0]
        #expect(plate.engravingTop == "MARTWY CIĄG · 322,5 KG × 5")
        #expect(plate.engravingBottom == "14.03.2027 · REKORD")
    }

    @Test func meetNameReplacesRecordWord() {
        let plate = plates([entry(.bench, 130, 1, "2027-10-10", meet: "Mistrzostwa Śląska")])[0]
        #expect(plate.engravingBottom == "10.10.2027 · MISTRZOSTWA ŚLĄSKA")
    }

    @Test func plateIdentityIsStableAcrossRecomputation() {
        let history = [entry(.bench, 120, 1, "2027-03-14")]
        #expect(plates(history)[0].id == plates(history)[0].id)
    }

    @Test func invalidEntriesAreIgnored() {
        #expect(plates([entry(.bench, 0, 1, "2027-03-14"), entry(.bench, -5, 1, "2027-03-15"), entry(.bench, .nan, 1, "2027-03-16")]).isEmpty)
    }
}
