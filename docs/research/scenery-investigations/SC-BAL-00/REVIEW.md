# Adversarial engineering review of the ambient balloon, revision 2

**Decision — permit a gated one-pass prototype only.** Block automatic admission, the compact handoff and return planning pending the tests below. These are findings against the proposal and experiments at [OpenRC 1c8f4650](https://github.com/bultodepapas/OpenRCsimulator/tree/1c8f4650322a425502f5cfaa346ae6c164abab8f). No shipping balloon implementation was tested. Line numbers marked v2 refer to the [reviewed plan](https://github.com/bultodepapas/OpenRCsimulator/blob/2a391b000e57ad4c0978250f78d9a99aa162273e/docs/plans/ambient-balloon.md). See the [lead verification and disposition](README.md) for updated paths and tests.

## 1. The host cannot perform the proposed live edit

**Integration blocker · v2 255–260, 291–295, 363–368.** [FlightSession.setup_weather](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/sim/flight_session.gd#L525-L575) rejects edits at tick > 0. At tick zero an installed session marks a pending reset. The proposed split-step weather swap and mid-climb edit test have no corresponding host transaction. Meanwhile [restore_checkpoint](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/sim/simulation.gd#L1088-L1119) pauses without emitting `stepped`. Listening only to ticks and skipping uploads while paused can leave the old balloon visible after a successful restore, including one to the same tick.

Use [resetting and last_transition()](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/sim/flight_session.gd#L1137-L1165) to invalidate by generation and distinguish pending selection, start and restore. Publish once after successful visual commit even while paused. Clear stale geometry on either the lighting or water failure path in `app/main.gd` lines 2847–2868. Leave rejected restores untouched. Test two starts at tick zero, same-tick restore, a refused live edit and paused redraw before resuming. Keep arbitrary weather swaps in a detached test harness.

## 2. The proposed native scene publisher lacks its bindings

**Build blocker for direct typed calls · v2 259, 268–275, 291, 353.** [The lock](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/research/native-kernel/toolchain-lock.json#L4-L28) pins a 4.8 beta engine, extension API 4.7 and a profile listing only OS and RefCounted. [The pinned generator](https://github.com/godotengine/godot-cpp/blob/507ed9d840c01a3c5b2a39af8bb4000bfac30bf5/build_profile.py#L25-L44) adds prerequisites and ancestors. It excludes Node3D, Camera3D and ShaderMaterial. Adding a translation unit alone cannot supply those wrappers. Linux, Windows and macOS verify the profile digest in `research/native-kernel/build.py` lines 1351–1359, `build_windows.py` 275–282 and `build_macos.py` 1120–1128.

Choose a minimal scene adapter applying C++ outputs to cached nodes or expand and rehash the profile. Require a clean generated-binding build and a real two-slot transform, material and teardown test on every package. The lab never exercises this boundary.

## 3. The compact transfer does not fit Gentle Practice

**Continuity blocker · v2 114–129, 157–166, 183–185, 313.** The 628 s projection survives its steady fixture. I replayed [Gentle Practice](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/physics/wind_config.gd#L16-L30) offline from N 520, E 245, h 105, with horizontal velocity matched to the first sampled wind. Seed 20261011 gave N −0.03690 and E −1.67721 m/s. I generated the committed turbulence sequence independently at 240 Hz, checked the initial draw and first update against [known answers](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/tests/test_wind_turbulence.gd#L40-L55), then used the pinned uniform sampler and lab dynamics. This uses local libm and an analytic camera. It establishes a counterexample to fixed timings, with host parity still open.

| Motion rate | First E ≤ −447 m | First E ≤ −495 m | Transit | Last sampled Far shoulder inside left plane |
| --- | ---: | ---: | ---: | ---: |
| 20 Hz | 419.050 s | 448.250 s | 29.200 s | 416.950 s |
| 40 Hz | 419.050 s | 448.225 s | 29.175 s | 416.975 s |

At 416.2 s a zero-yaw shoulder vertex remains **1.33 m inside** the side plane along the east axis. Even the latest possible 32 s start precedes the last visible vertex. This disproves complete frustum concealment within these endpoints. It says nothing about perceptibility through haze. The plan correctly separates the two weather fixtures.

The minimum 30 s forecast also falls short of 32 s plus 5 s of polling before uncertainty. Even in perfect steady wind, applying v2 line 165 literally with zero uncertainty starts the first transfer at 460 s, then every 625 s. A successor has 660 s to traverse the lane and the first five-second check with ≤37 s left is at 625 s. At that point E = −442.5 m and a Far shoulder remains inside the view until approximately 625.55 s.

**Gate.** Reserve ≥37 s plus forecast error. Schedule a distinct start tick for the verified window, then reevaluate it on each check. Test simultaneous old and new hulls against masks and actual committed weather. Extend only surveyed routes or explicitly accept a visible fade after review. Otherwise allow a gap.

## 4. The clock changes the outcome of the return experiment

**Return blocker · v2 143–158, 183, 344, 417–431.** `BalloonLab.cpp` lines 432–449 evaluate thresholds every 0.05 s. I changed only the two threshold predicates to require `i % 100 == 0` and omitted the frozen-baseline assertion at 480–482. The burner remained at 10 Hz. A separate control changed only the motion rate at line 425 to 40 Hz and omitted the same assertion.

| 600 one-hour cases | Centers contained | Also ≥4 turns | Nominal hull fits | Hull fits and ≥4 turns |
| --- | ---: | ---: | ---: | ---: |
| Published 20 Hz | 255 | 213 | 243 | 204 |
| 40 Hz control | 255 | 213 | 243 | 204 |
| 20 Hz with 5 s threshold checks | 240 | 201 | 237 | 201 |

The hull test requires |E| ≤ 411.85 m, |N−520| ≤ 111.85 m and h in [83.696, 157.356] m. North is monotonic or constant here. This bounds recorded positions only and omits tilt, terrain, uncertainty and exit reserve.

For `heat_fit`, ±145 m, zero crosswind, east increment +3.75 m/s, 1.225 kg/m³ and 288.15 K, maximum E changed from **410.77504 to 422.32441 m**. The center exited at 1960.75 s. Both runs made six turns. Even the standard ideal case moved its western extreme from −374.32 to −380.87 m. These tests isolate cadence. The proposed predictive director remains unimplemented.

**Gate.** Run the same discrete decision code inside prediction and playback. Sweep trigger phases across all 100 offsets and test expanded boundaries and transfer deadlines. At least one held-out case must force rejection for insufficient reserve. Keep returns disabled until every accepted forecast clears those checks.

## 5. The benchmark can miss every planning stall

**Performance gap · v2 158, 312–313, 321.** One synchronous decision every 5 s at 60 fps affects 1 in 300 frames. Even p99 can omit every decision. A 180 s rollout at 20 Hz requires 3,600 steps per candidate. A p95 target provides no bound on that burst. OpenRC also records `step_usec` [before emitting stepped](https://github.com/bultodepapas/OpenRCsimulator/blob/1c8f4650322a425502f5cfaa346ae6c164abab8f/app/sim/simulation.gd#L729-L734).

Record maximum and per-event wall time, candidate and sampler counts, frame misses and worst frames tagged by phase. Set a deterministic work cap and force exhaustion in a test. A missed deadline must preserve a validated exit. This is a measurement gap, with no GPU or host timing claim.

## Checks that survived

GCC 14.2 on Linux x86-64 reproduced the native-header checks, six reversals, 2,200.75 m³ capped volume and 39.90 / 36.01 px perspective widths. I compared all 1,921 embedded trace rows, 3,601 route rows and 600 outcome rows in `Balloon-Study.html` lines 140, 314 and 407 with fresh exports. Displayed fields agreed within rounding. That verifies data transfer only. The HTML steady player at lines 332–359 hardcodes 105 m, burner off and a 942 m slot offset. It cannot validate simultaneous weather-driven slots, GPU cost or aircraft readability.
