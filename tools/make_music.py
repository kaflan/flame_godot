#!/usr/bin/env python3
"""Synthesizes a music-box Christmas medley into audio/christmas.wav.

All melodies are traditional and in the public domain: Jingle Bells (1857),
Deck the Halls (trad. Welsh), Silent Night (1818), Joy to the World (1839),
O Come, All Ye Faithful (18th c.), We Wish You a Merry Christmas (trad.).
Also writes audio/christmas_tracks.json (song start times) for the on-screen title.
Pure Python (no numpy). Run:  python3 tools/make_music.py
"""
import json
import math
import random
import struct
import wave
from pathlib import Path

SR = 32000
OUT = Path(__file__).resolve().parent.parent / "audio" / "christmas.wav"

NOTE_IDX = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6,
            "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}


def freq(name: str) -> float:
    pitch, octave = name[:-1], int(name[-1])
    midi = 12 * (octave + 1) + NOTE_IDX[pitch]
    return 440.0 * 2 ** ((midi - 69) / 12)


# ---------------------------------------------------------------- songs
# Melody: list of (note or None for rest, beats). Chords: (root, beats) bass line.

def jingle_bells():
    half = [("E5", 1), ("E5", 1), ("E5", 2), ("E5", 1), ("E5", 1), ("E5", 2),
            ("E5", 1), ("G5", 1), ("C5", 1.5), ("D5", 0.5), ("E5", 4),
            ("F5", 1), ("F5", 1), ("F5", 1.5), ("F5", 0.5),
            ("F5", 1), ("E5", 1), ("E5", 1), ("E5", 0.5), ("E5", 0.5)]
    mel = half + [("E5", 1), ("D5", 1), ("D5", 1), ("E5", 1), ("D5", 2), ("G5", 2)]
    mel += half + [("G5", 1), ("G5", 1), ("F5", 1), ("D5", 1), ("C5", 4)]
    bars = ["C", "C", "C", "C", "F", "C", "D", "G", "C", "C", "C", "C", "F", "C", "G", "C"]
    return 132, 4, mel, bars, True


def deck_the_halls():
    a = [("G5", 1.5), ("F5", 0.5), ("E5", 1), ("D5", 1), ("C5", 1), ("D5", 1), ("E5", 1), ("C5", 1),
         ("D5", 0.5), ("E5", 0.5), ("F5", 0.5), ("D5", 0.5), ("E5", 1.5), ("D5", 0.5),
         ("C5", 1), ("B4", 1), ("C5", 2)]
    b = [("D5", 1.5), ("E5", 0.5), ("F5", 1), ("D5", 1), ("E5", 1.5), ("F5", 0.5), ("G5", 1), ("D5", 1),
         ("E5", 0.5), ("F#5", 0.5), ("G5", 1), ("A5", 0.5), ("B5", 0.5), ("C6", 1),
         ("B5", 1), ("A5", 1), ("G5", 2)]
    c = [("G5", 1.5), ("F5", 0.5), ("E5", 1), ("D5", 1), ("C5", 1), ("D5", 1), ("E5", 1), ("C5", 1),
         ("A5", 0.5), ("A5", 0.5), ("A5", 0.5), ("A5", 0.5), ("G5", 1.5), ("F5", 0.5),
         ("E5", 1), ("D5", 1), ("C5", 2)]
    mel = a + a + b + c
    bars = ["C", "C", "G", "C"] * 2 + ["G", "C", "D", "G"] + ["C", "C", "F", "C"]
    return 116, 4, mel, bars, False


def we_wish_you():
    mel = [("D5", 1),
           ("G5", 1), ("G5", 0.5), ("A5", 0.5), ("G5", 0.5), ("F#5", 0.5),
           ("E5", 1), ("E5", 1), ("E5", 1),
           ("A5", 1), ("A5", 0.5), ("B5", 0.5), ("A5", 0.5), ("G5", 0.5),
           ("F#5", 1), ("D5", 1), ("D5", 1),
           ("B5", 1), ("B5", 0.5), ("C6", 0.5), ("B5", 0.5), ("A5", 0.5),
           ("G5", 1), ("E5", 1), ("D5", 0.5), ("D5", 0.5),
           ("E5", 1), ("A5", 1), ("F#5", 1),
           ("G5", 3)]
    # pickup bar of 1 beat handled by a leading rest bar of length 1
    bars = [("D", 1), "G", "C", "A", "D", "E", "C", "D", "G"]
    return 138, 3, mel, bars, False


def silent_night():
    # Franz Gruber, 1818. 3/4.
    mel = [("G5", 1.5), ("A5", 0.5), ("G5", 1), ("E5", 3),
           ("G5", 1.5), ("A5", 0.5), ("G5", 1), ("E5", 3),
           ("D6", 2), ("D6", 1), ("B5", 3), ("C6", 2), ("C6", 1), ("G5", 3)]
    line = [("A5", 2), ("A5", 1), ("C6", 1.5), ("B5", 0.5), ("A5", 1),
            ("G5", 1.5), ("A5", 0.5), ("G5", 1), ("E5", 3)]
    mel += line + line
    mel += [("D6", 2), ("D6", 1), ("F6", 1.5), ("D6", 0.5), ("B5", 1), ("C6", 3), ("E6", 3),
            ("C6", 1.5), ("G5", 0.5), ("E5", 1), ("G5", 1.5), ("F5", 0.5), ("D5", 1), ("C5", 6)]
    bars = ["C", "C", "C", "C", "G", "G", "C", "C", "F", "F", "C", "C",
            "F", "F", "C", "C", "G", "G", "C", "C", "C", "G", "C", "C"]
    return 104, 3, mel, bars, False


def joy_to_the_world():
    # Lowell Mason arr., 1839. Key D, scale degrees mapped to notes below.
    deg = {1: "D5", 2: "E5", 3: "F#5", 4: "G5", 5: "A5", 6: "B5", 7: "C#6", 8: "D6"}
    seq = [(8, 1), (7, .75), (6, .25), (5, 1.5), (4, .5), (3, 1), (2, 1), (1, 1.5),
           (5, .5), (6, 1.5), (6, .5), (7, 1.5), (7, .5), (8, 3),
           (8, .5), (8, .5), (7, .5), (6, .5), (5, .75), (4, .25), (3, 1),
           (8, .5), (8, .5), (7, .5), (6, .5), (5, .75), (4, .25), (3, 1),
           (3, .5), (3, .5), (3, .5), (3, .5), (3, .25), (4, .25), (5, 1.5),
           (4, .25), (3, .25), (2, .5), (2, .5), (2, .5), (2, .25), (3, .25), (4, 1.5),
           (3, .25), (2, .25), (1, .5), (8, 1), (6, .5), (5, .75), (4, .25), (3, .5), (4, .5),
           (3, 1), (2, 1), (1, 2)]
    mel = [(deg[d], b) for d, b in seq]
    bars = [("D", 3), ("G", 1), ("A", 2), ("D", 1.5), ("G", 2), ("A", 2), ("D", 3.5),
            ("D", 2), ("A", 1), ("D", 1), ("D", 2), ("A", 1), ("D", 1),
            ("D", 4), ("A", 4), ("D", 2), ("G", 1.5), ("A", 3), ("D", 2)]
    return 112, 4, mel, bars, False


def o_come_all_ye_faithful():
    # Adeste Fideles, trad. 18th century. Key G, 4/4 with a one-beat pickup.
    mel = [("G5", 1),
           ("G5", 2), ("D5", 1), ("G5", 1), ("A5", 2), ("D5", 2),
           ("B5", 1), ("A5", 1), ("B5", 1), ("C6", 1), ("B5", 2), ("A5", 1), ("G5", 1),
           ("G5", 2), ("F#5", 1), ("E5", 1), ("F#5", 1), ("G5", 1), ("A5", 1), ("B5", 1),
           ("F#5", 2), ("E5", 1.5), ("D5", 0.5), ("D5", 4),
           # "O come let us adore Him, Christ the Lord"
           ("D6", 1), ("C6", 1), ("B5", 1), ("C6", 1), ("B5", 2), ("A5", 1), ("B5", 1),
           ("G5", 1), ("A5", 1), ("F#5", 1.5), ("G5", 0.5), ("G5", 4)]
    bars = [("G", 1), "G", "D", "G", "G", "C", "D", "A", "D", "G", "G", "D", "G"]
    return 108, 4, mel, bars, False


ROOT_OCT = {"C": "C3", "D": "D3", "E": "E3", "F": "F3", "G": "G2", "A": "A2", "B": "B2"}


# ---------------------------------------------------------------- synthesis
def add_bell(buf, start, f, amp, length=1.6):
    """Music-box / celesta tone: a few partials, each with its own decay."""
    partials = ((1.0, 1.0, 3.0), (2.0, 0.35, 6.0), (3.0, 0.12, 9.0), (4.17, 0.08, 14.0))
    n = int(length * SR)
    s0 = int(start * SR)
    end = min(len(buf), s0 + n)
    tw = 2 * math.pi / SR
    for mult, pa, decay in partials:
        w = tw * f * mult
        a = amp * pa
        k = math.exp(-decay / SR)
        env = a
        for i in range(s0, end):
            j = i - s0
            att = j / 160.0 if j < 160 else 1.0
            buf[i] += env * att * math.sin(w * j)
            env *= k


def add_bass(buf, start, f, amp, length):
    n = int((length + 0.4) * SR)
    s0 = int(start * SR)
    end = min(len(buf), s0 + n)
    w = 2 * math.pi * f / SR
    k = math.exp(-1.6 / SR)
    env = amp
    for i in range(s0, end):
        j = i - s0
        att = j / 400.0 if j < 400 else 1.0
        x = w * j
        buf[i] += env * att * (math.sin(x) + 0.3 * math.sin(2 * x) + 0.1 * math.sin(3 * x))
        env *= k


def add_jingle(buf, start, amp, rng):
    n = int(0.18 * SR)
    s0 = int(start * SR)
    end = min(len(buf), s0 + n)
    k = math.exp(-28.0 / SR)
    env = amp
    prev = 0.0
    for i in range(s0, end):
        noise = rng.uniform(-1, 1)
        hp = noise - prev  # crude high-pass
        prev = noise
        # shimmer from a few high sines
        j = i - s0
        sh = math.sin(j * 0.97) * 0.3 + math.sin(j * 1.31) * 0.2
        buf[i] += env * (hp * 0.5 + sh * hp)
        env *= k


def reverb(buf, wet=0.28):
    """Schroeder reverb: 4 parallel combs + 2 allpasses."""
    out = [0.0] * len(buf)
    for delay_ms, fb in ((29.7, 0.80), (37.1, 0.78), (41.1, 0.76), (43.7, 0.74)):
        d = int(delay_ms * SR / 1000)
        line = [0.0] * len(buf)
        for i in range(len(buf)):
            y = buf[i] + (fb * line[i - d] if i >= d else 0.0)
            line[i] = y
            out[i] += y * 0.25
    for delay_ms, g in ((5.0, 0.7), (1.7, 0.7)):
        d = int(delay_ms * SR / 1000)
        res = [0.0] * len(out)
        for i in range(len(out)):
            xd = out[i - d] if i >= d else 0.0
            yd = res[i - d] if i >= d else 0.0
            res[i] = -g * out[i] + xd + g * yd
        out = res
    return [b * (1 - wet) + o * wet for b, o in zip(buf, out)]


def main():
    rng = random.Random(7)
    songs = [jingle_bells(), deck_the_halls(), silent_night(), joy_to_the_world(),
             o_come_all_ye_faithful(), we_wish_you()]
    titles = ["Jingle Bells", "Deck the Halls", "Silent Night", "Joy to the World",
              "O Come, All Ye Faithful", "We Wish You a Merry Christmas"]
    tracks = []
    # length estimate
    total = 0.0
    for bpm, _, mel, _, _ in songs:
        total += sum(b for _, b in mel) * 60.0 / bpm + 2.5
    buf = [0.0] * int((total + 2.0) * SR)

    t = 0.5
    for (bpm, beats_per_bar, mel, bars, jingle), title in zip(songs, titles):
        tracks.append({"title": title, "start": round(t, 2)})
        spb = 60.0 / bpm
        # melody
        mt = t
        for note, beats in mel:
            if note:
                add_bell(buf, mt, freq(note), 0.32)
                add_bell(buf, mt + 0.004, freq(note) * 2.0, 0.05, 0.6)  # sparkle octave
            mt += beats * spb
        # bass + chord pulse
        bt = t
        for bar in bars:
            root, length = (bar if isinstance(bar, tuple) else (bar, beats_per_bar))
            f = freq(ROOT_OCT[root])
            add_bass(buf, bt, f, 0.16, length * spb)
            if length >= 3:
                fifth_t = bt + (2 if beats_per_bar == 4 else 1) * spb
                add_bass(buf, fifth_t, f * 1.5, 0.08, spb)
            if jingle:
                for b in range(int(length * 2)):
                    add_jingle(buf, bt + b * spb / 2, 0.05 if b % 2 else 0.08, rng)
            bt += length * spb
        t = max(mt, bt) + 2.0
        print(f"song done at {t:.1f}s")

    print("reverb...")
    buf = reverb(buf)
    peak = max(abs(x) for x in buf) or 1.0
    gain = 0.85 / peak
    # short fade-out at the very end for clean looping
    fade = int(1.0 * SR)
    for i in range(fade):
        buf[-1 - i] *= i / fade

    OUT.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, x * gain)) * 32767)) for x in buf))
    print(f"wrote {OUT} ({len(buf) / SR:.1f}s)")
    OUT.with_name("christmas_tracks.json").write_text(json.dumps(tracks, indent=1))


if __name__ == "__main__":
    main()
