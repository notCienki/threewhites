import SwiftUI
import ThreeWhitesDesign

/// What the two modes do, in a few calm sentences.
struct ModesExplanation: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    section("Trening", text: "Pomiary każdego powtórzenia: prędkość, zakres ruchu, pauza, zacięcie, ruch gryfu i spadek prędkości w serii. Bez oceny sędziowskiej — do codziennej pracy.")
                    VStack(alignment: .leading, spacing: 8) {
                        section("Zasady IPF", text: "Te same pomiary plus werdykt każdego powtórzenia według przepisów IPF 2026: pauza na klatce, brak ruchu gryfu w dół, głębokość przysiadu, wyprost kolan i łokci, barki za gryfem w martwym.")
                        HStack(spacing: 12) {
                            LightsView(mode: .verdict([.white, .white, .white]), size: 12).environment(\.twStaticSnapshot, true)
                            Text("trzy białe — zaliczone").twText(.caption).foregroundStyle(Color.tw(.textSecondary))
                        }
                        HStack(spacing: 12) {
                            LightsView(mode: .verdict([.red, .red, .red]), size: 12).environment(\.twStaticSnapshot, true)
                            Text("trzy czerwone — spalone, z powodem zapisanym wprost").twText(.caption).foregroundStyle(Color.tw(.textSecondary))
                        }
                    }
                    section("Ustawienie kamery", text: "Kryteria z sylwetki (głębokość, wyprost, łokcie) są oceniane tylko z nagrania z boku. Z innego kąta zobaczysz je jako nieocenione — z powodem.")
                }
                .padding(20)
            }
            .background(Color.tw(.background))
            .navigationTitle("Tryby")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Gotowe") { dismiss() } }
            }
        }
    }

    private func section(_ title: LocalizedStringKey, text: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            TWLabel(title)
            Text(text).twText(.body).foregroundStyle(Color.tw(.text)).fixedSize(horizontal: false, vertical: true)
        }
    }
}
