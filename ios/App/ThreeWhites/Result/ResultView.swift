import AVFoundation
import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign
import ThreeWhitesKit

/// The set's result: lights, speed, the recording with the bar path, every rep, then weight and save.
struct ResultView: View {
    @Environment(AppModel.self) private var app
    let liftSet: LiftSet
    let position: Int
    let count: Int

    @State private var weight: Double?
    @State private var reps = 0
    @State private var isEditingWeight = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var rpe: Double?
    @State private var note = ""
    @State private var selectedRep: Int?
    @State private var isConfirmingDiscard = false
    @State private var revealedPlate: RecordPlate?
    @State private var insights: [String] = []
    @State private var sharedVideo: URL?
    @State private var isRenderingVideo = false
    @State private var edits = 0
    @State private var isVideoMissing = false
    /// A set is committed once: the record reveal can end by a tap and by its timer.
    @State private var committed = false

    private var isSaved: Bool { liftSet.status == .saved }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let analysis = liftSet.analysis {
                    content(analysis, summary: SetSummary(analysis.set, mode: liftSet.mode))
                        .padding(.horizontal, 16)
                        .padding(.bottom, 24)
                }
            }
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .background(Color.tw(.background))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    TWLabel(count > 1 ? "Seria \(position + 1) z \(count)" : "\(liftSet.lift.displayName) · \(liftSet.mode == .ipf ? String(localized: "Zasady IPF") : String(localized: "Trening"))")
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button { close() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(isSaved ? "Zamknij" : "Odrzuć serię")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Udostępnij film z torem gryfu", systemImage: "square.and.arrow.up") { shareVideo(.path) }
                            .disabled(isRenderingVideo)
                        if ShareOverlay.canShowBody(liftSet) {
                            Button("Udostępnij film z kątami", systemImage: "figure.strengthtraining.traditional") { shareVideo(.body) }
                                .disabled(isRenderingVideo)
                        }
                        if isSaved || count == 1 {
                            Button("Popraw talerz", systemImage: "scope") { Task { await repick() } }
                        }
                        if isSaved {
                            Button("Usuń serię", systemImage: "trash", role: .destructive) { delete() }
                        }
                    } label: {
                        if isRenderingVideo { ProgressView() } else { Image(systemName: "ellipsis") }
                    }
                    .accessibilityLabel("Więcej")
                }
            }
            .safeAreaInset(edge: .bottom) { saveBar }
        }
        .overlay {
            if let revealedPlate {
                RecordReveal(plate: revealedPlate) { self.revealedPlate = nil; commit() }
            }
        }
        .sheet(isPresented: Binding(get: { sharedVideo != nil }, set: { if !$0 { sharedVideo = nil } })) {
            if let sharedVideo { ShareSheet(items: [sharedVideo]).presentationDetents([.medium, .large]) }
        }
        .sheet(isPresented: $isEditingWeight) {
            WeightSheet(weight: $weight, reps: $reps, rpe: $rpe, note: $note, lift: liftSet.lift)
                .presentationDetents([.medium, .large])
                .tint(Color.tw(.text))
        }
        .sheet(item: $selectedRep) { index in
            if let analysis = liftSet.analysis {
                RepDetailView(liftSet: liftSet, analysis: analysis, selection: index)
                    .tint(Color.tw(.text))
            }
        }
        .alert("Nie mogę otworzyć nagrania", isPresented: $isVideoMissing) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Film tej serii został usunięty z galerii albo przeniesiony.")
        }
        .confirmationDialog("Odrzucić serię?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
            Button("Odrzuć", role: .destructive) { try? app.session.skipCurrent(); app.changed() }
        } message: {
            Text("Wyniki tej serii nie trafią do historii. \(RecordingFate.text(for: liftSet.video))")
        }
        .onAppear {
            #if DEBUG
            applyBodyFixture()
            if let rep = LaunchOptions().openRep, (1...(liftSet.analysis?.set.reps.count ?? 0)).contains(rep) { selectedRep = rep - 1 }
            #endif
            prefill()
            insights = TechniqueInsights.sentences(for: liftSet, history: app.savedSets())
        }
    }

    @ViewBuilder
    private func content(_ analysis: StoredSetAnalysis, summary: SetSummary) -> some View {
        let _ = edits
        VStack(spacing: 18) {
            VStack(spacing: 10) {
                LightsView(mode: summary.lights, size: 30, playsHaptics: !isSaved)
                    .padding(.top, 8)
                if let headline = summary.headline {
                    Text(headline).twText(.body).foregroundStyle(Color.tw(.text))
                }
                MetricHero(value: TWFormat.velocity(summary.meanVelocity).replacingOccurrences(of: " m/s", with: ""), unit: "m/s")
                Text(summary.repLines.count > 1
                     ? "średnia prędkość serii · spadek \(Int(summary.velocityLossPercent.rounded())) %"
                     : "średnia prędkość")
                    .twText(.caption)
                    .foregroundStyle(Color.tw(.textSecondary))
            }
            RecordingCard(liftSet: liftSet, analysis: analysis, focus: nil)
            TWCard {
                VStack(spacing: 0) {
                    ForEach(summary.repLines, id: \.number) { line in
                        if line.number > 1 { Divider().overlay(Color.tw(.line)) }
                        RepRow(line: line, canRemove: summary.repLines.count > 1,
                               open: { selectedRep = line.number - 1 },
                               remove: { removeRep(at: line.number - 1) })
                    }
                }
            }
            if summary.repLines.count > 1 {
                TWCard {
                    VStack(alignment: .leading, spacing: 10) {
                        TWLabel("Prędkość powtórzeń")
                        RepVelocityChart(velocities: summary.repLines.map(\.meanVelocity), thresholds: liftSet.lift.velocityThresholds)
                    }
                }
            }
            TWCard {
                VStack(spacing: 0) {
                    MetricRow("Zakres ruchu", value: TWFormat.centimeters(median(analysis.set.reps.map(\.metrics.rangeMeters))))
                    if let sticking = analysis.set.reps.compactMap(\.metrics.stickingPoint).first {
                        MetricRow("Zacięcie", value: "\(TWFormat.centimeters(sticking.heightAboveTurnMeters)) nad dołem")
                    }
                    MetricRow("Ruch gryfu w poziomie",
                              value: TWFormat.centimeters(analysis.set.reps.map(\.metrics.horizontalDriftMeters).max() ?? 0),
                              showsDivider: analysis.set.reps.count > 1)
                    if analysis.set.reps.count > 1 {
                        MetricRow("Rozrzut toru", value: TWFormat.centimeters(analysis.set.metrics.pathSpreadMeters), showsDivider: false)
                    }
                }
            }
            if !insights.isEmpty {
                TWCard {
                    VStack(alignment: .leading, spacing: 8) {
                        TWLabel("Technika")
                        ForEach(insights, id: \.self) { sentence in
                            Text(sentence).twText(.body).foregroundStyle(Color.tw(.text))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            if let saved = liftSet.note, isSaved {
                TWCard {
                    VStack(alignment: .leading, spacing: 6) {
                        TWLabel("Notatka")
                        Text(saved).twText(.body).foregroundStyle(Color.tw(.text))
                    }
                }
            }
            if !analysis.notes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(analysis.notes, id: \.self) { note in
                        Label(note.text, systemImage: "info.circle").twText(.caption).foregroundStyle(Color.tw(.textSecondary))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var saveBar: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        return layout {
            Button { isEditingWeight = true } label: {
                Group {
                    if let weight {
                        Text(rpe.map { "\(TWFormat.set(kg: weight, reps: reps)) · RPE \($0.formatted(.number.precision(.fractionLength(0...1))))" }
                             ?? TWFormat.set(kg: weight, reps: reps))
                            .twText(.metricValue)
                    } else {
                        Text("Wpisz ciężar").font(.headline)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(.glass)
            Button { save() } label: {
                Text(isSaved ? "Gotowe" : "Zapisz")
                    .font(.headline)
                    .frame(minWidth: 110, maxWidth: typeSize.isAccessibilitySize ? .infinity : nil, minHeight: 52)
            }
            .buttonStyle(.glassProminent)
            .foregroundStyle(Color.tw(.background))
            .disabled(!isSaved && weight == nil)
        }
        .tint(Color.tw(.text))
        .foregroundStyle(Color.tw(.text))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    /// Renders the set's clip with the bar path and result, then offers it to share.
    private func shareVideo(_ content: ShareContent) {
        isRenderingVideo = true
        Task {
            defer { isRenderingVideo = false }
            guard let source = await app.recordings.url(for: liftSet.video),
                  let duration = try? await AVURLAsset(url: source).load(.duration).seconds,
                  let overlay = ShareOverlay(set: liftSet, videoDuration: duration, showing: content) else { return }
            let name = "ThreeWhites-\(liftSet.lift.rawValue)-\(Int(liftSet.date.timeIntervalSince1970)).mp4"
            let output = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            guard (try? await ShareVideoRenderer.render(source: source, overlay: overlay, to: output)) != nil else { return }
            sharedVideo = output
        }
    }

    /// The engine took something for a rep that was not one: drop it and work the set out again.
    private func removeRep(at index: Int) {
        guard (try? app.history.removeRep(at: index, from: liftSet)) != nil else { return }
        withAnimation(.snappy) {
            reps = liftSet.reps
            edits += 1
        }
        insights = TechniqueInsights.sentences(for: liftSet, history: app.savedSets())
        app.changed()
    }

    /// The bar was followed wrongly: point at the plate again and analyse the recording anew.
    private func repick() async {
        await app.session.repick(liftSet)
        if app.session.failure == .videoUnavailable { isVideoMissing = true }
    }

    #if DEBUG
    private func applyBodyFixture() {
        guard let url = LaunchOptions().bodyFixture, let stored = liftSet.analysis,
              let data = try? Data(contentsOf: url), let bodies = try? JSONDecoder().decode([[BodyFrame]].self, from: data),
              bodies.count == stored.set.reps.count else { return }
        let reps = zip(stored.set.reps, bodies).map { RepAnalysis(phases: $0.phases, metrics: $0.metrics, verdict: $0.verdict, body: $1) }
        let set = SetAnalysis(reps: reps, metrics: stored.set.metrics, timeRange: stored.set.timeRange, barPath: stored.set.barPath)
        liftSet.replaceAnalysis(StoredSetAnalysis(set: set, fps: stored.fps, frameSize: stored.frameSize, notes: stored.notes,
                                                  trackingConfidence: stored.trackingConfidence, scaleAdjusted: stored.scaleAdjusted))
        edits += 1
    }
    #endif

    private func prefill() {
        reps = liftSet.reps
        rpe = liftSet.rpe
        note = liftSet.note ?? ""
        weight = liftSet.weightKg ?? (try? app.history.suggestedWeight(for: liftSet.lift)) ?? nil
    }

    private func save() {
        guard let weight else { return }
        if isSaved {
            try? app.history.update(liftSet, weightKg: weight, reps: reps, rpe: rpe, note: note)
            app.changed()
            close()
            return
        }
        let previous = (liftSet.weightKg, liftSet.reps)
        liftSet.weightKg = weight
        liftSet.reps = reps
        let plate = RecordService.newPlate(saving: liftSet, among: app.savedSets())
        (liftSet.weightKg, liftSet.reps) = previous
        if let plate {
            revealedPlate = plate
        } else {
            commit()
        }
    }

    private func commit() {
        guard !committed, let weight else { return }
        committed = true
        try? app.session.save(weightKg: weight, reps: reps, rpe: rpe, note: note)
        app.changed()
    }

    private func close() {
        if isSaved {
            app.session.reset()
            app.isResultOpen = false
        } else {
            isConfirmingDiscard = true
        }
    }

    private func delete() {
        app.session.reset()
        app.isResultOpen = false
        app.deleteWithUndo(liftSet)
    }

    private func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        return sorted.isEmpty ? 0 : sorted[sorted.count / 2]
    }
}

extension Int: @retroactive Identifiable {
    public var id: Int { self }
}

private struct RepRow: View {
    let line: RepLine
    let canRemove: Bool
    let open: () -> Void
    let remove: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                Text("\(line.number)").twText(.caption).foregroundStyle(Color.tw(.textSecondary)).frame(width: 18)
                if !line.lights.isEmpty { MiniLights(mode: .verdict(line.lights)) }
                if let message = line.message {
                    Text(message).twText(.caption)
                        .foregroundStyle(line.isFailure ? Color.tw(.zoneNearFailure) : Color.tw(.textSecondary))
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                Text(TWFormat.velocity(line.meanVelocity)).twText(.metricValue)
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Color.tw(.textSecondary))
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if canRemove {
                Button("Usuń powtórzenie", systemImage: "minus.circle", role: .destructive, action: remove)
            }
        }
        .accessibilityHint("Szczegóły powtórzenia")
        .accessibilityActions {
            if canRemove { Button("Usuń powtórzenie", action: remove) }
        }
    }
}
