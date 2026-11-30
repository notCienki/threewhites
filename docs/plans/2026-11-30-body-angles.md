# Sylwetka i kąty w powtórzeniu — plan implementacji

**Goal:** Na ekranie powtórzenia ten sam film pokazuje do wyboru tor gryfu albo sylwetkę z kątami (kolano, biodro, pochylenie tułowia; w wyciskaniu łokieć). Pod filmem wykres kątów zsynchronizowany z odtwarzaniem i karta „Ciało” z kątami w kluczowych chwilach oraz wskazówkami.

**Architecture:** Poza liczona w `ThreeWhitesKit` w trakcie analizy (w obu trybach), sekwencyjnym dekodowaniem klatek, ~15 klatek/s w oknie każdego powtórzenia. Zapisywana z serią jako `RepAnalysis.body` (opcjonalne — stare serie dekodują się bez zmian). Kąty, chwile i wskazówki liczone z zapisanej sylwetki (czyste funkcje, testy). Widoki w `ios/App`, wykres Swift Charts.

**Decyzje (właściciel: „jeden film z przełącznikiem”, resztę zostawił mi):**
- Przełącznik `Tor | Ciało` nad filmem, przejście nakładek płynnym przenikaniem (bez animacji przy Reduce Motion).
- Sylwetka strony bliższej kamerze: głowa–bark–biodro–kolano–kostka i bark–łokieć–nadgarstek; etykiety kątów przy stawach. Punkty między próbkami interpolowane w czasie; przerwa > 0,2 s albo brak stawu = nic nie rysujemy (bez zgadywania).
- Kąty: kolano (biodro–kolano–kostka), biodro (bark–biodro–kolano), tułów (od pionu), łokieć (bark–łokieć–nadgarstek, tylko wyciskanie). Wygładzanie medianą z 3 próbek.
- Chwile: start, dół (przysiad, wyciskanie), zacięcie (klatka najmniejszej prędkości w fazie koncentrycznej), lockout.
- Wskazówki: „Biodra uciekają przed barkami” (przysiad, martwy: tułów pochyla się ≥ 8° w pierwszej 1/3 drogi gryfu w górę), „Pozycja startowa inna niż w 1. powtórzeniu” (tułów na starcie różni się ≥ 8°).
- Wykres: linie kątów w czasie, pionowa kreska = chwila filmu; przeciąganie po wykresie przewija film.
- Kolory serii: kolano `zoneFast`, biodro `zoneHeavy`, tułów `plateGreen`, łokieć `text`.

## Global Constraints

- Jak w `docs/plans/2026-11-26-app.md`: iOS 26, tylko frameworki Apple, TDD dla Kit/Core, widoki: build bez ostrzeżeń, commity krótkie po angielsku.
- Analiza serii może wydłużyć się najwyżej o kilka sekund na iPhonie 12 Pro.

## Tasks

1. **Kolorowe klatki po kolei** — `VideoFrameReader.readOriented(frames:)` sekwencyjnie dekoduje wybrane klatki dla Vision (zamiast generatora obrazu na każdą klatkę).
2. **Sylwetka powtórzenia** — `BodyFrame`, `BodyTrack`, ekstrakcja w `LiftAnalyzer` (wspólna z werdyktem IPF), zapis w `RepAnalysis.body`; test zgodności dekodowania starych serii.
3. **Kąty i chwile** — `BodyAngles` (seria kątów, wygładzanie, przerwy), `BodyMoments` (start/dół/zacięcie/lockout).
4. **Wskazówki** — `BodyInsights` (biodra przed barkami, zmiana pozycji startowej).
5. **Nakładka sylwetki i przełącznik** w `RecordingCard`.
6. **Wykres kątów** zsynchronizowany z filmem + karta „Ciało” w `RepDetailView`.
7. **Audyt** — przegląd diffu, nagrania regresyjne, zrzuty ekranu.
