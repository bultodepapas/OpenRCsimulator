"""Original toy display cues. Run offline with Python 3, no audio libraries required."""
import math
import random
import struct
import wave
from pathlib import Path

RATE = 32000
OUT = Path(__file__).resolve().parents[2] / "app/assets/toy_fireworks"
TAU = math.tau


def render(name, seconds, cue):
    rng = random.Random(443)
    samples = []
    low = mid = 0.0
    for i in range(round(seconds * RATE)):
        t = i / RATE
        noise = rng.uniform(-1, 1)
        low += .055 * (noise - low)
        mid += .48 * (noise - mid)
        signal = cue(t, low, mid - low)
        samples.append(signal * min(1, t * 900, (seconds - t) * 65))
    gain = 24000 / max(map(abs, samples))
    with wave.open(str(OUT / (name + ".wav")), "wb") as stream:
        stream.setparams((1, 2, RATE, 0, "NONE", ""))
        stream.writeframes(struct.pack(f"<{len(samples)}h", *(round(v * gain) for v in samples)))


def whistle(t, low, hiss):
    # A spring catch, then a sliding whistle with a quiet, breathy overtone.
    catch = (low + hiss) * math.exp(-55 * t)
    phase = TAU * (1180 * t - 135 * t * t) + 1.1 * math.sin(36 * t)
    air = math.sin(phase) + .14 * math.sin(phase * 2.01) + .20 * hiss
    return catch + .30 * air * min(1, t * 6) * math.exp(-.76 * t)


def whoosh(t, low, hiss):
    jet = low * 3 + hiss * (.75 + .12 * math.sin(45 * t))
    return jet * (1.2 * math.exp(-12 * t) + .67 * math.exp(-2.6 * t))


def pop(t, low, hiss):
    # Paper popper, followed by a scattering of quieter paper snaps.
    puff = math.sin(TAU * (88 * t + 2.8 * (1 - math.exp(-75 * t))))
    paper = (.55 + .45 * math.sin(113 * t) * math.sin(71 * t)) * math.exp(-6 * t)
    return (puff + 2 * low) * math.exp(-23 * t) + hiss * (2 * math.exp(-85 * t) + .65 * paper)


if __name__ == "__main__":
    render("whistle", 3.0, whistle)
    render("whoosh", 1.1, whoosh)
    render("pop", .69, pop)
