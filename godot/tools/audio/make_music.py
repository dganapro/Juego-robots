"""Música original del juego: calma, combate, jefe y victoria.
Necesita: fluidsynth, FluidR3_GM.sf2 (licencia MIT), numpy, scipy, mido y ffmpeg con libmp3lame.
    python3 tools/audio/make_music.py [calma combate jefe victoria]
Cada pista dura LOOP segundos + una cola: MusicDirector arranca la vuelta siguiente en LOOP
mientras la cola todavía suena, así la repetición no tiene corte. Al cambiar compases o ritmo,
actualizar MusicDirector.LOOPS con lo que imprime este script."""
import subprocess, sys, os, tempfile, warnings
import numpy as np, mido
from scipy.io import wavfile
from scipy.ndimage import uniform_filter1d, minimum_filter1d
from scipy.signal import butter, sosfilt, fftconvolve

warnings.filterwarnings("ignore")
SR = 44100
SF = '/usr/share/sounds/sf2/FluidR3_GM.sf2'
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'audio', 'music')
TMP = tempfile.mkdtemp()


def filt(x, kind, f, o=2):
    return sosfilt(butter(o, f, kind, fs=SR, output='sos'), x, axis=0)


class Song:
    def __init__(self, name, bpm, bars, tail, seed):
        self.name, self.bpm, self.bars, self.beat = name, bpm, bars, 60 / bpm
        self.loop = bars * 4 * self.beat
        self.n = int((self.loop + tail) * SR)
        self.rng = np.random.default_rng(seed)
        self.tracks = []

    def stem(self, prog, notes, drum=False, human=.005, vh=4):
        m = mido.MidiFile(ticks_per_beat=960); t = mido.MidiTrack(); m.tracks.append(t)
        t.append(mido.MetaMessage('set_tempo', tempo=int(60e6 / self.bpm))); ch = 9 if drum else 0
        t.append(mido.Message('program_change', channel=ch, program=prog)); ev = []
        for b, d, n, v in notes:
            b = max(0, b + self.rng.normal(0, human) / self.beat)
            v = int(np.clip(v + self.rng.normal(0, vh), 1, 127))
            ev += [(b, 1, n, v), (b + d, 0, n, 0)]
        ev.sort(key=lambda e: (e[0], e[1])); last = 0
        for b, on, n, v in ev:
            k = int(b * 960)
            t.append(mido.Message('note_on' if on else 'note_off', channel=ch, note=n, velocity=v, time=k - last)); last = k
        p = os.path.join(TMP, 's'); m.save(p + '.mid')
        subprocess.run(['fluidsynth', '-ni', '-q', '-g', '0.6', '-r', str(SR), '-R', '0', '-C', '0', '-O', 'float', '-T', 'wav',
                        '-F', p + '.wav', SF, p + '.mid'], check=True, capture_output=True)
        x = wavfile.read(p + '.wav')[1].astype(np.float32)
        o = np.zeros((self.n, 2), np.float32); k = min(self.n, len(x)); o[:k] = x[:k]
        return o

    def add(self, x, db, send):
        loud = x[np.abs(x).max(1) > 1e-3]
        self.tracks.append((x / (np.sqrt(np.mean(loud ** 2)) + 1e-9) * 10 ** (db / 20), send))

    def pulse(self, roots, step=.25, lo=260, hi=900, decay=16):
        """Secuencia de sintetizador en semicorcheas que abre y cierra el filtro."""
        o = np.zeros((self.n, 2)); per = int(4 / step)
        for i in range(self.bars * per):
            r = roots[i // per]; r = r + 12 if r < 38 else r
            r += [0, 0, 12, 0, 7, 0, 12, 0][i % 8]
            f = 440 * 2 ** ((r - 69) / 12); t = np.arange(int(.2 * SR)) / SR
            x = sum(np.sin(2 * np.pi * f * h * t) / h for h in range(1, 9))
            x = filt(x, 'low', lo + (hi - lo) * (.5 - .5 * np.cos(2 * np.pi * i / (per * 8)))) * np.exp(-t * decay) * np.minimum(1, t * 400)
            k = int(i * step * self.beat * SR); x = x[:self.n - k]; pan = .35 if i % 2 else -.35
            o[k:k + len(x), 0] += x * (1 - max(0, pan)); o[k:k + len(x), 1] += x * (1 + min(0, pan))
        return o

    def amp(self, x):
        x = filt(x.mean(1), 'high', 95); x = x / np.abs(x).max()
        x = np.tanh(x * 14 + .12) - np.tanh(.12); x = np.tanh(filt(x, 'high', 70) * 2.2); x = filt(x, 'low', 4200, 4)
        return filt(x + .45 * filt(x, 'bandpass', [1500, 2800], 1) - .35 * filt(x, 'bandpass', [320, 650], 1), 'low', 6000)

    def guitars(self, notes):
        p = [(b, d, n + k, v) for b, d, n, v in notes for k in (0, 7, 12)]
        l, r = self.amp(self.stem(27, p, human=.008)), self.amp(self.stem(29, p, human=.008))
        return np.stack([l + .12 * r, r + .12 * l], 1)

    def master(self, room=2.6, level=.8, fade_out=1.5):
        rng = self.rng; L = int(2.4 * SR); tt = np.arange(L) / SR
        ir = np.stack([filt(filt(rng.normal(size=L), 'low', 4500), 'high', 180) * np.exp(-tt * room) * np.minimum(1, tt * 60) for _ in (0, 1)], 1)
        ir /= np.sqrt((ir ** 2).sum(0))
        dry = sum(x for x, _ in self.tracks); wet = sum(x * s for x, s in self.tracks)
        y = dry + np.stack([fftconvolve(wet[:, c], ir[:, c])[:self.n] for c in (0, 1)], 1)
        y = filt(y, 'high', 32); y -= .18 * filt(y, 'bandpass', [220, 420], 1); y = filt(y, 'low', 12000, 1)
        pw = np.sqrt(uniform_filter1d((y ** 2).mean(1), int(.12 * SR))); th = 10 ** (-17 / 20)
        y *= np.where(pw > th, (np.maximum(pw, 1e-9) / th) ** -.35, 1)[:, None]
        T = self.n / SR; t = np.arange(self.n) / SR
        y *= np.interp(t, [0, .004, T - fade_out, T], [0, 1, 1, 0])[:, None]
        y *= level / np.percentile(np.abs(y), 99.95)
        g = minimum_filter1d(np.minimum(1, .84 / np.maximum(np.abs(y).max(1), 1e-9)), int(.008 * SR))
        y = np.clip(y * uniform_filter1d(g, int(.004 * SR))[:, None], -.9, .9)
        w = os.path.join(TMP, self.name + '.wav'); wavfile.write(w, SR, (y * 32767).astype(np.int16))
        os.makedirs(OUT, exist_ok=True)
        dst = os.path.join(OUT, self.name + '.mp3')
        subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-i', w, '-c:a', 'libmp3lame', '-b:a', '112k', '-map_metadata', '-1', dst], check=True)
        i = int(self.loop * SR); rms = lambda a: 20 * np.log10(np.sqrt(np.mean(a ** 2)) + 1e-9)
        print(f'{self.name}: LOOP {self.loop:.3f} s · {os.path.getsize(dst) // 1024} KB · nivel {rms(y[:i]):.1f} dB · cola {rms(y[i:]):.1f} dB')


def bar(b, k=0.0): return b * 4 + k


D, Eb, F, G, A, Bb, C = 38, 39, 41, 43, 45, 34, 36
TRI = {D: (50, 57, 62, 65), F: (53, 57, 60, 65), G: (50, 55, 58, 62), Bb: (50, 53, 58, 62), C: (48, 55, 60, 64), A: (49, 52, 57, 61), Eb: (51, 55, 58, 63)}
K, S, CR, HH, OH = 36, 38, 49, 42, 46


def calma():
    s = Song('calma', 84, 16, 3.5, 3)
    root = [D, D, Bb, Bb, F, F, C, C, G, G, Bb, Bb, D, D, A, A]
    pad = [(bar(b), 4.1, n, 66) for b in range(16) for n in TRI[root[b]][:3]]
    s.add(s.stem(49, pad), -21, .5); s.add(s.stem(52, [(b, d, n + 12, v - 14) for b, d, n, v in pad]), -28, .6)
    mel = [(0, 1.5, 69), (1.5, .5, 67), (2, 2, 65), (4, 3, 62), (8, 1.5, 65), (9.5, .5, 67), (10, 2, 62), (12, 3, 58),
           (16, 1.5, 65), (17.5, .5, 67), (18, 2, 69), (20, 3, 72), (24, 1.5, 67), (25.5, .5, 65), (26, 2, 64), (28, 3, 60),
           (32, 1.5, 62), (33.5, .5, 65), (34, 2, 70), (36, 3, 67), (40, 1.5, 65), (41.5, .5, 62), (42, 2, 58), (44, 3, 62),
           (48, 1.5, 69), (49.5, .5, 67), (50, 2, 65), (52, 3, 62), (56, 2, 64), (58, 2, 61), (60, 3, 57)]
    s.add(s.stem(0, [(b, d, n, 72) for b, d, n in mel], human=.012), -18, .5)
    s.add(s.stem(60, [(b, d, n - 12, 60) for b, d, n in mel if b >= 32], human=.015), -24, .6)
    s.add(s.stem(32, [(bar(b, k), 1.8, root[b], 78) for b in range(16) for k in (0, 2.5)]), -20, .05)
    s.add(s.pulse(root, .5, 220, 520, 9), -27, .3)
    s.add(s.stem(116, [(bar(b, k), 1, 40, v) for b in range(0, 16, 2) for k, v in ((0, 74), (3.5, 48))]), -25, .5)
    s.master(room=1.9, level=.62, fade_out=2.5)


def riff(b, r, alt):
    out = [(bar(b) + p / 4, .6 if i in (0, 3) else .36, r + (0, 0, 0, 0, 3, 5)[i] * alt, 118 if i in (0, 3) else 104) for i, p in enumerate((0, 3, 6, 9, 12, 14))]
    return out + [(bar(b) + p / 4, .14, r, 72) for p in (1, 2, 4, 5, 7, 8, 10, 11)]


def kit(s, bars, fills, dense=lambda b: True, double=False):
    dr, tk = [], []
    for b in range(bars):
        kicks = (0, 3, 6, 8, 10, 14) if not double else (0, 2, 3, 4, 6, 8, 10, 11, 12, 14)
        dr += [(bar(b) + p / 4, .2, K, 114 if p % 4 == 0 else 96) for p in kicks]
        dr += [(bar(b, k), .2, S, 118) for k in (1, 3)]
        if dense(b): dr += [(bar(b) + 3.75, .2, S, 58)]
        dr += [(bar(b) + i / 2, .1, OH if (b % 8 >= 4 and i % 2 == 0) else HH, 68 if i % 2 == 0 else 46) for i in range(8)]
        tk += [(bar(b) + p / 4, .4, 45, v) for p, v in ((0, 110), (6, 78), (10, 90), (14, 74))]
        if b % 8 == 0: dr.append((bar(b), 2, CR, 108))
        if b in fills: tk += [(bar(b) + 2 + i / 4, .22, (52, 52, 48, 48, 45, 45, 41, 41)[i], 74 + i * 6) for i in range(8)]
    return s.stem(16, dr, drum=True), s.stem(116, tk, human=.007)


def combate():
    s = Song('combate', 138, 32, 2.6, 11)
    root = [D, D, Bb, C] * 2 + [D, D, F, C] * 2 + [Bb, Bb, C, C, D, D, F, F] + [Bb, C, D, D, Bb, C, A, A]
    g = []
    for b in range(32):
        g += riff(b, root[b], 1 if b % 2 and root[b] == D else 0) if not 16 <= b < 24 else [(bar(b), 1.9, root[b], 116), (bar(b, 2), .9, root[b], 106), (bar(b, 3), .9, root[b], 110)]
    s.add(s.guitars(g), -17.5, .1)
    bass = s.stem(34, [(b, d, n - (0 if n < 37 else 12), v) for b, d, n, v in g])
    s.add(filt(np.tanh(filt(bass / np.abs(bass).max(), 'high', 32) * 3), 'low', 1400), -17, 0)
    mel = [(0, 1.5, 62), (1.5, 1.5, 65), (3, 1, 67), (4, 3, 69), (7, 1, 67), (8, 2, 65), (10, 2, 62), (12, 3, 64),
           (16, 1.5, 69), (17.5, 1.5, 72), (19, 1, 70), (20, 3, 69), (23, 1, 65), (24, 2, 67), (26, 1, 65), (27, 1, 64), (28, 3.6, 62)]
    top = [(0, 2, 70), (2, 2, 69), (4, 3, 65), (8, 2, 67), (10, 2, 72), (12, 3, 67), (16, 2, 74), (18, 1, 72), (19, 1, 69), (20, 3, 65), (24, 2, 69), (26, 2, 72), (28, 3.6, 69)]
    ml = [(bar(8) + b, d * .95, n, 100) for b, d, n in mel] + [(bar(16) + b, d * .95, n, 106) for b, d, n in top]
    ml += [(bar(24) + b, d * .95, n, 108) for b, d, n in mel[:12]] + [(bar(30), 3.5, 69, 110), (bar(31), 3.5, 73, 112)]
    s.add(s.stem(60, ml, human=.01) + .5 * s.stem(57, [(b, d, n - 12, v) for b, d, n, v in ml], human=.01), -16, .4)
    st = [(bar(b) + i / 2 + k / 4, .2, TRI[root[b]][(0, 2, 1, 2, 3, 2, 1, 2)[i]] + (12 if b >= 16 else 0), (86 if i % 4 == 0 else 66) - k * 14) for b in range(32) for i in range(8) for k in (0, 1)]
    s.add(s.stem(48, st) + .7 * s.stem(45, st), -21.5, .3)
    s.add(s.stem(52, [(bar(b), 3.95, n + 12, 70) for b in range(16, 32) for n in TRI[root[b]][:3]]), -25, .5)
    d, t = kit(s, 32, (7, 15, 23, 31)); s.add(d, -15, .12); s.add(t, -17, .3)
    s.add(s.pulse(root, .25, 300, 1100), -23, .12)
    s.master()


def jefe():
    s = Song('jefe', 152, 32, 2.8, 23)
    root = [D, D, Eb, D] * 2 + [D, D, Eb, C] * 2 + [Bb, Bb, Eb, Eb, D, D, C, C] + [G, G, Bb, Bb, Eb, Eb, A, A]
    g = []
    for b in range(32):
        r = root[b]
        if 16 <= b < 24: g += [(bar(b), 3.8, r, 120)]
        else:
            g += [(bar(b) + p / 4, .3 if p % 4 else .45, r + (1 if p == 14 and r == D else 0), 118 if p in (0, 6, 12) else 96) for p in (0, 1, 2, 4, 6, 7, 8, 10, 12, 14)]
    s.add(s.guitars(g), -17, .12)
    bass = s.stem(34, [(b, d, n - (0 if n < 37 else 12), v) for b, d, n, v in g])
    s.add(filt(np.tanh(filt(bass / np.abs(bass).max(), 'high', 32) * 3.4), 'low', 1300), -16.5, 0)
    stab = [(bar(b, k), .5, r + n, 116) for b in range(0, 32, 2) for r in (root[b] + (12 if root[b] < 38 else 0),) for k in (0, 1.5, 3) for n in (0, 7, 12)]
    low = [(bar(b), 3.8, root[b] + (12 if root[b] < 38 else 0) + k, 108) for b in range(8, 32) for k in (0, 7)]
    s.add(s.stem(58, low, human=.01) + .8 * s.stem(61, stab), -15.5, .35)
    ch = [(0, 3, 74), (3, 1, 75), (4, 4, 74), (8, 3, 70), (11, 1, 69), (12, 4, 67), (16, 3, 69), (19, 1, 70), (20, 4, 74), (24, 2, 75), (26, 2, 74), (28, 4, 72)]
    c2 = [(0, 4, 74), (4, 4, 79), (8, 4, 77), (12, 4, 74), (16, 4, 75), (20, 4, 79), (24, 4, 76), (28, 3.6, 73)]
    chl = [(bar(8) + b, d, n, 104) for b, d, n in ch] + [(bar(16) + b, d, n, 108) for b, d, n in ch[:9]] + [(bar(24) + b, d, n, 112) for b, d, n in c2]
    s.add(s.stem(52, chl + [(b, d, n - 12, v - 8) for b, d, n, v in chl], human=.012), -17.5, .6)
    st = [(bar(b) + i / 4, .18, TRI[root[b]][(0, 1, 2, 3)[i % 4]] + 12, 88 if i % 4 == 0 else 66) for b in range(32) for i in range(16)]
    s.add(s.stem(48, st), -23, .3)
    s.add(s.stem(14, [(bar(b), 6, 50, 112) for b in range(0, 32, 4)], human=0), -22, .6)
    d, t = kit(s, 32, (7, 11, 15, 19, 23, 27, 31), double=True); s.add(d, -14.5, .12); s.add(t, -15, .35)
    s.master(room=2.2)


def victoria():
    s = Song('victoria', 100, 4, 2.4, 5)
    f = [(0, .7, 62), (.75, .7, 65), (1.5, .45, 69), (2, 2, 74), (4, 1.4, 72), (5.5, .45, 70), (6, 2, 72), (8, 6.5, 74)]
    s.add(s.stem(56, [(b, d, n, 110) for b, d, n in f]) + s.stem(60, [(b, d, n - 12, 108) for b, d, n in f]), -14, .4)
    ch = [(0, 3.9, (50, 57, 62, 66)), (4, 1.9, (46, 53, 58, 62)), (6, 1.9, (48, 55, 60, 64)), (8, 7, (38, 50, 57, 62, 66, 69))]
    s.add(s.stem(49, [(b, d, n, 90) for b, d, c in ch for n in c]) + s.stem(52, [(b, d, n + 12, 84) for b, d, c in ch for n in c[1:]]), -17, .5)
    s.add(s.stem(58, [(b, d, c[0] - (12 if c[0] > 45 else 0), 110) for b, d, c in ch]), -18, .3)
    s.add(s.stem(116, [(0, 1, 38, 120), (4, 1, 38, 112), (6, 1, 38, 112)] + [(7 + i / 8, .1, 45 - i // 2, 76 + i * 5) for i in range(8)] + [(8, 3, 36, 127)]), -15, .4)
    s.add(s.stem(16, [(0, 2, CR, 110), (8, 4, CR, 120)], drum=True), -20, .3)
    s.master(room=1.7, fade_out=2.2)


if __name__ == '__main__':
    for n in sys.argv[1:] or ['calma', 'combate', 'jefe', 'victoria']:
        globals()[n]()
