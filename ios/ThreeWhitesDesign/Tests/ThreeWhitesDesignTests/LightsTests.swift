import Testing
@testable import ThreeWhitesDesign

@Suite struct LightsTests {
    @Test func verdictLightsUpLeftToRight() {
        #expect(LightsTimeline.verdict([.white, .white, .red], reduceMotion: false) == [
            LightStep(delay: 0, index: 0, state: .white),
            LightStep(delay: 0.35, index: 1, state: .white),
            LightStep(delay: 0.70, index: 2, state: .red)
        ])
    }

    @Test func verdictPlaysOncePerMode() {
        #expect(LightsPlayback.shouldPlay(.verdict([.white]), lastPlayed: nil))
        #expect(!LightsPlayback.shouldPlay(.verdict([.white]), lastPlayed: .verdict([.white])))
        #expect(LightsPlayback.shouldPlay(.verdict([.red]), lastPlayed: .verdict([.white])))
    }

    @Test func verdictWithReduceMotionIsInstant() {
        let steps = LightsTimeline.verdict([.white, .red, .white], reduceMotion: true)
        #expect(steps.count == 3)
        #expect(steps.allSatisfy { $0.delay == 0 })
    }
}

@Suite struct HapticTests {
    @Test func verdictHapticsFollowTheLights() {
        #expect(HapticPattern.verdict().map(\.time) == [0, 0.35, 0.70])
    }

    @Test func verdictHapticsKeepRhythmPerLight() {
        let events = HapticPattern.verdict(states: [.white, .red, .white])
        #expect(events.map(\.time) == [0, 0.35, 0.70])
        #expect(events[1].intensity == HapticPattern.fail[0].intensity)
        #expect(events[1].sharpness == HapticPattern.fail[0].sharpness)
        #expect(events[0] == HapticPattern.verdict(lightCount: 1)[0])
    }

    @Test func otherPatternsAreDefined() {
        #expect(HapticPattern.trainingDone.count == 1)
        #expect(!HapticPattern.fail.isEmpty)
        #expect(!HapticPattern.record.isEmpty)
    }

    @Test func eventValuesStayInCoreHapticsRange() {
        let all = HapticPattern.verdict() + HapticPattern.fail + HapticPattern.record + HapticPattern.trainingDone
        #expect(all.allSatisfy { (0...1).contains($0.intensity) && (0...1).contains($0.sharpness) && $0.time >= 0 })
    }
}
