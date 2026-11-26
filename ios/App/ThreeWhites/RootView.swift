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
            CameraView()
        }
        .fullScreenCover(isPresented: $model.isResultOverTabs) {
            SessionFlowView()
        }
        .task { await model.session.resumePending() }
    }
}

private struct HistoryPlaceholder: View {
    var body: some View {
        NavigationStack {
            Color.tw(.background).ignoresSafeArea().navigationTitle("Historia")
        }
    }
}
