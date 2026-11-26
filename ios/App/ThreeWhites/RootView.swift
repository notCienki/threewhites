import SwiftUI
import ThreeWhitesDesign

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView {
            Tab("Trening", systemImage: "figure.strengthtraining.traditional") {
                TrainingView()
            }
            Tab("Historia", systemImage: "clock.arrow.circlepath") {
                HistoryPlaceholder()
            }
        }
        .tint(Color.tw(.text))
        .fullScreenCover(isPresented: $model.isCameraOpen) {
            CameraPlaceholder()
        }
    }
}

private struct HistoryPlaceholder: View {
    var body: some View {
        NavigationStack {
            Color.tw(.background).ignoresSafeArea().navigationTitle("Historia")
        }
    }
}

private struct CameraPlaceholder: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button("Zamknij") { dismiss() }
    }
}
