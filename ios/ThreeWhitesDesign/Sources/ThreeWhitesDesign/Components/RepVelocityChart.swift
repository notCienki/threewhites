import SwiftUI

public struct RepVelocityChart: View {
    private let velocities: [Double]
    private let thresholds: VelocityThresholds

    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 62

    public init(velocities: [Double], thresholds: VelocityThresholds = .defaultBench) {
        self.velocities = velocities
        self.thresholds = thresholds
    }

    public static func relativeHeights(_ velocities: [Double]) -> [Double] {
        let valid = velocities.map { $0.isFinite && $0 > 0 ? $0 : 0 }
        guard let fastest = valid.max(), fastest > 0 else { return valid }
        return valid.map { $0 / fastest }
    }

    public static func accessibilityText(index: Int, mps: Double, _ thresholds: VelocityThresholds) -> String {
        let rep = String(localized: "Powtórzenie", bundle: DesignStrings.bundle)
        return "\(rep) \(index + 1): \(TWFormat.velocity(mps)), \(zone(for: mps, thresholds).spokenName)"
    }

    public var body: some View {
        let heights = Self.relativeHeights(velocities)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(Array(velocities.enumerated()), id: \.offset) { index, mps in
                VStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.tw(zone(for: mps, thresholds).color))
                        .frame(maxWidth: 64)
                        .frame(height: max(2, chartHeight * heights[index]))
                        .frame(height: chartHeight, alignment: .bottom)
                    Text("\(index + 1)")
                        .twText(.caption)
                        .foregroundStyle(Color.tw(.textSecondary))
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Self.accessibilityText(index: index, mps: mps, thresholds))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension VelocityZone {
    var spokenName: String {
        switch self {
        case .fast: String(localized: "szybko", bundle: DesignStrings.bundle)
        case .heavy: String(localized: "ciężko", bundle: DesignStrings.bundle)
        case .nearFailure: String(localized: "blisko upadku", bundle: DesignStrings.bundle)
        }
    }
}
