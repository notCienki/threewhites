#if os(macOS)
import AppKit
import SwiftUI
import ThreeWhitesDesign
import ThreeWhitesDesignSamples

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
            try write(ResultScreen().padding(.top, 26).frame(width: 390, height: 760, alignment: .top), "result-screen-\(suffix)", scheme)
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
