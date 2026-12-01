import Charts
import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign

/// Estimated one-rep max over time: a statistic, drawn quietly.
struct OneRepMaxChart: View {
    let points: [ProgressPoint]

    var body: some View {
        TWCard {
            VStack(alignment: .leading, spacing: 10) {
                TWLabel("Szacowane 1RM")
                if points.count < 2 {
                    Text("Wykres pojawi się po dwóch dniach z zapisanymi seriami.")
                        .twText(.caption).foregroundStyle(Color.tw(.textSecondary))
                } else {
                    if let last = points.last {
                        Text(TWFormat.weight(last.value)).twText(.metricValue)
                    }
                    Chart(points, id: \.day) { point in
                        LineMark(x: .value("Dzień", point.day), y: .value("1RM", point.value))
                            .foregroundStyle(Color.tw(.text))
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("Dzień", point.day), y: .value("1RM", point.value))
                            .foregroundStyle(Color.tw(.text))
                            .symbolSize(24)
                    }
                    .chartYScale(domain: .automatic(includesZero: false))
                    .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated)) } }
                    .frame(height: 160)
                    .accessibilityLabel("Szacowane 1RM w czasie")
                }
            }
        }
    }
}

/// Speed against load: each set's first rep, and the trend through them.
struct LoadVelocityChart: View {
    let points: [LoadVelocityPoint]

    var body: some View {
        TWCard {
            VStack(alignment: .leading, spacing: 10) {
                TWLabel("Prędkość a ciężar")
                if points.isEmpty {
                    Text("Każda zapisana seria doda tu punkt: ciężar i prędkość pierwszego powtórzenia.")
                        .twText(.caption).foregroundStyle(Color.tw(.textSecondary))
                } else {
                    Chart {
                        ForEach(Array(points.enumerated()), id: \.offset) { _, point in
                            PointMark(x: .value("Ciężar", point.weightKg), y: .value("Prędkość", point.velocity))
                                .foregroundStyle(Color.tw(.text).opacity(0.75))
                                .symbolSize(30)
                        }
                        if let trend = ProgressStats.trend(points), let low = points.map(\.weightKg).min(),
                           let high = points.map(\.weightKg).max() {
                            ForEach([low, high], id: \.self) { weight in
                                LineMark(x: .value("Ciężar", weight), y: .value("Prędkość", trend.intercept + trend.slope * weight))
                                    .foregroundStyle(Color.tw(.textSecondary))
                                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                            }
                        }
                    }
                    .chartXScale(domain: .automatic(includesZero: false))
                    .chartXAxisLabel("kg")
                    .chartYAxisLabel("m/s")
                    .frame(height: 180)
                    .accessibilityLabel("Prędkość pierwszego powtórzenia w zależności od ciężaru")
                }
            }
        }
    }
}
