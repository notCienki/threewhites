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
    /// Debug builds only: where the plate tap screen is tapped by itself (analysis pixels, "x,y"), for demos on the simulator.
    let tapPlate: CGPoint?
    /// Debug builds only: the rep (1-based) whose details open by themselves on the result.
    let openRep: Int?
    /// Debug builds only: body tracks (JSON, one array per rep) measured on a Mac, since the simulator has no Vision pose.
    let bodyFixture: URL?
    /// Debug builds only: the rep's details open scrolled to the angles, for screenshots.
    let repScroll: Bool

    init(defaults: UserDefaults = .standard) {
        sampleData = defaults.bool(forKey: "sampleData")
        #if DEBUG
        analyse = defaults.string(forKey: "analyse").map { URL(fileURLWithPath: $0) }
        openLatest = defaults.bool(forKey: "openLatest")
        sampleDraft = defaults.bool(forKey: "sampleDraft")
        tapPlate = defaults.string(forKey: "tapPlate").flatMap { text in
            let parts = text.split(separator: ",").compactMap { Double($0) }
            return parts.count == 2 ? CGPoint(x: parts[0], y: parts[1]) : nil
        }
        openRep = defaults.object(forKey: "openRep") == nil ? nil : defaults.integer(forKey: "openRep")
        bodyFixture = defaults.string(forKey: "bodyFixture").map { URL(fileURLWithPath: $0) }
        repScroll = defaults.bool(forKey: "repScroll")
        #else
        analyse = nil
        openLatest = false
        sampleDraft = false
        tapPlate = nil
        openRep = nil
        bodyFixture = nil
        repScroll = false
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
