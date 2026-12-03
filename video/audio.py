"""Soundtrack for the Huecast reel: a 120 BPM track driven by the edit plus the sound of
each shot (a stab on every type card, the sky's own sound on every cut,
ticks, taps, typing, the logo chime), placed from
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
# The edit drives the music: staccato stabs on the type cards, the groove
# from the first match cut to the end card, a held chord under the logo.
CHORDS = [[53, 57, 60, 64], [57, 60, 64, 67], [50, 53, 57, 60, 64], [48, 52, 55, 62]]
BAR = 4 * BEAT
first = lambda name: next(c['t'] / 1000 for c in cues['cues'] if c['name'] == name)
groove_from = next(c['t'] / 1000 for c in cues['cues'] if c['name'].startswith('m-'))
groove_to = first('logo')
chord_at = lambda t: CHORDS[int(t / BAR) % 4]


def pad_note(ch, sec, cutoff=1800):
    tt = t_(sec)
    s = np.zeros(len(tt))
    for m in ch:
        for det in (-0.08, 0.08):
            ph = 2 * np.pi * midi(m + det) * tt
            s += np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.25 * np.sin(3 * ph)
    return fft_filter(s, hi=cutoff)


def stab(ch, sec=0.22):
    tt = t_(sec)
    s = pad_note([m + 12 for m in ch], sec, 5000) * np.exp(-tt / 0.07) * np.minimum(tt / 0.003, 1)
    return s / (np.abs(s).max() + 1e-9)


def kick():
    tk = t_(0.45)
    f = 45 + 95 * np.exp(-tk / 0.04)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tk / 0.18)


# a soft bed under everything except the cold open, so the open hits dry
bars = int(np.ceil(DUR / BAR))
for b in range(bars):
    start = b * BAR
    if start + BAR <= first('type') + 3.0:
        continue
    sec = BAR + 1.0
    tt = t_(sec)
    shape = np.minimum(tt / 0.4, 1) * np.clip((sec - tt) / 1.0, 0, 1)
    p = pad_note(chord_at(start), sec) * shape
    place(p, start, 0.014, pan=-0.2)
    place(p, start + 0.011, 0.014, pan=0.2)

# the groove
nbeats = int(round(DUR / BEAT))
for k in range(nbeats):
    at = k * BEAT
    if not (groove_from - 0.01 <= at < groove_to - 0.01):
        continue
    place(kick(), at, 0.5)
    root = chord_at(at)[0] - 12
    for half in (0, 1):                       # eighth-note bass
        tb = t_(BEAT / 2)
        s = np.sin(2 * np.pi * midi(root) * tb) + 0.35 * np.sin(4 * np.pi * midi(root) * tb)
        s *= np.minimum(tb / 0.01, 1) * np.exp(-tb / 0.12)
        place(s, at + half * BEAT / 2, 0.2 if half else 0.26)
    hat = fft_filter(noise(0.06), lo=7000) * np.exp(-t_(0.06) / 0.015)
    place(hat, at + BEAT / 2, 0.12, pan=0.3)
    place(hat * 0.5, at + BEAT / 4, 0.1, pan=-0.3)
    place(hat * 0.5, at + 3 * BEAT / 4, 0.1, pan=-0.3)
    if k % 2 == 1:
        clap = fft_filter(noise(0.25), lo=900, hi=5000) * np.exp(-t_(0.25) / 0.06)
        place(clap, at, 0.2)
    ch = chord_at(at)                         # sixteenth plucks
    for q in range(4):
        m = ch[(k * 4 + q * 3) % len(ch)] + 24
        tp = t_(0.3)
        s = np.sin(2 * np.pi * midi(m) * tp) * np.exp(-tp / 0.08) * np.minimum(tp / 0.003, 1)
        place(s, at + q * BEAT / 4, 0.035, pan=0.4 if q % 2 else -0.4)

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
    n = int(sec * SR)
    s = np.zeros(n)
    notes = [84, 88, 91, 96, 93, 89]
    for _ in range(max(3, int(sec * 6))):
        m = notes[rng.integers(len(notes))]
        tt = t_(0.5)
        b = np.sin(2 * np.pi * midi(m) * tt) * np.exp(-tt / 0.15) * rng.uniform(0.4, 1)
        p = int(rng.uniform(0, max(sec - 0.1, 0.01)) * SR)
        k = min(len(b), n - p)
        s[p:p + k] += b[:k]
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


WEATHER = {
    'rain': lambda s: rain(s) * 0.9,
    'snow': lambda s: sparkle(s) * 1.4,
    'storm': lambda s: thunder(s) * 0.9,
    'fog': lambda s: fft_filter(noise(s), lo=200, hi=900) * np.sin(np.pi * t_(s) / s) * 0.5,
    'heat': lambda s: fft_filter(noise(s), lo=60, hi=300) * np.minimum(t_(s) / 0.02, 1) * 0.8,
    'night': lambda s: sparkle(s) * 0.9,
    'dawn': lambda s: sparkle(s) * 0.7,
    'dusk': lambda s: fft_filter(noise(s), lo=400, hi=2000) * np.sin(np.pi * t_(s) / s) * 0.3,
}
for c in cues['cues']:
    at, name = c['t'] / 1000, c['name']
    if name == 'type':
        place(stab(chord_at(at)), at, 0.28)
        place(kick() * 0.7, at, 0.5)
    elif name in WEATHER:                     # cold-open sky flash
        place(WEATHER[name](0.3), at, 0.3)
        place(hit() * 0.6, at, 0.35)
    elif name.startswith('m-'):               # match cut
        if abs(at - groove_from) < 1e-6:
            place(boom(), at, 0.45)
        place(WEATHER[name[2:]](0.5), at, 0.22)
    elif name == 'hero':
        place(whoosh(), at, 0.25)
        place(boom(), at, 0.45)
    elif name == 'tick':
        place(tick(), at, 0.22, pan=rng.uniform(-0.4, 0.4))
    elif name == 'tap':
        place(tap(), at, 0.35)
    elif name == 'key':
        place(key(), at, 0.32, pan=rng.uniform(-0.2, 0.2))
    elif name == 'press':
        place(press(), at, 0.25)
    elif name == 'whoosh':
        place(whoosh(), at, 0.3)
    elif name == 'logo':
        place(chime(), at, 0.24)
        place(boom() * 0.6, at, 0.5)
        sec = DUR - at + 0.5
        tt = t_(sec)
        held = pad_note(CHORDS[0], sec, 2400) * np.minimum(tt / 0.05, 1) * np.clip((sec - tt) / 1.2, 0, 1)
        place(held, at, 0.02)

# a gap of near silence right before every cut makes it land harder
for c in cues['cues']:
    if c['name'] == 'type' or c['name'] == 'hero' or c['name'] == 'logo' or c['name'].startswith('m-'):
        e = int(round(c['t'] / 1000 * SR))
        g = np.ones(int(0.12 * SR))
        g[-int(0.05 * SR):] = 0.3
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
