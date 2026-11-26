import Foundation

/// Numbers follow the phone's language and region („0,35 m/s” in Polish, “0.35 m/s” in English).
public enum TWFormat {
    public static func velocity(_ metersPerSecond: Double, locale: Locale = .autoupdatingCurrent) -> String {
        "\(number(metersPerSecond, fractionDigits: 2...2, locale)) m/s"
    }

    public static func weight(_ kilograms: Double, locale: Locale = .autoupdatingCurrent) -> String {
        "\(number(kilograms, fractionDigits: 0...2, locale)) kg"
    }

    public static func set(kg: Double, reps: Int, locale: Locale = .autoupdatingCurrent) -> String {
        "\(weight(kg, locale: locale)) × \(reps)"
    }

    public static func seconds(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
        "\(number(value, fractionDigits: 2...2, locale)) s"
    }

    public static func centimeters(_ meters: Double, locale: Locale = .autoupdatingCurrent) -> String {
        "\(number(meters * 100, fractionDigits: 0...0, locale)) cm"
    }

    public static func engravingDate(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let style = Date.VerbatimFormatStyle(
            format: "\(day: .twoDigits).\(month: .twoDigits).\(year: .defaultDigits)",
            timeZone: timeZone,
            calendar: calendar
        )
        return date.formatted(style)
    }

    public static func upper(_ text: String, locale: Locale = .autoupdatingCurrent) -> String {
        text.uppercased(with: locale)
    }

    private static func number(_ value: Double, fractionDigits: ClosedRange<Int>, _ locale: Locale) -> String {
        value.formatted(.number.precision(.fractionLength(fractionDigits)).grouping(.never).locale(locale))
    }
}
