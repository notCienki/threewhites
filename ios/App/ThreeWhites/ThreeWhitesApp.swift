import SwiftData
import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign

@main
struct ThreeWhitesApp: App {
    @State private var model = AppModel(launch: LaunchOptions())

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task {
                    #if DEBUG
                    let options = LaunchOptions()
                    if let video = options.analyse { await model.analyseCopy(of: video) }
                    if options.openLatest, let latest = model.savedSets().first { model.open([latest]) }
                    if options.sampleDraft { model.open(SampleData.draft(model.container.mainContext)) }
                    #endif
                }
                .modelContainer(model.container)
                .preferredColorScheme(LaunchOptions().colorScheme ?? model.preferences.appearance.colorScheme)
        }
    }
}

/// Launch arguments for screenshots and previews: `-sampleData YES -theme dark`.
struct LaunchOptions {
    let sampleData: Bool
    let colorScheme: ColorScheme?
    /// Debug builds only: a video file analysed right after launch.
    let analyse: URL?
    let openLatest: Bool
    let sampleDraft: Bool

    init(defaults: UserDefaults = .standard) {
        sampleData = defaults.bool(forKey: "sampleData")
        #if DEBUG
        analyse = defaults.string(forKey: "analyse").map { URL(fileURLWithPath: $0) }
        openLatest = defaults.bool(forKey: "openLatest")
        sampleDraft = defaults.bool(forKey: "sampleDraft")
        #else
        analyse = nil
        openLatest = false
        sampleDraft = false
        #endif
        colorScheme = switch defaults.string(forKey: "theme") {
        case "dark": .dark
        case "light": .light
        default: nil
        }
    }
}

extension Appearance {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
