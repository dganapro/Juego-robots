"""Genera sonidos provisionales sintetizados para el corte vertical.

Uso:  python tools/generate_placeholder_sfx.py   (requiere numpy)
Crea res://audio/sfx/<Nombre>.wav. Para usar tus propios sonidos, reemplaza
cada archivo por uno con el MISMO nombre (.wav u .ogg) y vuelve a generar las
escenas con tools/BuildScenes.gd.
"""
import os
import wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "audio", "sfx")
rng = np.random.default_rng(7)


def t_axis(seconds):
    return np.linspace(0.0, seconds, int(SR * seconds), endpoint=False)


def env(t, attack, decay):
    a = np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    return a * np.exp(-np.maximum(t - attack, 0.0) / decay)


def lowpass(x, cutoff):
    alpha = np.exp(-2.0 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc = (1 - alpha) * v + alpha * acc
        y[i] = acc
    return y


def noise(n):
    return rng.uniform(-1.0, 1.0, n)


def sweep(t, f0, f1):
    f = np.linspace(f0, f1, len(t))
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def save(name, x, gain=0.9):
    x = np.asarray(x, dtype=np.float64)
    peak = np.max(np.abs(x)) or 1.0
    x = np.tanh(x / peak * 1.4) * gain
    pcm = (x * 32767).astype(np.int16)
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print("ok", name)


def footstep():
    t = t_axis(0.55)
    thump = np.sin(2 * np.pi * (48 + 40 * np.exp(-t * 18)) * t) * env(t, 0.004, 0.16)
    clank = lowpass(noise(len(t)), 2400) * env(t, 0.001, 0.05) * 0.6
    servo = sweep(t, 340, 180) * env(t, 0.03, 0.12) * 0.12
    return thump + clank + servo


def landing():
    t = t_axis(1.0)
    boom = np.sin(2 * np.pi * (38 + 60 * np.exp(-t * 10)) * t) * env(t, 0.003, 0.3)
    crunch = lowpass(noise(len(t)), 1500) * env(t, 0.002, 0.18)
    ring = np.sin(2 * np.pi * 410 * t) * env(t, 0.002, 0.25) * 0.15
    return boom + crunch * 0.8 + ring


def thruster_loop():
    t = t_axis(2.0)
    n = lowpass(noise(len(t)), 900) * 0.8 + lowpass(noise(len(t)), 3500) * 0.25
    rumble = np.sin(2 * np.pi * 55 * t) * 0.25
    x = n + rumble
    fade = int(SR * 0.05)  # cruce suave para que el bucle no haga clic
    x[:fade] = x[:fade] * np.linspace(0, 1, fade) + x[-fade:] * np.linspace(1, 0, fade)
    return x[:-fade]


def quick_boost():
    t = t_axis(0.6)
    whoosh = lowpass(noise(len(t)), 4000) * env(t, 0.01, 0.2)
    burst = np.sin(2 * np.pi * (90 + 120 * np.exp(-t * 20)) * t) * env(t, 0.002, 0.08)
    return whoosh + burst * 0.9


def transform():
    t = t_axis(0.9)
    whine = sweep(t, 220, 900) * env(t, 0.02, 0.5) * 0.35
    clunks = np.zeros_like(t)
    for start in (0.05, 0.28, 0.5, 0.72):
        tt = np.clip(t - start, 0, None)
        mask = t >= start
        clunks += mask * (np.sin(2 * np.pi * 120 * tt) * np.exp(-tt * 40) + lowpass(noise(len(t)), 3000) * np.exp(-tt * 60) * 0.5)
    return whine + clunks


def impact_metal():
    t = t_axis(0.7)
    partials = [523, 1187, 1871, 2633, 3301]
    ring = sum(np.sin(2 * np.pi * f * t) * np.exp(-t * (6 + i * 3)) / (i + 1) for i, f in enumerate(partials))
    hit = lowpass(noise(len(t)), 5000) * env(t, 0.0005, 0.03)
    return ring * 0.6 + hit


def fire_primary():
    t = t_axis(0.22)
    crack = noise(len(t)) * env(t, 0.0005, 0.025)
    body = np.sin(2 * np.pi * (180 + 300 * np.exp(-t * 60)) * t) * env(t, 0.001, 0.05)
    tail = lowpass(noise(len(t)), 1800) * env(t, 0.005, 0.07) * 0.4
    return crack * 0.7 + body + tail


def fire_heavy():
    t = t_axis(1.2)
    boom = np.sin(2 * np.pi * (45 + 140 * np.exp(-t * 14)) * t) * env(t, 0.002, 0.35)
    blast = lowpass(noise(len(t)), 2500) * env(t, 0.001, 0.2)
    zap = sweep(t, 1400, 200) * env(t, 0.001, 0.1) * 0.3
    return boom + blast + zap


def enemy_shot():
    t = t_axis(0.7)
    charge = sweep(t, 300, 80) * env(t, 0.003, 0.25)
    buzz = np.sign(np.sin(2 * np.pi * 70 * t)) * env(t, 0.003, 0.2) * 0.3
    return charge + buzz + lowpass(noise(len(t)), 1200) * env(t, 0.002, 0.15) * 0.4


def explosion():
    t = t_axis(2.2)
    boom = np.sin(2 * np.pi * (32 + 80 * np.exp(-t * 6)) * t) * env(t, 0.005, 0.6)
    roar = lowpass(noise(len(t)), 900) * env(t, 0.01, 0.7)
    crackle = (rng.uniform(0, 1, len(t)) > 0.995) * noise(len(t)) * env(t, 0.2, 0.6)
    return boom + roar * 1.2 + crackle * 0.6


def sword_swing():
    t = t_axis(0.45)
    whoosh = lowpass(noise(len(t)), 3000) * np.sin(np.pi * np.clip(t / 0.3, 0, 1)) ** 2
    hum = sweep(t, 180, 420) * env(t, 0.02, 0.18) * 0.35
    return whoosh + hum


def sword_hit():
    t = t_axis(0.6)
    slice_ = noise(len(t)) * env(t, 0.0005, 0.03)
    clang = sum(np.sin(2 * np.pi * f * t) * np.exp(-t * d) for f, d in ((740, 9), (1310, 12), (2210, 16))) * 0.5
    thud = np.sin(2 * np.pi * (70 + 90 * np.exp(-t * 30)) * t) * env(t, 0.002, 0.12)
    squelch = lowpass(noise(len(t)), 700) * env(t, 0.01, 0.12) * 0.6
    return slice_ * 0.8 + clang + thud + squelch


def special():
    t = t_axis(1.3)
    charge = sweep(t, 120, 1100) * np.clip(t / 0.6, 0, 1) * np.exp(-np.maximum(t - 0.6, 0) * 8) * 0.5
    tt = np.clip(t - 0.6, 0, None)
    boom = (t >= 0.6) * (np.sin(2 * np.pi * (50 + 160 * np.exp(-tt * 12)) * tt) * np.exp(-tt * 4))
    crack = (t >= 0.6) * lowpass(noise(len(t)), 3500) * np.exp(-tt * 9)
    return charge + boom + crack * 0.8


def zombie_groan():
    t = t_axis(1.1)
    f0 = 85 + 15 * np.sin(2 * np.pi * 1.7 * t) + rng.uniform(-4, 4)
    buzz = np.sign(np.sin(2 * np.pi * np.cumsum(np.full(len(t), 1.0) * f0) / SR)) * 0.35
    formant = lowpass(buzz + noise(len(t)) * 0.15, 650)
    return formant * env(t, 0.12, 0.6)


def zombie_hit():
    t = t_axis(0.4)
    return lowpass(noise(len(t)), 900) * env(t, 0.002, 0.08) + np.sin(2 * np.pi * 110 * t) * env(t, 0.002, 0.06) * 0.6


def zombie_death():
    t = t_axis(1.2)
    f = 120 * np.exp(-t * 1.5) + 40
    growl = lowpass(np.sign(np.sin(2 * np.pi * np.cumsum(f) / SR)) * 0.4 + noise(len(t)) * 0.2, 500) * env(t, 0.02, 0.5)
    splat = lowpass(noise(len(t)), 1200) * env(t, 0.003, 0.15)
    return growl + splat


if __name__ == "__main__":
    save("SFX_Footstep", footstep())
    save("SFX_Landing", landing())
    save("SFX_ThrusterLoop", thruster_loop(), 0.6)
    save("SFX_QuickBoost", quick_boost())
    save("SFX_Transform", transform())
    save("SFX_ImpactMetal", impact_metal(), 0.7)
    save("SFX_FirePrimary", fire_primary(), 0.7)
    save("SFX_FireHeavy", fire_heavy())
    save("SFX_EnemyShot", enemy_shot())
    save("SFX_Explosion", explosion())
    save("SFX_SwordSwing", sword_swing(), 0.6)
    save("SFX_SwordHit", sword_hit(), 0.75)
    save("SFX_Special", special())
    save("SFX_ZombieGroan", zombie_groan(), 0.55)
    save("SFX_ZombieHit", zombie_hit(), 0.6)
    save("SFX_ZombieDeath", zombie_death(), 0.7)
