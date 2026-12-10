"""Synthesises bright, natural-sounding music into assets/music: three pieces for the game (nature-1..3.ogg)
and a theme for the main menu (menu-nature.ogg). A fingerpicked nylon guitar (Karplus-Strong) on open major
chords, a kalimba or a wooden flute playing short phrases of the major pentatonic, a round bass, a light pad,
and under it all a quiet outdoors: a stream, a breeze, now and then a bird. Major keys only, an unhurried
tempo (72-84 beats a minute), a small room's reverb. Each piece is a whole number of chord cycles and its
tail is laid over its start, so it can also loop without a seam.
    python3 tools/make_nature.py [name …]   (needs numpy, scipy and ffmpeg)"""
import numpy as np, os, subprocess, wave, sys
from scipy.signal import butter, sosfilt, oaconvolve, resample_poly

SR = 44100
OUT = os.environ.get("MUSIC_OUT") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "music")

# guitar voicings, bass first (MIDI)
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


# name, bpm, chords (a voicing a bar), cycles, seed, the melody's instrument, its scale, picking pattern,
# how often the melody plays (0..1), the outdoors' level, a fixed tune (the menu: (beat in the cycle, note,
# beats)) or None
PIECES = [
    ("nature-1", 76, [G, CADD9, G, DSUS, CADD9, G, D, G], 9, 11, "kalimba", pent(67),
     [0, 4, 2, 5, 1, 4, 2, 3], .55, 1.0, None),
    ("nature-2", 72, [D, GMAJ7_D, A, ASUS, D, GMAJ7_D, G, A], 9, 22, "flute", pent(74),
     [0, 3, 4, 5, 2, 5, 4, 3], .5, 1.0, None),
    ("nature-3", 80, [F, C_E, BBADD9, C, F, C_E, BBADD9, F], 9, 33, "kalimba", pent(65),
     [0, 4, 3, 5, 1, 5, 4, 2], .6, .9, None),
    ("menu-nature", 78, [E, AADD9, E, B, AADD9, E, B, E], 6, 44, "flute", pent(64),
     [0, 4, 2, 5, 1, 4, 3, 5], .5, .8,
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


_ks = {}


def guitar(m, var):
    """a nylon string, plucked (Karplus-Strong, worked out a period at a time); a few takes per note"""
    key = (m, var)
    if key in _ks:
        return _ks[key]
    r = np.random.default_rng(m * 7 + var)
    f = hz(m)
    K = 4                                           # worked out at 4× the rate: the period in quarter samples
    sr = SR * K
    N = int(round(sr / f - .5))                     # the loop's average adds half a sample
    n = int(3.2 * sr)
    y = np.zeros(n + N + 1)
    exc = r.uniform(-1, 1, N)
    exc = sosfilt(butter(2, 2200 / (sr / 2), output="sos"), exc)   # a soft fingertip, not a pick
    exc -= exc.mean()
    y[1:N + 1] = exc
    g = .5 * (.9975 if m < 55 else .9955)
    k = N + 1
    while k < len(y):
        e = min(k + N, len(y))
        y[k:e] = g * (y[k - N:e - N] + y[k - N - 1:e - N - 1])
        k = e
    s = resample_poly(y[1:n + 1], 1, K)
    s = sosfilt(butter(2, 3600 / (SR / 2), output="sos"), s)       # nylon: warm, no fizz
    n = len(s)
    s *= np.minimum(1, np.arange(n) / (.002 * SR))
    s[-int(.3 * SR):] *= np.linspace(1, 0, int(.3 * SR))
    s /= np.max(np.abs(s)) + 1e-9
    _ks[key] = s
    return s


def kalimba(m, vel):
    f = hz(m)
    n = int(2.4 * SR)
    t = np.arange(n) / SR
    s = np.sin(2 * np.pi * f * t) * np.exp(-t / .9)
    s += .22 * np.sin(2 * np.pi * f * 5.95 * t) * np.exp(-t / .08)          # the tine's bright ping
    s += .1 * np.sin(2 * np.pi * f * 2.0 * t) * np.exp(-t / .4)
    s *= np.minimum(1, t / .002)
    return s * vel


def flute(m, dur, vel):
    f = hz(m)
    n = int((dur + .5) * SR)
    t = np.arange(n) / SR
    vib = 1 + .004 * np.sin(2 * np.pi * 4.8 * t) * np.clip((t - .35) / .4, 0, 1)
    ph = 2 * np.pi * f * np.cumsum(vib) / SR
    s = np.sin(ph) + .18 * np.sin(2 * ph) + .05 * np.sin(3 * ph)
    breath = sosfilt(butter(2, [min(f * 1.5, 8000) / (SR / 2), min(f * 4, 15000) / (SR / 2)], btype="band", output="sos"),
                     rng.standard_normal(n)) * .25
    s += breath
    e = np.ones(n)
    a, r = int(.09 * SR), int(.35 * SR)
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
        w = sosfilt(butter(2, [500 / (SR / 2), 4200 / (SR / 2)], btype="band", output="sos"), r.standard_normal(n))
        bub = sosfilt(butter(1, 9 / (SR / 2), output="sos"), np.abs(r.standard_normal(n)))   # quick ripples
        bub = bub / (np.mean(bub) + 1e-9)
        out[:, c] += w * (.55 + .45 * bub) * .016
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
            ch = np.sin(2 * np.pi * np.cumsum(sweep) / SR + 3 * np.sin(2 * np.pi * 30 * x)) * np.sin(np.pi * x / d) ** 2
            i = int(tt * SR)
            j = min(i + m, n)
            out[i:j, 0] += ch[: j - i] * .022 * np.cos(pan * np.pi / 2)
            out[i:j, 1] += ch[: j - i] * .022 * np.sin(pan * np.pi / 2)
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


def render(name, bpm, chords, cycles, seed, inst, scale, pattern, busy, nature, tune):
    r = np.random.default_rng(seed)
    bt = 60.0 / bpm
    bar = 4 * bt
    L = int(round(bar * len(chords) * cycles * SR))
    TAIL = int(5 * SR)
    n = L + TAIL
    gtr = Mix(n)
    mel = Mix(n)
    low = Mix(n)
    for cy in range(cycles):
        for c, v in enumerate(chords):
            t0 = (cy * len(chords) + c) * bar
            # the guitar: eighths of the picking pattern, the bass a little louder, the timing a little loose
            for e, idx in enumerate(pattern):
                if cy == 0 and c == 0 and e % 2:
                    continue                                    # the first bar: a gentler start
                m = v[idx]
                vel = (.85 if idx <= 1 else .55) * r.uniform(.85, 1.05)
                at = t0 + e * bt / 2 + r.uniform(-.008, .008)
                pan = .32 + .36 * idx / 5
                gtr.put(guitar(m, int(r.integers(3))) * vel * .2, at, pan)
            # a round bass on the first beat, an octave under the guitar's own
            x = np.arange(int(bar * 1.1 * SR)) / SR
            bs = np.sin(2 * np.pi * hz(v[0] - 12) * x) * np.exp(-x / 1.6) * np.minimum(1, x / .01)
            low.put(bs * .16, t0, .5)
            # a light pad: the chord's upper notes, soft, swelling in
            x = np.arange(int((bar + 1.5) * SR)) / SR
            pe = np.sin(np.pi * np.clip(x / (bar + 1.5), 0, 1)) ** 1.5
            pd = sum(np.sin(2 * np.pi * hz(m) * x + r.uniform(0, 6)) + .2 * np.sin(4 * np.pi * hz(m) * x) for m in v[2:5])
            low.put(pd * pe * .012, t0 - .5, .5)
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
    dry = gtr.x + mel.x + low.x
    ir = room_ir(r)
    wet = np.stack([oaconvolve(dry[:, i], ir[:, i])[:n] for i in range(2)], axis=1)
    mix = dry * .8 + wet * .22 + outdoors(n, nature, seed + 1)
    mix = sosfilt(butter(1, 30 / (SR / 2), btype="high", output="sos"), mix, axis=0)
    mix[:TAIL] += mix[L:L + TAIL]
    mix = mix[:L]
    mix *= .19 / (np.sqrt((mix ** 2).mean()) + 1e-9)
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
