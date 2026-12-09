"""Synthesises calm music into assets/music: three long background pieces for concentration in the game
(calm-1..3.ogg) and a theme for the main menu (menu-calm.ogg). Soft felt-piano phrases over slow warm pads,
a round low bass and a hush of air, all in a long reverb. Slow (56-66 beats a minute), no drums, nothing
sudden; the piano leaves whole bars empty so the music breathes. Each piece is a whole number of chord
cycles and its tail is laid over its start, so it can also loop without a seam.
    python3 tools/make_calm.py   (needs numpy, scipy and ffmpeg)"""
import numpy as np, os, subprocess, wave, sys
from scipy.signal import butter, sosfilt, oaconvolve

SR = 44100
OUT = os.environ.get("MUSIC_OUT") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "music")

# name, beats a minute, chords (pad notes, bass, the scale the piano picks from), beats a chord, cycles,
# seed, how busy the piano is (0..1), melody (the menu: a fixed tune; None: phrases made up as it goes)
D_MAJ = [62, 64, 66, 69, 71, 74, 76, 78, 81, 83]
A_MIN = [57, 60, 62, 64, 67, 69, 72, 74, 76, 79]
EB_MAJ = [63, 65, 67, 70, 72, 75, 77, 79, 82, 84]
C_MAJ = [60, 62, 64, 67, 69, 72, 74, 76, 79, 81]
PIECES = [
    ("calm-1", 60, [([50, 57, 61, 64, 66], 38, D_MAJ), ([54, 57, 61, 64, 69], 42, D_MAJ),
                    ([55, 59, 62, 66, 69], 43, D_MAJ), ([52, 55, 59, 62, 66], 40, D_MAJ)], 8, 8, 101, .55, None),
    ("calm-2", 56, [([57, 60, 64, 67, 71], 33, A_MIN), ([53, 57, 60, 64, 67], 29, A_MIN),
                    ([48, 55, 59, 62, 64], 36, A_MIN), ([55, 59, 62, 64, 69], 31, A_MIN)], 8, 7, 202, .4, None),
    ("calm-3", 64, [([51, 58, 62, 65, 67], 39, EB_MAJ), ([48, 55, 58, 62, 63], 36, EB_MAJ),
                    ([56, 60, 63, 67, 70], 44, EB_MAJ), ([58, 62, 65, 67, 72], 46, EB_MAJ)], 8, 8, 303, .5, None),
    # the menu: Cmaj9 Am9 Fmaj9 G6sus, a tune that comes back every cycle with small changes
    ("menu-calm", 66, [([48, 55, 59, 62, 64], 36, C_MAJ), ([45, 52, 55, 60, 64], 33, C_MAJ),
                       ([41, 48, 57, 60, 64], 29, C_MAJ), ([43, 50, 55, 60, 62], 31, C_MAJ)], 8, 5, 404, .7,
     # (beat in the cycle, note, beats long)
     [(0, 76, 2), (2, 74, 1), (3, 72, 1), (4, 74, 3), (8, 72, 2), (10, 71, 1), (11, 69, 1), (12, 72, 3),
      (16, 69, 2), (18, 72, 1), (19, 76, 1), (20, 79, 3), (24, 77, 1.5), (25.5, 76, .5), (26, 74, 2), (28, 72, 4)]),
]


def hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def env(n, a, r):
    e = np.ones(n)
    na, nr = max(1, min(n, int(a * SR))), max(1, min(n, int(r * SR)))
    e[:na] = (1 - np.cos(np.linspace(0, np.pi, na))) / 2
    e[-nr:] *= (1 + np.cos(np.linspace(0, np.pi, nr))) / 2
    return e


class Mix:
    def __init__(self, n):
        self.x = np.zeros((n, 2))

    def put(self, sig, at, pan):
        i = int(at * SR)
        j = min(i + len(sig), len(self.x))
        if j <= i:
            return
        s = sig[: j - i]
        self.x[i:j, 0] += s * np.cos(pan * np.pi / 2)
        self.x[i:j, 1] += s * np.sin(pan * np.pi / 2)


def pad(rng, f, dur):
    """a warm pad voice: three detuned voices of soft harmonics, each partial breathing on its own"""
    n = int(dur * SR)
    t = np.arange(n) / SR
    s = np.zeros(n)
    for d in (-7, 0, 7):
        fd = f * 2 ** (d / 1200)
        for k, a in ((1, 1.0), (2, .35), (3, .14), (4, .06), (5, .025)):
            ph = rng.uniform(0, 2 * np.pi)
            lfo = 1 + .25 * np.sin(2 * np.pi * rng.uniform(.03, .09) * t + rng.uniform(0, 6))
            s += a * lfo * np.sin(2 * np.pi * fd * k * t + ph)
    return s / 3


def piano(rng, f, dur, vel):
    """a soft felt piano: slightly stretched partials, the high ones dying first, a muffled attack"""
    ring = max(dur, 1.0) + 2.5
    n = int(ring * SR)
    t = np.arange(n) / SR
    tau = 2.6 * (220 / f) ** .35
    s = np.zeros(n)
    B = .00035
    for k in range(1, 8):
        fk = k * f * np.sqrt(1 + B * k * k)
        if fk > 7000:
            break
        a = (1 / k ** 1.6) * (.6 + .4 * vel) ** (k - 1)
        s += a * np.exp(-t / (tau / k ** .7)) * np.sin(2 * np.pi * fk * t + rng.uniform(0, 6))
    s *= np.minimum(1, t / .012)                      # felt: no click
    # the key let go: a gentle damping after the note's length
    rel = np.ones(n)
    i = int(dur * SR)
    if i < n:
        rel[i:] = np.exp(-(t[i:] - dur) / .45)
    return s * rel * vel


def reverb_ir(rng, sec=4.2):
    n = int(sec * SR)
    t = np.arange(n) / SR
    ir = np.zeros((n, 2))
    sos = butter(2, 3800 / (SR / 2), output="sos")
    for c in range(2):
        noise = rng.standard_normal(n)
        noise = sosfilt(sos, noise)
        ir[:, c] = noise * np.exp(-t / (sec / 6.5))
    pre = int(.025 * SR)
    ir = np.vstack([np.zeros((pre, 2)), ir])
    return ir / np.sqrt((ir ** 2).sum(axis=0))


def phrase(rng, scale, chord, start_beat, beats, busy):
    """a made-up phrase over one chord: a few notes stepping through the scale, landing on a chord tone"""
    out = []
    if rng.random() > busy:
        return out                                     # a bar or two of nothing: the music breathes
    pats = [[0, 1.5, 3], [0, 2, 3, 5], [1, 2.5, 4], [0, 3, 4.5, 6], [2, 3, 4], [0, 1, 2, 4, 6]]
    p = pats[rng.integers(len(pats))]
    tones = [m for m in scale if (m % 12) in [c % 12 for c in chord]]
    i = int(rng.integers(2, len(scale) - 3))
    for j, b in enumerate(p):
        if b >= beats:
            break
        i = int(np.clip(i + rng.choice([-2, -1, -1, 1, 1, 2, 0]), 0, len(scale) - 1))
        m = scale[i]
        if j == len(p) - 1:                            # the last note on a tone of the chord
            m = min(tones, key=lambda x: abs(x - m)) if tones else m
        nxt = p[j + 1] if j + 1 < len(p) else beats
        out.append((start_beat + b, m, max(.8, nxt - b), rng.uniform(.45, .8)))
    return out


def render(name, bpm, chords, beats, cycles, seed, busy, tune):
    rng = np.random.default_rng(seed)
    bt = 60.0 / bpm
    ch = beats * bt
    L = int(round(ch * len(chords) * cycles * SR))
    TAIL = int(9 * SR)
    dry = Mix(L + TAIL)
    pno = Mix(L + TAIL)
    for cy in range(cycles):
        for c, (notes, bass, scale) in enumerate(chords):
            t0 = (cy * len(chords) + c) * ch
            dur = ch + 3.0                                     # into the next chord: a slow crossfade
            e = env(int(dur * SR), 2.8, 3.6)
            for i, m in enumerate(notes):
                dry.put(pad(rng, hz(m), dur) * e * .05, t0, .2 + .6 * i / (len(notes) - 1))
            x = np.arange(int(dur * SR)) / SR
            b = (np.sin(2 * np.pi * hz(bass) * x) + .2 * np.sin(2 * np.pi * 2 * hz(bass) * x)) * e * .12
            dry.put(b, t0, .5)
            # the piano: the tune (the menu) or phrases made up as it goes, from the second chord of the
            # first cycle on (the music starts with the pads alone)
            if cy == 0 and c == 0:
                continue
            notes_p = []
            if tune is not None:
                if cy % 2 == 1 or cy == cycles - 1 or (cy == 0 and c > 0):
                    for (b0, m, ln) in tune:
                        if c * beats <= b0 < (c + 1) * beats:
                            off = rng.uniform(-.03, .03) * bt
                            notes_p.append((b0 - c * beats + off / bt, m, ln, rng.uniform(.55, .75)))
                else:
                    notes_p = phrase(rng, scale, notes, 0, beats, busy * .8)
            else:
                notes_p = phrase(rng, scale, notes, 0, beats, busy)
            for (b0, m, ln, v) in notes_p:
                sig = piano(rng, hz(m), ln * bt, v)
                pan = .5 + (m - 70) / 40
                pno.put(sig * .09, t0 + b0 * bt, float(np.clip(pan, .2, .8)))
                if rng.random() < .25:                       # now and then a soft fifth below
                    pno.put(piano(rng, hz(m - 7), ln * bt, v * .6) * .05, t0 + b0 * bt + .01, .45)
    # air: a hush of filtered noise, slowly swelling
    n = L + TAIL
    t = np.arange(n) / SR
    sos = butter(2, [180 / (SR / 2), 900 / (SR / 2)], btype="band", output="sos")
    air = np.stack([sosfilt(sos, rng.standard_normal(n)), sosfilt(sos, rng.standard_normal(n))], axis=1)
    air *= (.55 + .45 * np.sin(2 * np.pi * t / (ch * 2) + 1.3))[:, None] * .012
    mix = dry.x + pno.x * 1.0 + air
    # warm: a gentle low-pass over everything
    mix = sosfilt(butter(2, 6000 / (SR / 2), output="sos"), mix, axis=0)
    ir = reverb_ir(rng)
    wet = np.stack([oaconvolve(mix[:, 0], ir[:, 0])[:n], oaconvolve(mix[:, 1], ir[:, 1])[:n]], axis=1)
    pw = np.stack([oaconvolve(pno.x[:, 0], ir[:, 0])[:n], oaconvolve(pno.x[:, 1], ir[:, 1])[:n]], axis=1)
    mix = mix * .72 + wet * .32 + pw * .18
    # the seam: the tail after the end is laid over the start
    mix[:TAIL] += mix[L:L + TAIL]
    mix = mix[:L]
    # a calm level (an RMS of about .19 of full scale; the menu and game mp3 tracks sit near .36), no peak over .85
    mix *= .19 / (np.sqrt((mix ** 2).mean()) + 1e-9)
    pk = np.max(np.abs(mix))
    if pk > .85:
        mix *= .85 / pk
    os.makedirs(OUT, exist_ok=True)
    tmp = os.path.join(OUT, "_%s.wav" % name)
    with wave.open(tmp, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((np.clip(mix, -1, 1) * 32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "4",
                    os.path.join(OUT, name + ".ogg")], check=True)
    os.remove(tmp)
    print("%s.ogg: %d:%02d" % (name, L // SR // 60, L // SR % 60))


if __name__ == "__main__":
    only = sys.argv[1:]
    for P in PIECES:
        if not only or P[0] in only:
            render(*P)
