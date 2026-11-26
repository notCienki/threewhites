import SwiftUI
import ThreeWhitesDesign

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = UserDefaults.standard.string(forKey: "startTab") == "history" ? AppTab.history : .training

    var body: some View {
        @Bindable var model = model
        TabView(selection: $tab) {
            Tab("Trening", systemImage: "figure.strengthtraining.traditional", value: AppTab.training) {
                TrainingView()
            }
            Tab("Historia", systemImage: "clock.arrow.circlepath", value: AppTab.history) {
                HistoryView()
            }
        }
        .tint(Color.tw(.text))
        .fullScreenCover(isPresented: $model.isCameraOpen) {
            CameraView()
        }
        .fullScreenCover(isPresented: $model.isResultOverTabs) {
            SessionFlowView()
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .active { Task { await model.resumeLeftovers() } }
        }
    }
}

enum AppTab: Hashable {
    case training, history
}
