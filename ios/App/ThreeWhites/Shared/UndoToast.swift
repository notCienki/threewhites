import SwiftUI
import ThreeWhitesDesign

/// „Usunięto serię · Cofnij”, for a few seconds after a delete.
struct UndoToast: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        if app.pendingDeletion != nil {
            HStack(spacing: 14) {
                Text("Usunięto serię").font(.subheadline.weight(.medium)).foregroundStyle(Color.tw(.text))
                Button("Cofnij") { withAnimation(.spring(duration: 0.3)) { app.undoDeletion() } }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.tw(.text))
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, 18)
            .glassEffect(.regular.interactive(), in: .capsule)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityElement(children: .contain)
        }
    }
}
