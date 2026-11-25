import SwiftUI
import ThreeWhitesDesign

public struct TypeSpecimen: View {
    public init() {}

    public var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("0,35").twText(.metricHero)
            Text("41 cm · 0,62 s · 120 kg × 1").twText(.metricValue)
            Text("Najszybsze powtórzenie w serii: 0,41 m/s.").twText(.body)
            Text("Wyciskanie · dziś 18:42").twText(.label).foregroundStyle(Color.tw(.textSecondary))
            Text("100 kg × 5 · średnia prędkość serii").twText(.caption).foregroundStyle(Color.tw(.textSecondary))
        }
        .foregroundStyle(Color.tw(.text))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
