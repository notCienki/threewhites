import SwiftUI
import ThreeWhitesDesign

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = AppTab(rawValue: UserDefaults.standard.string(forKey: "startTab") ?? "") ?? .training

    var body: some View {
        @Bindable var model = model
        TabView(selection: $tab) {
            Tab("Trening", systemImage: "figure.strengthtraining.traditional", value: AppTab.training) {
                TrainingView()
            }
            Tab("Historia", systemImage: "clock.arrow.circlepath", value: AppTab.history) {
                HistoryView()
            }
            Tab("Profil", systemImage: "person.crop.circle", value: AppTab.profile) {
                ProfileView()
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

enum AppTab: String, Hashable {
    case training, history, profile
}
