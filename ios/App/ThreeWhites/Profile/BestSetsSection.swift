import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign

struct BestSetsSection: View {
    let best: [BestSet]
    let open: (LiftSet, String) -> Void

    var body: some View {
        TWCard {
            VStack(alignment: .leading, spacing: 0) {
                TWLabel("Najlepsze wyniki").padding(.bottom, 4)
                if best.isEmpty {
                    Text("Pierwszy wynik pojawi się po zapisaniu serii.")
                        .twText(.caption).foregroundStyle(Color.tw(.textSecondary)).padding(.vertical, 6)
                }
                ForEach(best, id: \.reps) { row in
                    if row.reps != best.first?.reps { Divider().overlay(Color.tw(.line)) }
                    Button { open(row.liftSet, "best-\(row.reps)") } label: {
                        HStack {
                            Text("× \(row.reps)").twText(.body).foregroundStyle(Color.tw(.textSecondary))
                            Spacer()
                            Text(TWFormat.weight(row.weightKg)).twText(.metricValue)
                            Text(DayText.short(row.liftSet.date)).twText(.caption).foregroundStyle(Color.tw(.textSecondary))
                                .frame(minWidth: 52, alignment: .trailing)
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                        .resultZoomSource("best-\(row.reps)")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
