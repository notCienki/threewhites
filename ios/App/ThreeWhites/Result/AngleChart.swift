import Charts
import SwiftUI
import ThreeWhitesDesign
import ThreeWhitesKit

/// The rep's joint angles over time, following the video; dragging across it scrubs the video.
struct AngleChart: View {
    let series: [(angle: BodyAngle, samples: [AngleSample])]
    let moments: [MomentAngles]
    let range: ClosedRange<Double>
    let time: Double
    let scrub: (Double) -> Void

    @ScaledMetric(relativeTo: .body) private var chartHeight: CGFloat = 150
    @ScaledMetric(relativeTo: .title3) private var valueWidth: CGFloat = 44

    private var now: Double { min(max(time, range.lowerBound), range.upperBound) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) { legend }
                VStack(alignment: .leading, spacing: 6) { legend }
            }
            Chart {
                ForEach(series, id: \.angle) { item in
                    ForEach(Array(BodyAngles.segments(item.samples).enumerated()), id: \.offset) { index, segment in
                        ForEach(segment, id: \.time) { sample in
                            LineMark(x: .value("Czas", sample.time), y: .value("Kąt", sample.degrees),
                                     series: .value("Linia", "\(item.angle.rawValue)-\(index)"))
                                .foregroundStyle(item.angle.stroke)
                                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round, dash: item.angle.dash))
                                .interpolationMethod(.monotone)
                        }
                    }
                }
                ForEach(moments, id: \.moment) { moment in
                    RuleMark(x: .value("Chwila", moment.time))
                        .foregroundStyle(Color.tw(.textSecondary).opacity(0.45))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .annotation(position: .top, alignment: .center, spacing: 4) {
                            Text(moment.moment.title).twText(.caption).foregroundStyle(Color.tw(.textSecondary))
                        }
                }
                RuleMark(x: .value("Teraz", now))
                    .foregroundStyle(Color.tw(.text))
                    .lineStyle(StrokeStyle(lineWidth: 1.5))
                PointMark(x: .value("Teraz", now), y: .value("Kąt", 180))
                    .symbolSize(36)
                    .foregroundStyle(Color.tw(.text))
            }
            .chartXScale(domain: range)
            .chartYScale(domain: 0...180)
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(values: [0, 90, 180]) { value in
                    AxisGridLine().foregroundStyle(Color.tw(.line))
                    AxisValueLabel { Text("\(value.as(Int.self) ?? 0)°").twText(.caption) }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { geometry in
                    Rectangle().fill(.clear).contentShape(Rectangle())
                        .highPriorityGesture(DragGesture(minimumDistance: 0).onChanged { drag in
                            guard let plot = proxy.plotFrame else { return }
                            let x = drag.location.x - geometry[plot].origin.x
                            if let seconds: Double = proxy.value(atX: x) {
                                scrub(min(max(seconds, range.lowerBound), range.upperBound))
                            }
                        })
                }
            }
            .frame(height: chartHeight)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Wykres kątów w czasie powtórzenia")
            .accessibilityValue(accessibilitySummary)
        }
    }

    /// Each angle's line sample, name and value now; the value is hidden rather than dashed before the body is seen.
    private var legend: some View {
        ForEach(series, id: \.angle) { item in
            let value = BodyAngles.value(at: time, in: item.samples)
            HStack(spacing: 6) {
                AngleKey(angle: item.angle)
                Text(item.angle.title).twText(.caption).foregroundStyle(Color.tw(.textSecondary))
                Text(value.map(AngleFormat.degrees) ?? "0°")
                    .twText(.metricValue)
                    .foregroundStyle(Color.tw(.text))
                    .frame(minWidth: valueWidth, alignment: .leading)
                    .opacity(value == nil ? 0 : 1)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private var accessibilitySummary: String {
        series.compactMap { item in
            guard let low = item.samples.map(\.degrees).min(), let high = item.samples.map(\.degrees).max() else { return nil }
            return String(localized: "\(item.angle.title) od \(AngleFormat.degrees(low)) do \(AngleFormat.degrees(high))")
        }.joined(separator: ", ")
    }
}
