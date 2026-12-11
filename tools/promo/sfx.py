"""Python port of the game's synthesized SFX (GameCore/SoundEngine.swift) so promo edits carry the real
in-game sounds (the simulator recording has no audio). 44.1 kHz mono float arrays."""
import numpy as np

SR = 44100
PENT = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24, 26, 28, 31, 33, 36]
BASE = 392.0


def _finish(x):
    peak = max(1e-4, float(np.max(np.abs(x))))
    x = x * min(1.0, 0.85 / peak)
    n = len(x); f = min(64, n // 4)
    if f:
        x[:f] *= np.arange(f) / f
        x[-f:] *= np.arange(f, 0, -1) / f
    return x


def _t(d):
    return np.arange(int(d * SR)) / SR


def _tri(f, t):
    x = f * t - np.floor(f * t)
    return 4 * np.abs(x - 0.5) - 1


def _lp(noise, a):
    out = np.empty_like(noise); v = 0.0
    for i, n in enumerate(noise):
        v += a * (n - v); out[i] = v
    return out


def crunch(step, variant=None):
    variant = step % 3 if variant is None else variant
    hz = BASE * 2 ** (PENT[min(step, 15)] / 12)
    rng = np.random.default_rng(0xC0FFEE + variant * 7919)
    t = _t(0.12)
    noise = rng.random(len(t)) * 2 - 1
    cutoff = 1600 * min(3, np.sqrt(hz / BASE)) * (1 + 0.15 * variant)
    lp = _lp(noise, 1 - np.exp(-2 * np.pi * cutoff / SR))
    c1 = 0.016 + 0.004 * variant
    cr = np.where((t > c1) & (t < c1 + 0.006), noise * 0.8, 0) + np.where((t > 0.042) & (t < 0.047), noise * 0.6, 0)
    body = np.sin(2 * np.pi * (150 + 12 * variant) * t) * np.exp(-t * 55) * 0.4
    tone = _tri(hz, t) * 0.7 + np.sin(2 * np.pi * hz * 2 * t) * 0.25
    pluck = tone * np.exp(-t * 26) * np.minimum(1, t * 600) * 0.55
    return _finish(lp * np.exp(-t * 38) + body + pluck + cr * np.exp(-t * 20))


def bell(f, t, decay):
    w = 2 * np.pi * f * t
    v = (np.sin(w) + 0.35 * np.sin(2 * w) + 0.12 * np.sin(3.01 * w)) * np.exp(-t * decay) * np.minimum(1, t * 400)
    return np.where(t >= 0, v, 0)


def chomp():
    rng = np.random.default_rng(0xC40); t = _t(0.09)
    noise = rng.random(len(t)) * 2 - 1
    hp = np.empty_like(noise); h = 0.0; prev = 0.0
    for i, n in enumerate(noise):
        h = 0.85 * (h + n - prev); prev = n; hp[i] = h
    c1 = np.where(t < 0.012, hp * (1 - t / 0.012), 0)
    t2 = t - 0.035
    c2 = np.where((t2 >= 0) & (t2 < 0.012), hp * (1 - t2 / 0.012) * 0.8, 0)
    return _finish(c1 + c2 + np.sin(2 * np.pi * 120 * t) * np.exp(-t * 45) * 0.6)


def sparkle():
    t = _t(0.42)
    return _finish(bell(2093, t, 11) * 0.4 + bell(2637, t - 0.035, 11) * 0.35 + bell(3136, t - 0.07, 11) * 0.3)


def whoosh(d=0.35):
    rng = np.random.default_rng(0xBEEF); t = _t(d)
    noise = rng.random(len(t)) * 2 - 1
    out = np.empty_like(noise); v = 0.0
    for i, n in enumerate(noise):
        a = 1 - np.exp(-2 * np.pi * (250 + 3800 * t[i] / d) / SR); v += a * (n - v); out[i] = v
    swell = np.sin(np.pi * np.minimum(1, t / (d * 0.75))) ** 2
    return _finish(out * swell * 1.4)


def win():
    t = _t(1.1); v = np.zeros_like(t)
    for f, s in [(523.25, 0), (659.25, .11), (783.99, .22), (1046.5, .33)]:
        v += bell(f, t - s, 4.5) * 0.5
    for f in (523.25, 659.25, 783.99):
        v += bell(f, t - 0.5, 3) * 0.22
    return _finish(v)


def fanfare():
    t = _t(1.4); v = np.zeros_like(t); notes = [523.25, 659.25, 783.99, 1046.5]

    def brass(f, tt):
        x = sum(np.sin(2 * np.pi * f * h * tt) / h for h in range(1, 7)) * np.minimum(1, tt * 60)
        return np.where(tt >= 0, x, 0)
    for i, f in enumerate(notes):
        tn = t - i * 0.1
        v += np.where((tn >= 0) & (tn < 0.28), brass(f, tn) * np.exp(-tn * 6) * 0.22, 0)
    tc = t - 0.45
    for f in notes:
        v += np.where(tc >= 0, brass(f, tc) * np.exp(-np.maximum(tc, 0) * 2.6) * 0.1, 0)
    for i, f in enumerate([2093, 2637, 3136]):
        v += bell(f, t - 0.5 - i * 0.04, 8) * 0.12
    return _finish(v)


def star(i):
    f = [1318.5, 1568.0, 2093.0][i]; t = _t(0.6)
    return _finish(bell(f, t, 6))
