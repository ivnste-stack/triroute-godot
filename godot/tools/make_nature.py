"""Synthesises calm, bright, natural-sounding music into assets/music: three pieces for the game
(nature-1..3.ogg) and a theme for the main menu (menu-nature.ogg). Soft wooden mallets turning over the notes
of open major chords in quarters, a kalimba or a wooden flute playing short phrases of the major pentatonic,
a round bass that swells in, a warm pad, and under it all a quiet outdoors: a stream, a breeze, now and then
a bird. Major keys only, slow (64-70 beats a minute), nothing struck hard, everything a little muffled.
Each piece is a whole number of chord cycles and its tail is laid over its start: it loops without a seam.
    python3 tools/make_nature.py [name …]   (needs numpy, scipy and ffmpeg)"""
import numpy as np, os, subprocess, wave, sys
from scipy.signal import butter, sosfilt, oaconvolve

SR = 44100
OUT = os.environ.get("MUSIC_OUT") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "music")

# chord voicings, bass first (MIDI)
G = [43, 50, 55, 59, 62, 67]
CADD9 = [48, 52, 55, 62, 64, 67]
D = [50, 57, 62, 66, 69, 74]
DSUS = [50, 57, 62, 67, 69, 74]
GMAJ7_D = [50, 55, 59, 62, 66, 71]
A = [45, 52, 57, 61, 64, 69]
ASUS = [45, 52, 57, 62, 64, 69]
F = [41, 48, 53, 57, 60, 65]
C_E = [40, 48, 55, 60, 64, 67]
BBADD9 = [46, 53, 58, 60, 62, 65]
C = [48, 52, 55, 60, 64, 67]
FADD9 = [41, 48, 55, 57, 60, 67]
GSUS = [43, 50, 55, 60, 62, 67]
E = [40, 47, 52, 56, 59, 64]
AADD9 = [45, 52, 57, 59, 61, 64]
B = [47, 54, 59, 63, 66, 71]


def pent(root):   # the major pentatonic over two octaves from root
    return [root + o + s for o in (0, 12) for s in (0, 2, 4, 7, 9)] + [root + 24]


# name, bpm, chords (a voicing a bar), cycles, seed, the melody's instrument, its scale,
# how often the melody plays (0..1), the outdoors' level, a fixed tune (the menu: (beat in the cycle, note,
# beats)) or None
PIECES = [
    ("nature-1", 68, [G, CADD9, G, DSUS, CADD9, G, D, G], 9, 11, "kalimba", pent(67), .55, 1.0, None),
    ("nature-2", 64, [D, GMAJ7_D, A, ASUS, D, GMAJ7_D, G, A], 9, 22, "flute", pent(74), .5, 1.0, None),
    ("nature-3", 70, [F, C_E, BBADD9, C, F, C_E, BBADD9, F], 9, 33, "kalimba", pent(65), .6, .9, None),
    ("menu-nature", 70, [E, AADD9, E, B, AADD9, E, B, E], 6, 44, "flute", pent(64), .5, .8,
     [(4, 76, 1), (5, 78, 1), (6, 80, 2), (8, 78, 1.5), (9.5, 76, .5), (10, 73, 2), (12, 71, 4),
      (20, 76, 1), (21, 78, 1), (22, 80, 1), (23, 83, 1), (24, 80, 2), (26, 78, 2), (28, 76, 4)]),
]

rng = np.random.default_rng(0)


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


class Mix:
    def __init__(self, n):
        self.x = np.zeros((n, 2))

    def put(self, sig, at, pan):
        i = int(at * SR)
        j = min(i + len(sig), len(self.x))
        if j <= i or i < 0:
            return
        s = sig[: j - i]
        self.x[i:j, 0] += s * np.cos(pan * np.pi / 2)
        self.x[i:j, 1] += s * np.sin(pan * np.pi / 2)


def kalimba(m, vel):
    f = hz(m)
    n = int(2.4 * SR)
    t = np.arange(n) / SR
    s = np.sin(2 * np.pi * f * t) * np.exp(-t / .9)
    s += .07 * np.sin(2 * np.pi * f * 5.95 * t) * np.exp(-t / .05)          # the tine's bright ping
    s += .1 * np.sin(2 * np.pi * f * 2.0 * t) * np.exp(-t / .4)
    s *= np.minimum(1, t / .005)
    return s * vel


def mallet(m, vel):
    """a soft wooden mallet (a marimba played gently): round, the bright partial gone almost at once"""
    f = hz(m)
    n = int(2.6 * SR)
    t = np.arange(n) / SR
    tau = 1.5 * (262 / f) ** .5
    s = np.sin(2 * np.pi * f * t) * np.exp(-t / tau)
    s += .06 * np.sin(2 * np.pi * f * 3.93 * t) * np.exp(-t / .05)
    s += .04 * np.sin(2 * np.pi * f * 2 * t) * np.exp(-t / (tau / 3))
    a = int(.008 * SR)
    s[:a] *= (1 - np.cos(np.linspace(0, np.pi, a))) / 2
    return s * vel


def flute(m, dur, vel):
    f = hz(m)
    n = int((dur + .5) * SR)
    t = np.arange(n) / SR
    vib = 1 + .004 * np.sin(2 * np.pi * 4.8 * t) * np.clip((t - .35) / .4, 0, 1)
    ph = 2 * np.pi * f * np.cumsum(vib) / SR
    s = np.sin(ph) + .18 * np.sin(2 * ph) + .05 * np.sin(3 * ph)
    breath = sosfilt(butter(2, [min(f * 1.5, 8000) / (SR / 2), min(f * 4, 15000) / (SR / 2)], btype="band", output="sos"),
                     rng.standard_normal(n)) * .1
    s += breath
    e = np.ones(n)
    a, r = int(.16 * SR), int(.5 * SR)
    e[:a] = np.linspace(0, 1, a) ** 1.5
    e[int(dur * SR):] = 0
    rl = min(r, n - int(dur * SR))
    e[int(dur * SR):int(dur * SR) + rl] = np.linspace(1, 0, rl)
    return s * e * vel


def outdoors(n, level, seed):
    """a stream (bubbling noise), a breeze (slow, low noise) and a bird now and then"""
    r = np.random.default_rng(seed)
    t = np.arange(n) / SR
    out = np.zeros((n, 2))
    for c in range(2):
        w = sosfilt(butter(2, [280 / (SR / 2), 1700 / (SR / 2)], btype="band", output="sos"), r.standard_normal(n))
        bub = sosfilt(butter(1, 9 / (SR / 2), output="sos"), np.abs(r.standard_normal(n)))   # quick ripples
        bub = bub / (np.mean(bub) + 1e-9)
        out[:, c] += w * (.6 + .4 * bub) * .012
        br = sosfilt(butter(2, 380 / (SR / 2), output="sos"), r.standard_normal(n))
        out[:, c] += br * (.6 + .4 * np.sin(2 * np.pi * t / 23 + c * 1.7 + r.uniform(0, 6))) * .05
    at = r.uniform(3, 9)
    while at < n / SR - 2:
        pan = r.uniform(.1, .9)
        f0 = r.uniform(2600, 4200)
        k = int(r.integers(2, 6))
        tt = at
        for _ in range(k):
            d = r.uniform(.07, .16)
            m = int(d * SR)
            x = np.arange(m) / SR
            sweep = f0 * (1 + r.choice([-1, 1]) * .25 * x / d)
            ch = np.sin(2 * np.pi * np.cumsum(sweep) / SR + 1.2 * np.sin(2 * np.pi * 24 * x)) * np.sin(np.pi * x / d) ** 2
            i = int(tt * SR)
            j = min(i + m, n)
            out[i:j, 0] += ch[: j - i] * .014 * np.cos(pan * np.pi / 2)
            out[i:j, 1] += ch[: j - i] * .014 * np.sin(pan * np.pi / 2)
            tt += d + r.uniform(.05, .2)
        at += r.uniform(7, 16)
    return out * level


def room_ir(r, sec=1.6):
    n = int(sec * SR)
    t = np.arange(n) / SR
    ir = np.zeros((n, 2))
    for c in range(2):
        ir[:, c] = sosfilt(butter(2, 5000 / (SR / 2), output="sos"), r.standard_normal(n)) * np.exp(-t / (sec / 6))
    ir = np.vstack([np.zeros((int(.012 * SR), 2)), ir])
    return ir / np.sqrt((ir ** 2).sum(axis=0))


def phrase(r, scale, beats):
    """a short phrase: quarters and halves stepping through the pentatonic, ending long"""
    out = []
    b = float(r.choice([0, 1, 2]))
    i = int(r.integers(2, len(scale) - 3))
    while b < beats - 1:
        ln = float(r.choice([1, 1, 1, 2, .5])) if b < beats - 2 else beats - b
        i = int(np.clip(i + r.choice([-2, -1, 1, 1, 2, 0]), 0, len(scale) - 1))
        out.append((b, scale[i], ln))
        b += ln
        if r.random() < .15:
            b += 1
    return out


def render(name, bpm, chords, cycles, seed, inst, scale, busy, nature, tune):
    r = np.random.default_rng(seed)
    bt = 60.0 / bpm
    bar = 4 * bt
    L = int(round(bar * len(chords) * cycles * SR))
    TAIL = int(5 * SR)
    n = L + TAIL
    mal = Mix(n)
    mel = Mix(n)
    low = Mix(n)
    for cy in range(cycles):
        for c, v in enumerate(chords):
            t0 = (cy * len(chords) + c) * bar
            # soft wooden mallets: the chord's upper notes in quarters, slowly turning over, now and then a rest
            ords = [[0, 1, 2, 3], [0, 2, 1, 3], [3, 2, 1, 0], [0, 2, 3, 1], [1, 2, 3, 2]]
            od = ords[(c + cy) % len(ords)] if r.random() < .6 else ords[int(r.integers(len(ords)))]
            up = v[2:]
            for q, k in enumerate(od):
                if (cy == 0 and c == 0 and q % 2) or r.random() < .18:
                    continue
                m = up[k]
                at = t0 + q * bt + r.uniform(-.01, .01)
                mal.put(mallet(m, r.uniform(.45, .65)) * .16, at, .3 + .4 * k / 3)
            # a round bass, swelling in rather than struck
            x = np.arange(int(bar * 1.15 * SR)) / SR
            be = np.minimum(1, x / .12) * np.exp(-x / 2.6)
            bs = (np.sin(2 * np.pi * hz(v[0] - 12) * x) + .12 * np.sin(4 * np.pi * hz(v[0] - 12) * x)) * be
            low.put(bs * .13, t0, .5)
            # a warm pad: the chord's middle notes, soft, swelling in and out over the bar
            x = np.arange(int((bar + 2.0) * SR)) / SR
            pe = np.sin(np.pi * np.clip(x / (bar + 2.0), 0, 1)) ** 1.2
            pd = sum(sum(np.sin(2 * np.pi * hz(m) * 2 ** (d / 1200) * x + r.uniform(0, 6)) for d in (-5, 5)) / 2
                     + .12 * np.sin(4 * np.pi * hz(m) * x) for m in v[1:5])
            low.put(pd * pe * .02, t0 - .8, .5)
    # the melody: the tune (the menu) or phrases, two bars each, here and there; not in the first two bars
    nb = len(chords) * cycles
    if tune is not None:
        cyc = len(chords) * 4
        for cy in range(cycles):
            if cy == 0 or cy % 3 == 2:
                for k in range(0, len(chords), 2):
                    if r.random() < busy * .7:
                        for (b0, m, ln) in phrase(r, scale, 8):
                            _note(mel, inst, (cy * len(chords) + k) * bar + b0 * bt, m, ln * bt, r)
                continue
            for (b0, m, ln) in tune:
                _note(mel, inst, cy * cyc * bt + b0 * bt + r.uniform(-.01, .01), m, ln * bt, r)
    else:
        for k in range(2, nb, 2):
            if r.random() < busy:
                for (b0, m, ln) in phrase(r, scale, 8):
                    _note(mel, inst, k * bar + b0 * bt, m, ln * bt, r)
    dry = mal.x + mel.x + low.x
    ir = room_ir(r)
    wet = np.stack([oaconvolve(dry[:, i], ir[:, i])[:n] for i in range(2)], axis=1)
    mix = dry * .78 + wet * .28 + outdoors(n, nature * 1.2, seed + 1)
    mix = sosfilt(butter(2, 4200 / (SR / 2), output="sos"), mix, axis=0)   # soft, nothing sharp
    mix = sosfilt(butter(1, 30 / (SR / 2), btype="high", output="sos"), mix, axis=0)
    mix[:TAIL] += mix[L:L + TAIL]
    mix = mix[:L]
    mix *= .15 / (np.sqrt((mix ** 2).mean()) + 1e-9)
    pk = np.max(np.abs(mix))
    if pk > .89:
        mix *= .89 / pk
    os.makedirs(OUT, exist_ok=True)
    tmp = os.path.join(OUT, "_%s.wav" % name)
    with wave.open(tmp, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(mix, -1, 1) * 32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "4",
                    os.path.join(OUT, name + ".ogg")], check=True)
    os.remove(tmp)
    print("%s.ogg: %d:%02d" % (name, L // SR // 60, L // SR % 60))


def _note(mix, inst, at, m, dur, r):
    if inst == "kalimba":
        mix.put(kalimba(m, r.uniform(.5, .75)) * .14, at, float(np.clip(.5 + (m - 72) / 30, .25, .75)))
    else:
        mix.put(flute(m, dur, r.uniform(.6, .8)) * .07, at, .55)


if __name__ == "__main__":
    only = sys.argv[1:]
    for P in PIECES:
        if not only or P[0] in only:
            render(*P)
