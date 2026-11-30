# Audio review probes (2026-10-13)

Historical probes supporting [AUD-06/07](../../../docs/research/audio/AUD-06/README.md). The [qualification task](../../../docs/plans/audio-realism.md) owns current follow-up. Run from the repository root under the [shared-host admission rules](../../../docs/tools/shared.md#one-godot-script).

- `wavscan.py <wav...>`: duration, level, DC, dominant frequency, centroid and envelope variation.
- `seam.py <wav...>`: loop-seam click score (second difference at the tiled seam versus the rest of the file).
- `clamp_probe/`: standalone Godot 4.7.2 project. One 1 kHz `AudioStreamPlayer3D` (unit_size 8, max_db 0, filter off) steps through distance/volume cases. Capture the real mixer output on a headless Linux host with Movie Maker:

```sh
GODOT_472=/absolute/path/to/official/godot-4.7.2
AUDIO_PROBE=research/audio/review-2026-10-13/clamp_probe
AUDIO_CAPTURE=$(mktemp -d)
xvfb-run -a "$GODOT_472" --path "$AUDIO_PROBE" --import
xvfb-run -a "$GODOT_472" --path "$AUDIO_PROBE" --rendering-driver opengl3 --write-movie "$AUDIO_CAPTURE/out.png" --fixed-fps 60
python3 research/audio/review-2026-10-13/measure_clamp.py "$AUDIO_CAPTURE/out.wav"
```

Set `GODOT_472` to the retained official 4.7.2 binary for the historical comparison. The repository getter now selects a newer engine; using it produces a separate current-engine retest and must not be presented as the recorded 4.7.2 result.

Movie Maker writes `out.wav` (48 kHz, stereo, 32-bit) beside the PNG frames. Measured levels carry a constant -3.0 dB centre-pan offset.

- `loop_probe/`: standalone project that plays `motor_combustion.wav` as a forward loop without and with the AUD-07a guard tail (F14). Capture it like the clamp probe, then run `python3 research/audio/review-2026-10-13/measure_loop.py "$AUDIO_CAPTURE/out.wav"` from the repository root.
- `limiter_probe/`: a −20 dBFS tone with a 40 ms burst at 2.0 s through a bus limiter (F15). Run with `FX=hard REL=0.12 BURST_DB=12` (or `FX=hardslow REL=<s>`, `FX=limiter`, `FX=compressor`) in the environment, capture like the clamp probe, then `python3 research/audio/review-2026-10-13/measure_limiter.py "$AUDIO_CAPTURE/out.wav"`. Measured 2026-10-13 on Godot 4.7.2 with a +12 dB burst: `AudioEffectHardLimiter` stays −3.19 / −1.31 / −0.50 / −0.25 / −0.14 / −0.07 dB low for 18 s at release 0.05 / 0.12 / 0.3 / 0.6 / 1.0 / 2.0 s; `AudioEffectLimiter` returns to 0.00 dB and holds the −1.00 dBFS ceiling.

## Near-field clamp measurement (Godot 4.7.2)

One 1 kHz `AudioStreamPlayer3D`, `unit_size` 8, `max_db` 0, filter off, Godot 4.7.2, Movie Maker capture at 48 kHz. Levels include a constant −3.0 dB centre-pan offset. The clamp probe and commands above reproduce the method.

| Distance | `volume_db` | Measured | Expected without clamp | Expected with clamp |
| ---: | ---: | ---: | ---: | ---: |
| 2 m | −6 | −3.0 | +6.0 | 0.0 |
| 2 m | −16 | −7.0 | −4.0 | −4.0 |
| 2 m | −26 | −17.0 | −14.0 | −14.0 |
| 8 m | −6 | −9.0 | −6.0 | −6.0 |
| 16 m | −16 | −25.0 | −22.0 | −22.0 |
| 32 m | −16 | −31.1 | −28.0 | −28.0 |
| 100 m | −6 / −16 / −26 | −30.9 / −40.9 / −51.0 | −27.9 / −37.9 / −47.9 | same |

Every row matches the clamped prediction minus 3.0 dB.

The table preserves the nine reported distance/volume outcomes from the original investigation. The probe also includes an 8 m / −16 dB input; no additional measured value is claimed here. These are digital mixer levels, not calibrated sound-pressure levels.
