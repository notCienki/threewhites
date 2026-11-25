import Foundation

public enum TWFormat {
    private static let polish = Locale(identifier: "pl_PL")

    public static func velocity(_ metersPerSecond: Double) -> String {
        "\(number(metersPerSecond, fractionDigits: 2...2)) m/s"
    }

    public static func weight(_ kilograms: Double) -> String {
        "\(number(kilograms, fractionDigits: 0...2)) kg"
    }

    public static func set(kg: Double, reps: Int) -> String {
        "\(weight(kg)) × \(reps)"
    }

    public static func seconds(_ value: Double) -> String {
        "\(number(value, fractionDigits: 2...2)) s"
    }

    public static func centimeters(_ meters: Double) -> String {
        "\(number(meters * 100, fractionDigits: 0...0)) cm"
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

    public static func upper(_ text: String) -> String {
        text.uppercased(with: polish)
    }

    private static func number(_ value: Double, fractionDigits: ClosedRange<Int>) -> String {
        value.formatted(.number.precision(.fractionLength(fractionDigits)).grouping(.never).locale(polish))
    }
}
