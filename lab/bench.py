"""Analiza wyciskania z toru talerza (wynik plate_track.py).

Mierzy dla każdego powtórzenia: zakres ruchu, czas opuszczania, pauzę na klatce,
czas i prędkość wyciskania (średnia = MCV, szczytowa) oraz sprawdza kryteria IPF
mierzalne z wideo:
  - pauza: gryf nieruchomy na klatce (sędzia daje komendę "Press" dopiero wtedy),
  - zapadanie się gryfu w klatkę po zatrzymaniu (sinking),
  - ruch gryfu w dół w trakcie wyciskania,
  - powrót do wyprostu (wysokość jak po zdjęciu gryfu).
Kryteriów niewidocznych z boku (pośladki na ławce, stopy, komendy) nie oceniamy.

Użycie: uv run bench.py cache/<nazwa>.plate.npz [--plate-mm 450]
"""
import argparse
from dataclasses import dataclass, field
from pathlib import Path

import matplotlib
import numpy as np
from scipy.signal import find_peaks, savgol_filter

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

OUT = Path(__file__).parent / "out"

STILL_V = 0.04      # m/s: poniżej tego gryf uznajemy za nieruchomy
MAX_V = 2.0         # m/s: szybciej gryf przy wyciskaniu się nie porusza -> błąd śledzenia
PAUSE_TOL_M = 0.008 # pauza = czas, gdy gryf jest w promieniu 8 mm od najniższego punktu
# IPF nie podaje czasu pauzy w sekundach: gryf ma być nieruchomy, zanim sędzia da komendę "Press".
# Poniższe progi są NASZE (praktyka zawodów: komenda pada zwykle po ~0,5-1 s), nie z przepisów.
PAUSE_RED_S = 0.20  # krótsza = na zawodach praktycznie pewny brak komendy
PAUSE_OK_S = 0.50   # dłuższa = bezpieczna pauza
DIP_M = 0.010       # spadek gryfu > 1 cm w trakcie wyciskania = ruch w dół (dyskwalifikacja IPF)
SINK_M = 0.010      # zapadnięcie > 1 cm po zatrzymaniu


@dataclass
class Rep:
    n: int
    t_bottom: float
    rom_m: float
    ecc_s: float
    pause_s: float
    con_s: float
    mcv: float
    peak_v: float
    t_peak_v: float
    stick_cm: float | None = None   # wysokość zacięcia nad klatką
    stick_pct: float | None = None  # jako % zakresu ruchu
    stick_v: float | None = None    # minimalna prędkość w zacięciu
    issues: list = field(default_factory=list)

    @property
    def verdict(self):
        reds = [i for i in self.issues if i.startswith("CZERWONE")]
        return "CZERWONE" if reds else "BIAŁE"


def smooth_segments(x, win):
    """Savitzky-Golay osobno na każdym ciągłym fragmencie (bez NaN)."""
    y = np.full_like(x, np.nan)
    i = 0
    while i < len(x):
        if np.isnan(x[i]):
            i += 1
            continue
        j = i
        while j < len(x) and not np.isnan(x[j]):
            j += 1
        seg = x[i:j]
        y[i:j] = savgol_filter(seg, win, 2) if len(seg) > win else seg
        i = j
    return y


def tracker_glitches(cx, fps, max_jump_px=5.0, max_len_s=0.4):
    """Fragmenty, w których tracker przeskoczył na inny obiekt.

    Gryf nie przesuwa się w poziomie o > max_jump_px między klatkami (przy 60 fps i skali
    ~3 mm/px to > 0,8 m/s w bok). Fragment między skokiem "tam" a skokiem "z powrotem"
    (krótszy niż max_len_s) oznaczamy jako błędny.
    """
    bad = np.zeros(len(cx), bool)
    dx = np.diff(cx)
    jumps = np.where(np.abs(np.nan_to_num(dx)) > max_jump_px)[0]
    max_len = int(max_len_s * fps)
    for a in jumps:
        later = jumps[(jumps > a) & (jumps <= a + max_len)]
        for b in later:
            if np.sign(dx[b]) != np.sign(dx[a]):  # skok z powrotem
                bad[a + 1:b + 1] = True
                break
    return bad


def analyze(path: Path, plate_mm: float):
    # allow_pickle niepotrzebne: plik zawiera tylko tablice liczbowe
    d = np.load(path)
    fps = float(d["fps"])
    p = d["plate"]
    r_px = float(d["r"])
    m_per_px = plate_mm / 1000 / (2 * r_px)

    cx, cy = p[:, 0].copy(), p[:, 1].copy()
    # odrzucanie chwilowych przeskoków trackera na inny obiekt
    bad = tracker_glitches(cx, fps * 1.0)
    cy[bad] = np.nan
    # krótkie dziury (do 0,4 s) uzupełniamy liniowo; ruch gryfu jest płynny
    idx = np.arange(len(cy))
    ok = ~np.isnan(cy)
    filled = np.interp(idx, idx[ok], cy[ok])
    gap = ~ok
    for i in np.where(gap)[0]:
        lo = i
        while lo > 0 and gap[lo]:
            lo -= 1
        hi = i
        while hi < len(cy) - 1 and gap[hi]:
            hi += 1
        if hi - lo <= 0.4 * fps:
            cy[i] = filled[i]

    win = int(0.07 * fps) | 1
    cy_s = smooth_segments(cy, win)
    # poziom odniesienia: pierwsza sekunda, w której talerz jest śledzony (zwykle gryf na stojakach)
    first = int(np.argmax(~np.isnan(cy_s))) if (~np.isnan(cy_s)).any() else 0
    rack_px = np.nanmedian(cy_s[first:first + int(1.0 * fps)])
    h = (rack_px - cy_s) * m_per_px          # wysokość względem stojaków, w górę dodatnio
    v = np.gradient(h) * fps

    hh = np.nan_to_num(h, nan=np.nanmax(h))
    bottoms, _ = find_peaks(-hh, prominence=0.15, distance=int(0.8 * fps))

    reps = []
    for n, b in enumerate(bottoms, 1):
        lo = bottoms[n - 2] if n > 1 else max(0, b - int(4 * fps))
        hi = bottoms[n] if n < len(bottoms) else min(len(h) - 1, b + int(4 * fps))
        if np.isnan(h[lo:b]).all() or np.isnan(h[b:hi]).all() or np.isnan(h[b]):
            continue
        top0 = lo + int(np.nanargmax(h[lo:b]))
        top1 = b + int(np.nanargmax(h[b:hi]))
        # powtórzenie zaczyna się i kończy z gryfem nad stojakami (po zdjęciu)
        if h[top0] < 0.03 or h[top1] < 0.03 or np.isnan(h[top0:top1 + 1]).any():
            continue

        # pauza: gryf w promieniu PAUSE_TOL_M od najniższego punktu
        p0 = p1 = b
        while p0 > top0 and h[p0 - 1] - h[b] < PAUSE_TOL_M:
            p0 -= 1
        while p1 < top1 and h[p1 + 1] - h[b] < PAUSE_TOL_M:
            p1 += 1
        pause = (p1 - p0 + 1) / fps

        # początek opuszczania: ostatnia klatka przed dołem, gdy gryf był jeszcze nieruchomo u góry
        e0 = p0
        while e0 > top0 and v[e0 - 1] < -STILL_V / 2:
            e0 -= 1
        # koniec wyciskania: gryf wraca na górę (1 cm od najwyższego punktu po powtórzeniu).
        # Nie używamy "prędkość ~0", bo przy zacięciu (sticking point) gryf prawie staje w połowie.
        c1 = p1
        while c1 < top1 and h[c1] < h[top1] - 0.01:
            c1 += 1
        con_s = (c1 - p1) / fps
        rom = h[c1] - h[b]
        if rom < 0.15:
            continue  # szum przy zdejmowaniu/odkładaniu, nie powtórzenie
        if np.nanmax(np.abs(v[e0:c1 + 1])) > MAX_V:
            continue  # fizycznie niemożliwa prędkość = tracker zgubił talerz
        mcv = (h[c1] - h[p1]) / con_s if con_s > 0 else float("nan")
        k_peak = p1 + int(np.nanargmax(v[p1:c1 + 1]))

        rep = Rep(n=len(reps) + 1, t_bottom=b / fps, rom_m=rom, ecc_s=(p0 - e0) / fps, pause_s=pause,
                  con_s=con_s, mcv=mcv, peak_v=float(v[k_peak]), t_peak_v=(k_peak - p1) / fps)

        # zacięcie (sticking point): po pierwszym szczycie prędkości gryf wyraźnie zwalnia,
        # zanim dojdzie do końcowego hamowania przy wyproście
        L = c1 - p1
        if L > 0.3 * fps:
            # prędkość wygładzona w oknie ~0,15 s, żeby pojedyncze klatki nie udawały zacięcia
            wv = int(0.15 * fps) | 1
            vs = savgol_filter(np.nan_to_num(v), wv, 1)
            vc = vs[p1:c1 + 1]
            k_pk = int(np.nanargmax(vc[: max(2, int(0.4 * L))]))
            # szukamy zacięcia tylko do 80% wysokości ruchu; wyżej to normalne hamowanie przy wyproście
            above = np.where(h[p1:c1 + 1] >= h[b] + 0.8 * rom)[0]
            k_end = int(above[0]) if len(above) else int(0.8 * L)
            if k_end > k_pk + 2:
                k_min = k_pk + int(np.nanargmin(vc[k_pk:k_end]))
                reaccel = np.nanmax(vc[k_min:]) - vc[k_min] > 0.05
                if vc[k_min] < 0.5 * vc[k_pk] and reaccel:
                    rep.stick_cm = (h[p1 + k_min] - h[b]) * 100
                    rep.stick_pct = rep.stick_cm / (rom * 100) * 100
                    rep.stick_v = float(vc[k_min])

        # --- kryteria IPF ---
        if pause < PAUSE_RED_S:
            rep.issues.append(f"CZERWONE: pauza tylko {pause:.2f} s; na zawodach sędzia nie da komendy „Press”")
        elif pause < PAUSE_OK_S:
            rep.issues.append(f"UWAGA: pauza {pause:.2f} s; na zawodach może być za krótka (bezpiecznie ≥ {PAUSE_OK_S} s)")
        # zapadanie się: gryf zatrzymał się (|v| < STILL_V), a potem zjechał niżej o > SINK_M
        # tylko przy klatce (do 10 cm nad dołem) i po faktycznym opuszczaniu, nie u góry przed ruchem
        fast = [k for k in range(e0, b) if v[k] < -0.15]
        k_from = fast[0] if fast else b
        stops = [k for k in range(k_from, b)
                 if abs(v[k]) < STILL_V and SINK_M < h[k] - h[b] < 0.10]
        if stops:
            sink = h[stops[0]] - h[b]
            rep.issues.append(f"CZERWONE: gryf zatrzymał się i zapadł o {sink * 100:.1f} cm przed wyciskaniem")
        # ruch w dół w trakcie wyciskania
        seg = h[p1:c1 + 1]
        dip = float(np.nanmax(np.maximum.accumulate(seg) - seg)) if len(seg) else 0.0
        if dip > DIP_M:
            rep.issues.append(f"CZERWONE: gryf opadł o {dip * 100:.1f} cm w trakcie wyciskania")
        # wyprost: końcowa wysokość vs wysokość przed opuszczaniem
        short = h[e0] - h[c1]
        if short > 0.05:
            rep.issues.append(f"UWAGA: gryf skończył {short * 100:.1f} cm niżej niż zaczął; sprawdź wyprost łokci")
        reps.append(rep)

    return dict(fps=fps, h=h, v=v, cx=p[:, 0], cy=cy_s, m_per_px=m_per_px, reps=reps)


def report(name, res):
    reps = res["reps"]
    print(f"\n== {name} ==")
    print(f"skala: {res['m_per_px'] * 1000:.2f} mm/px")
    if not reps:
        print("nie znaleziono powtórzeń")
        return
    for r in reps:
        print(f"\nPowtórzenie {r.n} (dół w {r.t_bottom:.2f} s) -> {r.verdict}")
        print(f"  zakres ruchu:        {r.rom_m * 100:.1f} cm")
        print(f"  opuszczanie:         {r.ecc_s:.2f} s")
        print(f"  pauza na klatce:     {r.pause_s:.2f} s")
        print(f"  wyciskanie:          {r.con_s:.2f} s")
        print(f"  średnia prędkość:    {r.mcv:.2f} m/s")
        print(f"  prędkość szczytowa:  {r.peak_v:.2f} m/s ({r.t_peak_v:.2f} s od startu wyciskania)")
        if r.stick_cm is not None:
            print(f"  zacięcie:            {r.stick_cm:.0f} cm nad klatką ({r.stick_pct:.0f}% zakresu), "
                  f"prędkość spada do {r.stick_v:.2f} m/s")
        for i in r.issues:
            print(f"  - {i}")
    if len(reps) > 1:
        v0 = max(r.mcv for r in reps)
        print(f"\nspadek prędkości w serii: {(v0 - reps[-1].mcv) / v0 * 100:.0f}%")


def plot(name, res):
    OUT.mkdir(exist_ok=True)
    fps = res["fps"]
    t = np.arange(len(res["h"])) / fps
    fig, ax = plt.subplots(2, 1, figsize=(11, 5.5), sharex=True)
    ax[0].plot(t, res["h"] * 100, lw=1.2)
    ax[0].set_ylabel("wysokość gryfu [cm]\n(0 = stojaki)")
    ax[1].plot(t, res["v"], lw=1.2)
    ax[1].axhline(0, color="k", lw=0.5)
    ax[1].set_ylabel("prędkość [m/s]")
    ax[1].set_xlabel("czas [s]")
    for r in res["reps"]:
        c = "tab:red" if r.verdict == "CZERWONE" else "tab:green"
        for a in ax:
            a.axvline(r.t_bottom, color=c, alpha=0.4)
        ax[0].annotate(f"#{r.n} {r.mcv:.2f} m/s", (r.t_bottom, r.rom_m * -100 + np.nanmax(res["h"]) * 100),
                       color=c)
    if res["reps"]:
        t0 = res["reps"][0].t_bottom - 6
        t1 = res["reps"][-1].t_bottom + 4
        ax[0].set_xlim(max(0, t0), t1)
    fig.suptitle(name)
    fig.tight_layout()
    out = OUT / f"{name}.png"
    fig.savefig(out, dpi=90)
    print(f"\nwykres: {out}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("plate", type=Path)
    ap.add_argument("--plate-mm", type=float, default=450)
    args = ap.parse_args()
    name = args.plate.name.replace(".plate.npz", "")
    res = analyze(args.plate, args.plate_mm)
    report(name, res)
    plot(name, res)


if __name__ == "__main__":
    main()
