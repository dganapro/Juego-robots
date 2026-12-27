"""E7 · Mezcla los sonidos del juego a partir de grabaciones CC0.

Uso:  python3 tools/audio/mix_sfx.py <carpeta de CC0-Public-Domain-Sounds>
      Con "war" al final rehace solo disparos y espada.
      (requiere numpy, scipy y ffmpeg; la colección: github.com/lavenderdotpet/CC0-Public-Domain-Sounds)

Cada sonido se arma en capas: golpe (transitorio) + cuerpo + grave + cola. Una pieza de metal
pequeña grabada y reproducida más lento suena como una enorme. "Cuerpo" vive en 200-3000 Hz para
que se oiga en el parlante de un celular, que casi no reproduce graves.
Escribe audio/sfx/SFX_<Nombre>.wav y SFX_<Nombre>_2.wav, _3… (variantes que elige MechaAudio).
"""
import os
import subprocess
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "audio", "sfx")
SRC = sys.argv[1] if len(sys.argv) > 1 else "."
rng = np.random.default_rng(23)
used = set()
_cache = {}

DIRS = {
    "W": "warfork-cc0/sounds/weapons/%s.ogg", "K": "kenney_impactsounds/Audio/%s.ogg", "S": "sci-fi-sounds/Audio/%s.ogg",
    "M": "100-CC0-wood-metal-SFX/%s.ogg", "B": "25-CC0-bang-sfx/%s.ogg", "H": "75-cc0-breaking-falling-hit-sfx/bfh1_%s.ogg",
    "L": "30-cc0-sfx-loops/%s.ogg", "F": "50-cc0-sci-fi-sfx/%s.ogg", "P": "bb - Smol Mechanisms (May 2021)/%s.wav",
    "T": "bb - Toolbox Rummaging (Sept 2021)/%s.wav", "N": "bb - Fans and Drones (Jul 2021)/%s.wav",
    "C": "80-CC0-creature-SFX/%s.ogg", "D": "80-CC0-creature-sfx-2/%s.ogg", "J": "Micro Pack - Kitchen Knives/%s.wav",
    "I": "warfork-cc0/sounds/items/%s.ogg",
}


# ------------------------------------------------------------------ herramientas
def rec(key, speed=1.0, start=0.0, dur=None):
    """Grabación 'K:impactMetal_heavy_000' normalizada; speed < 1 = más grave y larga (más grande)."""
    if key not in _cache:
        d, n = key.split(":")
        path = os.path.join(SRC, DIRS[d] % n)
        raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                             capture_output=True, check=True).stdout
        x = np.frombuffer(raw, np.float32).astype(float)
        used.add(DIRS[d] % n)
        _cache[key] = hp(x / (np.abs(x).max() or 1.0), 25)
    x = _cache[key][int(start * SR):]
    if dur is not None:
        x = x[:int(dur * SR)]
    if speed != 1.0:
        n = int(len(x) / speed)
        x = np.interp(np.arange(n) * speed, np.arange(len(x)), x)
    x = x.copy()
    f = min(int(0.004 * SR), len(x) // 4)
    if f and start > 0:
        x[:f] *= np.linspace(0, 1, f)
    f = min(int(0.02 * SR), len(x) // 4)
    if f:
        x[-f:] *= np.linspace(1, 0, f)
    return x / (np.abs(x).max() or 1.0)


def onset(x, thr=0.12, pre=0.002):
    """Recorta el silencio inicial: el golpe suena en el cuadro en que se ve."""
    i = np.argmax(np.abs(x) > thr * np.abs(x).max())
    return x[max(i - int(pre * SR), 0):]


def filt(x, kind, f, order=2):
    return signal.sosfilt(signal.butter(order, f, kind, fs=SR, output="sos"), x)


def hp(x, f):
    return filt(x, "highpass", f)


def lp(x, f):
    return filt(x, "lowpass", f)


def bp(x, a, b):
    return filt(x, "bandpass", [a, b])


def sat(x, drive):
    """Saturación: agrega armónicos, así el grave se 'oye' también en parlantes chicos."""
    return np.tanh(x * drive) / np.tanh(drive)


def decay(x, tau, hold=0.0):
    t = np.arange(len(x)) / SR
    return x * np.exp(-np.maximum(t - hold, 0) / tau)


def fade(x, a=0.0, b=0.0):
    x = x.copy()
    if a:
        n = min(int(a * SR), len(x))
        x[:n] *= np.sin(np.linspace(0, np.pi / 2, n)) ** 2
    if b:
        n = min(int(b * SR), len(x))
        x[-n:] *= np.cos(np.linspace(0, np.pi / 2, n)) ** 2
    return x


def mix(dur, *layers):
    """layers: (inicio s, ganancia, señal)."""
    out = np.zeros(int(dur * SR))
    for at, g, x in layers:
        i = int(at * SR)
        n = min(len(x), len(out) - i)
        if n > 0:
            out[i:i + n] += g * x[:n]
    return out


def noise(dur):
    return rng.standard_normal(int(dur * SR)) * 0.3


def sub(dur, f0, f1, tau, drop=0.05):
    t = np.arange(int(dur * SR)) / SR
    f = f1 + (f0 - f1) * np.exp(-t / drop)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau)


def space(x, size=0.5, wet=0.22, tail=0.35):
    """Eco corto de explanada abierta: da tamaño sin sonar a cueva."""
    n = int(size * SR)
    ir = rng.standard_normal(n) * np.exp(-np.arange(n) / (size * 0.22 * SR))
    ir = lp(hp(ir, 180), 3800)
    ir[:int(0.012 * SR)] = 0
    ir /= np.sqrt((ir ** 2).sum())
    y = np.concatenate([x, np.zeros(int(tail * SR))])
    w = signal.fftconvolve(y, ir)[:len(y)]
    return fade(y + wet * w, 0, 0.08)


def servo(dur, f0, f1, grit=0.35, load=1.0):
    """Motor eléctrico con reductora: sube, sostiene y frena; engranaje grabado encima."""
    n = int(dur * SR)
    t = np.linspace(0, 1, n)
    prof = np.clip(np.minimum(t / 0.22, (1 - t) / 0.28), 0, 1)
    prof = prof * prof * (3 - 2 * prof)
    f = f0 + (f1 - f0) * prof
    f *= 1 + 0.006 * np.sin(2 * np.pi * 23 * t * dur) + 0.004 * lp(rng.standard_normal(n), 30) * 8
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = sum(np.sin(ph * k + k) / k ** 1.15 for k in (1, 2, 3, 5, 7))
    mesh = np.sin(ph * 6.37) * (0.5 + 0.5 * np.sin(ph * 0.5)) * 0.35
    gear = np.resize(rec("P:Cable Coiler 2", 0.55), n)
    gear = bp(gear, 500, 5000) * 1.6
    hiss = bp(rng.standard_normal(n), 1500, 5200) * 0.12
    y = (x * 0.42 + mesh + grit * gear * load + hiss) * (0.12 + 0.88 * prof)
    return fade(lp(sat(y, 1.3), 6500), 0.015, 0.04)


def hydraulic(dur, bright=1.0):
    """Pistón: aire a presión que se abre y se corta."""
    n = int(dur * SR)
    t = np.linspace(0, 1, n)
    x = rng.standard_normal(n)
    a = bp(x, 700, 2600 * bright)
    b = bp(x, 2500, 7000 * bright)
    e = np.clip(t / 0.08, 0, 1) * np.exp(-t * 3.2)
    return (a * 0.8 + b * 0.5 * np.exp(-t * 5)) * e * 0.8


def loop(x, xf=0.25):
    """Cruce de extremos para que el bucle no haga clic."""
    n = int(xf * SR)
    a, b = x[:n], x[-n:]
    w = np.linspace(0, np.pi / 2, n)
    y = x[:-n].copy()
    y[:n] = a * np.sin(w) + b * np.cos(w)
    return y


def phone_rms(x):
    """Sonoridad útil en celular: RMS de la parte más fuerte entre 250 y 6000 Hz."""
    y = bp(x, 250, 6000) ** 2
    w = int(0.05 * SR)
    p = np.convolve(y, np.ones(w) / w, "valid") if len(y) > w else np.array([y.mean()])
    return np.sqrt(p.max())


report = []


def save(name, x, level, is_loop=False):
    """level: sonoridad objetivo (RMS de celular); el limitador suave evita recortes."""
    x = np.asarray(x, float)
    x = x - x.mean() if is_loop else hp(x, 32)
    x = x * (level / max(phone_rms(x), 1e-6))
    pk = np.abs(x).max()
    if pk > 0.95:
        x = np.tanh(x / 0.95 * 1.05) * 0.92 if pk < 2.2 else np.tanh(x * 2.2 / pk) * 0.94
    if not is_loop:
        # Cola: corta donde ya no se oye.
        a = np.abs(x)
        last = len(a) - np.argmax(a[::-1] > 0.004)
        x = fade(x[:min(last + 200, len(x))], 0, 0.03)
    pcm = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    s = np.abs(np.fft.rfft(x)) ** 2
    fr = np.fft.rfftfreq(len(x), 1 / SR)
    report.append((name, len(x) / SR, np.abs(x).max(), phone_rms(x), 100 * s[fr > 250].sum() / s.sum()))


def variants(name, items, level):
    for i, x in enumerate(items):
        save(name if i == 0 else "%s_%d" % (name, i + 1), x, level)


def field(x, wet=0.3, tail=0.9):
    """Eco de campo abierto: el disparo rebota en los edificios lejanos y vuelve opaco."""
    y = np.concatenate([x, np.zeros(int(tail * SR))])
    out = y.copy()
    for at, g, cut in ((0.13, 1.0, 1700), (0.27, 0.7, 1100), (0.46, 0.45, 700)):
        i = int(at * SR)
        out[i:] += wet * g * lp(y, cut)[:len(y) - i]
    return fade(out, 0, 0.25)


# ------------------------------------------------------------------ combate de guerra (12-27)
def war():
    """Cañones y espada con peso: chasquido supersónico + golpe de recámara + cuerpo grave + eco lejano."""
    shots = []
    for i, (b, sp, bolt) in enumerate((("B:shot_01", 0.66, "M:metal_close_01"), ("B:shot_02", 0.62, "H:metal_hit_02"),
                                       ("B:shot_03", 0.6, "M:metal_hit_01"), ("B:shot_01", 0.58, "H:metal_hit_03"))):
        crack = decay(hp(noise(0.05), 1800) * 3, 0.007)
        x = mix(0.4, (0, 0.5, crack), (0, 1.0, sat(onset(rec(b, sp)), 2.4)), (0, 0.7, onset(rec("W:machinegun_fire", 0.7 + 0.04 * i))),
                (0, 1.0, sub(0.2, 210, 62, 0.05)), (0, 0.5, sat(rec("K:impactPlate_heavy_00%d" % i, 0.8), 2)), (0.045, 0.18, onset(rec(bolt, 0.95))))
        shots.append(field(decay(x, 0.12, 0.05), 0.2, 0.35))
    variants("SFX_FirePrimary", shots, 0.21)

    heavy = []
    for c, r, d in (("B:cannon_01", "W:riotgun_fire_strong", "H:rock_falling_01"), ("B:cannon_04", "W:rocket_fire_strong", "H:rock_falling_03"),
                    ("B:cannon_03", "W:gren_strong_explosion1", "H:rock_falling_05")):
        crack = decay(hp(noise(0.09), 1200) * 3, 0.014)
        x = mix(1.7, (0, 0.6, crack), (0, 1.0, sat(onset(rec(c, 0.56)), 2.6)), (0, 0.7, onset(rec(r, 0.62))), (0, 1.2, sub(1.0, 150, 34, 0.26)),
                (0, 0.45, decay(bp(noise(1.2), 180, 1500) * 2, 0.24)), (0.12, 0.1, lp(rec(d, 0.8), 3500)),
                (0.36, 0.26, onset(rec("M:metal_close_01", 0.5))), (0.5, 0.3, onset(rec("M:metal_slam_01", 0.62))), (0.42, 0.14, hydraulic(0.4)))
        heavy.append(field(x, 0.34, 0.9))
    variants("SFX_FireHeavy", heavy, 0.33)

    # Hoja contra blindaje: choque, chirrido que raja la plancha y pedazos que caen.
    cuts = []
    for i, (hit, tear, fall) in enumerate((("K:impactMetal_heavy_001", "M:metal_sheet_02", "H:metal_falling_03"),
                                           ("K:impactMetal_heavy_003", "M:metal_sheet_04", "H:metal_falling_04"),
                                           ("K:impactMetal_heavy_004", "M:metal_sheet_06", "H:metal_falling_05"))):
        grind = bp(rec("J:Big Knife - Unsheath %d" % (1 + i % 2), 0.42), 500, 5200)[:int(0.42 * SR)]
        x = mix(1.1, (0, 1.0, sat(rec(hit, 0.5), 3)), (0, 0.8, sat(rec("K:impactPlate_heavy_00%d" % (i + 1), 0.5), 2.6)), (0, 1.0, sub(0.45, 150, 46, 0.11)),
                (0.02, 0.6, decay(sat(onset(rec(tear, 0.55)), 2.4), 0.22, 0.06)), (0.03, 0.45, fade(sat(grind, 2.5), 0.01, 0.15)), (0.3, 0.16, rec(fall, 0.8)))
        cuts.append(space(x, 0.5, 0.22, 0.25))
    variants("SFX_MetalCut", cuts, 0.28)

    # Hoja contra carne: tajo, golpe sordo y chasquido de huesos y chatarra.
    sh = []
    for i in (1, 2, 3):
        x = mix(0.95, (0, 0.9, onset(rec("W:blade_hitflsh%d" % i, 0.58))), (0, 1.0, sat(rec("K:impactPunch_heavy_00%d" % i, 0.6), 2.8)),
                (0.02, 0.5, onset(rec("H:wood_breaking_0%d" % i, 0.55))), (0, 0.3, decay(onset(rec("M:metal_hit_0%d" % (1 if i == 1 else 3), 0.55)), 0.16)),
                (0, 1.0, sub(0.4, 145, 48, 0.1)))
        sh.append(space(x, 0.4, 0.18, 0.2))
    variants("SFX_SwordHit", sh, 0.27)


# ------------------------------------------------------------------ cuerpo del mecha
def build():
    # Pisada: planta de acero contra asfalto + peso + pistón que recupera.
    steps = []
    for i, (plate, clank, grit, sp) in enumerate([
            ("K:impactPlate_heavy_000", "H:metal_hit_02", "K:footstep_concrete_000", 0.62),
            ("K:impactPlate_heavy_002", "M:metal_sheet_05", "K:footstep_concrete_002", 0.58),
            ("K:impactPlate_heavy_004", "H:metal_hit_04", "K:footstep_concrete_003", 0.66),
            ("K:impactPlate_medium_001", "M:metal_sheet_03", "K:footstep_concrete_001", 0.55)]):
        steps.append(space(mix(0.75,
            (0, 1.0, sat(rec(plate, sp), 2.2)), (0, 0.8, sub(0.4, 130, 52, 0.09)),
            (0.004, 0.55, lp(decay(onset(rec(clank, 0.5)), 0.12), 3200)), (0.01, 0.4, rec(grit, 0.6)),
            (0.13 + 0.01 * i, 0.16, hydraulic(0.26))), 0.4, 0.16, 0.2))
    variants("SFX_Footstep", steps, 0.2)

    land = []
    for plate, slam, deb in (("K:impactPlate_heavy_001", "M:metal_slam_01", "H:rock_falling_01"),
                             ("K:impactPlate_heavy_003", "H:metal_falling_01", "H:rock_falling_03")):
        land.append(space(mix(1.3,
            (0, 1.0, sat(rec(plate, 0.42), 3)), (0, 1.0, sub(0.8, 150, 40, 0.2)), (0.0, 0.8, sat(onset(rec(slam, 0.48)), 2)),
            (0.06, 0.35, lp(rec(deb, 0.7), 4500)), (0.1, 0.3, hydraulic(0.55, 0.9)),
            (0.16, 0.14, servo(0.4, 260, 120))), 0.7, 0.3, 0.3))
    variants("SFX_Landing", land, 0.3)

    # Impacto en el blindaje.
    hits = []
    for a, b in (("K:impactMetal_heavy_001", "H:metal_hit_02"), ("K:impactMetal_medium_000", "M:metal_hit_03"),
                 ("K:impactMetal_heavy_003", "H:metal_hit_03"), ("K:impactMetal_medium_003", "M:metal_sheet_01")):
        hits.append(space(mix(0.7, (0, 1.0, sat(rec(a, 0.7), 2)), (0, 0.8, decay(onset(rec(b, 0.62)), 0.18)),
                              (0, 0.3, lp(rec("W:ric1", 0.8), 5000)), (0, 0.6, sub(0.25, 190, 80, 0.06))), 0.4, 0.2, 0.2))
    variants("SFX_ImpactMetal", hits, 0.24)

    # Propulsor: turbina de verdad (ventilador grande grabado + chorro).
    n = 3.25
    fan = rec("N:Furnace Fan", 1.0, 12, n)
    vent = rec("N:Air Vent", 1.6, 9, n * 1.6)[:int(n * SR)]
    jet = rec("S:thrusterFire_002", 1.0, 0.5, n)
    whine = sum(np.sin(2 * np.pi * np.round(f * (n - 0.25)) / (n - 0.25) * np.arange(int(n * SR)) / SR) * g
                for f, g in ((742, 0.05), (1486, 0.03), (2231, 0.018)))
    m = min(len(fan), len(vent), len(jet), len(whine))
    thr = lp(sat(jet[:m] * 1.1 + bp(fan[:m], 80, 1500) * 0.6 + hp(vent[:m], 300) * 0.5 + bp(noise(n)[:m], 350, 3200) * 0.55, 1.4), 6500) + whine[:m]
    save("SFX_ThrusterLoop", loop(thr), 0.13, True)

    # Motor de la forma terrestre y rotor del helicóptero.
    eng = rec("S:engineCircular_001", 1.0, 0.4, 3.2)
    mach = rec("L:machine_08", 0.8, 0.2, 2.6)[:len(eng)]
    e = eng + 0.0
    e[:len(mach)] += 0.35 * mach
    save("SFX_EngineLoop", loop(lp(sat(e + 0.25 * bp(noise(3.2)[:len(e)], 200, 1800), 2.2), 4200)), 0.12, True)
    rate = 11.0
    t = np.arange(int(SR * (22 / rate + 0.25))) / SR   # 22 palas + cruce
    blade = (0.5 + 0.5 * np.cos(2 * np.pi * rate * t)) ** 5
    air = bp(rng.standard_normal(len(t)), 90, 1400) * 0.7 + bp(rng.standard_normal(len(t)), 900, 3500) * 0.25
    chop = sat(air * (0.18 + blade * 1.2) + np.sin(2 * np.pi * 55 * t) * blade * 0.7, 1.6)
    turb = 0.05 * np.sin(2 * np.pi * 1210 * t) + 0.03 * np.sin(2 * np.pi * 1815 * t)
    save("SFX_RotorLoop", loop(chop + turb), 0.13, True)

    # Quick Boost: ignición + chorro que se aleja.
    boosts = []
    for a, b in (("W:rocket_fire_strong", "S:thrusterFire_002"), ("W:grenlaunch_strong", "S:thrusterFire_004")):
        boosts.append(space(mix(0.95, (0, 1.0, onset(rec(a, 0.85))), (0, 0.8, decay(rec(b, 1.1, 0.8, 0.9), 0.22, 0.06)),
                                (0, 0.55, decay(bp(noise(0.8), 500, 4500) * 2, 0.14, 0.05)), (0, 0.7, sub(0.4, 170, 60, 0.1))), 0.5, 0.2, 0.2))
    variants("SFX_QuickBoost", boosts, 0.26)

    # ------------------------------------------------------------------ armas
    war()

    booms = []
    for a, b, d in (("W:rocket_strong_explosion", "B:bang_06", "H:metal_falling_01"), ("W:gren_strong_explosion1", "B:fw_04", "H:rock_falling_01"),
                    ("F:explosion_01", "B:bang_10", "H:metal_falling_02")):
        booms.append(space(mix(2.4, (0, 1.0, sat(onset(rec(a, 0.7)), 2.2)), (0, 0.8, sat(onset(rec(b, 0.6)), 1.8)), (0, 1.0, sub(1.2, 120, 34, 0.32)),
                               (0.0, 0.45, decay(bp(noise(1.9), 250, 2600) * 2, 0.42)), (0.45, 0.16, rec(d, 0.75)), (0.8, 0.09, rec(d, 0.95))), 1.0, 0.4, 0.4))
    variants("SFX_Explosion", booms, 0.34)

    es = [space(mix(0.8, (0, 1.0, onset(rec(a, s))), (0, 0.5, sub(0.3, 240, 70, 0.08))), 0.5, 0.2, 0.2)
          for a, s in (("W:electrobolt_strong", 0.8), ("W:instagun_strong", 0.85))]
    variants("SFX_EnemyShot", es, 0.2)

    # Espada: el aire que corta una hoja de varias toneladas + filo.
    sw = []
    for i in (1, 2, 3):
        air_ = bp(rng.standard_normal(int(0.5 * SR)), 260, 2400)
        k = np.linspace(0, 1, len(air_))
        air_ *= np.exp(-((k - 0.34) / 0.17) ** 2)
        sw.append(space(mix(0.75, (0, 0.8, air_), (0.02, 0.8, lp(rec("W:blade_strike%d" % i, 0.62), 7000)),
                            (0.05, 0.16, fade(bp(rec("J:Big Knife - Unsheath %d" % (1 + i % 2), 0.6), 900, 6000), 0.03, 0.1))), 0.3, 0.12, 0.1))
    variants("SFX_SwordSwing", sw, 0.17)
    # Especial: carga y descarga.
    t = np.linspace(0, 1, int(0.55 * SR))
    ch = np.sin(2 * np.pi * np.cumsum(90 + 520 * t ** 2.4) / SR)
    ch = (sat(ch + 0.5 * np.sin(4 * np.pi * np.cumsum(90 + 520 * t ** 2.4) / SR), 1.8) * 0.4 + bp(rng.standard_normal(len(t)), 600, 4000) * 0.4 * t) * t ** 1.5
    save("SFX_Special", space(mix(1.8, (0, 0.7, ch), (0.5, 1.0, sat(onset(rec("W:instagun_strong", 0.7)), 1.8)), (0.5, 0.8, onset(rec("B:cannon_02", 0.7))),
                                  (0.5, 1.0, sub(0.8, 190, 40, 0.2)), (0.52, 0.3, rec("S:forceField_002", 0.8, 0, 0.8))), 0.8, 0.35, 0.3), 0.28)

    # Carga de espada, recoger botín y salva de misiles (antes reutilizaban "Especial" y "Cañón").
    save("SFX_Charge", space(mix(0.8, (0, 0.8, fade(ch, 0, 0.06)), (0.5, 0.5, onset(rec("P:Spring Loaded Blade 2", 0.7)))), 0.3, 0.15, 0.1), 0.15)
    save("SFX_Pickup", space(mix(0.6, (0, 0.8, onset(rec("I:armor_shard", 0.85))), (0, 0.6, onset(rec("I:ammo_pickup", 0.85)))), 0.25, 0.12, 0.1), 0.14)
    save("SFX_Missile", space(mix(1.2, *[(0.07 * j, 0.8, onset(rec("W:rocket_fire_strong", 1.05 + 0.08 * j))) for j in range(4)],
                                  (0, 0.5, decay(bp(noise(1.0), 600, 4500) * 2, 0.35, 0.2))), 0.6, 0.25, 0.25), 0.24)

    # ------------------------------------------------------------------ servos
    variants("SFX_Servo", [servo(0.34, 150, 430), servo(0.42, 130, 360, 0.5), servo(0.28, 190, 520)], 0.1)
    s = np.arange(int(2.0 * SR)) / SR
    ph = 2 * np.pi * np.cumsum(230 * (1 + 0.012 * np.sin(2 * np.pi * 17 * s) + 0.12 * lp(rng.standard_normal(len(s)), 12))) / SR
    core = sum(np.sin(ph * k + k) / k ** 0.9 for k in (1, 2, 3, 5, 7)) * 0.16 + np.sin(ph * 6) * (0.5 + 0.5 * np.sin(ph * 0.1)) * 0.12
    gear = bp(np.resize(rec("P:Cable Coiler 3", 0.6), len(s)), 500, 4500)
    gear /= np.sqrt((gear ** 2).mean()) * 5
    save("SFX_ServoLoop", loop(lp(sat(core + gear + 0.08 * bp(rng.standard_normal(len(s)), 900, 4000), 1.4), 5200), 0.2), 0.07, True)

    # ------------------------------------------------------------------ transformación, una pieza por etapa
    # Seguros: cuatro trinquetes que se sueltan en cascada.
    lk = [(0.00, 1.0, onset(rec("P:Spring Loaded Blade 1", 0.5))), (0.055, 0.8, onset(rec("M:metal_hit_01", 0.6))),
          (0.11, 0.7, onset(rec("P:Spring Loaded Blade 3", 0.55))), (0.0, 0.8, sub(0.18, 180, 80, 0.04)), (0.04, 0.35, hydraulic(0.4))]
    save("SFX_TfUnlock", space(mix(0.6, *lk), 0.35, 0.18, 0.15), 0.24)
    # Motores grandes que mueven el cuerpo.
    save("SFX_TfServo", space(mix(0.72, (0, 1.0, servo(0.66, 95, 300, 0.6, 1.2)), (0.03, 0.5, servo(0.55, 210, 640, 0.3)),
                                  (0, 0.4, lp(rec("T:Drawer Move", 0.7, 0.75, 0.5), 3000))), 0.3, 0.12, 0.1), 0.17)
    # Piernas: corredera pesada + tope.
    save("SFX_TfLegs", space(mix(0.75, (0, 0.55, fade(lp(rec("T:Drawer Move", 0.55, 0.9, 0.35), 3500), 0.02)), (0.0, 0.45, hydraulic(0.5)),
                                 (0.2, 1.0, sat(rec("K:impactPlate_heavy_002", 0.55), 2.4)), (0.2, 0.75, decay(onset(rec("M:metal_slam_01", 0.62)), 0.2)),
                                 (0.2, 0.7, sub(0.3, 150, 58, 0.08))), 0.45, 0.2, 0.15), 0.28)
    # Brazos: dos cierres rápidos.
    save("SFX_TfArms", space(mix(0.5, (0, 0.4, servo(0.22, 240, 620)), (0.1, 0.9, onset(rec("H:metal_hit_02", 0.62))),
                                 (0.17, 0.8, onset(rec("M:metal_hit_03", 0.7))), (0.1, 0.6, sat(rec("K:impactMetal_heavy_003", 0.7), 2))), 0.35, 0.18, 0.12), 0.22)
    # Alas / palas: hoja larga que sale y traba.
    save("SFX_TfWings", space(mix(0.7, (0, 0.75, fade(lp(rec("J:Big Knife - Unsheath 1", 0.55), 6500), 0.01, 0.1)),
                                  (0.0, 0.5, fade(bp(noise(0.34), 500, 3200) * 2, 0.16, 0.1)), (0.24, 1.0, onset(rec("M:metal_close_01", 0.7))),
                                  (0.24, 0.6, sat(rec("K:impactPlate_medium_000", 0.7), 2)), (0.31, 0.5, onset(rec("P:Spring Loaded Blade 5", 0.6)))), 0.4, 0.2, 0.15), 0.24)
    # Cierre: todo encaja a la vez.
    save("SFX_TfLock", space(mix(0.9, (0, 1.0, sat(rec("K:impactPlate_heavy_001", 0.5), 3)), (0, 0.9, sat(onset(rec("M:metal_slam_01", 0.55)), 2)),
                                 (0.0, 0.5, onset(rec("H:metal_hit_04", 0.5))), (0.035, 0.6, onset(rec("M:metal_close_01", 0.55))), (0, 1.0, sub(0.5, 170, 46, 0.13)),
                                 (0.08, 0.35, hydraulic(0.45, 1.1))), 0.6, 0.28, 0.25), 0.33)
    # Encendidos: reactor, motor de tierra, rotor, robot que se planta.
    k = np.linspace(0, 1, int(0.7 * SR))
    whn = np.sin(2 * np.pi * np.cumsum(260 + 1100 * k ** 0.6) / SR) * 0.16 * np.sin(np.pi * np.clip(k * 1.1, 0, 1)) ** 0.7
    save("SFX_TfJet", space(mix(1.4, (0, 0.8, whn), (0.14, 1.0, onset(rec("W:rocket_fire_strong", 0.72))), (0.14, 0.8, decay(rec("S:thrusterFire_002", 1.0, 0.8, 1.1), 0.4, 0.15)),
                                (0.14, 0.8, sub(0.5, 150, 48, 0.14))), 0.7, 0.28, 0.25), 0.28)
    rev = rec("S:engineCircular_001", 1.0, 0.4, 1.3)
    g = np.linspace(0, 1, len(rev))
    warp = np.cumsum(0.65 + 0.9 * np.sin(np.pi * np.clip(g * 1.15, 0, 1)) ** 1.3)
    rev = np.interp(warp[warp < len(rev)], np.arange(len(rev)), rev)
    save("SFX_TfEngine", space(mix(1.3, (0, 0.5, onset(rec("P:Ratchet Harsh 1", 0.5, 0, 0.12))), (0.03, 1.0, fade(sat(rev, 3), 0.03, 0.3)),
                                   (0.03, 0.4, fade(bp(noise(0.8), 200, 1600) * 1.6, 0.1, 0.4))), 0.5, 0.2, 0.2), 0.24)
    r = np.arange(int(1.2 * SR)) / SR
    fr = 3 + 8 * np.clip(r / 1.0, 0, 1)
    b_ = (0.5 + 0.5 * np.cos(2 * np.pi * np.cumsum(fr) / SR)) ** 4
    rot = bp(rng.standard_normal(len(r)), 90, 1600) * b_ * (0.35 + 0.65 * r / 1.2) + 0.022 * np.sin(2 * np.pi * np.cumsum(300 + 900 * r / 1.2) / SR)
    save("SFX_TfRotor", fade(sat(rot, 1.8), 0.02, 0.25), 0.2)
    save("SFX_TfStand", space(mix(1.0, (0, 1.0, sat(rec("K:impactPlate_heavy_004", 0.48), 2.6)), (0, 0.9, sub(0.4, 140, 48, 0.12)),
                                  (0.01, 0.6, onset(rec("H:metal_hit_02", 0.5))), (0.07, 0.45, hydraulic(0.6)), (0.1, 0.22, servo(0.4, 330, 140))), 0.5, 0.22, 0.2), 0.28)
    # Compatibilidad: la transformación entera en una sola toma (títeres sin plegado).
    def ld(n_):
        with wave.open(os.path.join(OUT, n_ + ".wav")) as w:
            return np.frombuffer(w.readframes(-1), "<i2") / 32768.0
    save("SFX_Transform", mix(1.5, (0, 0.8, ld("SFX_TfUnlock")), (0.1, 0.7, ld("SFX_TfServo")), (0.25, 0.7, ld("SFX_TfLegs")), (0.5, 0.7, ld("SFX_TfArms")), (0.75, 1.0, ld("SFX_TfLock"))), 0.26)

    # ------------------------------------------------------------------ zombis
    def growl(a, s_):
        """Voz con aspereza de garganta: la distorsión sube el gruñido a la zona que oye un celular."""
        v = rec(a, s_)
        rasp = bp(rng.standard_normal(len(v)), 350, 2600) * np.abs(lp(np.abs(v), 60)) * 1.6
        return hp(sat(v, 5.0) * 0.45 + bp(sat(v, 9.0), 280, 2600) * 1.2 + rasp, 90)

    gr = [space(growl(a, s_), 0.4, 0.15, 0.15) for a, s_ in (("C:monster_04", 0.95), ("D:grunt_07", 0.85), ("D:monster_09", 0.75), ("C:monster_06", 0.9))]
    variants("SFX_ZombieGroan", gr, 0.13)
    zh = [mix(0.45, (0, 0.9, sat(rec("K:impactPunch_medium_00%d" % i, 0.85), 2.5)), (0, 0.6, onset(rec("W:blade_hitflsh%d" % (i + 1), 0.8, 0, 0.3)))) for i in (0, 1, 2)]
    variants("SFX_ZombieHit", zh, 0.15)
    zd = [space(mix(1.2, (0, 1.0, growl(a, s)), (0.0, 0.6, sat(rec("K:impactPunch_heavy_00%d" % i, 0.7), 2)), (0.35, 0.35, rec("K:impactSoft_heavy_00%d" % i, 0.8))), 0.4, 0.15, 0.15)
          for i, (a, s) in enumerate((("D:die_03", 0.7), ("D:die_02", 0.65), ("D:grunt_09", 0.7)))]
    variants("SFX_ZombieDeath", zd, 0.17)


def credits():
    with open(os.path.join(OUT, "..", "CREDITOS.md"), "w", encoding="utf-8") as f:
        f.write("# Origen de los sonidos\n\nMezclados por `tools/audio/mix_sfx.py` a partir de grabaciones **CC0 1.0** (dominio público, no exigen crédito) "
                "de la colección https://github.com/lavenderdotpet/CC0-Public-Domain-Sounds (Kenney, rubberduck, Ben Burnes, Team Forbidden/Warfork). "
                "Servos, pistones, rotor y capas graves son síntesis propia.\n\n")
        for u in sorted(used):
            f.write("- %s\n" % u)


if __name__ == "__main__":
    if "war" in sys.argv[2:]:
        # Solo el combate: el resto no se toca. Los créditos existentes se conservan y se suman los nuevos.
        cred = os.path.join(OUT, "..", "CREDITOS.md")
        with open(cred, encoding="utf-8") as f_:
            used.update(l_[2:].strip() for l_ in f_ if l_.startswith("- "))
        war()
    else:
        build()
    credits()
    print("%-22s %6s %5s %6s %s" % ("sonido", "s", "pico", "celu", "% energía > 250 Hz"))
    for r_ in report:
        print("%-22s %6.2f %5.2f %6.3f %5.1f" % r_)
    print("total %.1f s" % sum(r_[1] for r_ in report))
