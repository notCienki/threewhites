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
                .modelContainer(model.container)
                .preferredColorScheme(LaunchOptions().colorScheme)
        }
    }
}

/// Launch arguments for screenshots and previews: `-sampleData YES -theme dark`.
struct LaunchOptions {
    let sampleData: Bool
    let colorScheme: ColorScheme?

    init(defaults: UserDefaults = .standard) {
        sampleData = defaults.bool(forKey: "sampleData")
        colorScheme = switch defaults.string(forKey: "theme") {
        case "dark": .dark
        case "light": .light
        default: nil
        }
    }
}
