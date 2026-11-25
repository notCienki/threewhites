import SwiftUI

public struct MetricRow: View {
    private let title: LocalizedStringKey
    private let value: String

    @Environment(\.dynamicTypeSize) private var typeSize

    public init(_ title: LocalizedStringKey, value: String) {
        self.title = title
        self.value = value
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
            Rectangle().fill(Color.tw(.line)).frame(height: 1)
        }
        .accessibilityElement(children: .combine)
    }
}
