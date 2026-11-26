import SwiftUI
import Testing
@testable import ThreeWhitesDesign

@MainActor
@Suite struct RenderTests {
    init() {
        useSourceCopy()
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func lightsRenderInBothThemes(scheme: ColorScheme) {
        let view = LightsView(mode: .verdict([.white, .white, .red]), playsHaptics: false)
        #expect(renderPNG(view, scheme: scheme, size: CGSize(width: 160, height: 50)) != nil)
    }

    @Test func verdictAccessibilityTextCountsLights() {
        #expect(LightsView.accessibilityText(for: .verdict([.white, .white, .red])) == "Werdykt: dwa białe, jedno czerwone")
        #expect(LightsView.accessibilityText(for: .verdict([.white, .white, .white])) == "Werdykt: trzy białe")
        #expect(LightsView.accessibilityText(for: .verdict([.red, .red, .red])) == "Werdykt: trzy czerwone")
    }

    @Test func otherModesHaveAccessibilityText() {
        #expect(LightsView.accessibilityText(for: .scanning) == "Analiza nagrania")
        #expect(LightsView.accessibilityText(for: .trainingDone) == "Analiza zakończona")
        #expect(LightsView.accessibilityText(for: .record) == "Nowy rekord")
    }

    @Test func finalStatesPerMode() {
        #expect(LightsView.finalStates(for: .verdict([.white, .white, .red])) == [.white, .white, .red])
        #expect(LightsView.finalStates(for: .idle) == [.off, .off, .off])
        #expect(LightsView.finalStates(for: .record) == [.white, .white, .white])
        #expect(LightsView.finalStates(for: .verdict([.red])) == [.red, .off, .off])
    }

    @Test func motionIsReducedBySystemSettingOrForcedPreview() {
        #expect(TWMotion.isReduced(system: false, forced: false) == false)
        #expect(TWMotion.isReduced(system: true, forced: false) == true)
        #expect(TWMotion.isReduced(system: false, forced: true) == true)
    }

    @Test func reduceMotionDisablesAnimation() {
        #expect(TWMotion.respecting(TWMotion.ignite, reduceMotion: true) == nil)
        #expect(TWMotion.respecting(TWMotion.ignite, reduceMotion: false) == TWMotion.ignite)
    }
}
