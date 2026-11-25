import SwiftUI
import ThreeWhitesDesign

public struct ResultScreen: View {
    public init() {}

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                TWLabel("Wyciskanie · dziś 18:42")
                Spacer()
            }
            LightsView(mode: .verdict([.white, .white, .white]), playsHaptics: false)
                .padding(.top, 18)
                .padding(.bottom, 10)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("0,35").twText(.metricHero)
                Text("m/s").twText(.metricValue).foregroundStyle(Color.tw(.textSecondary))
            }
            Text("100 kg × 5 · średnia prędkość serii")
                .twText(.caption)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.tw(.textSecondary))
            RepVelocityChart(velocities: Samples.velocities).padding(.top, 18)
            VStack(spacing: 0) {
                MetricRow("Zakres ruchu", value: TWFormat.centimeters(0.41))
                MetricRow("Pauza na klatce", value: TWFormat.seconds(0.62))
                MetricRow("Spadek prędkości", value: "65 %")
            }
            .padding(.top, 10)
            TWCard {
                HStack(spacing: 12) {
                    RecordPlateView(plate: Samples.setRecord, diameter: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        TWLabel("Nowy rekord")
                        Text("Wyciskanie 100 kg × 5").twText(.metricValue)
                    }
                }
            }
            .padding(.top, 14)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Color.tw(.text))
        .padding(20)
    }
}
