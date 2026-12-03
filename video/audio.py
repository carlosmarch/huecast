"""Soundtrack for the Huecast reel: a warm 100 BPM loop plus the sound of
each scene (rain, thunder, snow, taps, ticks, the brand chime), placed from
the cues the renderer writes. The mix wraps around, so it loops seamlessly.

    python3 audio.py frames/cues.json reel.wav
"""
import json
import sys
import wave

import numpy as np

SR = 44100
rng = np.random.default_rng(3)

cues = json.load(open(sys.argv[1]))
out_path = sys.argv[2]
DUR = cues['duration'] / 1000
BEAT = 60 / cues['bpm']
N = int(round(DUR * SR))
mix = np.zeros((N, 2))


def t_(sec):
    return np.arange(int(sec * SR)) / SR


def place(sig, at, gain=1.0, pan=0.0):
    """Add a mono or stereo signal at `at` seconds, wrapping past the end."""
    if sig.ndim == 1:
        l, r = np.sqrt(0.5 - pan / 2), np.sqrt(0.5 + pan / 2)
        sig = np.stack([sig * l, sig * r], 1)
    idx = (int(round(at * SR)) + np.arange(len(sig))) % N
    np.add.at(mix, idx, sig * gain)


def fft_filter(x, lo=None, hi=None):
    """Brick-ish band filter with soft edges, in the frequency domain."""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if lo:
        g *= 1 / (1 + (lo / np.maximum(f, 1)) ** 4)
    if hi:
        g *= 1 / (1 + (f / hi) ** 4)
    return np.fft.irfft(X * g, len(x))


def env(n, a, d, sustain_end=None):
    t = np.arange(n) / SR
    e = np.minimum(t / max(a, 1e-4), 1) * np.exp(-np.maximum(t - a, 0) / d)
    return e


def midi(m):
    return 440 * 2 ** ((m - 69) / 12)


def noise(sec):
    return rng.standard_normal(int(sec * SR))


# ---------------------------------------------------------------- music
# F maj7 · A m7 · D m9 · C add9   (one chord a bar of 4 beats)
CHORDS = [[53, 57, 60, 64], [57, 60, 64, 67], [50, 53, 57, 60, 64], [48, 52, 55, 62]]
BAR = 4 * BEAT
bars = int(round(DUR / BAR))
drums_from = 2 * BAR          # the beat drops with the third scene
outro = DUR - 6 * BEAT        # end card

for b in range(bars):
    start = b * BAR
    ch = CHORDS[b % 4]
    # pad: detuned saws, lowpassed, slow swell
    tt = t_(BAR + 1.2)
    pad = np.zeros(len(tt))
    for m in ch:
        for det in (-0.08, 0.08):
            ph = 2 * np.pi * midi(m + det) * tt
            pad += np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.25 * np.sin(3 * ph)
    pad = fft_filter(pad, hi=1800)
    shape = np.minimum(tt / 0.5, 1) * np.clip((BAR + 1.2 - tt) / 1.2, 0, 1)
    place(pad * shape, start, 0.018, pan=-0.15)
    place(pad * shape, start + 0.012, 0.018, pan=0.15)

    # bass: root on each beat, sidechained feel
    root = ch[0] - 12
    if start >= drums_from:
        for k in range(4):
            tb = t_(BEAT)
            s = np.sin(2 * np.pi * midi(root) * tb) + 0.3 * np.sin(4 * np.pi * midi(root) * tb)
            s *= np.minimum(tb / 0.06, 1) * np.exp(-tb / 0.35)
            place(s, start + k * BEAT, 0.22)

    # pluck arpeggio in eighths
    if start >= BAR:
        pattern = [0, 2, 1, 3, 2, 1, 3, 2]
        for k in range(8):
            m = ch[pattern[k] % len(ch)] + 12
            tp = t_(0.6)
            s = (np.sin(2 * np.pi * midi(m) * tp) + 0.4 * np.sin(4 * np.pi * midi(m) * tp + 1)) * np.exp(-tp / 0.16)
            s *= np.minimum(tp / 0.004, 1)
            place(s, start + k * BEAT / 2, 0.06, pan=0.35 if k % 2 else -0.35)

# drums
nbeats = int(round(DUR / BEAT))
for k in range(nbeats):
    at = k * BEAT
    if at < drums_from or at >= DUR - 2 * BEAT:
        continue
    tk = t_(0.45)
    f = 45 + 95 * np.exp(-tk / 0.04)
    kick = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tk / 0.18)
    place(kick, at, 0.55)
    hat = fft_filter(noise(0.08), lo=7000) * np.exp(-t_(0.08) / 0.018)
    place(hat, at + BEAT / 2, 0.12, pan=0.25)
    if k % 2 == 1:
        clap = fft_filter(noise(0.25), lo=900, hi=5000) * np.exp(-t_(0.25) / 0.06)
        place(clap, at, 0.18)

# ---------------------------------------------------------------- sounds
def boom():
    tt = t_(2.5)
    f = 32 + 60 * np.exp(-tt / 0.15)
    s = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / 0.9)
    s += fft_filter(noise(2.5), hi=400) * np.exp(-tt / 0.3) * 0.3
    return s


def riser(sec=2.2):
    tt = t_(sec)
    x = noise(sec)
    out = np.zeros_like(x)
    seg = int(0.05 * SR)
    for i in range(0, len(x), seg):
        c = 400 + 5000 * (i / len(x)) ** 2
        out[i:i + seg] = fft_filter(x[i:i + seg + 0], lo=c * 0.7, hi=c * 1.4)
    return out * (tt / sec) ** 1.5 * np.clip((sec - tt) / 0.15, 0, 1)


def rain(sec):
    x = fft_filter(noise(sec), lo=900, hi=9000)
    drops = np.zeros_like(x)
    for p in rng.integers(0, len(x) - 2000, int(sec * 60)):
        drops[p:p + 600] += rng.standard_normal(600) * np.exp(-np.arange(600) / 90)
    tt = t_(sec)
    fade = np.minimum(tt / 0.15, 1) * np.clip((sec - tt) / 0.12, 0, 1)
    return (x * 0.6 + fft_filter(drops, lo=2000) * 0.5) * fade


def thunder(sec):
    tt = t_(sec)
    crack = fft_filter(noise(sec), lo=200) * np.exp(-tt / 0.08)
    rumble = fft_filter(np.cumsum(noise(sec)) * 0.02, hi=160)
    rumble = rumble / (np.abs(rumble).max() + 1e-9) * np.minimum(tt / 0.25, 1) * np.exp(-tt / 1.1)
    return crack * 0.5 + rumble * 1.3


def sparkle(sec):
    s = np.zeros(int(sec * SR))
    notes = [84, 88, 91, 96, 93, 89]
    for i in range(14):
        at = rng.uniform(0, sec - 0.5)
        m = notes[rng.integers(len(notes))]
        tt = t_(0.5)
        b = np.sin(2 * np.pi * midi(m) * tt) * np.exp(-tt / 0.15)
        p = int(at * SR)
        s[p:p + len(b)] += b * rng.uniform(0.4, 1)
    return s


def hit():
    """The cut: a punchy low impact with a bright noise snap."""
    tt = t_(0.9)
    f = 50 + 160 * np.exp(-tt / 0.03)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / 0.22)
    snap = fft_filter(noise(0.9), lo=1500) * np.exp(-tt / 0.035)
    sub = np.sin(2 * np.pi * 41 * tt) * np.exp(-tt / 0.5) * np.minimum(tt / 0.01, 1)
    return np.tanh(1.6 * (body + 0.55 * snap + 0.5 * sub))


def tick():
    tt = t_(0.04)
    return np.sin(2 * np.pi * 2600 * tt) * np.exp(-tt / 0.006)


def tap():
    tt = t_(0.09)
    return (np.sin(2 * np.pi * 1300 * tt * (1 - tt * 3)) * np.exp(-tt / 0.018)
            + fft_filter(noise(0.09), lo=3000) * np.exp(-tt / 0.006) * 0.4)


def key():
    tt = t_(0.05)
    return fft_filter(noise(0.05), lo=1500, hi=7000) * np.exp(-tt / 0.008)


def press():
    tt = t_(0.7)
    f = 180 + 120 * tt
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.minimum(tt / 0.05, 1) * np.exp(-tt / 0.35)


def whoosh():
    sec = 0.8
    tt = t_(sec)
    x = noise(sec)
    out = np.zeros_like(x)
    seg = int(0.04 * SR)
    for i in range(0, len(x), seg):
        c = 3000 * np.exp(-3 * i / len(x)) + 300
        out[i:i + seg] = fft_filter(x[i:i + seg], lo=c * 0.6, hi=c * 1.6)
    return out * np.sin(np.pi * tt / sec) ** 2


def roll():
    s = np.zeros(int(0.2 * SR))
    for i, m in enumerate((88, 95)):
        tt = t_(0.12)
        b = np.sin(2 * np.pi * midi(m) * tt) * np.exp(-tt / 0.04)
        p = int(i * 0.06 * SR)
        s[p:p + len(b)] += b
    return s


def chime():
    sec = 3.4
    tt = t_(sec)
    s = np.zeros(len(tt))
    for m, d in ((77, 0), (81, 0.09), (84, 0.18), (89, 0.27)):
        p = int(d * SR)
        u = tt[:len(tt) - p]
        for h, a in ((1, 1), (2.76, 0.25), (5.4, 0.08)):
            s[p:] += a * np.sin(2 * np.pi * midi(m) * h * u) * np.exp(-u / (1.4 / h))
    return s


scene_starts = sorted({c['t'] for c in cues['cues'] if c['name'] in ('rain', 'thunder', 'snow')})
for c in cues['cues']:
    at, name = c['t'] / 1000, c['name']
    bed = 4 * BEAT
    if name == 'boom':
        place(boom(), at, 0.7)
    elif name == 'rise':
        place(riser(2.0), at + 4 * BEAT - 2.0, 0.12)
        place(sparkle(2.0), at + 0.1, 0.05, pan=0.2)
    elif name == 'rain':
        place(rain(bed), at, 0.16)
    elif name == 'thunder':
        place(thunder(bed), at, 0.55)
        place(rain(bed), at, 0.08)
    elif name == 'snow':
        place(sparkle(bed), at, 0.07, pan=-0.2)
        place(fft_filter(noise(bed), lo=300, hi=1500) * np.sin(np.pi * t_(bed) / bed), at, 0.05)
    elif name == 'hit':
        place(hit(), at, 0.55)
    elif name == 'tick':
        place(tick(), at, 0.22, pan=rng.uniform(-0.4, 0.4))
    elif name == 'tap':
        place(tap(), at, 0.35)
    elif name == 'key':
        place(key(), at, 0.3, pan=rng.uniform(-0.2, 0.2))
    elif name == 'press':
        place(press(), at, 0.25)
    elif name == 'whoosh':
        place(whoosh(), at, 0.3)
    elif name == 'roll':
        place(roll(), at, 0.18)
    elif name == 'chime':
        place(chime(), at, 0.22)
        place(boom() * 0.5, at, 0.5)

# a gap of near silence right before every cut makes it land harder
for c in cues['cues']:
    if c['name'] in ('hit', 'boom'):
        e = int(round(c['t'] / 1000 * SR))
        g = np.ones(int(0.12 * SR))
        g[-int(0.07 * SR):] = 0.15
        idx = (e - len(g) + np.arange(len(g))) % N
        mix[idx] *= g[:, None]

# ---------------------------------------------------------------- reverb + master
ir_len = int(1.6 * SR)
ir = rng.standard_normal((ir_len, 2)) * np.exp(-np.arange(ir_len) / (0.4 * SR))[:, None]
ir[:int(0.01 * SR)] = 0
wet = np.zeros_like(mix)
L = 1 << int(np.ceil(np.log2(N + ir_len)))
for ch in range(2):
    full = np.fft.irfft(np.fft.rfft(mix[:, ch], L) * np.fft.rfft(ir[:, ch], L), L)[:N + ir_len]
    w = full[:N].copy()
    w[:ir_len] += full[N:N + ir_len]          # tail wraps to the start: seamless loop
    wet[:, ch] = w
wet *= 0.25 / (np.abs(wet).max() + 1e-9) * np.abs(mix).max()
master = mix + wet
master = np.tanh(master / np.abs(master).max() * 1.4)
master *= 0.89 / np.abs(master).max()

pcm = (master * 32767).astype(np.int16)
with wave.open(out_path, 'wb') as w:
    w.setnchannels(2)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(pcm.tobytes())
print(f'{out_path}: {DUR:.2f}s')
