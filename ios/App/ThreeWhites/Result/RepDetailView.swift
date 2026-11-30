import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign
import ThreeWhitesKit

/// One rep at a time, like the judges' lights on the platform; swipe between reps.
struct RepDetailView: View {
    let liftSet: LiftSet
    let analysis: StoredSetAnalysis
    @State var selection: Int
    @Environment(\.dismiss) private var dismiss

    private var count: Int { analysis.set.reps.count }

    var body: some View {
        NavigationStack {
            TabView(selection: $selection) {
                ForEach(analysis.set.reps.indices, id: \.self) { index in
                    ScrollViewReader { proxy in
                        ScrollView {
                            RepPage(liftSet: liftSet, analysis: analysis, rep: analysis.set.reps[index], index: index)
                                .padding(16)
                        }
                        .contentMargins(.bottom, count > 1 ? 56 : 16, for: .scrollContent)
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
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea(edges: .bottom)
            .overlay(alignment: .bottom) {
                if count > 1 { PageDots(count: count, selection: selection).padding(.bottom, 8) }
            }
            .background(Color.tw(.background))
            .navigationTitle("Powtórzenie \(min(selection, count - 1) + 1) z \(count)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Zamknij")
                }
            }
        }
    }
}

/// Which rep is shown, on glass so it stays readable over any content.
private struct PageDots: View {
    let count: Int
    let selection: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(Color.tw(index == selection ? .text : .textSecondary).opacity(index == selection ? 1 : 0.4))
                    .frame(width: 6, height: 6)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
        .animation(.smooth(duration: 0.2), value: selection)
        .accessibilityHidden(true)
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
            VStack(spacing: 2) {
                MetricHero(value: TWFormat.velocity(rep.metrics.meanVelocity).replacingOccurrences(of: " m/s", with: ""), unit: "m/s")
                Text("średnia prędkość powtórzenia").twText(.caption).foregroundStyle(Color.tw(.textSecondary))
            }
            VStack(spacing: 8) {
                if hasBody {
                    Picker("Na filmie", selection: $overlay) {
                        Text("Tor gryfu").tag(RecordingOverlay.path)
                        Text("Ciało").tag(RecordingOverlay.body)
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 260)
                    .sensoryFeedback(.selection, trigger: overlay)
                }
                RecordingCard(liftSet: liftSet, analysis: analysis, focus: focus,
                              overlay: hasBody ? overlay : .path, playhead: $time, scrub: scrub)
            }
            if hasBody, let body = rep.body {
                let moments = BodyMoments.moments(of: rep, lift: liftSet.lift, fps: analysis.fps, frameSize: analysis.frameSize)
                BodyCard(lift: liftSet.lift,
                         series: BodyAngles.angles(for: liftSet.lift).map {
                             (angle: $0, samples: BodyAngles.series($0, in: body, frameSize: analysis.frameSize))
                         },
                         moments: moments, range: shownRange, time: time,
                         insights: BodyInsights.insights(for: rep, in: analysis.set.reps, lift: liftSet.lift,
                                                         fps: analysis.fps, frameSize: analysis.frameSize)) { scrub = VideoSeek($0) }
                    .id("angles")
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
                    MetricRow("Ruch gryfu w poziomie", value: TWFormat.centimeters(rep.metrics.horizontalDriftMeters), showsDivider: false)
                }
            }
        }
    }
}

/// The body through the rep: the angle curves, the angles at the moments that matter, and the cues they give.
private struct BodyCard: View {
    let lift: Lift
    let series: [(angle: BodyAngle, samples: [AngleSample])]
    let moments: [MomentAngles]
    let range: ClosedRange<Double>
    let time: Double
    let insights: [BodyInsight]
    let show: (Double) -> Void

    @ScaledMetric(relativeTo: .title3) private var valueWidth: CGFloat = 56

    var body: some View {
        TWCard {
            VStack(alignment: .leading, spacing: 12) {
                TWLabel("Ciało")
                AngleChart(series: series, moments: moments, range: range, time: time, scrub: show)
                if !moments.isEmpty {
                    Divider().overlay(Color.tw(.line)).padding(.vertical, 4)
                    Grid(alignment: .leading, horizontalSpacing: 8, verticalSpacing: 10) {
                        GridRow {
                            Color.clear.frame(maxWidth: .infinity).gridCellUnsizedAxes(.vertical)
                            ForEach(BodyAngles.angles(for: lift), id: \.self) { angle in
                                HStack(spacing: 4) {
                                    AngleKey(angle: angle)
                                    Text(angle.title).twText(.caption).foregroundStyle(Color.tw(.textSecondary))
                                }
                                .frame(minWidth: valueWidth, alignment: .trailing)
                                .gridColumnAlignment(.trailing)
                            }
                        }
                        ForEach(moments, id: \.moment) { moment in
                            GridRow {
                                Text(moment.moment.title).twText(.body).frame(maxWidth: .infinity, alignment: .leading)
                                ForEach(BodyAngles.angles(for: lift), id: \.self) { angle in
                                    Text(moment.values[angle].map(AngleFormat.degrees) ?? "–").twText(.metricValue)
                                        .frame(minWidth: valueWidth, alignment: .trailing)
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
                    Text(insight.text(for: lift)).twText(.body).foregroundStyle(Color.tw(.text))
                }
                Text("Dokładność kilku stopni. Stawu za talerzem nie zgaduję.")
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
