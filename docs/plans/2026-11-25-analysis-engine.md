# Analysis Engine (ThreeWhitesKit) — plan implementacji

**Goal:** Pakiet `ThreeWhitesKit`, który z pliku wideo serii wylicza tor gryfu, powtórzenia, metryki i werdykt IPF dla przysiadu, wyciskania i martwego ciągu — w całości na urządzeniu, z pewnością per kryterium.

**Architecture:** Czysty pakiet Swift bez UI, testowany `swift test` na Macu. Warstwy: odczyt klatek (AVFoundation) → znalezienie talerza (Vision + ruch) → precyzyjne śledzenie (dopasowanie wzorca, Accelerate) → czyszczenie trajektorii → segmentacja serii i powtórzeń → metryki → kryteria IPF z toru gryfu i z sylwetki (Vision body pose) → werdykt. Logika liczbowa testowana na danych syntetycznych i na trajektoriach wyeksportowanych z prototypu (`lab/`). Aplikacja (kamera, ekrany, historia) to osobny, drugi plan.

**Tech Stack:** Swift 6.4, Swift Testing, AVFoundation, Vision, Accelerate (vDSP/vImage), CoreGraphics; Python (lab) tylko do eksportu danych referencyjnych.

**Spec:** `docs/design/2026-11-25-analysis-engine.md` (lokalnie), przepisy: `docs/design/ipf-rules-2026.md` (lokalnie).

## Global Constraints

- iOS 26.0 / macOS 26.0; zero zależności zewnętrznych; wyłącznie frameworki Apple; żadnych bibliotek AGPL/płatnych.
- Analiza wyłącznie na urządzeniu, zero kodu sieciowego.
- Kod, nazwy i komentarze po angielsku; minimum komentarzy; czysty kod; teksty dla użytkownika (powody werdyktu) po polsku w katalogu `Localizable.xcstrings` pakietu.
- Ścisłe TDD: test, uruchomienie (musi nie przejść), implementacja, uruchomienie. Nigdy nie poprawiać testu pod kod.
- Commity: krótkie, po angielsku, bez wzmianek o narzędziach AI. Po każdym zadaniu audyt różnic (poprawność, czystość, bezpieczeństwo).
- Jednostki: metry, sekundy, m/s; skala `metersPerPixel = plateDiameterMeters / (2 × promień talerza w px)`; domyślna średnica 0,45 m.
- Klatki analizowane w szerokości 540 px (po obrocie); progi w pikselach podane dla 540 px.
- Progi z prototypu: przeskok trackera > 5 px/klatkę w poziomie; uzupełnianie dziur ≤ 0,4 s; wygładzanie Savitzky–Golay okno 0,07 s rząd 2; prędkość > 2,0 m/s = błąd śledzenia; powtórzenie wymaga zakresu ≥ 0,15 m; pauza = gryf w promieniu 8 mm od dołu; ruch w dół > 1 cm = spalone; zapadnięcie > 1 cm po zatrzymaniu (do 10 cm nad dołem) = spalone; zacięcie: prędkość (wygładzona 0,15 s) < 50 % pierwszego szczytu i ponowne przyspieszenie > 0,05 m/s, tylko do 80 % zakresu.
- Pauza (wyciskanie): < 0,20 s spalone; 0,20–0,50 s zaliczone z adnotacją „Pauza na granicy”; ≥ 0,50 s zaliczone.
- Kryteria z sylwetki tylko przy widoku z boku; w przeciwnym razie „nieocenione” z powodem „Kamera nie z boku”.

## Review Focus

1. **Seria w filmie z podejściem, ustawianiem i odkładaniem** (oraz druga osoba w kadrze): powtórzenia liczą się tylko w obrębie serii — test w Task 4 (fixture 6737: 2 powtórzenia właściciela + 1 innej osoby w osobnej serii).
2. **Nagranie pionowe i poziome, 30 i 60 kl./s**: odczyt klatek z poprawnym obrotem i znacznikami czasu — test w Task 8.
3. **Brak talerza / talerz nieruchomy w tle**: silnik zwraca prośbę o stuknięcie zamiast zgadywać — test w Task 10.
4. **Talerz mniejszy niż 45 cm**: zakres ruchu odbiega > 15 % od typowego → przeliczona skala i obniżona pewność — test w Task 5.
5. **Spalona próba (6771) i bój z zacięciem (6742)**: werdykt czerwony z powodu „ruch gryfu w dół” tylko gdy gryf naprawdę opada, nie przy zacięciu — testy w Task 6 (fixtures).

---

### Task 1: Pakiet `ThreeWhitesKit`, przeniesienie `Lift`, dane referencyjne z prototypu

**Files:**
- Create: `ios/ThreeWhitesKit/Package.swift`, `ios/ThreeWhitesKit/Sources/ThreeWhitesKit/Model/Lift.swift`, `.../Model/Trajectory.swift`, `.../Resources/Localizable.xcstrings`
- Modify: `ios/ThreeWhitesDesign/Package.swift` (zależność od `../ThreeWhitesKit`), usuń `ios/ThreeWhitesDesign/Sources/ThreeWhitesDesign/Model/Lift.swift`, dodaj `import ThreeWhitesKit` tam, gdzie używany jest `Lift`
- Create: `lab/export_fixtures.py`; Output: `ios/ThreeWhitesKit/Tests/ThreeWhitesKitTests/Fixtures/*.json`
- Test: `ios/ThreeWhitesKit/Tests/ThreeWhitesKitTests/FixtureTests.swift`

**Interfaces:**
- Produces:
  - `public enum Lift: String, CaseIterable, Codable, Sendable { case squat, bench, deadlift; var displayName: String }` (przeniesione bez zmian, teksty w katalogu Kit).
  - `public struct TrackedPoint: Equatable, Sendable { public let x: Double; public let y: Double; public let score: Double }`
  - `public struct Trajectory: Equatable, Sendable { public let fps: Double; public let frameWidth: Int; public let plateRadiusPx: Double; public let points: [TrackedPoint?] }` (jeden element na klatkę, `nil` = zgubiony).
  - Test helper `Fixture.load(_ name: String) -> Trajectory` w `Tests/ThreeWhitesKitTests/Support/Fixture.swift`.
- Fixtures (JSON `{fps, frameWidth, plateRadiusPx, points:[[x,y,score]|null]}`): `bench-6739`, `bench-6742`, `bench-6765`, `bench-6771`, `bench-6878`, `bench-6737` (z `lab/cache/*.plate.npz`).

- [ ] **Step 1:** `lab/export_fixtures.py`: dla każdego pliku z listy zapisz JSON jak wyżej (`r` z npz jako `plateRadiusPx`, NaN → `null`, liczby zaokrąglone do 2 miejsc). Run `cd lab && uv run export_fixtures.py ../ios/ThreeWhitesKit/Tests/ThreeWhitesKitTests/Fixtures` → 6 plików.
- [ ] **Step 2: Failing tests** (`FixtureTests.swift`):
```swift
@Test func fixtureLoadsWithFrameRate() { let t = Fixture.load("bench-6739"); #expect(t.fps == 60); #expect(t.plateRadiusPx == 80); #expect(t.points.count == 2606) }
@Test func liftNamesMovedToKit() { #expect(Lift.deadlift.displayName == "Martwy ciąg") }
```
- [ ] **Step 3:** `cd ios/ThreeWhitesKit && swift test` → FAIL (brak typów).
- [ ] **Step 4:** Implement Package (iOS 26/macOS 26, `defaultLocalization: "pl"`, zasoby `Resources` i `Tests/.../Fixtures` jako `.copy`), typy, przeniesienie `Lift`.
- [ ] **Step 5:** `swift test` w obu pakietach → PASS (Design: 59/59 bez zmian).
- [ ] **Step 6:** Commit: `Add ThreeWhitesKit package with trajectory model and fixtures`

---

### Task 2: Czyszczenie trajektorii i skala

**Files:** Create `.../Signal/SavitzkyGolay.swift`, `.../Signal/TrajectoryCleaner.swift`; Test `.../TrajectoryCleanerTests.swift`

**Interfaces:**
- Consumes: `Trajectory`.
- Produces:
  - `enum SavitzkyGolay { static func smooth(_ x: [Double], window: Int, order: Int) -> [Double]; static func derivative(_ x: [Double], window: Int, order: Int, dt: Double) -> [Double] }` (okno nieparzyste; brzegi: dopasowanie wielomianu na pierwszym/ostatnim oknie).
  - `public struct BarSignal: Sendable { public let fps: Double; public let metersPerPixel: Double; public let height: [Double?]; public let velocity: [Double?]; public let horizontal: [Double?] }` (wysokość w m względem pierwszej śledzonej sekundy, w górę dodatnio; `nil` gdzie brak danych).
  - `public enum TrajectoryCleaner { public static func signal(from t: Trajectory, plateDiameterMeters: Double = 0.45) -> BarSignal }` — kolejno: usunięcie przeskoków (skok |Δx| > 5 px·(frameWidth/540) tam i z powrotem w ≤ 0,4 s → `nil`), uzupełnienie dziur ≤ 0,4 s liniowo, wygładzanie SG (okno `Int(0.07·fps) | 1`, rząd 2) na każdym ciągłym odcinku, prędkość z pochodnej SG, punkty z |v| > 2,0 m/s → `nil`.

- [ ] **Step 1: Failing tests**
```swift
@Test func smoothingKeepsPolynomial() { let x = (0..<50).map { Double($0 * $0) }; let s = SavitzkyGolay.smooth(x, window: 7, order: 2); #expect(zip(x, s).allSatisfy { abs($0 - $1) < 1e-6 }) }
@Test func constantSpeedGivesConstantVelocity() { /* bar rising 0.5 m/s, plate r=80px → 0.45/160 m/px */ let sig = TrajectoryCleaner.signal(from: linearTrajectory(speed: 0.5, fps: 60)); #expect(sig.velocity.compactMap { $0 }.allSatisfy { abs($0 - 0.5) < 0.01 }) }
@Test func shortGlitchIsRemovedAndFilled() { /* 5 frames jump 18 px sideways */ let sig = TrajectoryCleaner.signal(from: glitchTrajectory()); #expect(sig.height.allSatisfy { $0 != nil }); #expect(sig.velocity.compactMap { $0 }.allSatisfy { abs($0) < 0.05 }) }
@Test func longGapStaysEmpty() { let sig = TrajectoryCleaner.signal(from: gapTrajectory(seconds: 0.6)); #expect(sig.height.contains { $0 == nil }) }
@Test func shortGapIsFilled() { #expect(TrajectoryCleaner.signal(from: gapTrajectory(seconds: 0.3)).height.allSatisfy { $0 != nil }) }
@Test func scaleFromPlate() { #expect(abs(TrajectoryCleaner.signal(from: Fixture.load("bench-6739")).metersPerPixel - 0.0028125) < 1e-9) }
```
(generatory trajektorii w `Tests/.../Support/SyntheticTrajectories.swift`).
- [ ] **Step 2:** `swift test` → FAIL. **Step 3:** Implement (SG przez rozwiązanie najmniejszych kwadratów na Accelerate lub jawne współczynniki z macierzy Vandermonde'a). **Step 4:** PASS.
- [ ] **Step 5:** Commit: `Add trajectory cleaning and Savitzky-Golay filter`

---

### Task 3: Powtórzenia i fazy (wszystkie boje)

**Files:** Create `.../Analysis/RepSegmenter.swift`; Test `.../RepSegmenterTests.swift`

**Interfaces:**
- Consumes: `BarSignal`, `Lift`.
- Produces: `public struct RepPhases: Equatable, Sendable { public let start: Int; public let turn: Int; public let pauseStart: Int; public let pauseEnd: Int; public let end: Int }` (indeksy klatek; `turn` = dół dla przysiadu/wyciskania, góra dla martwego; dla martwego `pauseStart == pauseEnd == turn`); `public enum RepSegmenter { public static func reps(in s: BarSignal, lift: Lift) -> [RepPhases] }`.
  - Przysiad, wyciskanie: minima wysokości o wyrazistości ≥ 0,15 m; start = początek opuszczania (prędkość < −0,02 m/s), koniec = powrót do 1 cm od najwyższego punktu po powtórzeniu (nie „prędkość ≈ 0” — zacięcie); pauza = ciąg klatek w promieniu 8 mm od dołu.
  - Martwy: maksima wysokości o wyrazistości ≥ 0,15 m; start = oderwanie od podłogi (prędkość > 0,02 m/s), koniec = zatrzymanie u góry (|v| < 0,04 m/s przez 0,1 s); powtórzenie kończy się przed kolejnym oderwaniem.
  - Odrzucane: zakres < 0,15 m, |v| > 2 m/s w powtórzeniu, dziury w obrębie powtórzenia.

- [ ] **Step 1: Failing tests**
```swift
@Test func threeBenchRepsFromSyntheticSet() { #expect(RepSegmenter.reps(in: syntheticBenchSet(reps: 3, rom: 0.41, pause: 0.6), lift: .bench).count == 3) }
@Test func benchPauseMeasured() { let r = RepSegmenter.reps(in: syntheticBenchSet(reps: 1, rom: 0.41, pause: 0.6), lift: .bench)[0]; #expect(abs(Double(r.pauseEnd - r.pauseStart + 1) / 60 - 0.6) < 0.05) }
@Test func deadliftRepsStartFromFloor() { #expect(RepSegmenter.reps(in: syntheticDeadliftSet(reps: 2, rom: 0.55), lift: .deadlift).count == 2) }
@Test func grindingRepEndsAtTopNotAtSlowdown() { let s = syntheticBenchSet(reps: 1, rom: 0.41, pause: 0.1, stallAtFraction: 0.33); let r = RepSegmenter.reps(in: s, lift: .bench)[0]; #expect(s.height[r.end]! > s.height[r.turn]! + 0.39) }
@Test func fixture6739IsOneRep() { #expect(RepSegmenter.reps(in: TrajectoryCleaner.signal(from: Fixture.load("bench-6739")), lift: .bench).count == 1) }
@Test func fixture6765IsSetOfEight() { #expect(RepSegmenter.reps(in: TrajectoryCleaner.signal(from: Fixture.load("bench-6765")), lift: .bench).count >= 8) }
```
- [ ] **Step 2:** FAIL. **Step 3:** Implement (wyszukiwanie szczytów z wyrazistością — własna funkcja `peaks(_:minProminence:minDistance:)`). **Step 4:** PASS.
- [ ] **Step 5:** Commit: `Add rep segmentation for squat, bench and deadlift`

---

### Task 4: Segmentacja serii

**Files:** Create `.../Analysis/SetSegmenter.swift`; Test `.../SetSegmenterTests.swift`

**Interfaces:**
- Consumes: `[RepPhases]`, `BarSignal`.
- Produces: `public enum SetSegmenter { public static func sets(_ reps: [RepPhases], in s: BarSignal) -> [[RepPhases]] }` — nowa seria, gdy przerwa między końcem a startem kolejnego powtórzenia > 8 s lub gryf w międzyczasie wrócił na wysokość odłożenia (± 3 cm wysokości z początku nagrania) na > 3 s.

- [ ] **Step 1: Failing tests**
```swift
@Test func longRestSplitsSets() { let s = twoSetsSignal(restSeconds: 30); #expect(SetSegmenter.sets(RepSegmenter.reps(in: s, lift: .bench), in: s).map(\.count) == [3, 2]) }
@Test func normalRepRhythmStaysOneSet() { let s = syntheticBenchSet(reps: 5, rom: 0.4, pause: 0.3); #expect(SetSegmenter.sets(RepSegmenter.reps(in: s, lift: .bench), in: s).count == 1) }
@Test func fixture6737SeparatesOtherLifter() { let s = TrajectoryCleaner.signal(from: Fixture.load("bench-6737")); let sets = SetSegmenter.sets(RepSegmenter.reps(in: s, lift: .bench), in: s); #expect(sets.first?.count == 2); #expect(sets.count == 2) }
```
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit: `Add set segmentation`

---

### Task 5: Metryki powtórzeń i serii, kalibracja skali z zakresu ruchu

**Files:** Create `.../Analysis/RepMetrics.swift`, `.../Analysis/ScaleCalibrator.swift`; Test `.../RepMetricsTests.swift`

**Interfaces:**
- Consumes: `RepPhases`, `BarSignal`.
- Produces:
  - `public struct StickingPoint: Equatable, Sendable { public let heightAboveTurnMeters: Double; public let fractionOfRange: Double; public let minVelocity: Double }`
  - `public struct RepMetrics: Equatable, Sendable { public let rangeMeters: Double; public let eccentricSeconds: Double; public let pauseSeconds: Double; public let concentricSeconds: Double; public let meanVelocity: Double; public let peakVelocity: Double; public let stickingPoint: StickingPoint? }` + `public static func measure(_ r: RepPhases, in s: BarSignal, lift: Lift) -> RepMetrics` (MCV = przemieszczenie / czas fazy koncentrycznej).
  - `public struct SetMetrics: Equatable, Sendable { public let reps: [RepMetrics]; public let velocityLossPercent: Double }` (strata = (najlepsza MCV − ostatnia) / najlepsza × 100; 0 dla jednego powtórzenia).
  - `public enum ScaleCalibrator { public static func calibrated(metersPerPixel: Double, measuredRange: Double, typicalRange: Double?) -> (metersPerPixel: Double, adjusted: Bool) }` — korekta gdy |measured/typical − 1| > 0,15.

- [ ] **Step 1: Failing tests**
```swift
@Test func fixture6739Metrics() { let m = measureFirst("bench-6739"); #expect(abs(m.rangeMeters - 0.41) <= 0.01); #expect(abs(m.meanVelocity - 0.35) <= 0.02); #expect(m.pauseSeconds < 0.2) }
@Test func fixture6742HasStickingPoint() { let m = measureFirst("bench-6742"); #expect(abs(m.meanVelocity - 0.21) <= 0.02); #expect(abs((m.stickingPoint?.heightAboveTurnMeters ?? 0) - 0.14) <= 0.02) }
@Test func fixture6765VelocityDrops() { let set = measureSet("bench-6765"); #expect(set.reps.first!.meanVelocity > 0.24); #expect(set.velocityLossPercent > 60) }
@Test func normalDecelerationIsNotSticking() { #expect(RepMetrics.measure(oneRep(syntheticBenchSet(reps: 1, rom: 0.4, pause: 0.6)), …).stickingPoint == nil) }
@Test func smallerPlateIsRecalibrated() { let c = ScaleCalibrator.calibrated(metersPerPixel: 0.0028, measuredRange: 0.33, typicalRange: 0.41); #expect(c.adjusted); #expect(abs(c.metersPerPixel - 0.0028 * 0.41 / 0.33) < 1e-9) }
@Test func normalRangeKeepsScale() { #expect(!ScaleCalibrator.calibrated(metersPerPixel: 0.0028, measuredRange: 0.40, typicalRange: 0.41).adjusted) }
```
(`measureFirst`/`measureSet` — pomocniki: fixture → signal → reps → metrics.)
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit: `Add rep metrics, set velocity loss and scale calibration`

---

### Task 6: Kryteria IPF z toru gryfu

**Files:** Create `.../Judging/Criterion.swift`, `.../Judging/BarPathCriteria.swift`, katalog tekstów; Test `.../BarPathCriteriaTests.swift`

**Interfaces:**
- Produces:
  - `public enum IPFCriterion: String, CaseIterable, Sendable { case benchMotionlessPause, benchNoSinking, benchNoDownwardPress, benchElbowsBelowShoulders, benchLockout, squatDepth, squatNoDownwardAscent, squatKneesLocked, deadliftNoDownwardBeforeLockout, deadliftKneesLocked, deadliftShouldersBack, deadliftNoThighSupport }`
  - `public enum CriterionOutcome: Equatable, Sendable { case passed(note: String?), failed(reason: String), notAssessed(reason: String) }`
  - `public struct CriterionResult: Equatable, Sendable { public let criterion: IPFCriterion; public let outcome: CriterionOutcome }`
  - `public enum BarPathCriteria { public static func evaluate(_ r: RepPhases, in s: BarSignal, lift: Lift) -> [CriterionResult] }` — wyciskanie: pauza / zapadnięcie / ruch w dół; przysiad: ruch w dół przy wstawaniu (w tym podwójne odbicie); martwy: ruch w dół przed pozycją końcową, z wyjątkiem osiadania w ostatnich 0,3 s, gdy gryf jest ≥ 97 % wysokości końcowej.
  - Teksty (pl): „Pauza za krótka: X s”, „Pauza na granicy”, „Gryf zapadł się o X cm po zatrzymaniu”, „Gryf opadł o X cm w trakcie wyciskania”, „Gryf opadł o X cm podczas wstawania”, „Gryf opadł o X cm przed wyprostem” (liczby przez `TWFormat`-owe zasady: przecinek, bez zbędnych zer — własny formatter w Kit).

- [ ] **Step 1: Failing tests**
```swift
@Test func pauseThresholds() { #expect(outcome(benchPause: 0.1) == .failed(reason: "Pauza za krótka: 0,10 s")); #expect(outcome(benchPause: 0.3) == .passed(note: "Pauza na granicy")); #expect(outcome(benchPause: 0.6) == .passed(note: nil)) }
@Test func downwardPressFails() { #expect(pressOutcome(dipCm: 2) == .failed(reason: "Gryf opadł o 2 cm w trakcie wyciskania")); #expect(pressOutcome(dipCm: 0.5) == .passed(note: nil)) }
@Test func stallIsNotDownward() { #expect(benchCriteria(fixture: "bench-6742").first { $0.criterion == .benchNoDownwardPress }?.outcome == .passed(note: nil)) }
@Test func missedAttemptFails() { if case .failed = benchCriteria(fixture: "bench-6771").first(where: { $0.criterion == .benchNoDownwardPress })?.outcome {} else { Issue.record("6771 should fail on downward movement") } }
@Test func deadliftSettlingAtTopAllowed() { #expect(deadliftOutcome(settleCm: 1.5, atTop: true) == .passed(note: nil)); if case .failed = deadliftOutcome(settleCm: 3, atTop: false) {} else { Issue.record("hitch must fail") } }
@Test func squatDoubleBounceFails() { if case .failed = squatOutcome(bounce: true) {} else { Issue.record("double bounce must fail") } }
```
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit: `Add IPF bar-path criteria`

---

### Task 7: Kryteria IPF z sylwetki i werdykt

**Files:** Create `.../Judging/PoseFrame.swift`, `.../Judging/PoseCriteria.swift`, `.../Judging/IPFJudge.swift`; Test `.../PoseCriteriaTests.swift`, `.../IPFJudgeTests.swift`

**Interfaces:**
- Produces:
  - `public enum Joint: Sendable { case nose, leftEar, rightEar, leftShoulder, rightShoulder, leftElbow, rightElbow, leftWrist, rightWrist, leftHip, rightHip, leftKnee, rightKnee, leftAnkle, rightAnkle }`
  - `public struct PoseFrame: Sendable { public let frameIndex: Int; public let joints: [Joint: CGPoint] }` (obraz 540 px, y w dół; tylko stawy z pewnością ≥ 0,3).
  - `public enum PoseCriteria { public static func isSideView(_ p: PoseFrame) -> Bool; public static func evaluate(lift: Lift, rep: RepPhases, signal: BarSignal, poses: [PoseFrame], barX: Double) -> [CriterionResult] }`
    - widok z boku: |x lewego barku − x prawego| < 0,35 × długość tułowia (bark–biodro);
    - przysiad, głębokość: w klatce `turn` y(biodro) > y(kolano) → zaliczone; margines < 1,5 cm → adnotacja „Głębokość na granicy”;
    - wyprost kolan (przysiad start/koniec, martwy koniec): kąt biodro–kolano–kostka ≥ 170°;
    - wyciskanie: łokcie w `turn` na poziomie lub poniżej barków (y łokcia ≥ y barku); wyprost łokci na końcu: kąt bark–łokieć–nadgarstek ≥ 165°;
    - martwy: barki za projekcją gryfu w klatce `end` — kierunek twarzy ze znaku (x nosa − średnia x uszu); podpieranie na udach: zatrzymanie gryfu ≥ 0,25 s na wysokości między kolanem a biodrem, po którym ruch trwa dalej → spalone;
    - brak widoku z boku lub brak stawów → `notAssessed(reason: "Kamera nie z boku")` / `"Nie widać sylwetki"`.
  - `public enum VerdictColor: Sendable { case white, red, none }`; `public struct RepVerdict: Equatable, Sendable { public let color: VerdictColor; public let criteria: [CriterionResult]; public var failures: [CriterionResult]; public var notAssessed: [CriterionResult] }`; `public enum IPFJudge { public static func verdict(_ criteria: [CriterionResult], trackingConfidence: Double) -> RepVerdict }` — pewność < 0,5 → `.none`; dowolne `failed` → `.red`; inaczej `.white`.

- [ ] **Step 1: Failing tests**
```swift
@Test func squatDepthBelowParallelPasses() { #expect(depth(hipY: 520, kneeY: 500) == .passed(note: nil)) }
@Test func squatAboveParallelFails() { if case .failed = depth(hipY: 470, kneeY: 500) {} else { Issue.record() } }
@Test func frontViewIsNotAssessed() { #expect(depthFrontView() == .notAssessed(reason: "Kamera nie z boku")) }
@Test func benchElbowsMustReachShoulders() { if case .failed = elbows(elbowY: 380, shoulderY: 400) {} else { Issue.record() } }
@Test func lockedKneeAngle() { #expect(kneesLocked(angle: 175) == .passed(note: nil)); if case .failed = kneesLocked(angle: 150) {} else { Issue.record() } }
@Test func deadliftShouldersBehindBar() { #expect(shouldersBack(shoulderX: 240, barX: 260, facingRight: true) == .passed(note: nil)) }
@Test func anyFailureIsRed() { #expect(IPFJudge.verdict([pass, fail, notAssessed], trackingConfidence: 0.9).color == .red) }
@Test func allPassedIsWhiteEvenWithNotAssessed() { #expect(IPFJudge.verdict([pass, notAssessed], trackingConfidence: 0.9).color == .white) }
@Test func lowConfidenceGivesNoVerdict() { #expect(IPFJudge.verdict([pass], trackingConfidence: 0.3).color == .none) }
```
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit: `Add IPF pose criteria and verdict`

---

### Task 8: Odczyt klatek z pliku wideo

**Files:** Create `.../Video/GrayFrame.swift`, `.../Video/VideoFrameReader.swift`; Test `.../VideoFrameReaderTests.swift`, `Support/TestVideo.swift`

**Interfaces:**
- Produces: `public struct GrayFrame: Sendable { public let index: Int; public let time: Double; public let width: Int; public let height: Int; public let pixels: [UInt8] }`; `public struct VideoInfo: Sendable { public let fps: Double; public let frameCount: Int; public let width: Int; public let height: Int }` (po obrocie, przeskalowane do `targetWidth`); `public final class VideoFrameReader { public init(url: URL, targetWidth: Int = 540) async throws; public let info: VideoInfo; public func frames() -> AsyncThrowingStream<GrayFrame, Error>; public func color(at index: Int) async throws -> CGImage }` (AVAssetReader, wyjście 420f, luminancja → skalowanie vImage, obrót z `preferredTransform`).
- Test support: `TestVideo.make(size: CGSize, fps: Int, seconds: Double, portrait: Bool, draw: (Int, CGContext) -> Void) async throws -> URL` (AVAssetWriter, H.264, do katalogu tymczasowego).

- [ ] **Step 1: Failing tests**
```swift
@Test func readsAllFramesWithTimes() async throws { let url = try await TestVideo.make(size: .init(width: 1080, height: 1920), fps: 60, seconds: 1, portrait: false) { _, _ in }; let r = try await VideoFrameReader(url: url); #expect(r.info.fps == 60); #expect(r.info.width == 540); var n = 0; for try await f in r.frames() { #expect(abs(f.time - Double(f.index) / 60) < 0.002); n += 1 }; #expect(n == 60) }
@Test func portraitTransformIsApplied() async throws { let url = try await TestVideo.make(size: .init(width: 1920, height: 1080), fps: 30, seconds: 0.5, portrait: true) { _, _ in }; let r = try await VideoFrameReader(url: url); #expect(r.info.height > r.info.width) }
@Test func brightSquareLandsWhereDrawn() async throws { /* draw white 100x100 square at top-left of 1080-wide frame → pixels at (10,10) in 540-wide frame bright */ }
```
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit: `Add video frame reader`

---

### Task 9: Tracker talerza

**Files:** Create `.../Tracking/PlateTracker.swift`, `.../Tracking/TemplateMatcher.swift`; Test `.../PlateTrackerTests.swift`, `Support/SyntheticFrames.swift`

**Interfaces:**
- Consumes: `GrayFrame`, `Trajectory`, `TrackedPoint`.
- Produces: `public struct PlateSeed: Equatable, Sendable { public let frameIndex: Int; public let center: CGPoint; public let radius: Double }`; `struct TemplateMatcher { static func bestMatch(template: GrayPatch, in window: GrayPatch) -> (offset: CGPoint, score: Double) }` (znormalizowana korelacja wzajemna, szczyt subpikselowy z paraboli); `public enum PlateTracker { public static func track(frames: [GrayFrame], seed: PlateSeed, fps: Double) -> Trajectory }` — śledzenie w obie strony od `seed.frameIndex`; okno ±0,6 r w pionie, ±0,12 r w poziomie; próg dopasowania 0,4; odświeżanie wzorca 5 % przy wyniku > 0,85; wzorzec przycięty do kadru.

- [ ] **Step 1: Failing tests**
```swift
@Test func followsMovingDiskWithSubpixelAccuracy() { let (frames, truth) = SyntheticFrames.movingDisk(path: .sine(amplitude: 120, period: 2), radius: 60, fps: 60, seconds: 3); let t = PlateTracker.track(frames: frames, seed: .init(frameIndex: 0, center: truth[0], radius: 60), fps: 60); #expect(zip(t.points, truth).allSatisfy { p, q in guard let p else { return false }; return hypot(p.x - q.x, p.y - q.y) < 0.5 }) }
@Test func staysOnSeededDiskNextToIdenticalOne() { let (frames, truth) = SyntheticFrames.twinDisks(offset: 22, radius: 60, fps: 60, seconds: 2); let t = PlateTracker.track(frames: frames, seed: .init(frameIndex: 0, center: truth[0], radius: 60), fps: 60); #expect(t.points.compactMap { $0 }.allSatisfy { abs($0.x - truth[0].x) < 6 }) }
@Test func tracksBackwardsFromSeed() { let (frames, truth) = SyntheticFrames.movingDisk(path: .linear(speed: 40), radius: 60, fps: 60, seconds: 2); let t = PlateTracker.track(frames: frames, seed: .init(frameIndex: 60, center: truth[60], radius: 60), fps: 60); #expect(t.points[0] != nil) }
@Test func shortOcclusionRecovers() { /* 8 frames covered by a dark bar → points after occlusion tracked */ }
```
- [ ] **Step 2:** FAIL. **Step 3:** Implement (NCC przez vDSP; wzorzec i okno jako `[Float]`). **Step 4:** PASS. **Step 5:** Commit: `Add subpixel plate tracker`

---

### Task 10: Znajdowanie talerza i pewność

**Files:** Create `.../Detection/PlateCandidateFinder.swift`, `.../Detection/PlateSelector.swift`, `.../Detection/PersonMask.swift`; Test `.../PlateSelectorTests.swift`

**Interfaces:**
- Consumes: `VideoFrameReader`, `PlateTracker`, `GrayFrame`.
- Produces:
  - `public struct PlateCandidate: Equatable, Sendable { public let frameIndex: Int; public let center: CGPoint; public let radius: Double; public let ellipseFit: Double }`
  - `protocol PlateCandidateFinding { func candidates(in frame: GrayFrame, color: CGImage?) throws -> [PlateCandidate] }`; `struct ContourCandidateFinder: PlateCandidateFinding` (Vision `VNDetectContoursRequest` → kontury zamknięte → dopasowanie elipsy; IoU elipsy ≥ 0,8; wysokość ≥ 5 % szerokości kadru; odrzucenie leżących na masce osoby > 50 % z `VNGeneratePersonSegmentationRequest`).
  - `public enum PlateSelection: Equatable, Sendable { case found(PlateSeed, confidence: Double), needsTap(frameIndex: Int) }`; `public enum PlateSelector { public static func select(candidates: [PlateCandidate], frames: [GrayFrame], fps: Double) -> PlateSelection }` — dla każdego kandydata zgrubne śledzenie; wynik = ruch pionowy (w średnicach) × pokrycie × potwierdzenie × √r; wymagany ruch ≥ 0,35 średnicy i potwierdzenie ≥ 0,3; pewność < 0,6 lub brak kandydata → `needsTap(frameIndex:)` (klatka z największą liczbą kandydatów albo środkowa).

- [ ] **Step 1: Failing tests** (logika wyboru na kandydatach syntetycznych, bez Vision)
```swift
@Test func movingPlateBeatsStaticBackgroundPlate() { let (frames, _) = SyntheticFrames.movingAndStaticDisk(); let c = [cand(atMoving: 0), cand(atStatic: 0)]; if case .found(let seed, _) = PlateSelector.select(candidates: c, frames: frames, fps: 60) { #expect(seed.center == c[0].center) } else { Issue.record() } }
@Test func noCandidatesAsksForTap() { #expect(PlateSelector.select(candidates: [], frames: SyntheticFrames.empty(), fps: 60) == .needsTap(frameIndex: 0)) }
@Test func onlyStaticPlateAsksForTap() { if case .needsTap = PlateSelector.select(candidates: [cand(atStatic: 0)], frames: SyntheticFrames.movingAndStaticDisk().frames, fps: 60) {} else { Issue.record() } }
@Test func contourFinderFindsDrawnDisk() throws { let f = SyntheticFrames.diskFrame(radius: 80); #expect(try ContourCandidateFinder().candidates(in: f, color: nil).contains { abs($0.radius - 80) < 6 }) }
```
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit: `Add plate detection with tap fallback`

---

### Task 11: Sylwetka z Vision

**Files:** Create `.../Pose/PoseExtractor.swift`; Test `.../PoseExtractorTests.swift`

**Interfaces:**
- Consumes: `VideoFrameReader.color(at:)`, `PoseFrame`, `Joint`.
- Produces: `public enum PoseExtractor { public static func poses(reader: VideoFrameReader, frames: [Int], nearBar: (Int) -> CGPoint?) async throws -> [PoseFrame]; static func lifter(among: [PoseFrame], bar: CGPoint?) -> PoseFrame? }` — `VNDetectHumanBodyPoseRequest`, współrzędne przeliczone na 540 px; zawodnik = osoba, której nadgarstki (wyciskanie) / biodra (przysiad, martwy) są najbliżej gryfu.

- [ ] **Step 1: Failing tests** — `lifter` na syntetycznych `PoseFrame` (dwie osoby; wybrana ta przy gryfie); oraz test lokalny `@Test(.enabled(if: Recordings.available))` uruchamiający ekstrakcję na `nagrania/wyciskanie/2026-10-01_skos-od-nog_IMG_6739.MOV` (klatka dołu): wykryte barki i łokcie.
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit: `Add body pose extraction`

---

### Task 12: Pełna analiza nagrania

**Files:** Create `.../LiftAnalysis.swift`; Test `.../LiftAnalysisTests.swift`, `.../RecordingRegressionTests.swift`

**Interfaces:**
- Consumes: wszystko powyżej.
- Produces:
  - `public enum AnalysisMode: Sendable { case training, ipf }`
  - `public struct AnalysisOptions: Sendable { public var lift: Lift; public var mode: AnalysisMode; public var plateDiameterMeters: Double = 0.45; public var typicalRangeMeters: Double? }`
  - `public struct RepAnalysis: Sendable { public let phases: RepPhases; public let metrics: RepMetrics; public let verdict: RepVerdict? }`; `public struct SetAnalysis: Sendable { public let reps: [RepAnalysis]; public let metrics: SetMetrics; public let timeRange: ClosedRange<Double> }`
  - `public struct AnalysisResult: Sendable { public let sets: [SetAnalysis]; public let trackingConfidence: Double; public let scaleAdjusted: Bool; public let notes: [String] }`
  - `public enum AnalysisOutcome: Sendable { case done(AnalysisResult), needsPlateTap(frameIndex: Int, image: CGImage) }`
  - `public actor LiftAnalyzer { public init(); public func analyze(_ url: URL, options: AnalysisOptions, seed: PlateSeed? = nil, progress: @Sendable (Double) -> Void) async throws -> AnalysisOutcome }` — kolejność: klatki → (seed lub detekcja; `needsTap` przerywa) → tracker → sygnał → kalibracja skali → powtórzenia → serie → metryki → (tryb IPF) kryteria z toru + sylwetka na klatkach `start/turn/end` → werdykty. Pewność śledzenia = udział śledzonych klatek w seriach × średni wynik dopasowania.

- [ ] **Step 1: Failing tests**
```swift
@Test func syntheticVideoEndToEnd() async throws { let url = try await TestVideo.benchLikeDisk(reps: 3); let out = try await LiftAnalyzer().analyze(url, options: .init(lift: .bench, mode: .training), seed: knownSeed) { _ in }; guard case .done(let r) = out else { Issue.record(); return }; #expect(r.sets.first?.reps.count == 3) }
@Test func trainingModeHasNoVerdict() async throws { /* same → verdict == nil */ }
@Test(.enabled(if: Recordings.available)) func recording6739MatchesPrototype() async throws { /* MCV 0,35 ± 0,02, ROM 0,41 ± 0,01, 1 rep */ }
@Test(.enabled(if: Recordings.available)) func recording6771IsRed() async throws { /* ipf mode → verdict .red with benchNoDownwardPress */ }
@Test(.enabled(if: Recordings.available)) func analysisTimeIsMeasured() async throws { /* log seconds for 6739 */ }
```
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit: `Add end-to-end lift analysis`
