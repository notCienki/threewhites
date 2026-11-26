import SwiftUI
import ThreeWhitesDesign

/// A record: a flash of white, the plate is cast, a moment to look at it, then on.
struct RecordReveal: View {
    let plate: RecordPlate
    let finished: () -> Void
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color.tw(.background).opacity(shown ? 0.96 : 0).ignoresSafeArea()
            VStack(spacing: 20) {
                LightsView(mode: .record, size: 18, playsHaptics: true)
                RecordPlateView(plate: plate, diameter: 240, reveal: true)
                Text("Nowy rekord").twText(.body).foregroundStyle(Color.tw(.text))
            }
            .scaleEffect(shown || reduceMotion ? 1 : 0.9)
            .opacity(shown ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: finished)
        .task {
            withAnimation(.spring(duration: 0.5, bounce: 0.2)) { shown = true }
            do { try await Task.sleep(for: .seconds(2.6)) } catch { return }
            finished()
        }
        .accessibilityAddTraits(.isModal)
    }
}
