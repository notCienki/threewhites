import SwiftUI

/// The screen's main number with its unit; the unit moves below the number at accessibility sizes.
public struct MetricHero: View {
    private let value: String
    private let unit: String

    @Environment(\.dynamicTypeSize) private var typeSize

    public init(value: String, unit: String) {
        self.value = value
        self.unit = unit
    }

    static func stacksUnit(_ size: DynamicTypeSize) -> Bool {
        size.isAccessibilitySize
    }

    public var body: some View {
        let layout = Self.stacksUnit(typeSize)
            ? AnyLayout(VStackLayout(spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 4))
        layout {
            Text(value).twText(.metricHero)
            Text(unit).twText(.metricValue).foregroundStyle(Color.tw(.textSecondary))
        }
        .accessibilityElement(children: .combine)
    }
}
