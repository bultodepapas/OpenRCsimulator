# SC-BAL-00 · Route, timing and host audit

**11 December 2026 · Offline design evidence**
[Current specification](../../../plans/ambient-balloon.md) · [Adversarial report](REVIEW.md) · [Source register](SOURCES.md) · [Lab](../../../../research/scenery/balloon/BalloonLab.cpp) · [Offline study](../../../../research/scenery/balloon/Balloon-Study.html)

An independent GPT-6.3 Astra reviewer received the three [revision 2 inputs](https://github.com/bultodepapas/OpenRCsimulator/commit/2a391b000e57ad4c0978250f78d9a99aa162273e) without the earlier discussion. The task was to disprove the plan using reproducible counterexamples, separate defects from missing future work, and name the test required to close each finding. The reviewer inspected the original snapshot. The lead rechecked the findings on [main at 24cc386e](https://github.com/bultodepapas/OpenRCsimulator/tree/24cc386e93aab479af224c764e1e31dc17936f93). Compared with the prior main check at 8302c101 this includes twelve additional commits. The three numerical weather headers still match the original 1c8f4650 inputs byte for byte. The main restore code moved and the new gusty approach supplied another challenge.

The publication base advanced by four more commits to [c90b4813](https://github.com/bultodepapas/OpenRCsimulator/tree/c90b4813d45373e7d04a2f52046f0fe35b1cf72a). The [ORFL packet helper](../../../../app/sim/orfl_packet.gd), flight-log tests, roadmap and companion qualification changed. The lab headers, transitions, rendering inputs and edited indexes were unchanged. Test recording integrity on the new revision before any in-game parity claim.

The [joint review](../SC-SKY-00/README.md) adds the new band, interval validation and delayed retirement cases. The current header-backed lab requires the newer spatial provider. Use the original revision for the historical header set.

## Five decisions after verification

| Review item | Evidence and disposition | Still required |
| --- | --- | --- |
| 1 · Host transition | Accepted. [FlightSession](../../../../app/sim/flight_session.gd) 525–575, 1145–1160 and 8008–8016, [Simulation](../../../../app/sim/simulation.gd) 1088–1119 and [main](../../../../app/main.gd) 2868–2914. Remove live swaps. Use the existing generation and kind receipt. Publish after the full visual commit, including while paused | Accepted and refused restores, same-tick reset, delayed scene readiness and both partial visual failures on a running host |
| 2 · Native bindings | Accepted for typed scene wrappers. [The lock](../../../../research/native-kernel/toolchain-lock.json) and the pinned generator show the profile limit. Build scripts check its digest. Keep the existing profile and restrict the scene bridge to cached property updates | Clean Linux, Windows and macOS extension builds, ABI receipts and actual packet delivery. No newly required renderer classes |
| 3 · Handoff | Accepted for the stock fixture. A separately coded turbulence stream reproduces the late exit. Keep the 628 s **ideal** cycle as a regression. Test both hulls, deadlines and a solo exit when the overlap is too short | New seeds, repeated turnover, survey margins, other cameras, real depth masks and perceptibility |
| 4 · Threshold cadence | Accepted. The 20 Hz sample loop, 40 Hz control and delayed 5 s loop reproduce the review counts. Changing phase defeats a nominally acceptable route | Test the actual predictive controller before it can select a return, including hold time, seed rotation, uncertainty, known budgets and unavailable forecasts |
| 5 · Rare stalls | Accepted as a measurement gap. Only one in 300 frames at 60 Hz includes a five-second planning event. The step timer precedes callbacks. Include per-event maximum, work quotas and deadline failures | Hardware traces. There is no evidence yet of a measured game slowdown |

The design issues have actionable corrections. These decisions do not certify production integration. Earlier line references in the [report](REVIEW.md) remain tied to [the plan](https://github.com/bultodepapas/OpenRCsimulator/blob/2a391b000e57ad4c0978250f78d9a99aa162273e/docs/plans/ambient-balloon.md), [lab](https://github.com/bultodepapas/OpenRCsimulator/blob/2a391b000e57ad4c0978250f78d9a99aa162273e/research/scenery/balloon/BalloonLab.cpp) and [study](https://github.com/bultodepapas/OpenRCsimulator/blob/2a391b000e57ad4c0978250f78d9a99aa162273e/research/scenery/balloon/Balloon-Study.html) as reviewed.

## Reproduce from the repository root

Use Linux x86-64, GCC 14.2, C++17, Python 3.9+ and the three header files from this checkout. This study has no dependency on a Godot installation. Run the following as one Bash session.

```bash
set -eu
lab=research/scenery/balloon
tmp=$(mktemp -d)
flags=(-std=c++17 -O2 -Wall -Wextra -pedantic -Werror -ffp-contract=off)
g++ "${flags[@]}" "$lab/BalloonLab.cpp" -o "$tmp/basic"
"$tmp/basic"
g++ "${flags[@]}" -DWITH_OPENRC -Iresearch/native-kernel/src "$lab/BalloonLab.cpp" -o "$tmp/lab"
"$tmp/lab"
"$tmp/lab" --csv > "$tmp/trace.csv"
"$tmp/lab" --box > "$tmp/box.csv"
for mode in sweep slow fine
do
    "$tmp/lab" "--$mode" > "$tmp/$mode.csv"
done
python3 "$lab/check.py" "$tmp"
```

The [checker](../../../../research/scenery/balloon/check.py) recomputes the crosswind bound, flight classifications, four aggregate counts, duplicate input detection, event order, 20/40 Hz agreement and all four embedded arrays. To regenerate the study after an intentional model change, review any changed regression expectations, run `python3 "$lab/check.py" "$tmp" --refresh` and run the ordinary check again. Only the arrays in the authored HTML are generated. Inspect any diff. Run the optional check below in the same session.

```bash
g++ -std=c++17 -O1 -g -no-pie -DWITH_OPENRC -Iresearch/native-kernel/src \
    -ffp-contract=off -fsanitize=address,undefined -fno-sanitize-recover=all \
    -fno-omit-frame-pointer "$lab/BalloonLab.cpp" -o "$tmp/san"
ASAN_OPTIONS=detect_leaks=0 "$tmp/san"
ASAN_OPTIONS=detect_leaks=0 "$tmp/san" --sweep > "$tmp/checked.csv"
cmp "$tmp/checked.csv" "$tmp/sweep.csv"
```

The optimized and sanitized default runs and 20 Hz CSV agreed byte for byte here. AddressSanitizer and UndefinedBehaviorSanitizer reported no errors in that scope. LeakSanitizer could not run under the tracing environment, so leak detection was disabled. The default 480 s export and one-hour opposing trace matched revision 2. Scripted Node/Skia checks exercised 1,200 grid selections, seven presets, skins, drawing modes and clocks. A simulated DOM cannot establish real browser layout or input handling.

## The handoff counterexample and an alternative

The C++ timing check executes 1,728,001 tick endpoints in two hours on the idealized 1.5 m/s track. It schedules 11 transfers with both bounds outside the fixed 16∶9 frustum. A conservative side plane threshold is 443.60841 m on this track. The last 5 s poll before the first −447 m trigger is at t = 460 s with about 1.39 m slack. Polling only after crossing the trigger delays the start to 465 s, overshooting the end by 5.5 m after 32 s. On later full passes even the early 625 s trigger can be visible. A planning interval and an action timestamp serve different purposes.

The lab reconstructs only the [Gentle Practice settings](../../../../app/physics/wind_config.gd), independently checks the initial PCG draw and one OU update against [known answers](../../../../app/tests/test_wind_turbulence.gd), and supplies the accepted-length auxiliary window to the native uniform sampler. It uses local libm and fixed standard fixture air. The real game supplies its own committed turbulence sequence. No second generator belongs in the runtime observer.

At seed 20261011, the last observed in-frustum shoulder at 20 Hz is at 416.95 s. After the −447 m crossing at 419.05 s, only 29.20 s remain. A 24 s candidate works there, with minimum east-axis slack of 3.148 m across both cylinders. On seeds 20261012–20261075 only **33/64** satisfy that same criterion even with zero additional reserve. The next batch uses the same 64 new seeds for both policies and a strict five-second reserve.

| Additional seeds 20261076–20261139 inclusive | 20 Hz | 40 Hz | Disagreements |
| --- | ---: | ---: | ---: |
| Start at E ≤ −447 m, transfer for 24 s | 37/64 | 37/64 | 0 |
| Start west of the pilot when outgoing side-plane slack reaches 3 m, transfer for 16 s | 52/64 | 52/64 | 0 |

The numbers are integer seeds. The test advances a second slot from N 520, E +495, h 105 with wind-matched horizontal velocity and a fresh controller. Each slot samples the same spatially uniform weather. Require both upright cylinders to clear their respective horizontal frustum sides at every sampled motion endpoint during transfer. Require more than five seconds between completion and the first sampled −495 m crossing. The fixed camera is pitched by `atan2(6.3,300)`. Slack is `abs(E) − z tan(FOVx/2) − 8.15 hypot(1,tan(FOVx/2)) − 14 abs(sin(pitch)) tan(FOVx/2)`. These are coverage tests with a hindsight evaluator. The trigger does not see future random values. Neither policy is a validated predictor. The 12 missed cases demand fallback. No safety probability or margin for the real terrain follows from this comparison.

## Layer returns and phase sensitivity

Compare three matched 600-case grids, one hour per case. The original motion runs at 20 Hz. `--fine` changes motion to 40 Hz. `--slow` keeps 20 Hz motion and checks altitude thresholds every 100 steps. Burner decisions remain at 10 Hz. This totals 172.8 million integration steps across the three grids. Read the last three output fields for signed gap, first cylinder contact and the nominal fit flag.

- Four models include the original, a 1:2:1 wind average at h−5, h, h+5 m, downward relative drag of 0.90 and alternative heat loss/power of 6,862 W/K and 2.673 MW. Only one assumption changes per variant.
- Pair each model with trigger E ±145 or ±55 m, air at (1.225 kg/m³, 288.15 K), (0.93, 300) or (1.30, 275), crossflow −0.10, −0.03, 0, +0.03 or +0.10 m/s, and upper east wind 0, 0.30, 0.75, 1.50 or 2.25 m/s. Subtract 1.50 from the CSV increment to get upper wind. The 140 m layer has 26 m half-thickness. The free-air join is 70–90 m in these sweeps and 80–100 m in `--box` to keep all sweep probes out of the join.
- Start N 520, E +245, h 105 at lower-layer wind. Count turns at an opposite east velocity above 0.05 m/s. Continue after exit for diagnostics. The center test uses N 400–640, E ±420, h 70–165. The body test subtracts 8.15 m radially, 13.696 m below and 7.645 m above. This rounds the top outward by a millimeter. A gap within 10⁻⁷ m of contact fails. `−1` means no sampled event. The independent checker uses monotonic N here. Arbitrary trajectories require full segment checks.

| Run | Center stays | Center and ≥4 turns | Cylinder fits | Cylinder and ≥4 turns |
| --- | ---: | ---: | ---: | ---: |
| 20 Hz | 255 | 213 | 243 | 204 |
| 40 Hz | 255 | 213 | 243 | 204 |
| 20 Hz with a 5 s decision poll | 240 | 201 | 237 | 201 |

The center-only case near E −418.74 m first touches the cylinder limit at 456.00 s. The visual study now marks it as failed. For the 5 s clock at every one of 100 phase offsets (0 to 99 motion steps), the base case with ±145 m thresholds, zero lateral wind and eastern increment +3.0 passes all 100 nominal cylinder tests. Switch to `heat_fit` and increment +3.75. Across phases maximum east position ranges from 415.32 to 422.71 m. The center fits 65 times. The envelope fits **zero** times. Holding for more turns cannot repair this clearance failure.

## New main scenario as a negative control

For [gusty crosswind final](../../../../app/data/scenarios/gusty_crosswind_final_v1.json) take the southward component only. From 70 m through the box top, the mean magnitude is at least the smaller of the log profile at 70 m and the free-air magnitude. No additional shear layers are present. The authored gust events do not overlap and their largest positive north component is 1 m/s. Subtract the conservative mode bound `2 (1 + 1.875/(2π)) rms sqrt(count)` from [WindSpatialField](../../../../app/physics/wind_spatial_field.gd). This leaves at least 2.52638 m/s southward. At 100 m and above the wall taper is complete even at the longest wavelength. The bound tightens to 3.55699 m/s.

For a wind-matched start, each horizontal step is a convex combination of the previous velocity and the sampled wind. The southward lower bound persists while the centroid stays in the stated band. Starting at N 520 leaves 111.85 m before body contact, hence at most 44.28 s in the box, or 31.45 s if the centroid stays at or above 100 m. Earlier vertical or east exit only shortens the usable time. This analytic rejection does not simulate the aircraft, evaluate the live loader or disqualify other routes.

## Other regression evidence

Linux x86-64, GCC 14.2. The standalone test uses constant ambient air within each case. Its 480 s demonstration slews the requested height from 105 to 130 m and back through a synthetic layer. Upward air peaks at 1.1 m/s in a finite 185–215 s event. The chart keeps every fifth sample from the 20 Hz CSV.

| Test | Measured result | Design consequence |
| --- | --- | --- |
| 30 min still air, 1.225 kg/m³, 288.15 K | Zero horizontal drift, −1.32 to +1.14 m vertical error, 57 pulses | Calm can remain visually active |
| 30 min still air, 0.93 kg/m³, 300 K | −2.95 to 0 m error, 81 pulses | Ambient density changes heater demand |
| One 4 s pulse at equilibrium | +0.14 m at 4 s, +1.61 m at 10 s | Decouple immediate glow from the gradual rise |
| 4 m/s eastward wind from rest | 3.800 m/s east after 300 s, monotonic approach | Initialize a balloon already aloft with the wind to avoid a lengthy acceleration |
| 480 s synthetic flight | 15 burns, 134.40 m peak at 230.45 s, final height 105.59 m | Peak occurs after the updraft. At 215 s the paired difference was +2.82 m |
| Time resolution | Maximum 3D distance from the 40 Hz run at common 0.1 s samples was 0.908 m at 10 Hz and 0.205 m at 20 Hz | Start at 20 Hz. The 40 Hz run is a comparison, not ground truth |
| Repeatability and invalid inputs | Duplicate 20 Hz state matched at each 0.1 s check. Six invalid-input cases were rejected | Continue with real host rollback and cross-platform checks |
| OpenRC uniform sampler | From E +245 m to E −655 m over 600 s, N fixed at 520 m | Direction convention verified in a free drift check with no route recycling |
| Opposing layers, 3,600 s | Six wind-driven reversals. East extrema −374.32 and +305.00 m. The 1 Hz export shows velocity sign changes near 439, 1,031, 1,609, 2,187, 2,765 and 3,344 s | Allow the same balloon to return only after forecasting the turn. Use the handoff in sustained one-way wind |
| OpenRC spatial sampler | Prepared coefficients modeled on the practice thermal gave 1.2 m/s up on axis at t = 195 s and 100 m height, zero at N 520. Peak height difference from a 400 s moving on-axis start vs thermal disabled was +11.14 m | A reserve based only on the 2.82 m synthetic result would be inadequate. Height 201 m and epoch beyond the 86,400 s horizon were both refused |

The optional checks construct profiles and a cell directly in C++ and use the native numerical samplers. They bypass configuration validation, GDExtension, session timing, imported assets and the production renderer. The diagrams display rounded output, with 1 Hz samples in the one-hour route. The test establishes numerical behavior for these inputs. In-game pacing, actual visibility, flight-log parity, device performance and pilot acceptance remain open.
