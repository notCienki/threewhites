import Foundation

/// The weight typed or stepped in after a set: 2.5 kg steps, typed values rounded to 1.25 kg.
public struct WeightEntry: Equatable, Sendable {
    static let step = 2.5
    static let smallestPlates = 1.25
    static let maxKg = 600.0

    public var kg: Double

    public init(kg: Double) {
        self.kg = kg
    }

    public mutating func step(_ direction: Int) {
        kg = max(0, kg + Double(direction.signum()) * Self.step)
    }

    public static func parse(_ text: String) -> Double? {
        let normalized = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard normalized.allSatisfy({ $0.isNumber || $0 == "." }), let value = Double(normalized),
              value > 0, value <= maxKg else { return nil }
        return (value / smallestPlates).rounded() * smallestPlates
    }
}
