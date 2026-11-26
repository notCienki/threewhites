import SwiftUI
import ThreeWhitesDesign

struct RootView: View {
    @Environment(AppModel.self) private var model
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
        .task { await model.session.resumePending() }
    }
}

enum AppTab: Hashable {
    case training, history
}
