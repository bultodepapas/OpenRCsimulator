"""Synthesize the original OpenRC entrance cue as stereo PCM. Uses only the standard library."""

import math
import random
import struct
import wave
from pathlib import Path

RATE = 24000
DURATION = 3.25
OUTPUT = Path(__file__).resolve().parents[2] / "app/assets/branding/flyby.wav"


def ring(time, frequency, decay):
    """A struck, lightly damped metal partial with a soft attack."""
    if time <= 0:
        return 0.0
    return (1 - math.exp(-time * 70)) * math.exp(-time / decay) * math.sin(math.tau * frequency * time)


def render():
    noise = random.Random(813)
    low = breath = phase = 0.0
    pcm = bytearray()
    for i in range(round(DURATION * RATE)):
        t = i / RATE
        # A small propeller crossing the listener: approach, rounded pitch drop, receding harmonics.
        crossing = (t - 1.10) / 0.34
        distance = math.sqrt(1 + crossing * crossing)
        bearing = crossing / distance
        phase += math.tau * (144 - 26 * bearing) / RATE
        blades = math.sin(phase) + 0.42 * math.sin(2 * phase) + 0.21 * math.sin(3 * phase)
        breath += 0.34 * (noise.uniform(-1, 1) - breath)
        low += 0.035 * (breath - low)
        air = (breath - low) * (0.8 + 0.2 * math.cos(phase))
        pass_by = (0.21 * blades + 0.68 * air) / (distance ** 1.6)
        # A two-note, open-fifth response as the white ink settles. The tail stays in the centre.
        resonance = 0.16 * ring(t - 1.90, 440, 0.34) + 0.115 * ring(t - 2.14, 660, 0.30)
        resonance += 0.031 * ring(t - 2.14, 1323, 0.15)
        envelope = min(1.0, t / 0.22, (DURATION - t) / 0.30)
        pan = 0.58 * bearing
        for side in (-1, 1):
            sample = (pass_by * math.sqrt((1 + side * pan) / 2) + resonance) * envelope
            pcm.extend(struct.pack("<h", round(32767 * sample)))
    return pcm


if __name__ == "__main__":
    with wave.open(str(OUTPUT), "wb") as output:
        output.setparams((2, 2, RATE, 0, "NONE", "not compressed"))
        output.writeframes(render())
