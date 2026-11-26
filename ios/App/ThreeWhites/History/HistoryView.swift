import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign
import ThreeWhitesKit

struct HistoryView: View {
    @Environment(AppModel.self) private var app
    @State private var days: [HistoryDay] = []

    var body: some View {
        NavigationStack {
            Group {
                if days.isEmpty {
                    ContentUnavailableView {
                        Label("Brak zapisanych serii", systemImage: "clock.arrow.circlepath")
                    } description: {
                        Text("Zapisane serie pojawią się tutaj, dzień po dniu.")
                    }
                } else {
                    List {
                        ForEach(days) { day in
                            Section {
                                ForEach(day.rows) { row in
                                    HistoryRow(row: row) { app.open([row.liftSet], from: ZoomID.set(row.liftSet.id)) }
                                        .resultZoomSource(ZoomID.set(row.liftSet.id))
                                        .listRowBackground(Color.tw(.surface))
                                        .contextMenu {
                                            Button("Usuń", systemImage: "trash", role: .destructive) { app.deleteWithUndo(row.liftSet) }
                                        }
                                }
                            } header: {
                                Text(day.title).twText(.label).foregroundStyle(Color.tw(.textSecondary))
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(Color.tw(.background))
            .navigationTitle("Historia")
        }
        .task(id: app.revision) { days = HistoryDay.build(from: app) }
    }
}

/// History rows with everything a row shows worked out once per change, not on every scroll.
struct HistoryDay: Identifiable {
    let id: Date
    let title: String
    let rows: [HistoryRowModel]

    @MainActor
    static func build(from app: AppModel, calendar: Calendar = .current) -> [HistoryDay] {
        let saved = app.savedSets()
        let recordIDs = Set(RecordService.plates(from: saved).compactMap { plate in
            saved.first { $0.lift == plate.lift && $0.reps == plate.reps && $0.weightKg == plate.weightKg && $0.date == plate.date }?.id
        })
        return ((try? app.history.days(calendar: calendar)) ?? []).filter { $0.sets.contains { !app.isHidden($0) } }.map { section in
            HistoryDay(id: section.day, title: title(section.day, calendar: calendar),
                       rows: section.sets.filter { !app.isHidden($0) }.map { HistoryRowModel(liftSet: $0, isRecord: recordIDs.contains($0.id)) })
        }
    }

    private static func title(_ day: Date, calendar: Calendar) -> String {
        if calendar.isDateInToday(day) { return String(localized: "Dziś") }
        if calendar.isDateInYesterday(day) { return String(localized: "Wczoraj") }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale.autoupdatingCurrent))
    }
}

struct HistoryRowModel: Identifiable {
    let liftSet: LiftSet
    let isRecord: Bool
    let lights: LightsMode?
    let meanVelocity: Double

    init(liftSet: LiftSet, isRecord: Bool) {
        self.liftSet = liftSet
        self.isRecord = isRecord
        let summary = liftSet.analysis.map { SetSummary($0.set, mode: liftSet.mode) }
        lights = liftSet.mode == .ipf ? summary?.lights : nil
        meanVelocity = summary?.meanVelocity ?? 0
    }

    var id: UUID { liftSet.id }
}

private struct HistoryRow: View {
    let row: HistoryRowModel
    let open: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: open) {
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.liftSet.lift.displayName).twText(.body)
                    Text(row.liftSet.date.formatted(date: .omitted, time: .shortened)).twText(.caption)
                        .foregroundStyle(Color.tw(.textSecondary))
                }
                if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
                if let lights = row.lights { MiniLights(mode: lights) }
                if row.isRecord { RecordMark() }
                VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 2) {
                    Text(TWFormat.set(kg: row.liftSet.weightKg ?? 0, reps: row.liftSet.reps)).twText(.metricValue)
                    Text(row.liftSet.rpe.map { "\(TWFormat.velocity(row.meanVelocity)) · RPE \($0.formatted(.number.precision(.fractionLength(0...1))))" }
                         ?? TWFormat.velocity(row.meanVelocity))
                        .twText(.caption).foregroundStyle(Color.tw(.textSecondary))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
