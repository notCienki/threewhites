import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign
import ThreeWhitesKit

struct RecentCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let latest: [Lift: LiftSet]
    let hasRecord: (LiftSet) -> Bool
    let open: (LiftSet, String) -> Void

    var body: some View {
        TWCard {
            VStack(alignment: .leading, spacing: 0) {
                TWLabel("Ostatnio").padding(.bottom, 4)
                if latest.isEmpty {
                    Text("Nagraj pierwszą serię. Najlepiej z boku, z całym talerzem w kadrze.")
                        .twText(.body)
                        .foregroundStyle(Color.tw(.textSecondary))
                        .padding(.vertical, 8)
                } else {
                    ForEach(Lift.allCases, id: \.self) { lift in
                        if lift != Lift.allCases.first { Divider().overlay(Color.tw(.line)) }
                        row(lift, latest[lift])
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ lift: Lift, _ set: LiftSet?) -> some View {
        Button {
            if let set { open(set, ZoomID.set(set.id)) }
        } label: {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                : AnyLayout(HStackLayout(spacing: 8))
            layout {
                Text(lift.displayName).twText(.body)
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                if let set, let weight = set.weightKg {
                    // Marks, weight and day stay together, in fixed slots so the weights line up from row to row.
                    HStack(spacing: 8) {
                        HStack(spacing: 4) {
                            if set.mode == .ipf, let analysis = set.analysis {
                                MiniLights(mode: SetSummary(analysis.set, mode: .ipf).lights)
                            }
                            if hasRecord(set) { RecordMark() }
                        }
                        .frame(minWidth: typeSize.isAccessibilitySize ? nil : 40, alignment: .trailing)
                        Text(TWFormat.set(kg: weight, reps: set.reps)).twText(.metricValue)
                        Text(DayText.short(set.date)).twText(.caption).foregroundStyle(Color.tw(.textSecondary))
                            .frame(minWidth: 52, alignment: .trailing)
                    }
                } else {
                    Text("—").foregroundStyle(Color.tw(.textSecondary))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .resultZoomSource(set.map { ZoomID.set($0.id) } ?? lift.rawValue)
            .padding(.vertical, typeSize.isAccessibilitySize ? 6 : 0)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(set == nil)
    }
}
