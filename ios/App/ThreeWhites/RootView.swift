import SwiftUI
import ThreeWhitesDesign

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var zoom
    @State private var tab = AppTab(rawValue: UserDefaults.standard.string(forKey: "startTab") ?? "") ?? .training

    var body: some View {
        @Bindable var model = model
        // Pages instead of system tabs, so a sideways swipe moves between them; the bar below follows the page.
        TabView(selection: $tab) {
            TrainingView().tag(AppTab.training)
            HistoryView().tag(AppTab.history)
            ProfileView().tag(AppTab.profile)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .ignoresSafeArea(edges: .bottom)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                UndoToast()
                SwipeTabBar(selection: $tab)
            }
            .animation(.spring(duration: 0.35, bounce: 0.15), value: model.pendingDeletion?.id)
        }
        .environment(\.resultZoom, zoom)
        .background(Color.tw(.background))
        .tint(Color.tw(.text))
        .fullScreenCover(isPresented: $model.isResultOverTabs) {
            SessionFlowView().resultZoomTransition(from: model.zoomSource)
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

enum AppTab: String, Hashable, CaseIterable {
    case training, history, profile

    var title: LocalizedStringKey {
        switch self {
        case .training: "Trening"
        case .history: "Historia"
        case .profile: "Profil"
        }
    }

    var symbol: String {
        switch self {
        case .training: "figure.strengthtraining.traditional"
        case .history: "clock.arrow.circlepath"
        case .profile: "person.crop.circle"
        }
    }
}

/// A Liquid Glass bar for the swipeable pages; the highlight slides to the current page.
struct SwipeTabBar: View {
    @Binding var selection: AppTab
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button {
                    withAnimation(.spring(duration: 0.35, bounce: 0.15)) { selection = tab }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol).font(.system(size: 19, weight: .medium))
                        Text(tab.title).font(.caption2.weight(.semibold))
                    }
                    .foregroundStyle(selection == tab ? Color.tw(.text) : Color.tw(.textSecondary))
                    .frame(width: 84, height: 54)
                    .background {
                        if selection == tab {
                            Capsule().fill(Color.tw(.text).opacity(0.1)).matchedGeometryEffect(id: "highlight", in: highlight)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityShowsLargeContentViewer {
                    Label(tab.title, systemImage: tab.symbol)
                }
                .accessibilityAddTraits(selection == tab ? .isSelected : [])
            }
        }
        .padding(5)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.bottom, 6)
        .animation(.spring(duration: 0.35, bounce: 0.15), value: selection)
        .sensoryFeedback(.selection, trigger: selection)
    }
}
