#!/usr/bin/env python3
"""Makes the short sound effects in assets/sounds/ (needs numpy)."""
import os
import wave

import numpy as np

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "sounds")


def save(name, samples):
    samples = samples / max(np.abs(samples).max(), 1e-9) * 0.85
    fade = min(200, len(samples) // 4)
    samples[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(os.path.join(OUT, f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((samples * 32767).astype(np.int16).tobytes())


def t(seconds):
    return np.arange(int(RATE * seconds)) / RATE


def bell(freq, seconds=1.4):
    x = t(seconds)
    parts = [(1.0, 1.0, 3.0), (2.76, 0.5, 5.0), (5.4, 0.3, 8.0), (8.9, 0.15, 12.0)]
    return sum(a * np.sin(2 * np.pi * freq * k * x) * np.exp(-d * x) for k, a, d in parts)


def place(total, *clips):
    out = np.zeros(int(RATE * total))
    for start, clip in clips:
        i = int(RATE * start)
        n = min(len(clip), len(out) - i)
        out[i:i + n] += clip[:n]
    return out


def jingle_hit():
    x = t(0.18)
    rng = np.random.default_rng(3)
    tone = sum(np.sin(2 * np.pi * f * x + rng.uniform(0, 6)) for f in (3100, 3700, 4300, 5200, 6100))
    return tone * np.exp(-28 * x) * (0.6 + 0.4 * rng.standard_normal(len(x)).clip(-1, 1))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    save("bell", place(1.6, (0, bell(880)), (0.28, bell(660))))
    save("jingle", place(1.0, *[(i * 0.16, jingle_hit()) for i in range(5)]))
    x = t(0.22)
    save("pop", np.sin(2 * np.pi * (300 * x + 2200 * x * x)) * np.exp(-14 * x))
    x = t(0.4)
    save("boing", np.sin(2 * np.pi * (180 * x + 500 * x * x) + 3 * np.sin(2 * np.pi * 14 * x)) * np.exp(-6 * x))
    notes = [1047, 1319, 1568, 2093, 2637]
    save("sparkle", place(1.1, *[(i * 0.09, bell(n, 0.7)) for i, n in enumerate(notes)]))
    x = t(0.5)
    save("whoosh", np.random.default_rng(1).standard_normal(len(x)) * np.sin(np.pi * x / 0.5) ** 2 * 0.5
         + 0.3 * np.sin(2 * np.pi * (200 + 600 * x) * x))
    save("drum", place(0.9, *[(s, np.sin(2 * np.pi * 110 * t(0.2) * (1 - t(0.2))) * np.exp(-18 * t(0.2)))
                              for s in (0, 0.2, 0.4, 0.5, 0.6)]))
