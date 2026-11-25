import SwiftUI

public struct TWCard<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.tw(.surface), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
