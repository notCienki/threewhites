import Testing
import ThreeWhitesDesign
import ThreeWhitesKit
@testable import ThreeWhitesCore

@Suite struct SetSummaryTests {
    init() {
        useSourceCopy()
    }

    private func summary(_ verdicts: [RepVerdict?], mode: AnalysisMode = .ipf) -> SetSummary {
        SetSummary(sampleSet(velocities: Array([0.45, 0.4, 0.33].prefix(verdicts.count)), verdicts: verdicts), mode: mode)
    }

    @Test func allWhiteIsWhite() {
        let s = summary([sampleVerdict(.white), sampleVerdict(.white), sampleVerdict(.white)])
        #expect(s.lights == .verdict([.white, .white, .white]))
        #expect(s.headline == "3 z 3 zaliczone")
        #expect(s.isClean)
    }

    @Test func anyRedMakesTheSetRed() {
        let s = summary([sampleVerdict(.white), sampleVerdict(.white), sampleVerdict(.red, reason: "Pauza 0,12 s")])
        #expect(s.lights == .verdict([.red, .red, .red]))
        #expect(s.headline == "2 z 3 zaliczone")
        #expect(!s.isClean)
        #expect(s.repLines[2] == RepLine(number: 3, lights: [.red, .red, .red], message: "Pauza 0,12 s", isFailure: true, meanVelocity: 0.33))
    }

    @Test func notJudgedRepsDoNotTurnTheSetRed() {
        let s = summary([sampleVerdict(.white), sampleVerdict(.white), sampleVerdict(.none, notAssessed: "Kamera nie z boku")])
        #expect(s.lights == .verdict([.white, .white, .white]))
        #expect(s.judged == 2)
        #expect(s.passed == 2)
        #expect(s.repLines[2].lights == [.off, .off, .off])
        #expect(s.repLines[2].message == "Kamera nie z boku")
    }

    @Test func nothingJudgedIsOff() {
        let s = summary([sampleVerdict(.none), sampleVerdict(.none)])
        #expect(s.lights == .verdict([.off, .off, .off]))
        #expect(s.headline == "Bez werdyktu")
    }

    @Test func trainingModeHasNoVerdict() {
        let s = summary([nil, nil, nil], mode: .training)
        #expect(s.lights == .trainingDone)
        #expect(s.headline == nil)
        #expect(s.repLines.allSatisfy { $0.lights.isEmpty && $0.message == nil })
    }

    @Test func failureReasonWinsOverNote() {
        let verdict = RepVerdict(color: .red, criteria: [
            CriterionResult(.benchMotionlessPause, .passed(note: "Pauza na granicy")),
            CriterionResult(.benchNoDownwardPress, .failed(reason: "Gryf opadł o 2 cm w trakcie wyciskania"))
        ])
        #expect(summary([verdict]).repLines[0].message == "Gryf opadł o 2 cm w trakcie wyciskania")
    }

    @Test func borderlineNoteIsShownOnAPassedRep() {
        #expect(summary([sampleVerdict(.white, note: "Pauza na granicy")]).repLines[0].message == "Pauza na granicy")
    }

    @Test func meanVelocityAndLossComeFromTheReps() {
        let s = summary([nil, nil, nil], mode: .training)
        #expect(abs(s.meanVelocity - (0.45 + 0.4 + 0.33) / 3) < 1e-9)
        #expect(abs(s.velocityLossPercent - (0.45 - 0.33) / 0.45 * 100) < 1e-9)
    }
}
