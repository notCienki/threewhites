import Foundation

public enum Lift: String, CaseIterable, Codable, Sendable {
    case squat, bench, deadlift

    public var displayName: String {
        switch self {
        case .squat: String(localized: "Przysiad", bundle: .module)
        case .bench: String(localized: "Wyciskanie", bundle: .module)
        case .deadlift: String(localized: "Martwy ciąg", bundle: .module)
        }
    }
}
