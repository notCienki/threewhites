import SwiftData
import SwiftUI
import ThreeWhitesDesign

@main
struct ThreeWhitesApp: App {
    @State private var model = AppModel(launch: LaunchOptions())

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task {
                    if let video = LaunchOptions().analyse { await model.analyseCopy(of: video) }
                }
                .modelContainer(model.container)
                .preferredColorScheme(LaunchOptions().colorScheme)
        }
    }
}

/// Launch arguments for screenshots and previews: `-sampleData YES -theme dark`.
struct LaunchOptions {
    let sampleData: Bool
    let colorScheme: ColorScheme?
    /// Debug builds only: a video file analysed right after launch.
    let analyse: URL?

    init(defaults: UserDefaults = .standard) {
        sampleData = defaults.bool(forKey: "sampleData")
        #if DEBUG
        analyse = defaults.string(forKey: "analyse").map { URL(fileURLWithPath: $0) }
        #else
        analyse = nil
        #endif
        colorScheme = switch defaults.string(forKey: "theme") {
        case "dark": .dark
        case "light": .light
        default: nil
        }
    }
}
