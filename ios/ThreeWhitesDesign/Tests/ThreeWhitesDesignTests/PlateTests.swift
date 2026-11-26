import SwiftUI
import ThreeWhitesKit
import Testing
import ThreeWhitesKit
@testable import ThreeWhitesDesign

@MainActor
@Suite struct PlateTests {
    init() {
        useSourceCopy()
    }

    private let longest = "MARTWY CIĄG · 322,5 KG × 5"

    @Test func longestEngravingFitsArcAtReadableSize() {
        let size = ArcText.fittingFontSize(text: longest, radius: 88, maxArc: .degrees(160), preferred: 13)
        #expect(size >= 9)
        #expect(ArcText.arcAngle(text: longest, radius: 88, fontSize: size) <= .degrees(160))
    }

    @Test func longMeetNameIsTruncatedNotShrunkBelowMinimum() {
        let text = "14.03.2027 · MISTRZOSTWA POLSKI W TRÓJBOJU SIŁOWYM KLASYCZNYM"
        let fitted = ArcText.fitted(text: text, radius: 84.7, maxArc: .degrees(160), preferred: 10.56, minimum: 8)
        #expect(fitted.fontSize >= 8)
        #expect(fitted.text.hasSuffix("…"))
        #expect(ArcText.arcAngle(text: fitted.text, radius: 84.7, fontSize: fitted.fontSize) <= .degrees(160))
    }

    @Test func fittingTextIsUnchangedWhenItFits() {
        let fitted = ArcText.fitted(text: "14.03.2027 · REKORD", radius: 84.7, maxArc: .degrees(160), preferred: 10.56, minimum: 8)
        #expect(fitted.text == "14.03.2027 · REKORD")
        #expect(fitted.fontSize == 10.56)
    }

    @Test func shortEngravingKeepsPreferredSize() {
        #expect(ArcText.fittingFontSize(text: "PRZYSIAD · 100 KG × 1", radius: 88, maxArc: .degrees(160), preferred: 13) == 13)
    }

    @Test func longerTextNeedsWiderArc() {
        #expect(ArcText.arcAngle(text: longest, radius: 88, fontSize: 12) > ArcText.arcAngle(text: "REKORD", radius: 88, fontSize: 12))
    }

    @Test func rackKeepsPlateWidthInsteadOfSqueezing() {
        #expect(RecordRackView.plateWidth(count: 30) == RecordRackView.plateWidth(count: 3))
    }

    @Test func rackPlatesShrinkWithOrderButStayVisible() {
        let heights = (0..<30).map { RecordRackView.plateHeight(index: $0, maxHeight: 100) }
        #expect(heights.first == 100)
        #expect(zip(heights, heights.dropFirst()).allSatisfy { $0 >= $1 })
        #expect(heights.allSatisfy { $0 >= 40 })
    }

    @Test func rackAlwaysShowsAllThreeLiftsInOrder() {
        let sections = RecordRackView.sections([samplePlate()])
        #expect(sections.map(\.lift) == [.squat, .bench, .deadlift])
        #expect(sections.map(\.plates.count) == [0, 1, 0])
    }

    @Test func plateAccessibilityText() {
        #expect(RecordPlateView.accessibilityText(for: samplePlate()) == "Rekord: Wyciskanie 120 kg × 1, 14.03.2027")
    }

    @Test(arguments: [ColorScheme.light, .dark])
    func plateRendersInBothThemes(scheme: ColorScheme) {
        #expect(renderPNG(RecordPlateView(plate: samplePlate()), scheme: scheme, size: CGSize(width: 240, height: 240)) != nil)
    }
}
