# ThreeWhites – ustalenia projektu

Osobisty asystent trójboju (SBD) z analizą wideo. Dla mnie i 1–2 znajomych, nie startup.

## Zasady
- Przepisy: **IPF** (głębokość, pauza i komendy w wyciskaniu, lockout, werdykt 3 białe / czerwone).
- Budżet: **za darmo**, jak długo się da. Zaakceptowany koszt: Apple Developer Program (99 USD/rok) na TestFlight dla znajomych.

## Urządzenia
- Ja: iPhone 12 Pro (iOS 26 tak, Apple Intelligence nie; ma LiDAR).
- Kolega 1: iPhone 16 (Apple Intelligence tak).
- Kolega 2: model nieznany.
- Kamera docelowo: DJI Osmo Pocket (import nagrań; podgląd na żywo raczej niemożliwy).
- Serwer: własny VPS Mikrus.

## Architektura
1. Prototyp w Pythonie na Macu (laboratorium, pomiary, trenowanie modeli).
2. Rdzeń `ThreeWhitesKit` w Swifcie (Vision, Core ML, AVFoundation), analiza na urządzeniu.
3. Aplikacja iOS w SwiftUI (iOS 26).
4. Backend: Supabase (darmowy plan) – konta (Sign in with Apple), wyniki, widok trenera/admina przez RLS. Wideo zostaje na telefonach, do Supabase tylko krótkie skompresowane klipy z auto-usuwaniem. Mikrus: cron podtrzymujący projekt Supabase (żeby nie był pauzowany) + zapas na przyszłość.

## Funkcje (zakres)
- Tryb boju wybierany przy nagraniu: **trening** (bez werdyktu sędziowskiego, np. touch-and-go) albo **zawody IPF** (pełna ocena i światła).
- Pomiary: prędkość gryfu, spadek prędkości, tor gryfu, ROM, pauza, głębokość, lockout, tempo.
- Werdykt sędziowski IPF, RPE z prędkości, profil siła–prędkość / e1RM, trendy, dobór podejść.
- Silnik analityczny w kodzie (wszystkie iPhone'y): statystyki, porównania z przeszłością, prognozy (e1RM, profil siła–prędkość, trendy, dobór podejść), wskazówki z reguł opisane gotowymi tekstami.
- Apple Foundation Models tylko jako dodatek na wspierających iPhone'ach (15 Pro+ / 16+): ładniejsze opisy i pytania do „trenera”. Bez zewnętrznych LLM (Gemini odrzucone).
- Integracja z Hevy w aplikacji: przycisk „Połącz z Hevy” → strona ustawień deweloperskich Hevy w aplikacji → wklejenie klucza jednym przyciskiem; klucz tylko w Keychain na telefonie. Wymaga Hevy Pro. Zapas bez Pro: import eksportu CSV z Hevy przez „Udostępnij”.
- Rola trenera/admina: wgląd w dane zawodników.
- Nagrania: import z galerii/plików, nagrywanie w aplikacji, drugi iPhone jako zdalna kamera (Multipeer), AirDrop.

## Nagrywanie (wskazówki)
- Statyw, kamera nieruchoma (Osmo: tryb Lock), 60 fps, całe ciało + talerz w kadrze.
- Przysiad / martwy ciąg: czysty bok, wysokość bioder, 3–4 m.
- Wyciskanie: kamera w osi gryfu (patrzy na talerz „na wprost”), obrócona ~10–15° w stronę nóg, żeby było widać klatkę; wysokość ławki/klatki, 2,5–4 m; cały talerz w kadrze w każdej fazie (nie przy krawędzi); asekurujący nie stoi między kamerą a talerzem.
- Obecne nagrania wyciskania są ze skosu od nóg; brakuje bocznych nagrań przysiadu i martwego ciągu.
