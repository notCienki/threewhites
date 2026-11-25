import Foundation

/// Polish number formatting for verdict reasons.
enum KitFormat {
    private static let polish = Locale(identifier: "pl_PL")

    static func seconds(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(2)).locale(polish))
    }

    /// Whole centimetres: video measurement is not more precise than that.
    static func centimeters(_ meters: Double) -> String {
        max(1, (meters * 100).rounded()).formatted(.number.precision(.fractionLength(0)).locale(polish))
    }
}
