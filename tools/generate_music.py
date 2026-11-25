"""Render the game's original percussion and plucked-string loops."""
from array import array
from math import exp, sin, tau
from pathlib import Path
from random import Random
import sys
import wave

SAMPLE_RATE = 22050
OUTPUT = Path(__file__).resolve().parents[1] / "godot" / "assets" / "music"
# Tempo, tonic (MIDI), two-bar melodic phrase, and drum accents in half beats.
TRACKS = {
    "camp": (72, 45, (0, None, 7, None, 3, None, 5, None, 0, None, 10, 7, None, 3, None, None), (0, 8, 12)),
    "dry_valley": (92, 43, (0, None, 5, 7, None, 5, 3, None, 0, 3, None, 10, 7, None, 5, 3), (0, 4, 6, 8, 12, 15)),
    "deep_forest": (105, 50, (0, 3, None, 0, None, 7, 5, 3, 0, None, 10, 12, None, 10, 7, 3), (0, 3, 4, 8, 10, 12, 14)),
    "marsh": (80, 40, (0, None, 3, None, None, 6, 5, None, 0, None, 10, None, 7, 6, None, 3), (0, 3, 8, 11, 14)),
    "volcano": (112, 41, (0, None, 0, 3, 7, None, 3, 5, 0, 0, None, 10, 12, 10, 7, 3), (0, 2, 4, 7, 8, 10, 12, 15)),
}


def pluck(t, frequency):
    envelope = min(t / 0.007, 1.0) * exp(-8 * t)
    body = sin(tau * frequency * t)
    overtone = sin(tau * 2.003 * frequency * t) * 0.24 * exp(-9 * t)
    return (body + overtone) * envelope


def drum(t, frequency, noise):
    envelope = min(t / 0.004, 1.0) * exp(-15 * t)
    phase = tau * frequency * (t + 0.017 * (1.0 - exp(-40 * t)))
    return (sin(phase) + 0.22 * noise * exp(-60 * t)) * envelope


def render(name, tempo, tonic, phrase, accents):
    step = 30 / tempo
    samples = [0.0] * round(SAMPLE_RATE * step * len(phrase) * 4)
    random = Random(tonic)

    def mix(onset, duration, level, instrument):
        offset = round(onset * SAMPLE_RATE)
        for index in range(round(duration * SAMPLE_RATE)):
            t = index / SAMPLE_RATE
            fade = min(1.0, (duration - t) / 0.036)
            samples[(offset + index) % len(samples)] += level * fade * instrument(t)

    for bar in range(4):
        root = 0 if bar < 2 else (5 if bar == 2 else 3)
        for beat, note in enumerate(phrase):
            onset = (bar * len(phrase) + beat) * step
            if note is not None:
                hz = 440 * 2 ** ((tonic + root + note - 69) / 12)
                mix(onset, 0.64, 0.14 if beat % 4 == 0 else 0.105, lambda t: pluck(t, hz))
                mix(onset + step * 0.75, 0.37, 0.027, lambda t: pluck(t, hz))
            if beat in (0, 8):
                hz = 440 * 2 ** ((tonic + root - 12 - 69) / 12)
                mix(onset, 1.3, 0.13, lambda t: pluck(t, hz))
            if beat in accents:
                hz = 58 if beat % 4 == 0 else 94
                mix(onset, 0.29, 0.16 if beat % 4 == 0 else 0.08,
                    lambda t: drum(t, hz, random.uniform(-1.0, 1.0)))

    pcm = array("h", (round(32767 * max(-1.0, min(value, 1.0))) for value in samples))
    if sys.byteorder != "little":
        pcm.byteswap()
    with wave.open(str(OUTPUT / f"{name}.wav"), "wb") as track:
        track.setparams((1, 2, SAMPLE_RATE, len(pcm), "NONE", "not compressed"))
        track.writeframes(pcm.tobytes())


if __name__ == "__main__":
    OUTPUT.mkdir(parents=True, exist_ok=True)
    for name, spec in TRACKS.items():
        render(name, *spec)
