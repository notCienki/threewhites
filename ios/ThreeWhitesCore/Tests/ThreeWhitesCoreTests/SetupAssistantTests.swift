import CoreGraphics
import Testing
import ThreeWhitesKit
@testable import ThreeWhitesCore

@Suite struct SetupAssistantTests {
    private let frame = CGSize(width: 540, height: 960)

    /// A standing lifter seen from the side, fully in the frame.
    private func sidePerson(dx: Double = 0, shoulderSpread: Double = 6, ankleY: Double = 900) -> PoseFrame {
        PoseFrame(frameIndex: 0, joints: [
            .nose: CGPoint(x: 290 + dx, y: 220), .leftEar: CGPoint(x: 270 + dx, y: 215),
            .leftShoulder: CGPoint(x: 265 + dx, y: 300), .rightShoulder: CGPoint(x: 265 + dx + shoulderSpread, y: 300),
            .leftHip: CGPoint(x: 260 + dx, y: 520), .rightHip: CGPoint(x: 265 + dx, y: 520),
            .leftKnee: CGPoint(x: 280 + dx, y: 700), .leftAnkle: CGPoint(x: 265 + dx, y: ankleY)
        ])
    }

    private func settled(_ assistant: inout SetupAssistant, roll: Double = 0, motion: Double = 0, pose: PoseFrame?) -> SetupHint {
        var hint = SetupHint.ready
        for _ in 0..<3 { hint = assistant.hint(rollDegrees: roll, motionMagnitude: motion, pose: pose, frameSize: frame) }
        return hint
    }

    @Test func shakingPhoneSaysHoldStill() {
        var assistant = SetupAssistant()
        #expect(settled(&assistant, motion: 0.2, pose: sidePerson()) == .holdStill)
    }

    @Test func tiltedPhoneSaysLevel() {
        var assistant = SetupAssistant()
        #expect(settled(&assistant, roll: 7, pose: sidePerson()) == .levelPhone)
    }

    @Test func cutOffLifterSaysStepBack() {
        var assistant = SetupAssistant()
        #expect(settled(&assistant, pose: sidePerson(ankleY: 955)) == .stepBack)
    }

    @Test func frontViewSaysTurnToSide() {
        var assistant = SetupAssistant()
        #expect(settled(&assistant, pose: sidePerson(shoulderSpread: 120)) == .turnToSide)
    }

    @Test func goodSetupIsReady() {
        var assistant = SetupAssistant()
        #expect(settled(&assistant, pose: sidePerson()) == .ready)
    }

    @Test func noPersonYetIsNotANag() {
        var assistant = SetupAssistant()
        #expect(settled(&assistant, pose: nil) == .ready)
    }

    @Test func hintDoesNotFlickerOnOneOddFrame() {
        var assistant = SetupAssistant()
        #expect(settled(&assistant, pose: sidePerson()) == .ready)
        #expect(assistant.hint(rollDegrees: 0, motionMagnitude: 0.3, pose: sidePerson(), frameSize: frame) == .ready)
        #expect(assistant.hint(rollDegrees: 0, motionMagnitude: 0, pose: sidePerson(), frameSize: frame) == .ready)
        #expect(settled(&assistant, motion: 0.3, pose: sidePerson()) == .holdStill)
    }

    @Test func everyHintHasText() {
        for hint in [SetupHint.holdStill, .levelPhone, .stepBack, .turnToSide, .ready] {
            #expect(!hint.text.isEmpty)
        }
    }
}
