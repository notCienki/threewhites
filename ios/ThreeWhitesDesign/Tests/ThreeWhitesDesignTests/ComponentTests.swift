import SwiftUI
import Testing
@testable import ThreeWhitesDesign

@MainActor
@Suite struct ComponentTests {
    init() {
        useSourceCopy()
    }

    @Test func metricRowStacksFromFirstAccessibilitySize() {
        #expect(MetricRow.usesVerticalLayout(.large) == false)
        #expect(MetricRow.usesVerticalLayout(.xxxLarge) == false)
        #expect(MetricRow.usesVerticalLayout(.accessibility1) == true)
        #expect(MetricRow.usesVerticalLayout(.accessibility5) == true)
    }

    @Test func heroNumberShrinksInsteadOfWrapping() {
        let hero = TWTextStyle.metricHero.spec
        #expect(hero.lineLimit == 1)
        #expect(hero.minimumScaleFactor == 0.5)
    }

    @Test func heroUnitStacksAtAccessibilitySizes() {
        #expect(MetricHero.stacksUnit(.large) == false)
        #expect(MetricHero.stacksUnit(.accessibility1) == true)
    }

    @Test func rackPlatesAreComfortableTapTargets() {
        #expect(RecordRackView.hitTargetWidth >= 44)
    }

    @Test func chartBarHeightsAreRelativeToFastestRep() {
        #expect(RepVelocityChart.relativeHeights([0.52, 0.26]) == [1.0, 0.5])
    }

    @Test func singleRepIsOneFullBar() {
        #expect(RepVelocityChart.relativeHeights([0.35]) == [1.0])
    }

    @Test func emptyOrInvalidVelocitiesDoNotCrash() {
        #expect(RepVelocityChart.relativeHeights([]) == [])
        #expect(RepVelocityChart.relativeHeights([0, 0]) == [0, 0])
        #expect(RepVelocityChart.relativeHeights([0.4, .nan, -0.1]) == [1.0, 0, 0])
    }

    @Test func chartBarsReadZoneForVoiceOver() {
        #expect(RepVelocityChart.accessibilityText(index: 0, mps: 0.52, .defaultBench) == "Powtórzenie 1: 0,52 m/s, szybko")
        #expect(RepVelocityChart.accessibilityText(index: 3, mps: 0.29, .defaultBench) == "Powtórzenie 4: 0,29 m/s, ciężko")
        #expect(RepVelocityChart.accessibilityText(index: 4, mps: 0.18, .defaultBench) == "Powtórzenie 5: 0,18 m/s, blisko upadku")
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func componentsRender(scheme: ColorScheme) {
        let view = TWCard {
            VStack {
                TWLabel("Wyciskanie")
                RepVelocityChart(velocities: [0.52, 0.46, 0.39, 0.29, 0.18])
                MetricRow("Zakres ruchu", value: TWFormat.centimeters(0.41))
            }
        }
        #expect(renderPNG(view, scheme: scheme, size: CGSize(width: 320, height: 260)) != nil)
    }
}
