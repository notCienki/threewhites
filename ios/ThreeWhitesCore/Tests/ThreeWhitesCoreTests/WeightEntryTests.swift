import Testing
@testable import ThreeWhitesCore

@Suite struct WeightEntryTests {
    @Test func stepMovesByTwoAndAHalf() {
        var entry = WeightEntry(kg: 120)
        entry.step(1)
        #expect(entry.kg == 122.5)
        entry.step(-1)
        entry.step(-1)
        #expect(entry.kg == 117.5)
    }

    @Test func stepNeverGoesBelowZero() {
        var entry = WeightEntry(kg: 1.25)
        entry.step(-1)
        #expect(entry.kg == 0)
    }

    @Test func parseAcceptsCommaAndRoundsToQuarterPlates() {
        #expect(WeightEntry.parse("122,6") == 122.5)
        #expect(WeightEntry.parse("101.3") == 101.25)
        #expect(WeightEntry.parse(" 140 ") == 140)
    }

    @Test func parseRejectsNonsense() {
        for text in ["", "abc", "-5", "0", "700", "12,5kg"] {
            #expect(WeightEntry.parse(text) == nil)
        }
    }
}
