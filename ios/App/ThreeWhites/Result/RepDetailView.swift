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
                    ScrollView {
                        page(analysis.set.reps[index], index: index)
                            .padding(16)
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
        let line = SetSummary(analysis.set, mode: liftSet.mode).repLines[index]
        VStack(spacing: 16) {
            LightsView(mode: line.lights.isEmpty ? .trainingDone : .verdict(line.lights), size: 28)
            MetricHero(value: TWFormat.velocity(rep.metrics.meanVelocity).replacingOccurrences(of: " m/s", with: ""), unit: "m/s")
            RecordingCard(liftSet: liftSet, analysis: analysis,
                          focus: Double(rep.phases.start) / analysis.fps...Double(rep.phases.end) / analysis.fps)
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
