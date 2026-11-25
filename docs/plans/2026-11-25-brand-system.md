# System marki ThreeWhites — plan implementacji

**Goal:** Zbudować pakiet SwiftUI `ThreeWhitesDesign` (tokeny, typografia, logika rekordów, światła, talerz rekordu, wykres, wibracje), aplikację-katalog, ikonę aplikacji i księgę marki — zgodnie z zaakceptowanym projektem.

**Architecture:** Lokalny pakiet Swift w `ios/ThreeWhitesDesign` jest jedynym źródłem prawdy: logika (strefy prędkości, rekordy, sekwencje świateł, wzorce wibracji, formatowanie) to czyste typy testowane `swift test` na Macu; widoki SwiftUI je konsumują. Aplikacja-katalog (`ios/Catalog`, projekt generowany XcodeGen) pokazuje każdy komponent na żywo. Cel `brand-render` (macOS) renderuje komponenty do PNG przez `ImageRenderer` — z tych zrzutów powstaje księga marki.

**Tech Stack:** Swift 6.4, SwiftUI, Swift Testing, Core Haptics, XcodeGen, Icon Composer (Xcode 27.2), iOS deployment target 26.0, macOS 26.0 (testy i rendery).

**Spec:** `docs/design/2026-11-25-brand-system.md` — wykonawca czyta oba dokumenty.

## Global Constraints

- Code, identifiers, comments and commit messages in English; UI copy in Polish via the string catalog.
- Clean code: small focused types and files, no dead code, comments only where the code cannot explain itself.
- Strict TDD: write and run the failing test before the implementation; never adjust a test to fit the code.
- Commits: short, imperative, human-style English subject line; no body unless needed; no mention of AI tools anywhere.
- Security: no secrets in the repo, no network access from the design package, no force-unwraps on external input.
- After each task: audit (review the diff for correctness, clean code and security) before moving on.

- iOS deployment target **26.0** (iPhone 12 Pro musi działać), macOS 26.0 tylko dla testów i renderów.
- Zero zależności zewnętrznych w pakiecie; krój wyłącznie **SF Pro** (systemowy).
- Kolory neutralne dokładnie jak w spec 5.2 (jasny / ciemny „ciepła czerń”); kolory danych `#3A62A8` / `#E3B53B` / `#C8323F` / `#3C7F55` mogą być korygowane **osobno dla motywu** wyłącznie po to, by spełnić kontrast (spec §7), bez zmiany odcienia.
- Kolory talerzy IPF wyłącznie jako znaczenie danych; jedyny akcent marki to białe światło `#FFFFFF`.
- Liczby: duże — SF Pro Condensed Light, wartości — SF Pro Condensed Semibold, zawsze cyfry o stałej szerokości; etykiety SF Pro Semibold 11 pt, wersaliki, rozstrzelenie 1,2; wszystko skalowane Dynamic Type.
- Formatowanie liczb po polsku (przecinek dziesiętny): „0,35 m/s”, „120 kg × 1”, „322,5 kg”.
- Teksty bez wykrzykników i emotek; wszystkie teksty UI w `Localizable.xcstrings` (pl).
- Talerze rekordów tylko dla 1, 2, 3, 5 powtórzeń; talerz raz zdobyty nigdy nie znika; rekord = ciężar ściśle większy od dotychczasowego dla tej liczby powtórzeń.
- „Ogranicz ruch”: brak sekwencji i drżenia, stany pokazywane od razu; wibracje zostają.
- Kontrast: tekst ≥ 4,5:1, elementy graficzne danych ≥ 3:1 (WCAG 2.2) w obu motywach.

## Review Focus

1. **Największy rozmiar tekstu (AX5):** duże liczby i wiersze wartości nie są ucinane — wiersz przechodzi w układ pionowy (test w Task 6).
2. **„Ogranicz ruch” włączone:** werdykt pokazuje wszystkie trzy światła od razu (opóźnienia 0), bez drżenia; wibracja werdyktu nadal gra (test w Task 3).
3. **Nietypowe ciężary i prędkości:** 322,5 kg, 102,25 kg, 0,05 m/s, 1,2 m/s formatują się poprawnie po polsku; grawer najdłuższego tekstu („MARTWY CIĄG · 322,5 KG × 5”) mieści się na łuku (testy w Task 2 i Task 5).
4. **Polskie znaki w wersalikach graweru i nazwach zawodów** („MARTWY CIĄG”, „MISTRZOSTWA ŚLĄSKA”) — test w Task 2.
5. **Stojak z wieloma talerzami** (np. 30 rekordów w jednym boju) — przewija się poziomo zamiast ściskać talerze (test w Task 5).

---

### Task 1: Pakiet, tokeny kolorów i test kontrastu

**Files:**
- Create: `ios/ThreeWhitesDesign/Package.swift`
- Create: `ios/ThreeWhitesDesign/Sources/ThreeWhitesDesign/Tokens/Palette.swift`
- Create: `ios/ThreeWhitesDesign/Sources/ThreeWhitesDesign/Tokens/Contrast.swift`
- Test: `ios/ThreeWhitesDesign/Tests/ThreeWhitesDesignTests/PaletteTests.swift`

**Interfaces:**
- Produces:
  - `struct RGB: Equatable { let r, g, b: Double; init(hex: UInt32) }`
  - `enum TWTheme { case light, dark }`
  - `enum TWColorToken: CaseIterable { case background, surface, text, textSecondary, line, lightOff, lightOn, zoneFast, zoneHeavy, zoneNearFailure, plateGreen }`
  - `enum TWPalette { static func rgb(_ token: TWColorToken, _ theme: TWTheme) -> RGB }`
  - `extension Color { static func tw(_ token: TWColorToken) -> Color }` — adaptacyjny (jasny/ciemny) przez `UIColor`/`NSColor` z dynamicznym providerem.
  - `func contrastRatio(_ a: RGB, _ b: RGB) -> Double` (WCAG 2.2, luminancja względna).
  - Tryb „Zwiększ kontrast” (spec §3): `Color.tw(.textSecondary)` i `Color.tw(.line)` przy `colorSchemeContrast == .increased` używają odpowiednio `.text` i `.textSecondary` (przez `UITraitCollection.accessibilityContrast` w dynamicznym providerze).

- [ ] **Step 1:** `Package.swift`: pakiet `ThreeWhitesDesign`, `platforms: [.iOS(.v26), .macOS(.v26)]`, biblioteka `ThreeWhitesDesign`, cel testów `ThreeWhitesDesignTests`, `defaultLocalization: "pl"`.

- [ ] **Step 2: Write the failing tests** (`PaletteTests.swift`, Swift Testing)

```swift
@Test func neutralTokensMatchSpec() {
    #expect(TWPalette.rgb(.background, .light) == RGB(hex: 0xF7F4EE))
    #expect(TWPalette.rgb(.surface, .light) == RGB(hex: 0xEFEAE1))
    #expect(TWPalette.rgb(.text, .light) == RGB(hex: 0x17150F))
    #expect(TWPalette.rgb(.textSecondary, .light) == RGB(hex: 0x6B6357))
    #expect(TWPalette.rgb(.background, .dark) == RGB(hex: 0x12100C))
    #expect(TWPalette.rgb(.surface, .dark) == RGB(hex: 0x1D1A15))
    #expect(TWPalette.rgb(.text, .dark) == RGB(hex: 0xF3EFE7))
    #expect(TWPalette.rgb(.textSecondary, .dark) == RGB(hex: 0x9C9384))
    #expect(TWPalette.rgb(.lightOn, .light) == RGB(hex: 0xFFFFFF))
}
@Test func knownContrastRatio() {   // czarny na białym = 21:1
    #expect(abs(contrastRatio(RGB(hex: 0x000000), RGB(hex: 0xFFFFFF)) - 21) < 0.01)
}
@Test(arguments: [TWTheme.light, .dark]) func textMeetsAA(theme: TWTheme) {
    for bg in [TWColorToken.background, .surface] {
        #expect(contrastRatio(TWPalette.rgb(.text, theme), TWPalette.rgb(bg, theme)) >= 4.5)
        #expect(contrastRatio(TWPalette.rgb(.textSecondary, theme), TWPalette.rgb(bg, theme)) >= 4.5)
    }
}
@Test(arguments: [TWTheme.light, .dark]) func dataColorsMeetGraphicsContrast(theme: TWTheme) {
    for z in [TWColorToken.zoneFast, .zoneHeavy, .zoneNearFailure] {
        #expect(contrastRatio(TWPalette.rgb(z, theme), TWPalette.rgb(.background, theme)) >= 3.0)
    }
}
```

- [ ] **Step 3:** Run `cd ios/ThreeWhitesDesign && swift test` → FAIL (typy nie istnieją).
- [ ] **Step 4:** Implement `Palette.swift` i `Contrast.swift`. Wartości neutralne z Global Constraints. Kolory danych start od wartości ze spec; jeśli `dataColorsMeetGraphicsContrast` nie przechodzi (spodziewane: żółty w jasnym), przyciemnij/rozjaśnij tylko jasność danego koloru w danym motywie do pierwszej wartości spełniającej 3:1 i zapisz tę wartość w komentarzu przy tokenie.
- [ ] **Step 5:** `swift test` → PASS.
- [ ] **Step 6:** Commit: `git add ios/ThreeWhitesDesign && git commit -m "Add design package with color tokens"`

---

### Task 2: Typografia, formatowanie liczb i grawer

**Files:**
- Create: `ios/ThreeWhitesDesign/Sources/ThreeWhitesDesign/Tokens/Typography.swift`
- Create: `ios/ThreeWhitesDesign/Sources/ThreeWhitesDesign/Format/TWFormat.swift`
- Create: `ios/ThreeWhitesDesign/Sources/ThreeWhitesDesign/Model/Lift.swift`
- Create: `ios/ThreeWhitesDesign/Sources/ThreeWhitesDesign/Resources/Localizable.xcstrings`
- Test: `ios/ThreeWhitesDesign/Tests/ThreeWhitesDesignTests/FormatTests.swift`

**Interfaces:**
- Produces:
  - `enum Lift: String, CaseIterable, Codable { case squat, bench, deadlift; var displayName: String }` → „Przysiad”, „Wyciskanie”, „Martwy ciąg”.
  - `enum TWFormat { static func velocity(_ mps: Double) -> String; static func weight(_ kg: Double) -> String; static func set(kg: Double, reps: Int) -> String; static func seconds(_ s: Double) -> String; static func centimeters(_ m: Double) -> String; static func engravingDate(_ d: Date) -> String; static func upper(_ s: String) -> String }`
  - `enum TWTextStyle { case metricHero, metricValue, body, label, caption }` + `extension View { func twText(_ style: TWTextStyle) -> some View }` — hero: SF Pro Condensed Light, relativeTo `.largeTitle`, bazowo 82 pt; value: Condensed Semibold relativeTo `.title3` 19 pt; label: Semibold 11 pt relativeTo `.caption2`, `.tracking(1.2)`, `.textCase(.uppercase)`; liczby z `.monospacedDigit()`.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func velocityPolish() { #expect(TWFormat.velocity(0.35) == "0,35 m/s"); #expect(TWFormat.velocity(0.05) == "0,05 m/s"); #expect(TWFormat.velocity(1.2) == "1,20 m/s") }
@Test func weights() { #expect(TWFormat.weight(120) == "120 kg"); #expect(TWFormat.weight(322.5) == "322,5 kg"); #expect(TWFormat.weight(102.25) == "102,25 kg") }
@Test func setText() { #expect(TWFormat.set(kg: 120, reps: 1) == "120 kg × 1") }
@Test func secondsAndCm() { #expect(TWFormat.seconds(0.08) == "0,08 s"); #expect(TWFormat.centimeters(0.41) == "41 cm") }
@Test func engravingDate() { #expect(TWFormat.engravingDate(date(2027, 3, 14)) == "14.03.2027") }
@Test func polishUppercase() { #expect(TWFormat.upper("Martwy ciąg") == "MARTWY CIĄG"); #expect(TWFormat.upper("Mistrzostwa Śląska") == "MISTRZOSTWA ŚLĄSKA") }
@Test func liftNames() { #expect(Lift.deadlift.displayName == "Martwy ciąg") }
```
(`date(_:_:_:)` — pomocnik w pliku testów, kalendarz gregoriański, strefa `Europe/Warsaw`.)

- [ ] **Step 2:** `swift test --filter FormatTests` → FAIL.
- [ ] **Step 3:** Implement. Formatowanie przez `FormatStyle` z `Locale(identifier: "pl_PL")`; ciężar: 0–2 miejsca po przecinku bez zbędnych zer; prędkość zawsze 2 miejsca; `upper` z `uppercased(with: Locale(identifier: "pl_PL"))`. Teksty `displayName` przez `String(localized:bundle: .module)`.
- [ ] **Step 4:** `swift test` → PASS.
- [ ] **Step 5:** Commit: `"Add typography and number formatting"`

---

### Task 3: Logika domenowa — strefy prędkości, sekwencje świateł, rekordy, wibracje

**Files:**
- Create: `ios/ThreeWhitesDesign/Sources/ThreeWhitesDesign/Model/VelocityZone.swift`
- Create: `ios/ThreeWhitesDesign/Sources/ThreeWhitesDesign/Model/Lights.swift`
- Create: `ios/ThreeWhitesDesign/Sources/ThreeWhitesDesign/Model/RecordBook.swift`
- Create: `ios/ThreeWhitesDesign/Sources/ThreeWhitesDesign/Haptics/HapticPattern.swift`
- Create: `ios/ThreeWhitesDesign/Sources/ThreeWhitesDesign/Haptics/HapticPlayer.swift` (`#if os(iOS)`, Core Haptics)
- Test: `.../Tests/ThreeWhitesDesignTests/{VelocityZoneTests,LightsTests,RecordBookTests,HapticTests}.swift`

**Interfaces:**
- Consumes: `Lift`, `TWFormat` (Task 2).
- Produces:
  - `enum VelocityZone { case fast, heavy, nearFailure }`; `struct VelocityThresholds { var heavyBelow: Double; var nearFailureBelow: Double; static let defaultBench = VelocityThresholds(heavyBelow: 0.30, nearFailureBelow: 0.20) }`; `func zone(for mps: Double, _ t: VelocityThresholds) -> VelocityZone`; `extension VelocityZone { var color: TWColorToken }`.
  - `enum LightState { case off, white, red }`; `enum LightsMode: Equatable { case idle, scanning, verdict([LightState]), trainingDone, struggling, record }`.
  - `struct LightStep: Equatable { let delay: Double; let index: Int; let state: LightState }`; `enum LightsTimeline { static let stepInterval = 0.35; static func verdict(_ states: [LightState], reduceMotion: Bool) -> [LightStep] }`.
  - `struct LiftEntry { let lift: Lift; let weightKg: Double; let reps: Int; let date: Date; let meetName: String? }`; `struct RecordPlate: Identifiable, Equatable { let id: UUID; let lift: Lift; let weightKg: Double; let reps: Int; let date: Date; let meetName: String?; var engravingTop: String; var engravingBottom: String }`; `enum RecordBook { static let plateReps: Set<Int> = [1, 2, 3, 5]; static func plates(from history: [LiftEntry]) -> [RecordPlate] }`.
  - `struct HapticEvent: Equatable { let time: Double; let intensity: Float; let sharpness: Float }`; `enum HapticPattern { static func verdict(lightCount: Int = 3) -> [HapticEvent]; static let fail: [HapticEvent]; static let record: [HapticEvent]; static let trainingDone: [HapticEvent] }`; `@MainActor final class HapticPlayer { static let shared; func play(_ events: [HapticEvent]) }` (no-op na macOS / bez obsługi haptyki).

- [ ] **Step 1: Write the failing tests**

```swift
// VelocityZoneTests
@Test func zones() { let t = VelocityThresholds.defaultBench
  #expect(zone(for: 0.52, t) == .fast); #expect(zone(for: 0.29, t) == .heavy); #expect(zone(for: 0.18, t) == .nearFailure)
  #expect(VelocityZone.nearFailure.color == .zoneNearFailure) }

// LightsTests
@Test func verdictIsSequential() {
  #expect(LightsTimeline.verdict([.white, .white, .red], reduceMotion: false) ==
    [LightStep(delay: 0, index: 0, state: .white), LightStep(delay: 0.35, index: 1, state: .white), LightStep(delay: 0.70, index: 2, state: .red)]) }
@Test func verdictReduceMotionIsInstant() {
  #expect(LightsTimeline.verdict([.white, .red, .white], reduceMotion: true).allSatisfy { $0.delay == 0 }) }

// RecordBookTests
@Test func historyNeverRemovesPlates() {   // 120×1 w marcu, 120×5 w czerwcu
  let p = RecordBook.plates(from: [e(.bench, 120, 1, "2027-03-14"), e(.bench, 120, 5, "2027-06-02")])
  #expect(p.map { "\($0.weightKg)x\($0.reps)" } == ["120.0x1", "120.0x5"]) }
@Test func equalWeightIsNotRecord() { #expect(RecordBook.plates(from: [e(.bench,120,1,"2027-03-14"), e(.bench,120,1,"2027-04-01")]).count == 1) }
@Test func onlyEligibleReps() { #expect(RecordBook.plates(from: [e(.squat,150,4,"2027-01-01"), e(.squat,140,8,"2027-01-02")]).isEmpty) }
@Test func unsortedInputSortedByDate() {
  let p = RecordBook.plates(from: [e(.bench,125,1,"2027-05-01"), e(.bench,120,1,"2027-03-14")])
  #expect(p.map(\.weightKg) == [120, 125]) }
@Test func engraving() {
  let p = RecordBook.plates(from: [e(.deadlift, 322.5, 5, "2027-03-14")])[0]
  #expect(p.engravingTop == "MARTWY CIĄG · 322,5 KG × 5"); #expect(p.engravingBottom == "14.03.2027 · REKORD") }
@Test func meetNameReplacesRekord() {
  let p = RecordBook.plates(from: [e(.bench, 130, 1, "2027-10-10", meet: "Mistrzostwa Śląska")])[0]
  #expect(p.engravingBottom == "10.10.2027 · MISTRZOSTWA ŚLĄSKA") }

// HapticTests
@Test func verdictHapticsMatchLights() { #expect(HapticPattern.verdict().map(\.time) == [0, 0.35, 0.70]) }
```
(`e(...)` — pomocnik w pliku testów tworzący `LiftEntry`.)

- [ ] **Step 2:** `swift test` → FAIL.
- [ ] **Step 3:** Implement. `RecordBook.plates`: sortuj po dacie; dla każdej pary (bój, powtórzenia ∈ `plateReps`) trzymaj najlepszy ciężar; nowy talerz tylko gdy ciężar > najlepszy; wynik w kolejności chronologicznej. Grawer przez `TWFormat.upper` / `weight` / `engravingDate`. `HapticPlayer` na iOS: `CHHapticEngine`, zdarzenia `.hapticTransient`; tworzenie silnika leniwie, błędy ignorowane (brak haptyki ≠ błąd aplikacji).
- [ ] **Step 4:** `swift test` → PASS.
- [ ] **Step 5:** Commit: `"Add velocity zones, light timeline, record book and haptics"`

---

### Task 4: `LightsView` — trzy światła z charakterem

**Files:**
- Create: `ios/ThreeWhitesDesign/Sources/ThreeWhitesDesign/Components/LightsView.swift`
- Create: `ios/ThreeWhitesDesign/Sources/ThreeWhitesDesign/Tokens/Motion.swift`
- Test: `.../Tests/ThreeWhitesDesignTests/RenderTests.swift`

**Interfaces:**
- Consumes: `LightsMode`, `LightsTimeline`, `HapticPattern`, `HapticPlayer`, `Color.tw`.
- Produces: `public struct LightsView: View { public init(mode: LightsMode, size: CGFloat = 26, playsHaptics: Bool = true) }` (rozmiary 8–32 pt: małe jako znak w nagłówku i werdykt w miniaturze w historii — spec 6.1; podążanie za przewijaniem to zadanie ekranów aplikacji, nie tego etapu); `enum TWMotion { static let ignite: Animation; static let settle: Animation; static func respecting(_ a: Animation, reduceMotion: Bool) -> Animation? }`; pomocniki testowe w `Tests/ThreeWhitesDesignTests/RenderSupport.swift`: `@MainActor func renderPNG<V: View>(_ v: V, scheme: ColorScheme, size: CGSize) -> Data?` oraz `func samplePlate() -> RecordPlate` (Wyciskanie 120 kg × 1, 14.03.2027).

Zachowania (spec 5.1 + 6.1): `idle` — zgaszone, rzadkie mrugnięcie (co 6–10 s, losowo, jedno światło na 120 ms); `scanning` — jasność płynie lewo→prawo w pętli 1,6 s; `verdict` — zapalanie wg `LightsTimeline.verdict`, każde z wibracją; czerwone gaśnie miękko na czerwono; `trainingDone` — trzy razem, jeden miękki puls + `HapticPattern.trainingDone`; `struggling` — drżenie ±1 pt, 12 Hz; `record` — biały rozbłysk (skala 1→1,15→1, 0,5 s). Jasny motyw: obrys `line` 1 pt; ciemny: neutralna poświata białego, promień 6, krycie 0,18 (bez koloru). Przy `accessibilityReduceMotion`: brak pętli, drżenia i sekwencji (stan końcowy od razu). VoiceOver: etykieta np. „Werdykt: dwa białe, jedno czerwone”.

- [ ] **Step 1: Write the failing tests**

```swift
@Test(arguments: [ColorScheme.light, .dark]) func lightsRender(scheme: ColorScheme) {
  #expect(renderPNG(LightsView(mode: .verdict([.white, .white, .red]), playsHaptics: false), scheme: scheme, size: .init(width: 160, height: 50)) != nil) }
@Test func lightsAccessibilityLabel() { #expect(LightsView.accessibilityText(for: .verdict([.white, .white, .red])) == "Werdykt: dwa białe, jedno czerwone") }
```
- [ ] **Step 2:** `swift test --filter RenderTests` → FAIL.
- [ ] **Step 3:** Implement (`TimelineView` dla pętli; `.animation(TWMotion.respecting(...))`; `static func accessibilityText(for:) -> String`).
- [ ] **Step 4:** `swift test` → PASS.
- [ ] **Step 5:** Commit: `"Add LightsView"`

---

### Task 5: Talerz rekordu i stojak rekordów

**Files:**
- Create: `.../Components/RecordPlateView.swift`, `.../Components/RecordRackView.swift`, `.../Components/ArcText.swift`
- Test: `.../Tests/ThreeWhitesDesignTests/PlateTests.swift`

**Interfaces:**
- Consumes: `RecordPlate`, `RecordBook`, `Lift`, `HapticPattern.record`; w testach `renderPNG` i `samplePlate` (Task 4).
- Produces: `public struct RecordPlateView: View { public init(plate: RecordPlate, diameter: CGFloat = 220, reveal: Bool = false) }`; `public struct RecordRackView: View { public init(plates: [RecordPlate], onSelect: (RecordPlate) -> Void) }`; `struct ArcText: View { init(_ text: String, radius: CGFloat, fontSize: CGFloat, centerAngle: Angle) }` + `static func fittingFontSize(text: String, radius: CGFloat, maxArc: Angle, preferred: CGFloat) -> CGFloat`.

Wygląd (spec 5.4): matowa biel (gradient radialny `#FFFFFF`→`#E7E1D6`), wypukła krawędź, szczotkowana stalowa tuleja z otworem w kolorze tła, grawer po łuku u góry (`engravingTop`) i u dołu (`engravingBottom`), trzy małe światła u góry. `reveal: true` — jedna animacja: chłodny biały błysk (krycie 0→0,85→0 w 0,4 s) + skala 0,82→1,03→1 + `HapticPattern.record`; potem bez poświaty. Stojak: trzy sekcje (Przysiad / Wyciskanie / Martwy ciąg), talerze z boku (prostokąty zaokrąglone, wysokość maleje z kolejnością), poziome przewijanie w sekcji; stuknięcie → `onSelect`.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func longestEngravingFitsArc() {   // ≤ 160° łuku na talerzu 220 pt, czcionka ≥ 9 pt
  let size = ArcText.fittingFontSize(text: "MARTWY CIĄG · 322,5 KG × 5", radius: 88, maxArc: .degrees(160), preferred: 13)
  #expect(size >= 9) }
@Test func rackWithManyPlatesKeepsPlateWidth() {
  #expect(RecordRackView.plateWidth(count: 30) == RecordRackView.plateWidth(count: 3)) }   // przewijanie zamiast ściskania
@Test(arguments: [ColorScheme.light, .dark]) func plateRenders(scheme: ColorScheme) {
  #expect(renderPNG(RecordPlateView(plate: samplePlate()), scheme: scheme, size: .init(width: 240, height: 240)) != nil) }
```
- [ ] **Step 2:** `swift test --filter PlateTests` → FAIL.
- [ ] **Step 3:** Implement (`ArcText`: litery jako osobne `Text` obracane wzdłuż łuku; szerokość liter z `NSString.size(withAttributes:)`/`UIFont`; `static func plateWidth(count:) -> CGFloat` stałe 16 pt).
- [ ] **Step 4:** `swift test` → PASS.
- [ ] **Step 5:** Commit: `"Add record plate and record rack"`

---

### Task 6: Wykres powtórzeń, wiersz wartości, karta, etykieta

**Files:**
- Create: `.../Components/RepVelocityChart.swift`, `.../Components/MetricRow.swift`, `.../Components/TWCard.swift`, `.../Components/TWLabel.swift`
- Test: `.../Tests/ThreeWhitesDesignTests/ComponentTests.swift`

**Interfaces:**
- Consumes: `VelocityZone`, `VelocityThresholds`, `TWFormat`, `twText`, `Color.tw`.
- Produces: `public struct RepVelocityChart: View { public init(velocities: [Double], thresholds: VelocityThresholds = .defaultBench) }` (słupek na powtórzenie, wysokość względem maksimum serii, kolor strefy, numer pod słupkiem; jeden słupek przy singlu; VoiceOver: „Powtórzenie 1: 0,52 m/s, szybko”…); `public struct MetricRow: View { public init(_ title: LocalizedStringKey, value: String); static func usesVerticalLayout(_ size: DynamicTypeSize) -> Bool }` (poziomo; od `.accessibility1` pionowo); `public struct TWCard<Content: View>: View`; `public struct TWLabel: View { public init(_ text: LocalizedStringKey) }`.

- [ ] **Step 1: Write the failing tests**

```swift
@Test func metricRowStacksAtAccessibilitySizes() {
  #expect(MetricRow.usesVerticalLayout(.large) == false); #expect(MetricRow.usesVerticalLayout(.accessibility5) == true) }
@Test func chartBarHeightsRelativeToBest() { #expect(RepVelocityChart.relativeHeights([0.52, 0.26]) == [1.0, 0.5]) }
@Test func chartAccessibility() { #expect(RepVelocityChart.accessibilityText(index: 0, mps: 0.52, .defaultBench) == "Powtórzenie 1: 0,52 m/s, szybko") }
@Test func singleRepOneBar() { #expect(RepVelocityChart.relativeHeights([0.35]) == [1.0]) }
```
- [ ] **Step 2:** `swift test --filter ComponentTests` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** `swift test` → PASS.
- [ ] **Step 5:** Commit: `"Add rep velocity chart, metric row, card and label"`

---

### Task 7: `brand-render` — zrzuty komponentów do księgi marki

**Files:**
- Modify: `ios/ThreeWhitesDesign/Package.swift` (cel wykonywalny `brand-render`, tylko macOS)
- Create: `ios/ThreeWhitesDesign/Sources/BrandRender/main.swift`
- Output: `docs/branding/render/*.png`

**Interfaces:**
- Consumes: wszystkie komponenty z Task 4–6.
- Produces: `swift run brand-render <katalog>` zapisuje (skala 2×, jasny i ciemny): `swiatla-{spoczynek,analiza,werdykt-biale,werdykt-czerwone,trening,rekord}-{jasny,ciemny}.png`, `talerz-{jasny,ciemny}.png`, `stojak-{jasny,ciemny}.png`, `wykres-{jasny,ciemny}.png`, `ekran-wyniku-{jasny,ciemny}.png` (kompozycja jak render z sesji: etykieta, światła, 0,35 m/s, wykres 5 powtórzeń, 3 wiersze, karta rekordu), `kolory.png`, `typografia.png`. Stany animowane renderowane w klatce końcowej.

- [ ] **Step 1:** Implement `main.swift` (wzorzec: `ImageRenderer`, `environment(\.colorScheme)`, zapis PNG jak w renderach z sesji).
- [ ] **Step 2:** Run `cd ios/ThreeWhitesDesign && swift run brand-render ../../docs/branding/render` → 20+ plików PNG, każdy > 5 KB: `ls -la docs/branding/render`.
- [ ] **Step 3:** Obejrzyj `ekran-wyniku-jasny.png` i `ekran-wyniku-ciemny.png` i porównaj z `docs/branding/szkice/motywy-jasny-ciemny.png` — ten sam układ i kolory; popraw rozbieżności w komponentach.
- [ ] **Step 4:** Commit: `"Add brand-render tool"`

---

### Task 8: Aplikacja-katalog na iOS

**Files:**
- Create: `ios/Catalog/project.yml` (XcodeGen), `ios/Catalog/Catalog/CatalogApp.swift`, `ios/Catalog/Catalog/CatalogScreens.swift`
- Generated (nie commitować): `ios/Catalog/Catalog.xcodeproj` — dodaj `ios/Catalog/*.xcodeproj` do `.gitignore`.

**Interfaces:**
- Consumes: pakiet `ThreeWhitesDesign` (lokalna zależność `path: ../ThreeWhitesDesign`).
- Produces: aplikacja „ThreeWhites Katalog” (bundle id `pl.threewhites.catalog`, iOS 26.0): lista sekcji Światła / Talerz i stojak / Wykres / Wiersze i karty / Kolory / Typografia / Ekran wyniku; w każdej sekcji przełączniki stanów (np. tryb świateł, „Wybij rekord”), na pasku: motyw (system/jasny/ciemny), rozmiar tekstu (`.dynamicTypeSize` do `.accessibility5`), „Ogranicz ruch (podgląd)”.

- [ ] **Step 1:** Zainstaluj narzędzia: `brew install xcodegen` i środowisko symulatora `xcodebuild -downloadPlatform iOS` (~8 GB; poinformuj właściciela przed pobraniem). Sprawdź: `xcrun simctl list devices available | grep iPhone` pokazuje urządzenia.
- [ ] **Step 2:** Napisz `project.yml` i ekrany; `cd ios/Catalog && xcodegen generate`.
- [ ] **Step 3:** Build: `xcodebuild -project ios/Catalog/Catalog.xcodeproj -scheme Catalog -destination 'platform=iOS Simulator,name=iPhone 17 Pro' build` (nazwa urządzenia wg listy z Step 1) → `** BUILD SUCCEEDED **`.
- [ ] **Step 4:** Uruchom w symulatorze (`xcrun simctl install/launch`), zrób zrzuty `xcrun simctl io booted screenshot` każdej sekcji w jasnym i ciemnym motywie oraz przy `accessibility5`; obejrzyj: brak ucinania tekstu, światła animują się płynnie, przełącznik „Ogranicz ruch” wyłącza sekwencje.
- [ ] **Step 5:** Commit: `"Add design catalog app"`

---

### Task 9: Ikona aplikacji

**Files:**
- Create: `design/icon/warstwy/{tlo,talerz,tuleja,grawer}.svg`
- Create: `design/icon/ThreeWhites.icon` (Icon Composer)
- Create: `design/icon/podglad/ikona-{1024,180,60}.png`
- Modify: `ios/Catalog/project.yml` (ikona aplikacji)

Wygląd (spec 5.6, szkic `docs/branding/szkice/ikona-v3.html`, wariant „THREE ●●● WHITES”): tło ciepła czerń (gradient `#28241D`→`#110F0B`), biały talerz środek (58, 60) promień 52 w układzie 100×100 wychodzący poza krawędź, linie 46 i 33, stalowa tuleja r 15, otwór r 7, grawer po łuku r 40 „THREE ●●● WHITES” (SF Pro Bold, kolor `#B3A995`). Każdy element na osobnej warstwie (Icon Composer nadaje głębię i warianty jasny/ciemny/przyciemniany/przezroczysty).

- [ ] **Step 1:** Wygeneruj warstwy SVG (1024×1024, grawer zamieniony na krzywe, żeby nie zależał od fontu) i podglądy PNG; obejrzyj `ikona-60.png` — czytelny talerz, nie „płyta CD”.
- [ ] **Step 2:** Złóż `ThreeWhites.icon`: spróbuj zbudować pakiet `.icon` (folder z `icon.json` + `Assets/`) programowo wg formatu z pliku utworzonego w Icon Composer; jeśli format nie jest możliwy do odtworzenia, przygotuj warstwy i poproś właściciela o złożenie w Icon Composer (przeciągnięcie 4 warstw, zapis) — instrukcja krok po kroku.
- [ ] **Step 3:** Podepnij ikonę w katalogu, `xcodegen generate`, build jak w Task 8 Step 3 → sukces; zrzut ekranu głównego symulatora z ikoną w trybie jasnym i ciemnym.
- [ ] **Step 4:** Commit: `"Add app icon"`

---

### Task 10: Księga marki

**Files:**
- Create: `docs/branding/ksiega-marki.html`

Przed pisaniem strony wczytaj skill `artifact-design`. Treść (po polsku): znak i charakter świateł (tabela zachowań ze spec 5.1 + zrzuty stanów), kolory (tokeny jasny/ciemny z wartościami po korektach z Task 1, zasada „kolor = znaczenie”), typografia (style z Task 2), talerz i stojak rekordów (zasady z 5.4), wykres i strefy, ikona (podglądy z Task 9), ruch i wibracje (czasy z Task 3–4, „Ogranicz ruch”), ton tekstów (5.7), czego nie robimy (anty-cele ze spec §2). Obrazy z `docs/branding/render/` i `design/icon/podglad/`.

- [ ] **Step 1:** Napisz stronę; obrazy jako pliki obok strony.
- [ ] **Step 2:** Opublikuj jako prywatny Artifact (pliki obrazów przez `files`), sprawdź, że wszystkie obrazy się ładują.
- [ ] **Step 3:** Commit: `"Add brand book"`
