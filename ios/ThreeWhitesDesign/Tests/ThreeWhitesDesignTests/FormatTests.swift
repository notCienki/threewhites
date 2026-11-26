import Foundation
import SwiftUI
import Testing
@testable import ThreeWhitesDesign

@Suite struct FormatTests {
    private let polish = Locale(identifier: "pl_PL")

    private let warsaw = TimeZone(identifier: "Europe/Warsaw")!

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = warsaw
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @Test func velocityUsesPolishDecimalCommaAndTwoDigits() {
        #expect(TWFormat.velocity(0.35, locale: polish) == "0,35 m/s")
        #expect(TWFormat.velocity(0.05, locale: polish) == "0,05 m/s")
        #expect(TWFormat.velocity(1.2, locale: polish) == "1,20 m/s")
    }

    @Test func weightDropsTrailingZeros() {
        #expect(TWFormat.weight(120, locale: polish) == "120 kg")
        #expect(TWFormat.weight(322.5, locale: polish) == "322,5 kg")
        #expect(TWFormat.weight(102.25, locale: polish) == "102,25 kg")
    }

    @Test func setCombinesWeightAndReps() {
        #expect(TWFormat.set(kg: 120, reps: 1, locale: polish) == "120 kg × 1")
    }

    @Test func secondsAndCentimeters() {
        #expect(TWFormat.seconds(0.08, locale: polish) == "0,08 s")
        #expect(TWFormat.centimeters(0.41, locale: polish) == "41 cm")
    }

    @Test func engravingDateIsDayMonthYear() {
        #expect(TWFormat.engravingDate(date(2027, 3, 14), timeZone: warsaw) == "14.03.2027")
    }

    @Test func uppercaseKeepsPolishLetters() {
        #expect(TWFormat.upper("Martwy ciąg") == "MARTWY CIĄG")
        #expect(TWFormat.upper("Mistrzostwa Śląska") == "MISTRZOSTWA ŚLĄSKA")
    }


    @Test func textStylesMatchSpec() {
        let hero = TWTextStyle.metricHero.spec
        #expect(hero.size == 82 && hero.weight == .light && hero.width == .condensed && hero.relativeTo == .largeTitle)
        let value = TWTextStyle.metricValue.spec
        #expect(value.size == 19 && value.weight == .semibold && value.width == .condensed && value.relativeTo == .title3)
        let label = TWTextStyle.label.spec
        #expect(label.size == 11 && label.weight == .semibold && label.tracking == 1.2 && label.uppercase)
        #expect(TWTextStyle.metricHero.spec.monospacedDigits && TWTextStyle.metricValue.spec.monospacedDigits)
    }

    @Test func numbersFollowTheLanguage() {
        let english = Locale(identifier: "en_US")
        #expect(TWFormat.velocity(0.35, locale: english) == "0.35 m/s")
        #expect(TWFormat.weight(322.5, locale: english) == "322.5 kg")
        #expect(TWFormat.set(kg: 102.5, reps: 3, locale: english) == "102.5 kg × 3")
    }
}
