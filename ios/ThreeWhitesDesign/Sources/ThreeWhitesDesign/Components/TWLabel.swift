import SwiftUI

public struct TWLabel: View {
    private let text: LocalizedStringKey

    public init(_ text: LocalizedStringKey) {
        self.text = text
    }

    public var body: some View {
        Text(text)
            .twText(.label)
            .foregroundStyle(Color.tw(.textSecondary))
    }
}
