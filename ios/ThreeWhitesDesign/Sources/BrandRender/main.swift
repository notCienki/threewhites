#if os(macOS)
import AppKit
import SwiftUI
import ThreeWhitesDesign

@MainActor
struct BrandRenderer {
    let outputDirectory: URL

    func renderAll() throws {
        try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        for scheme in [ColorScheme.light, .dark] {
            let suffix = scheme == .light ? "light" : "dark"
            for (name, mode) in lightModes {
                try write(LightsView(mode: mode, playsHaptics: false).padding(28), "lights-\(name)-\(suffix)", scheme)
            }
            try write(RecordPlateView(plate: Samples.plate).padding(28), "plate-\(suffix)", scheme)
            try write(RecordRackView(plates: Samples.rack) { _ in }.frame(width: 340).padding(24), "rack-\(suffix)", scheme)
            try write(RepVelocityChart(velocities: Samples.velocities).frame(width: 300).padding(24), "chart-\(suffix)", scheme)
            try write(ResultScreen(), "result-screen-\(suffix)", scheme)
            try write(ColorSwatches(scheme: scheme).padding(24), "colors-\(suffix)", scheme)
            try write(TypeSpecimen().frame(width: 360).padding(24), "typography-\(suffix)", scheme)
        }
    }

    private var lightModes: [(String, LightsMode)] {
        [
            ("idle", .idle),
            ("scanning", .scanning),
            ("verdict-white", .verdict([.white, .white, .white])),
            ("verdict-red", .verdict([.white, .white, .red])),
            ("training-done", .trainingDone),
            ("record", .record)
        ]
    }

    private func write(_ view: some View, _ name: String, _ scheme: ColorScheme) throws {
        let content = view
            .background(Color.tw(.background))
            .environment(\.colorScheme, scheme)
            .environment(\.twStaticSnapshot, true)
            .environment(\.locale, Locale(identifier: "pl_PL"))
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        guard let tiff = renderer.nsImage?.tiffRepresentation,
              let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else {
            throw RenderError.failed(name)
        }
        try png.write(to: outputDirectory.appendingPathComponent("\(name).png"))
    }
}

enum RenderError: Error {
    case failed(String)
}

enum Samples {
    static let date = Date(timeIntervalSince1970: 1_805_544_000)
    static let velocities = [0.52, 0.46, 0.39, 0.29, 0.18]
    static let plate = RecordBook.plates(from: [LiftEntry(lift: .bench, weightKg: 120, reps: 1, date: date)])[0]
    static let setRecord = RecordBook.plates(from: [LiftEntry(lift: .bench, weightKg: 100, reps: 5, date: date)])[0]
    static let rack = RecordBook.plates(from:
        progression(.squat, from: 180, step: 5, count: 6)
            + progression(.bench, from: 110, step: 2.5, count: 4)
            + [LiftEntry(lift: .bench, weightKg: 100, reps: 5, date: date)]
            + progression(.deadlift, from: 220, step: 5, count: 8)
    )

    private static func progression(_ lift: Lift, from start: Double, step: Double, count: Int) -> [LiftEntry] {
        (0..<count).map { month in
            let weight = start + Double(month) * step
            let day = date.addingTimeInterval(Double(month) * 30 * 86_400)
            return LiftEntry(lift: lift, weightKg: weight, reps: 1, date: day)
        }
    }
}

struct ResultScreen: View {
    var body: some View {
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
        .padding(.horizontal, 20)
        .padding(.top, 46)
        .padding(.bottom, 20)
        .frame(width: 390, height: 760)
    }
}

struct ColorSwatches: View {
    let scheme: ColorScheme
    private let tokens: [(String, TWColorToken)] = [
        ("background", .background), ("surface", .surface), ("text", .text), ("textSecondary", .textSecondary),
        ("line", .line), ("lightOff", .lightOff), ("lightOn", .lightOn),
        ("zoneFast", .zoneFast), ("zoneHeavy", .zoneHeavy), ("zoneNearFailure", .zoneNearFailure)
    ]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(110), spacing: 14), count: 5), spacing: 16) {
            ForEach(tokens, id: \.0) { name, token in
                VStack(alignment: .leading, spacing: 6) {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color.tw(token))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.tw(.line)))
                        .frame(height: 56)
                    Text(name).twText(.caption).foregroundStyle(Color.tw(.text))
                    Text(hex(TWPalette.rgb(token, scheme == .light ? .light : .dark)))
                        .twText(.caption)
                        .foregroundStyle(Color.tw(.textSecondary))
                }
            }
        }
    }

    private func hex(_ rgb: RGB) -> String {
        String(format: "#%02X%02X%02X", Int(rgb.r * 255), Int(rgb.g * 255), Int(rgb.b * 255))
    }
}

struct TypeSpecimen: View {
    var body: some View {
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

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: brand-render <output-directory>\n".utf8))
    exit(64)
}
do {
    try MainActor.assumeIsolated {
        try BrandRenderer(outputDirectory: URL(fileURLWithPath: arguments[1])).renderAll()
    }
} catch {
    FileHandle.standardError.write(Data("brand-render: \(error)\n".utf8))
    exit(1)
}
#endif
