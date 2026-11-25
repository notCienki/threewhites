# ThreeWhites – laboratorium (prototyp w Pythonie)

Prototyp analizy bojów na Macu. Tu sprawdzamy algorytmy na prawdziwych nagraniach,
zanim trafią do aplikacji w Swifcie.

## Wyciskanie: jak uruchomić

```bash
cd lab
# 1. śledzenie talerza; --init x,y,r = środek i promień talerza w 1. klatce (przy szer. 540 px)
uv run plate_track.py ../nagrania/wyciskanie/<plik>.MOV --init 91,527,80
# 2. analiza (raport w terminalu + wykres w out/)
uv run bench.py cache/<plik>.plate.npz
# 3. wideo z nałożoną analizą (out/<plik>_analiza.mp4)
uv run overlay.py cache/<plik>.plate.npz
```

## Jak to działa

- **Śledzimy talerz, nie ciało.** Model sylwetki (YOLO11-pose, `extract_pose.py`) z kąta
  „skos od nóg” gubi ręce zawodnika i myli je z rękami asekurującego. Talerz jest duży,
  kontrastowy i porusza się razem z gryfem.
- **Skala z talerza:** średnica talerza 25/20 kg wg IPF = 450 mm. Pionowa średnica w obrazie
  nie zależy od obrotu kamery w poziomie, więc działa także ze skosu.
- **Dopasowanie wzorca (NCC)** z wąskim oknem w poziomie, bo przy kilku identycznych
  talerzach na gryfie tracker przeskakiwał między nimi.
- **Filtry błędów:** przeskoki w poziomie > 5 px/klatkę (fizycznie niemożliwe) są
  usuwane i interpolowane; „powtórzenia” z prędkością > 2 m/s są odrzucane.

## Co mierzymy

Zakres ruchu, czas opuszczania, pauza (gryf w promieniu 8 mm od dołu), czas wyciskania,
średnia prędkość wyciskania (MCV), prędkość szczytowa, zacięcie (sticking point:
zwolnienie po pierwszym szczycie prędkości i ponowne przyspieszenie).

Kontrole IPF mierzalne z wideo: pauza, zapadnięcie gryfu po zatrzymaniu, ruch gryfu w dół
w trakcie wyciskania. Progi czasu pauzy (0,2 s / 0,5 s) są nasze; IPF wymaga tylko, żeby gryf
był nieruchomy przed komendą „Press”.

## Automatyczne znajdowanie talerza (`auto_plate.py`)

YOLOE (model z opisem słownym) proponuje kandydatów co 1 s; każdego śledzimy zgrubnie
i wybieramy ten, który robi duży ruch pionowy, ma eliptyczny obrys, nie leży na człowieku
i jest potwierdzany przez detekcje wzdłuż trajektorii. Stan na 25.11.2026: poprawny wybór
w ~10–14 z 16 nagrań zależnie od ustawień; reguły są kruche, bo YOLOE słabo zna talerze
(zwłaszcza widziane z przodu/krawędzią). Docelowo: własny detektor (YOLO11n) trenowany na
klatkach opisanych automatycznie przez zweryfikowany tracker, eksport do Core ML.

## Znane ograniczenia

- Gdy automat zawiedzie, pozycję talerza podajemy ręcznie (`--init`, `--start-frame`).
- Prędkość szczytowa jest zawyżana przez drgania końca gryfu przy ciężkich bojach;
  wiarygodna jest średnia prędkość (MCV).
- Ze skosu poziomy tor gryfu jest zniekształcony perspektywą; do toru w poziomie potrzebne
  jest nagranie z czystego boku.
- Nie oceniamy: wyprostu łokci, pośladków na ławce, stóp, komend.
