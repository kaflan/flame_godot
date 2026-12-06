#!/usr/bin/env python3
"""Synthesizes a seamless 12 s campfire crackle loop into audio/crackle.wav."""
import math
import random
import struct
import wave
from pathlib import Path

SR = 32000
SECONDS = 12.0
OUT = Path(__file__).resolve().parent.parent / "audio" / "crackle.wav"


def main():
    rng = random.Random(3)
    n = int(SR * SECONDS)
    buf = [0.0] * n
    # Low roar: brown noise, low-passed.
    b = 0.0
    lp = 0.0
    for i in range(n):
        b = (b + rng.uniform(-1, 1) * 0.02) * 0.998
        lp += (b - lp) * 0.05
        buf[i] = lp * 2.2
    # Crackles: short decaying noise bursts, some sharp pops.
    t = 0.0
    while t < SECONDS - 0.05:
        t += rng.expovariate(9.0)
        s0 = int(t * SR)
        big = rng.random() < 0.12
        amp = rng.uniform(0.15, 0.35) * (2.2 if big else 1.0)
        length = int(SR * (0.03 if not big else 0.08))
        decay = math.exp(-(120.0 if not big else 50.0) / SR)
        env = amp
        prev = 0.0
        for j in range(length):
            idx = (s0 + j) % n  # wrap so the loop is seamless
            x = rng.uniform(-1, 1)
            buf[idx] += env * (x - prev * 0.6)
            prev = x
            env *= decay
    peak = max(abs(x) for x in buf)
    with wave.open(str(OUT), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(x / peak * 0.8 * 32767)) for x in buf))
    print(f"wrote {OUT}")


if __name__ == "__main__":
    main()
