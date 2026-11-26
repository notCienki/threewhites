import Foundation

public enum Lift: String, CaseIterable, Codable, Sendable {
    case squat, bench, deadlift

    public var displayName: String {
        switch self {
        case .squat: String(localized: "Przysiad", bundle: KitStrings.bundle)
        case .bench: String(localized: "Wyciskanie", bundle: KitStrings.bundle)
        case .deadlift: String(localized: "Martwy ciąg", bundle: KitStrings.bundle)
        }
    }
}
