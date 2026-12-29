#!/usr/bin/env python3
"""Bake original mono boat sounds. Godot handles pitch, gain and spatial mixing."""
import argparse
import io
import wave
from pathlib import Path

import numpy as np

DEST = Path(__file__).resolve().parents[2] / "app/assets/audio/boats"
RATE = 32000
TAU = 2 * np.pi


def unit(x):
    x = x - x.mean()
    return x / np.sqrt(np.mean(x * x))


def noise(rng, t, low, high):
    # Periodic filtered noise. No duplicated end frame or silent crossfade.
    bins = np.fft.rfftfreq(t.size, 1 / RATE)
    spectrum = np.fft.rfft(rng.standard_normal(t.size))
    spectrum *= (1 - np.exp(-(bins / low)**2)) * np.exp(-(bins / high)**4)
    return unit(np.fft.irfft(spectrum, t.size))


def loops(rng):
    # Exactly 300 turns at 12,000 RPM. Keep the top orders below Nyquist
    # at the fastest expected playback rate. Slight phase drift breaks up
    # static harmonics without changing the average rotation frequency.
    t = np.arange(3 * RATE // 2) / RATE
    turn = TAU * 200 * t
    phase = turn + 0.07 * noise(rng, t, 2, 13)
    air = noise(rng, t, 650, 4750)
    rumble = noise(rng, t, 90, 870)
    for name, orders in [
        ("sprint", {1: .29, 3: .23, 6: .47, 12: .20, 18: .08}),
        ("outboard", {1: .39, 2: .31, 4: .34, 8: .20, 12: .14, 16: .06}),
    ]:
        rotor = sum(a * np.sin(k * phase + 0.38*k) for k, a in orders.items())
        yield name, unit(rotor + .17*rumble + .11*air) * .145

    # One firing per turn, short exhaust impulse and a resonant pipe.
    crank = turn + .24 * noise(rng, t, 3, 26)
    fire = np.exp(3.6 * (np.cos(crank) - 1))
    pipe = sum(np.sin(h*crank + 0.18*h) * a for h, a in enumerate(
        [0, .68, .56, .52, .35, .32, .24, .16, .09, .07, .05, .04]))
    exhaust = (pipe + fire*(1.25 + .88*air)) * (1 + .17*noise(rng, t, 6, 74))
    yield "two_stroke", unit(np.tanh(exhaust*.86) + .16*rumble) * .18

    # 400 blade passages per second at unity. The runtime sets the ratio
    # from shaft RPM and blade count, independently of the clutch.
    chop = 2*turn + .28*noise(rng, t, 3, 31)
    pulse = (.52 + .38*np.cos(chop) + .1*np.cos(2*chop))
    churn = pulse*(.61 + .65*rumble + .42*air) + .18*noise(rng, t, 75, 450)
    yield "prop", unit(np.tanh(churn)) * .14

    # The turbulent wake is broadband and survives closed throttle.
    t = np.arange(4 * RATE) / RATE
    wash = .75*noise(rng, t, 100, 520) + .65*noise(rng, t, 600, 2650)
    wash += .52*noise(rng, t, 2400, 9200)
    envelope = np.clip(1 + .21*noise(rng, t, 1, 9) + .12*noise(rng, t, 12, 44), .3, 1.7)
    yield "wash", unit(np.tanh(.5 * wash * envelope)) * .135


def strikes(rng):
    t = np.arange(RATE // 2) / RATE
    attack = 1 - np.exp(-t * 2200)
    # A yielding hollow float, versus a short hard hull knock and a scrape.
    soft = np.sin(TAU*(115*t + 1.5*(1-np.exp(-45*t)))) + .32*np.sin(TAU*352*t)
    soft += .43*noise(rng, t, 90, 610)
    hard = .7*np.sin(TAU*142*t) + .43*np.sin(TAU*430*t) + .55*noise(rng, t, 120, 1550)
    gravel = noise(rng, t, 380, 4100) * np.abs(noise(rng, t, 15, 90))
    for name, signal in [
        ("float", soft*np.exp(-18*t)),
        ("ground", hard*np.exp(-29*t) + .23*gravel*np.exp(-10*t)),
    ]:
        signal *= attack * np.minimum(1.0, (0.5-t)*20.0)
        yield name, .78 * signal / np.max(np.abs(signal))


def encode(samples):
    assert np.max(np.abs(samples)) < 1.0
    data = io.BytesIO()
    with wave.open(data, "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        out.writeframes(np.rint(samples * 32767).astype("<i2").tobytes())
    return data.getvalue()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    if not args.check:
        DEST.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(720460)
    for filename, pcm in [*loops(rng), *strikes(rng)]:
        path = DEST / (filename + ".wav")
        expected = encode(pcm)
        if args.check:
            if path.read_bytes() != expected:
                raise SystemExit(f"Stale boat audio: {path}")
        else:
            path.write_bytes(expected)
        print(filename, len(pcm), round(float(np.max(np.abs(pcm))), 3))
