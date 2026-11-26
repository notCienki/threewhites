import SwiftUI
import ThreeWhitesKit

extension AnalysisMode {
    var title: LocalizedStringKey {
        switch self {
        case .training: "Trening"
        case .ipf: "Zasady IPF"
        }
    }
}

enum DayText {
    /// „dziś”, „wczoraj”, otherwise the short weekday („wt.”), or the date for older sets.
    static func short(_ date: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return String(localized: "dziś") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "wczoraj")
        }
        let polish = Locale(identifier: "pl_PL")
        if let days = calendar.dateComponents([.day], from: date, to: now).day, days < 7 {
            return date.formatted(.dateTime.weekday(.abbreviated).locale(polish))
        }
        return date.formatted(.dateTime.day().month(.abbreviated).locale(polish))
    }
}
