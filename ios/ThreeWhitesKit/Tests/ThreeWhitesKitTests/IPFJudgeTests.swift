import Testing
@testable import ThreeWhitesKit

@Suite struct IPFJudgeTests {
    private let pass = CriterionResult(.benchMotionlessPause, .passed(note: nil))
    private let fail = CriterionResult(.benchNoDownwardPress, .failed(reason: "Gryf opadł o 2 cm w trakcie wyciskania"))
    private let unknown = CriterionResult(.benchElbowsBelowShoulders, .notAssessed(reason: "Kamera nie z boku"))

    @Test func anyFailureIsRed() {
        let verdict = IPFJudge.verdict([pass, fail, unknown], trackingConfidence: 0.9)
        #expect(verdict.color == .red)
        #expect(verdict.failures == [fail])
    }

    @Test func allAssessedPassedIsWhiteAndListsUnassessed() {
        let verdict = IPFJudge.verdict([pass, unknown], trackingConfidence: 0.9)
        #expect(verdict.color == .white)
        #expect(verdict.notAssessed == [unknown])
    }

    @Test func lowConfidenceGivesNoVerdict() {
        #expect(IPFJudge.verdict([pass], trackingConfidence: 0.3).color == .none)
    }

    @Test func nothingAssessedGivesNoVerdict() {
        #expect(IPFJudge.verdict([unknown], trackingConfidence: 0.9).color == .none)
    }
}
