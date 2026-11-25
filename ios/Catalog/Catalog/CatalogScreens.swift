import SwiftUI
import ThreeWhitesDesign
import ThreeWhitesDesignSamples

enum CatalogSection: String, CaseIterable, Identifiable, Hashable {
    case lights, plate, chart, rows, colors, typography, result

    var id: Self { self }

    var title: String {
        switch self {
        case .lights: "Światła"
        case .plate: "Talerz i stojak"
        case .chart: "Wykres"
        case .rows: "Wiersze i karty"
        case .colors: "Kolory"
        case .typography: "Typografia"
        case .result: "Ekran wyniku"
        }
    }

    @MainActor @ViewBuilder
    var screen: some View {
        switch self {
        case .lights: LightsCatalog()
        case .plate: PlateCatalog()
        case .chart: ChartCatalog()
        case .rows: RowsCatalog()
        case .colors: CatalogPage { ColorSwatchesAdaptive() }
        case .typography: CatalogPage { TypeSpecimen() }
        case .result: ScrollView { ResultScreen() }.background(Color.tw(.background))
        }
    }
}

private struct CatalogPage<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            content.padding(20)
        }
        .frame(maxWidth: .infinity)
        .background(Color.tw(.background))
        .foregroundStyle(Color.tw(.text))
    }
}

private struct LightsCatalog: View {
    private let modes: [(String, LightsMode)] = [
        ("Spoczynek", .idle),
        ("Analiza", .scanning),
        ("Trzy białe", .verdict([.white, .white, .white])),
        ("Spalony bój", .verdict([.white, .white, .red])),
        ("Trening: gotowe", .trainingDone),
        ("Zacięcie", .struggling),
        ("Rekord", .record)
    ]
    @State private var selected = 2
    @State private var replay = 0

    var body: some View {
        CatalogPage {
            VStack(spacing: 28) {
                LightsView(mode: modes[selected].1, size: 32, playsHaptics: true)
                    .id(replay)
                    .frame(height: 80)
                LightsView(mode: modes[selected].1, size: 10, playsHaptics: false)
                    .id(replay)
                Picker("Stan", selection: $selected) {
                    ForEach(modes.indices, id: \.self) { Text(modes[$0].0).tag($0) }
                }
                .pickerStyle(.inline)
                Button("Odtwórz ponownie") { replay += 1 }
                    .buttonStyle(.bordered)
            }
        }
    }
}

private struct PlateCatalog: View {
    @State private var revealCount = 0
    @State private var selected: RecordPlate?

    var body: some View {
        CatalogPage {
            VStack(spacing: 28) {
                RecordPlateView(plate: Samples.plate, reveal: revealCount > 0)
                    .id(revealCount)
                Button("Wybij rekord") { revealCount += 1 }
                    .buttonStyle(.bordered)
                RecordRackView(plates: Samples.rack) { selected = $0 }
                if let selected {
                    Text(RecordPlateView.accessibilityText(for: selected))
                        .twText(.caption)
                        .foregroundStyle(Color.tw(.textSecondary))
                }
            }
        }
    }
}

private struct ChartCatalog: View {
    var body: some View {
        CatalogPage {
            VStack(alignment: .leading, spacing: 24) {
                TWLabel("Singiel")
                RepVelocityChart(velocities: [0.35])
                TWLabel("Seria 5 powtórzeń")
                RepVelocityChart(velocities: Samples.velocities)
                TWLabel("Seria 8 powtórzeń")
                RepVelocityChart(velocities: [0.61, 0.58, 0.55, 0.5, 0.44, 0.37, 0.27, 0.16])
            }
        }
    }
}

private struct RowsCatalog: View {
    var body: some View {
        CatalogPage {
            VStack(alignment: .leading, spacing: 20) {
                TWLabel("Wyciskanie · dziś 18:42")
                VStack(spacing: 0) {
                    MetricRow("Zakres ruchu", value: TWFormat.centimeters(0.41))
                    MetricRow("Pauza na klatce", value: TWFormat.seconds(0.62))
                    MetricRow("Najcięższy bój", value: TWFormat.weight(322.5))
                }
                TWCard {
                    Text("Najszybsze powtórzenie w serii: 0,41 m/s.").twText(.body)
                }
            }
        }
    }
}

private struct ColorSwatchesAdaptive: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ColorSwatches(scheme: scheme)
    }
}
