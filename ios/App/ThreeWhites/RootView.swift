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
        .fullScreenCover(isPresented: $model.isResultOverTabs) {
            SessionFlowView()
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active: Task { await model.resumeLeftovers() }
            case .background: model.enterBackground()
            default: break
            }
        }
    }
}

enum AppTab: String, Hashable {
    case training, history, profile
}
