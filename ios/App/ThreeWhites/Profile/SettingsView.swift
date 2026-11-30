import SwiftUI
import ThreeWhitesCore
import ThreeWhitesDesign

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var preferences = app.preferences
        Form {
            Section {
                Picker("Motyw", selection: $preferences.appearance) {
                    Text("Systemowy").tag(Appearance.system)
                    Text("Jasny").tag(Appearance.light)
                    Text("Ciemny").tag(Appearance.dark)
                }
                .listRowBackground(Color.tw(.surface))
            } header: {
                TWLabel("Wygląd")
            }
            Section {
                Picker("Jakość", selection: $preferences.capture.resolution) {
                    Text("1080p").tag(CaptureSettings.Resolution.hd1080)
                    Text("4K").tag(CaptureSettings.Resolution.uhd4K)
                }
                .listRowBackground(Color.tw(.surface))
                Picker("Klatki na sekundę", selection: $preferences.capture.fps) {
                    Text("60").tag(60)
                    Text("30").tag(30)
                }
                .listRowBackground(Color.tw(.surface))
                Picker("Średnica talerza", selection: $preferences.capture.plateDiameterCm) {
                    ForEach([45.0, 40, 35, 30, 25], id: \.self) { Text("\(Int($0)) cm").tag($0) }
                }
                .listRowBackground(Color.tw(.surface))
            } header: {
                TWLabel("Nagrywanie")
            } footer: {
                Text("60 kl./s mierzy prędkość dokładniej. 4K wydłuża analizę mniej więcej dwukrotnie.")
            }
            Section {
                NavigationLink("Jak nagrywać") {
                    ScrollView { FilmingGuide { dismiss() } }.background(Color.tw(.background))
                }
                .listRowBackground(Color.tw(.surface))
            } header: {
                TWLabel("Pomoc")
            }
            Section {
                NavigationLink("Polityka prywatności") { PrivacyPolicyView() }
                    .listRowBackground(Color.tw(.surface))
                LabeledContent("Wersja", value: Self.version)
                    .listRowBackground(Color.tw(.surface))
            } header: {
                TWLabel("Informacje")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.tw(.background))
        .navigationTitle("Ustawienia")
        .navigationBarTitleDisplayMode(.inline)
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
