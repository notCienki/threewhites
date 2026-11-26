import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign
import ThreeWhitesKit

struct TrainingView: View {
    @Environment(AppModel.self) private var model
    @Namespace private var transition

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(model.drafts()) { draft in
                        DraftRow(set: draft) { open([draft]) }
                    }
                    NewSetCard(onRecord: { model.isCameraOpen = true }, onImport: {})
                        .matchedTransitionSource(id: "camera", in: transition)
                    RecentCard(latest: model.latestByLift(), hasRecord: model.hasRecord) { open([$0]) }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Color.tw(.background))
            .navigationTitle("Trening")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    MiniLights(mode: .idle).accessibilityHidden(true)
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
    }

    private func open(_ sets: [LiftSet]) {
        model.session.review(sets)
        model.isResultOpen = true
    }
}

private struct DraftRow: View {
    let set: LiftSet
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            TWCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        TWLabel("Niezapisana seria")
                        Text(set.lift.displayName).twText(.body)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(Color.tw(.textSecondary))
                }
            }
        }
        .buttonStyle(.plain)
    }
}
