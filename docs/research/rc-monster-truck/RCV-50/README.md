# RCV-50 · Car audio, 16 December 2026

The [RCV-25 audio work](../../../plans/rc-monster-truck.md#11-execution-order-and-reviewable-steps) uses the [RCV-49 chassis and powertrains](../RCV-49/README.md). Each car runs one spatial generator. All synthesis reads detached observations. No new recordings, physics fields, random simulation inputs or model changes are required.

## What to listen for

- **Bisonte.** The whine rises with wheel speed. Motor brightness follows an estimate of drive torque from throttle, damage, direction and back EMF at each wheel. On lift-off, gear mesh continues while brake torque adds a separate tone. The retained 8:1 audio reduction and spectral orders are estimates. They do not establish the motor pole count or gear tooth counts.
- **MONSTER CAR 2.** The two-stroke uses the [aircraft glow spectrum](../../../../app/audio/glow_voice.gd) with one pulse per turn. Intake, pipe resonance, slight cycle variations, signed clutch slip and engine load give it a distinct idle and overrun. A stopped engine leaves rolling and sliding audible. The [older recording](../RCV-36/audio/README.md) documents the earlier voice.
- **Both.** Loaded wheels supply rolling speed and absolute slip. The existing road sample at the car selects pavement, loose soil or softer turf and mud. Surfaces under individual wheels can differ from this center sample. At 240 Hz the voice retains wheel and wall load peaks and observes changes in shell impact energy. A 1 g reference keeps the force scale independent of the gravity slider. Pausing, servicing or resetting clears queued audio. The [aircraft queue calculation](../../../../app/render/engine_audio.gd) allows 35 or 50 ms where the mixer permits, with additional space for large driver bursts.

## Matched drive

Run the [preview](../../../../research/rc-monster-truck/rcv50/preview.gd) from an imported source checkout with the ground extension installed. Choose a fresh absolute prefix in an existing scratch directory. The two WAV files are 22,050 Hz mono PCM before player trim, spatial attenuation and device processing.

```sh
python3 tools/godot/run_checked.py --label rcv50 --timeout 200 -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/rc-monster-truck/rcv50/preview.gd" -- --output="$PWD/tmp/rcv50-drive"
```

The same level road and controls drive each revision. Wait one second, ramp up to full power, lift at 4 s and steer for 0.6 s, apply 70% throttle at 5 s, then brake at 95% from 6 to 8.5 s. Compare the launch, turn and stop at a fixed monitor level. This tape contains no jumps or wall strikes.

Uranio Linux x86-64, Godot 4.8 beta 2, headless Dummy, ground library SHA-256 prefix `12b9b50a76b4`. Each drive executed 2,160 native body steps and Nitro also executed 2,160 native midpoint steps. The old electric player used the [generic engine oscillator](../../../../app/render/engine_voice.gd) at eight times average absolute wheel RPM with an 18,000 RPM reference. The old Nitro voice was Git blob `a45e8365f76a937a3505f857bd273fdae0d4caad`.

| Car | Earlier median / p95 (µs) | Revised median / p95 (µs) | Revised peak / RMS | Revised WAV SHA-256 prefix |
| --- | ---: | ---: | ---: | --- |
| Bisonte | 70 / 74 | 218 / 237 | 0.175 / 0.037 | `0f376a138d17` |
| MONSTER CAR 2 | 729 / 825 | 433 / 461 | 0.329 / 0.080 | `1d490c3d4215` |

These are single-run timings for 540 observation and PCM blocks per car, alternating 367 and 368 samples. They exclude physics, tick contact capture, generator submission and mixing. Bisonte adds about 0.15 ms per median block over its single oscillator. Precomputing the three electric waveforms reduced the mixed cost on Ángela M1 from 185 to 147 µs per 368 samples in four paired 500-block runs with fixed wheel speed and slip. The Linux host also ran other work during the wider session. Treat these figures as indicative CPU costs. They cannot predict game FPS, underruns or GPU use.

## Verification and limits

Ángela M1, Godot 4.8 beta 2, headless Dummy, reference simulation. The [shared voice checks](../../../../app/tests/test_rcv_car_audio.gd) passed 53 checks, the [Nitro tests](../../../../app/tests/test_rcv_nitro_audio.gd) passed 23 and the [effects activity](../../../../app/tests/test_rcv_effects_activity.gd) passed 22. The [scene comparison](../../../../app/tests/test_rcv_car_audio_activity.gd) matched the state arrays at 96 ticks with audio enabled and disabled for each car and exercised mute, resume and reset. Aircraft engine audio and oscillator suites passed 147 and 78 checks. The earlier Linux aircraft run timed out.

The sound levels, resonances and surface textures are authored. Validate starting, stalls, landings and pass-bys on real audio devices in the pilot and chase cameras. Synchronized truck recordings and driver feedback are still needed for acoustic calibration.
