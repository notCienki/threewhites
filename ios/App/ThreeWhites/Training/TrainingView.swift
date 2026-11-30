import PhotosUI
import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign
import ThreeWhitesKit

struct TrainingView: View {
    @Environment(AppModel.self) private var model
    @Namespace private var transition
    @State private var isPickingVideo = false
    @State private var pickedVideo: PhotosPickerItem?

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    let drafts = model.drafts()
                    if !drafts.isEmpty {
                        DraftsCard(drafts: drafts) { model.open([$0], from: ZoomID.set($0.id)) }
                    }
                    NewSetCard(onRecord: { model.isCameraOpen = true }, onImport: { isPickingVideo = true })
                        .matchedTransitionSource(id: "camera", in: transition)
                    RecentCard(latest: model.latestByLift(), hasRecord: model.hasRecord) { model.open([$0], from: $1) }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Color.tw(.background))
            .navigationTitle("Trening")
            .fullScreenCover(isPresented: $model.isCameraOpen) {
                CameraView().navigationTransition(.zoom(sourceID: "camera", in: transition))
            }
            .photosPicker(isPresented: $isPickingVideo, selection: $pickedVideo, matching: .videos, photoLibrary: .shared())
            .onChange(of: pickedVideo) { _, item in
                guard let item else { return }
                pickedVideo = nil
                Task { await model.importVideo(item) }
            }
        }
    }
}

/// Sets analysed but not saved yet, one row each, so they never push the record button out of sight.
private struct DraftsCard: View {
    let drafts: [LiftSet]
    let open: (LiftSet) -> Void

    var body: some View {
        TWCard {
            VStack(alignment: .leading, spacing: 4) {
                TWLabel("Niezapisane")
                VStack(spacing: 0) {
                    ForEach(Array(drafts.enumerated()), id: \.element.id) { index, draft in
                        if index > 0 { Divider().overlay(Color.tw(.line)) }
                        Button { open(draft) } label: {
                            HStack(spacing: 8) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(draft.lift.displayName).twText(.body).foregroundStyle(Color.tw(.text))
                                    Text("\(DayText.short(draft.date)), \(draft.date.formatted(date: .omitted, time: .shortened))")
                                        .twText(.caption).foregroundStyle(Color.tw(.textSecondary))
                                }
                                Spacer(minLength: 8)
                                Text("\(draft.detectedReps) powt.").twText(.metricValue).foregroundStyle(Color.tw(.text))
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                                    .foregroundStyle(Color.tw(.textSecondary))
                            }
                            .frame(minHeight: 44)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .resultZoomSource(ZoomID.set(draft.id))
                    }
                }
            }
        }
    }
}
