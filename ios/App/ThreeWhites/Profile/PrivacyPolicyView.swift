import SwiftUI
import ThreeWhitesDesign

struct PrivacyPolicyView: View {
    private let sections: [(title: LocalizedStringKey, body: LocalizedStringKey)] = [
        ("W skrócie",
         "ThreeWhites działa w całości na Twoim telefonie. Aplikacja nie ma kont, nie łączy się z internetem i nie wysyła nigdzie nagrań ani wyników."),
        ("Nagrania",
         "Nagrania serii zapisują się w Twojej galerii, w albumie „ThreeWhites”. Aplikacja tylko dodaje do niej filmy i odczytuje je do analizy oraz odtwarzania; nigdy niczego z galerii nie usuwa. Bez dostępu do galerii nagrania zostają w aplikacji."),
        ("Wyniki",
         "Historia serii, rekordy i ustawienia są zapisane w pamięci aplikacji na tym telefonie. Usunięcie aplikacji usuwa je razem z nią; nagrania w galerii zostają."),
        ("Uprawnienia",
         "Kamera — nagrywanie serii. Mikrofon — dźwięk w nagraniu. Galeria — zapis i import nagrań. Czujniki ruchu — pomoc w wypoziomowaniu telefonu. Każde z nich możesz w dowolnej chwili wyłączyć w Ustawieniach iOS."),
        ("Analiza",
         "Analiza ruchu (tor gryfu, sylwetka, werdykt) odbywa się na telefonie, narzędziami Apple. Żadne dane nie trafiają do zewnętrznych usług."),
        ("Zmiany",
         "Gdy aplikacja zacznie korzystać z kont lub synchronizacji, ta polityka zostanie zaktualizowana, zanim cokolwiek opuści telefon.")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                    VStack(alignment: .leading, spacing: 6) {
                        TWLabel(section.title)
                        Text(section.body).twText(.body).foregroundStyle(Color.tw(.text))
                    }
                }
                Text("Obowiązuje od 26 listopada 2026.").twText(.caption).foregroundStyle(Color.tw(.textSecondary))
            }
            .padding(20)
        }
        .background(Color.tw(.background))
        .navigationTitle("Polityka prywatności")
        .navigationBarTitleDisplayMode(.inline)
    }
}
