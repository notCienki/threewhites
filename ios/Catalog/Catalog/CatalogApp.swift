import SwiftUI
import ThreeWhitesDesign

@main
struct CatalogApp: App {
    var body: some Scene {
        WindowGroup {
            CatalogRoot()
        }
    }
}

enum ThemeChoice: String, CaseIterable, Identifiable {
    case system = "System", light = "Jasny", dark = "Ciemny"

    var id: Self { self }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Launch arguments (e.g. `-section lights -theme dark -textSize ax5`) open a preset preview for screenshots.
struct LaunchOptions {
    let section: CatalogSection?
    let theme: ThemeChoice
    let textSize: DynamicTypeSize

    init(defaults: UserDefaults = .standard) {
        section = defaults.string(forKey: "section").flatMap(CatalogSection.init(rawValue:))
        theme = defaults.string(forKey: "theme") == "dark" ? .dark : (defaults.string(forKey: "theme") == "light" ? .light : .system)
        textSize = defaults.string(forKey: "textSize") == "ax5" ? .accessibility5 : .large
    }
}

struct CatalogRoot: View {
    private static let launch = LaunchOptions()
    @State private var path = Self.launch.section.map { [$0] } ?? []
    @State private var theme = Self.launch.theme
    @State private var textSize = Self.launch.textSize
    @State private var reducedMotion = false

    var body: some View {
        NavigationStack(path: $path) {
            List(CatalogSection.allCases) { section in
                NavigationLink(section.title, value: section)
            }
            .navigationTitle("ThreeWhites")
            .navigationDestination(for: CatalogSection.self) { section in
                section.screen
                    .navigationTitle(section.title)
                    .navigationBarTitleDisplayMode(.inline)
            }
            .toolbar { settingsMenu }
        }
        .preferredColorScheme(theme.colorScheme)
        .dynamicTypeSize(textSize)
        .environment(\.twForceReducedMotion, reducedMotion)
    }

    private var settingsMenu: some View {
        Menu("Podgląd", systemImage: "slider.horizontal.3") {
            Picker("Motyw", selection: $theme) {
                ForEach(ThemeChoice.allCases) { Text($0.rawValue).tag($0) }
            }
            Picker("Rozmiar tekstu", selection: $textSize) {
                Text("Domyślny").tag(DynamicTypeSize.large)
                Text("Bardzo duży").tag(DynamicTypeSize.xxxLarge)
                Text("Dostępność 3").tag(DynamicTypeSize.accessibility3)
                Text("Dostępność 5").tag(DynamicTypeSize.accessibility5)
            }
            Toggle("Ogranicz ruch", isOn: $reducedMotion)
        }
    }
}
