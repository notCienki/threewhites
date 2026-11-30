import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign
import ThreeWhitesKit

/// One rep at a time, like the judges' lights on the platform; swipe between reps.
struct RepDetailView: View {
    let liftSet: LiftSet
    let analysis: StoredSetAnalysis
    @State var selection: Int

    var body: some View {
        NavigationStack {
            TabView(selection: $selection) {
                ForEach(analysis.set.reps.indices, id: \.self) { index in
                    ScrollViewReader { proxy in
                        ScrollView {
                            page(analysis.set.reps[index], index: index)
                                .padding(16)
                                .padding(.bottom, 28)
                        }
                        #if DEBUG
                        .task {
                            guard LaunchOptions().repScroll else { return }
                            try? await Task.sleep(for: .seconds(1))
                            proxy.scrollTo("angles", anchor: .top)
                        }
                        #endif
                    }
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: analysis.set.reps.count > 1 ? .always : .never))
            .background(Color.tw(.background))
            .navigationTitle("Powtórzenie \(selection + 1) z \(analysis.set.reps.count)")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    @ViewBuilder
    private func page(_ rep: RepAnalysis, index: Int) -> some View {
        RepPage(liftSet: liftSet, analysis: analysis, rep: rep, index: index)
    }
}

/// One rep: lights, speed, the recording with the bar path or the body, the angles, the verdict and the numbers.
private struct RepPage: View {
    let liftSet: LiftSet
    let analysis: StoredSetAnalysis
    let rep: RepAnalysis
    let index: Int

    @AppStorage("recordingOverlay") private var overlay: RecordingOverlay = .path
    @State private var time: Double = 0
    @State private var scrub: VideoSeek?

    private var focus: ClosedRange<Double> {
        Double(rep.phases.start) / analysis.fps...Double(rep.phases.end) / analysis.fps
    }

    /// The video shown around the rep, as `RecordingCard` plays it.
    private var shownRange: ClosedRange<Double> { max(0, focus.lowerBound - 0.5)...(focus.upperBound + 0.5) }

    private var hasBody: Bool { rep.body?.isEmpty == false }

    var body: some View {
        let line = SetSummary(analysis.set, mode: liftSet.mode).repLines[index]
        VStack(spacing: 16) {
            LightsView(mode: line.lights.isEmpty ? .trainingDone : .verdict(line.lights), size: 28)
            MetricHero(value: TWFormat.velocity(rep.metrics.meanVelocity).replacingOccurrences(of: " m/s", with: ""), unit: "m/s")
            if hasBody {
                Picker("Na filmie", selection: $overlay) {
                    Text("Tor gryfu").tag(RecordingOverlay.path)
                    Text("Ciało").tag(RecordingOverlay.body)
                }
                .pickerStyle(.segmented)
                .sensoryFeedback(.selection, trigger: overlay)
            }
            RecordingCard(liftSet: liftSet, analysis: analysis, focus: focus,
                          overlay: hasBody ? overlay : .path, playhead: $time, scrub: scrub)
            if hasBody, let body = rep.body {
                let moments = BodyMoments.moments(of: rep, lift: liftSet.lift, fps: analysis.fps, frameSize: analysis.frameSize)
                TWCard {
                    AngleChart(series: BodyAngles.angles(for: liftSet.lift).map {
                                   (angle: $0, samples: BodyAngles.series($0, in: body, frameSize: analysis.frameSize))
                               },
                               moments: moments, range: shownRange, time: time) { scrub = VideoSeek($0) }
                }
                .id("angles")
                BodyCard(lift: liftSet.lift, moments: moments,
                         insights: BodyInsights.insights(for: rep, in: analysis.set.reps, lift: liftSet.lift,
                                                         fps: analysis.fps, frameSize: analysis.frameSize)) { scrub = VideoSeek($0) }
            }
            if let verdict = rep.verdict {
                TWCard {
                    VStack(spacing: 0) {
                        ForEach(Array(verdict.criteria.enumerated()), id: \.offset) { offset, result in
                            if offset > 0 { Divider().overlay(Color.tw(.line)) }
                            CriterionRow(result: result)
                        }
                    }
                }
            }
            TWCard {
                VStack(spacing: 0) {
                    MetricRow("Prędkość szczytowa", value: TWFormat.velocity(rep.metrics.peakVelocity))
                    MetricRow("Zakres ruchu", value: TWFormat.centimeters(rep.metrics.rangeMeters))
                    if liftSet.lift != .deadlift {
                        MetricRow("Opuszczanie", value: TWFormat.seconds(rep.metrics.eccentricSeconds))
                        MetricRow("Pauza", value: TWFormat.seconds(rep.metrics.pauseSeconds))
                    }
                    MetricRow(liftSet.lift == .bench ? "Wyciskanie" : "Wstawanie", value: TWFormat.seconds(rep.metrics.concentricSeconds))
                    if let sticking = rep.metrics.stickingPoint {
                        MetricRow("Zacięcie", value: "\(TWFormat.centimeters(sticking.heightAboveTurnMeters)) nad dołem")
                    }
                    MetricRow("Ruch gryfu w poziomie", value: TWFormat.centimeters(rep.metrics.horizontalDriftMeters))
                }
            }
        }
    }
}

/// The body at the moments that matter, the cues it gives, and how far to trust a single camera.
private struct BodyCard: View {
    let lift: Lift
    let moments: [MomentAngles]
    let insights: [BodyInsight]
    let show: (Double) -> Void

    var body: some View {
        TWCard {
            VStack(alignment: .leading, spacing: 12) {
                TWLabel("Ciało")
                if !moments.isEmpty {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                        GridRow {
                            Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                            ForEach(BodyAngles.angles(for: lift), id: \.self) { angle in
                                Text(angle.title).twText(.caption).foregroundStyle(Color.tw(.textSecondary))
                                    .gridColumnAlignment(.trailing)
                            }
                        }
                        ForEach(moments, id: \.moment) { moment in
                            GridRow {
                                Text(moment.moment.title).twText(.body)
                                ForEach(BodyAngles.angles(for: lift), id: \.self) { angle in
                                    Text(moment.values[angle].map(AngleFormat.degrees) ?? "–").twText(.metricValue)
                                }
                            }
                            .foregroundStyle(Color.tw(.text))
                            .contentShape(Rectangle())
                            .onTapGesture { show(moment.time) }
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityHint("Pokazuje tę chwilę na filmie")
                        }
                    }
                }
                ForEach(insights, id: \.self) { insight in
                    Label(insight.text(for: lift), systemImage: "exclamationmark.circle")
                        .twText(.body)
                        .foregroundStyle(Color.tw(.text))
                }
                Text("Kąty z jednej kamery mają dokładność kilku stopni. Staw zasłonięty przez talerz nie jest zgadywany.")
                    .twText(.caption)
                    .foregroundStyle(Color.tw(.textSecondary))
            }
        }
    }
}

private struct CriterionRow: View {
    let result: CriterionResult

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.criterion.title).twText(.body)
                if let detail { Text(detail).twText(.caption).foregroundStyle(Color.tw(.textSecondary)) }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch result.outcome {
        case .passed: "checkmark.circle.fill"
        case .failed: "xmark.circle.fill"
        case .notAssessed: "minus.circle"
        }
    }

    private var color: Color {
        switch result.outcome {
        case .passed: Color.tw(.text)
        case .failed: Color.tw(.zoneNearFailure)
        case .notAssessed: Color.tw(.textSecondary)
        }
    }

    private var detail: String? {
        switch result.outcome {
        case .passed(let note): note
        case .failed(let reason): reason
        case .notAssessed(let reason): String(localized: "Nieocenione: \(reason)")
        }
    }
}
