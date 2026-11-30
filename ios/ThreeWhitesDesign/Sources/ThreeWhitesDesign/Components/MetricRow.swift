import SwiftUI

public struct MetricRow: View {
    private let title: LocalizedStringKey
    private let value: String
    private let showsDivider: Bool

    @Environment(\.dynamicTypeSize) private var typeSize

    /// `showsDivider` is false for the last row of a card, which needs no line under it.
    public init(_ title: LocalizedStringKey, value: String, showsDivider: Bool = true) {
        self.title = title
        self.value = value
        self.showsDivider = showsDivider
    }

    static func usesVerticalLayout(_ size: DynamicTypeSize) -> Bool {
        size.isAccessibilitySize
    }

    public var body: some View {
        let layout = Self.usesVerticalLayout(typeSize)
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            Text(title).twText(.body)
            if !Self.usesVerticalLayout(typeSize) { Spacer(minLength: 12) }
            Text(value).twText(.metricValue)
        }
        .foregroundStyle(Color.tw(.text))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) {
            if showsDivider { Rectangle().fill(Color.tw(.line)).frame(height: 1) }
        }
        .accessibilityElement(children: .combine)
    }
}
