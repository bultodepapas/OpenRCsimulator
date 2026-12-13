# SC-FLYBY-00 · Crossing and sound study

**12 December 2026** · [Development plan](../../../plans/ambient-flyby.md) · [6.65 s movie](../../../../research/scenery/flyby/Blackbird.mp4) · [Interactive study](../../../../research/scenery/flyby/Flyby-Study.html) · [C++17 lab](../../../../research/scenery/flyby/FlybyLab.cpp)

Review base [1ddaa8f8](https://github.com/bultodepapas/OpenRCsimulator/tree/1ddaa8f8ddd86f5b798fd9cfcae66e4b42a6a7e9) includes [main 1a9c2ea3](https://github.com/bultodepapas/OpenRCsimulator/tree/1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453). This study contains an original silhouette, illustrated terrain and synthesized mono audio for evaluation. No photographs, extracted models or recordings are bundled. The preview camera is stationary. The elapsed seconds and sound level are illustrative.

## What informed the shot

- [NASA Historical Data Book, volume 8, table 3-39](https://www.nasa.gov/wp-content/uploads/2023/04/sp-4012v8-tables.pdf#page=209) supplies the 32.73 m length and 16.94 m span. [NASA’s photo gallery](https://www.nasa.gov/gallery/sr-71-blackbird/), [a side view above Rogers Dry Lake](https://www.nasa.gov/image-article/sr-71-blackbird-4/) and [the aircraft fact sheet](https://www.nasa.gov/wp-content/uploads/2021/09/495839main_FS-030_SR-71.pdf) inform the nose, chines, nacelles, fins and graphite finish. The low altitude and Mach number are invented scene parameters.
- [NASA Glenn’s Mach angle](https://www.grc.nasa.gov/www/k-12/airplane/machang.html) and [speed of sound derivation](https://www.grc.nasa.gov/www/BGH/snddrv) motivate the constant-air calculation. The [NASA sonic boom fact sheet](https://www.nasa.gov/wp-content/uploads/2021/09/120274main_FS-016-DFRC.pdf) describes the continuous footprint and the often fused pressure arrivals. No physical loudness, atmospheric focusing or measured SR-71 waveform is claimed.
- [Club layout](../../../../app/data/fields/default.json) lines 5–28 and 62–87 establish the pilot and runway. [Postcards](../../../../app/scenery/postcards.gd) line 19 provides `pilot_north`. [Camera spec](../../../../app/spec.gd) lines 59 and 78–81 and [camera rig](../../../../app/render/camera/camera_rig.gd) explain why actual tracked images can differ from the fixed shot.
- [Flight entry](../../../../app/main.gd) lines 1371–1379, [FlightAudio](../../../../app/audio/flight_audio.gd) lines 61, 279–282, 436–438 and 546–562, and [Soundscape](../../../../app/audio/soundscape.gd) lines 419–427 and 872–896 establish ownership of the listener, sound speed, pause gain, environmental bus and teardown. [Field audio](../../../../app/audio/field_site_audio.gd) lines 164–176 illustrates the pending-start pause hazard. The [propagation solver](../../../../app/audio/soundscape_model.gd) line 24 relies on a subsonic source. The [audio plan](../../../AUDIO-PLAN.md) identifies the existing Master control and outstanding device qualification.

## Reproduction

From the repository root, use the [suite](../../../../research/scenery/verify.sh) or run the focused executable in a new temporary directory. The standalone study has no engine dependency.

```bash
bash research/scenery/verify.sh

out=$(mktemp -d)
g++ -std=c++17 -O2 -ffp-contract=off -Wall -Wextra -Werror -pedantic \
  research/scenery/flyby/FlybyLab.cpp -o "$out/flyby"
"$out/flyby"
"$out/flyby" --json > "$out/reference.json"
```

The export is the source of the HTML `reference` element. It includes projection inputs, centerline times, listener arrival and base64-encoded little-endian signed mono PCM. Replace that element’s content with the single JSON line after a deliberate change. The runner compares optimized and ASan/UBSan output, compares both exports byte for byte on the reference host and checks the embedded data. Leak detection is off. Review decoded values with tolerances on other math libraries.

## Offline findings

The [full Linux x86-64 run](verify-linux-x86_64.txt) completed with exit code 0 using GCC 14.2.0 and Python 3.12.16. All eight optimized and ASan/UBSan programs agreed on this host. The embedded constants and all 36,000 mono samples matched the C++ export.

| Test | Result and limit |
| --- | --- |
| Camera | For depth `z = north × cos(pitch) + heightAboveEye × sin(pitch)`, focal length `f = heightPx / (2 tan(25°))` and `pitch = atan2(6.3, 300)`, length is `f × 32.73 / z`. The projected width of the two tips uses their different depths. At 720p, 1080p and 2160p the nose-to-tail extents are 25.10, 37.64 and 75.29 px. |
| Silhouette | The C++ centerline approximation exits at +1.563108 s. The HTML takes the latest projected vertex over all 276 faces. The far nacelle extends visibility to +1.569787 s. The gap to first arrival changes from 0.858590 to 0.851910 s. A positive screen sample is still required for recognition review. |
| Acoustics | 81 independent arrival minima covered 3 assumed sound speeds, 3 offsets, 3 heights and 3 Mach values. Minimize `t + hypot(d, v × t) / c` over the finite segment before listener passage. All analytic and numerical minima agreed within 10⁻¹⁰ s. Tangent −1.552370 s, arrival +2.421698 s, first accepted tick +582. |
| Clock | 1,283 start phases across 24, 30, 50, 60, 90, 120, 144, 165, 240 and 360 Hz. One receipt per continuous crossing. Separate checks cover a negative arming tick, 59 versus 60 visible ticks, a normal exit, a hold, a discontinuity, a gap, a rewind and muted playback. The caller still owns generation fencing and accepted history. |
| Scheduling | All 14,641 adjacent passenger-center pairs permit a 24 s reservation with two seconds of clearance on each side. The shortest gap allows centers 524, 525 or 526 in the earlier bucket. The 100,000 deterministic test intervals averaged 6.007201 eligible hours. Independent initial residual samples averaged 3.109009 h, near the expected 28/9 h. These are opportunity intervals. The fraction of encounters actually seen remains unknown. |
| Resource arbitration | Test the existing body grant alone and against a balloon pair, water, a separate storm volume and habitat at caps 0–10. The body must actually receive its allowed draw. In a gap no ice is requested. This does not measure available device headroom. |
| Dry cue | One 24 kHz mono clip, 36,000 samples, 72,000 PCM bytes. Peak −15.393 dBFS. The second 40 ms energy window has 0.5448 times the energy of the first. Original sound design, with no field recordings. |

## Inspect the media

The accompanying movie uses the HTML canvas drawing routines on a 1920 × 1080 surface at 60 fps for 399 frames. Evaluate `draw(i / 60 − 2.3)` for frames 0–398 in the original eastbound full view. Place the dry PCM at sample `round((2.3 + arrival) × 24000)` and fill silence to 6.65 s. Encode H.264 with AAC mono at 48 kHz. This is an offline composition check, separate from the simulator render path.

The decoded movie shows uninterrupted dark coverage in the sky strip from frames 45 through 232. At frame 138, columns 941–978 contain the silhouette. The first decoded sample above −60 dBFS is at 4.72044 s, within 2 ms of the design onset. The compressed audio peaks at approximately −15.40 dBFS. The separate canvas check used Node with a canvas renderer and a simulated Web Audio scheduler. Actual browser playback, speaker output, operating-system latency and in-engine mixing need direct review.

## Release evidence still needed

Attach a surveyed route, pilot-in-motion recognition comparison, accepted-clock trace, one silent missed pass, one audible clear pass, a teardown test, actual mixer recordings, scene counts and device timings. Use [S5](../../../plans/ambient-flyby.md#s5--order-of-delivery-and-sign-off) for promotion. Visibility and audio always remain subordinate to the RC aircraft.
