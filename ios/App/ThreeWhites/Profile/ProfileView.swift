import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign
import ThreeWhitesKit

struct ProfileView: View {
    @Environment(AppModel.self) private var app
    @State private var lift: Lift = .bench
    @State private var data = ProfileData()

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    TWCard {
                        VStack(alignment: .leading, spacing: 12) {
                            TWLabel("Rekordy")
                            RecordRackView(plates: data.plates) { plate in
                                if let set = data.setFor(plate) { app.open([set]) }
                            }
                        }
                    }
                    Picker("Bój", selection: $lift) {
                        ForEach(Lift.allCases, id: \.self) { Text($0.displayName).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    BestSetsSection(best: data.best) { app.open([$0]) }
                    OneRepMaxChart(points: data.oneRepMax)
                    LoadVelocityChart(points: data.loadVelocity)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .background(Color.tw(.background))
            .navigationTitle("Profil")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { SettingsView() } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Ustawienia")
                }
            }
        }
        .task(id: TaskKey(revision: app.revision, lift: lift)) { data = ProfileData(app: app, lift: lift) }
    }

    private struct TaskKey: Equatable {
        let revision: Int
        let lift: Lift
    }
}

/// Everything the profile shows, worked out once per data change.
struct ProfileData {
    var plates: [RecordPlate] = []
    var best: [BestSet] = []
    var oneRepMax: [ProgressPoint] = []
    var loadVelocity: [LoadVelocityPoint] = []
    private var saved: [LiftSet] = []

    init() {}

    @MainActor
    init(app: AppModel, lift: Lift) {
        saved = app.savedSets()
        plates = RecordService.plates(from: saved)
        best = ProgressStats.bestByReps(saved, lift: lift)
        oneRepMax = ProgressStats.oneRepMaxHistory(saved, lift: lift)
        loadVelocity = ProgressStats.loadVelocity(saved, lift: lift)
    }

    func setFor(_ plate: RecordPlate) -> LiftSet? {
        saved.first { $0.lift == plate.lift && $0.reps == plate.reps && $0.weightKg == plate.weightKg && $0.date == plate.date }
    }
}
