# M1 native tour and Windows native check, 2026-11-28

This record measures what the native push bought on an Apple M1 and confirms the native answers live on Windows. It
also re-tests the M1 half-second disturbance (F4). Tour source: `c84c2f8b9` (v0.4.0 candidate), pinned Godot 4.8-beta2. The later transition repairs below are UI-T2 (`80be1d7fc`) and UI-T3 (`fb7b1a86b`); their before/after results are separate from the original tour.
Raw captures stay outside Git.

## Hosts

- **angela:**
  - Apple M1 MacBook Air, 8 GB, fanless, macOS 27.0.1, built-in Retina panel 2560×1600.
  - The active display mode is macOS's default "looks like 1440×900", so a full-screen window draws **2880×1800**.
    That is 26% more pixels than the panel, and the compositor downsamples them.
  - macOS photo analysis (`mediaanalysisd`, `photoanalysisd`) used about two cores in the background throughout.
- **Windows workstation:** RTX 3090, 4K 120 Hz primary display, shared with other agents' queue work.

## Native kernel on macOS ARM64

- **Build:** `research/native-kernel/ci_macos.py` built and installed the current kernel source with the default
  toolchain profile (`apple-clang-2100.3.34.2-sdk-27.0`, Command Line Tools only).
- **Gates:** all 17 oracle gates were bit-identical; for example, base oracle 594,080 of 594,080 and stage oracle
  140,771 of 140,771.
- **Mutation control:** it failed as required, with 112,421 of 140,771 identical.
- **Domain and route guards:** the domain guard passed 72 checks and the default-route guard 74.
- **Additional batch parity remains unqualified by this run.** Some session probes, such as
  [`test_native_tick_driver.gd`](../../../app/tests/test_native_tick_driver.gd), omit Mac session admission. Direct-library
  probes such as [`test_native_shadow_parts.gd`](../../../app/tests/test_native_shadow_parts.gd) call
  `NativeStage.library_status()` without its Mac opt-in. These routes can report `SKIP`; a skip is not parity evidence.
  This is distinct from the oracle roster above: [`ci_macos.py`](../../../research/native-kernel/ci_macos.py)
  supplies `--experimental-native-macos` to its verification roster, and the session/replay tests support that route.

## The M1 half-second disturbance is absent on angela

Method: fold every frame interval on a 500 ms period, and compare the peak phase bin with the same fold at 700 ms.
Also count frames slower than the median + 2 ms; a 2 Hz disturbance adds about 60 such frames in 30 s.

| Workload | 500 ms fold excess | 700 ms control | Frames > median + 2 ms |
| --- | ---: | ---: | ---: |
| Bare engine, empty project, vsync, Forward+ / Mobile, Dummy audio, 30 s | +0.10 / +0.16 ms | +0.04 / +0.16 ms | 5 / 6 |
| Bare engine, Mobile, CoreAudio, 30 s | +0.23 ms | +0.27 ms | 11 |
| App Home, windowed, 30 s | +0.14 ms | +0.06 ms | 7 |
| App paused flight, windowed, 30 s | +0.12 ms | +0.12 ms | 0 |
| Full-screen tour: circuit / pause / Settings (Stik) | +0.12 / +0.94 / +7.98 ms | +0.08 / +1.13 / +7.53 ms | 135 / 6 / 14 |

On ANGEL, the same flight showed a 2 Hz disturbance with a slow-frame concentration of 0.95–0.99
([record](2026-11-24-flight-tick-cost.md#the-m1-half-second-disturbance)). Current source does not reproduce it on
another M1, in the bare engine or in the app, so it is specific to that host or fixed since 24 November.
`/usr/bin/sample` and `spindump` work with Command Line Tools only, so attribution on ANGEL no longer needs full Xcode.

## Mini GOD TEST at full screen

Settings: `performance-tour --repeats 1 --window-mode borderless --resolution 2880x1800 --rendering-method mobile
--rendering-driver metal`, actual backend `native`, vsync off. Values are per-frame medians in ms; "auto" is the
same run with `--graphics automatic` after a 5-minute cool-down.

| Aircraft | Home, frame / GPU | Circuit, frame / GPU | Ticks; tick scripts | `_process` | Pause GPU | Settings GPU | Lighting Apply GPU |
| --- | --- | --- | --- | ---: | ---: | ---: | ---: |
| Ugly Stik 60 | 47.5 / 47.4 (auto 37.2 / 37.1) | 18.2 / 17.9 (auto 18.1 / 17.9) | 4; 2.11 | 2.04 | 19.5 | 21.6 | 41.4 |
| Avanti jet | 37.4 / 37.2 | 22.2 / 21.8 (auto 22.1 / 21.8) | 5; 3.31 | 2.26 | 23.2 | 30.0 | 34.5 |
| F4U Corsair | 37.5 / 37.3 | 24.7 / 24.6 (auto 24.5 / 24.5) | 6; 3.52 | 2.43 | 23.8 | 30.7 | 38.1 |

Other measurements:
- Render CPU was 0.6–1.6 ms in every phase.
- Draw calls were 189–470, with about 0.39–0.48 M primitives.
- Video memory was 1.6–1.8 GB.

Findings:
- **GPU-bound.** The GPU sets the frame in every phase. The circuit runs at 40–55 FPS, Home at about 27 FPS, and
  Settings and lighting Apply at 24–46 FPS.
- **Content, not heat.** The rise from Stik to Corsair is content, not thermal throttling: after the cool-down, the
  automatic run repeated each aircraft's values within 1%.
- **Automatic graphics changes nothing on the M1.** The case identity records `graphics.applied: {}`. The effective
  display is MSAA 4×, 100% render scale and no dynamic resolution, identical to the fixed workload, so a fresh
  install gets these frame times.
- **Physics per tick.** Native physics with observers took **0.53–0.66 ms per tick**, catch-up ticks included. ANGEL
  measured 0.75–1.06 ms on 24 November, the same chip on a different host.
- **Pause on the glow Stik.** The paused glow Stik still spent 1.43–1.45 ms per frame in physics callbacks, against
  0.36–0.45 ms on the jet and Corsair.
- **No stalls in flight.** No circuit or pause frame exceeded 50 ms in either run.
- **Transition stalls,** reproduced in both runs:

  | Transition | Stall | Where the time goes |
  | --- | --- | --- |
  | Return to Home | 0.42–0.83 s in one frame | `between`, likely flight teardown |
  | Lighting Apply | 0.32–0.65 s | `pre_process` (deferred calls) |
  | First Home | 0.22–0.23 s | `pre_process` |
  | Opening Settings | 0.11–0.22 s | `pre_process` |

- **Loading:**

  | Step | Measured | Target |
  | --- | --- | ---: |
  | Startup to Home | 13.8–14.2 s (21.0 s on the cold first launch) | 5 s |
  | Fly to ready | 5.8–8.5 s (14.3 s once) | 2 s |

## Where the M1 frame goes

**Setup.** Full screen at 2880×1800. The app used angela's saved profile (MetalFX Spatial at 0.667, MSAA 4×, vsync).
The Corsair was airborne, then frozen so that the camera stayed still.
- Baseline GPU: 19.9 ms.
- Corsair in steady flight: 49 FPS, GPU 20.0 ms, p99 26.8 ms, no stall above 50 ms.

**GPU, by `ablate`.** Switching each component off saved:

| Component off | GPU saved |
| --- | ---: |
| Smoke particles (1 draw call) | 1.05 ms |
| MSAA 4× | 0.93 ms |
| Shadows | 0.48 ms |
| Canvas (154 of the 248 draw calls) | 0.32 ms |
| SubViewports | 0.21 ms |
| Whole field (147,000 primitives) | 0.20 ms |
| Aircraft | 0 ms |

All of these together explain about 3.5 ms.

**GPU, by direct toggles.**

| Change | GPU |
| --- | ---: |
| Sky replaced by a solid colour | −0.2 ms |
| Tonemap off | 0 ms |
| 3D scale 0.5 / 0.667 / 1.0 | **15.0 / 19.9 / 28.5 ms** |
| Bilinear instead of MetalFX at 0.667 | 17.2 ms |

- **The frame is pixel-bound.** MetalFX Spatial at 0.5 holds 60 FPS (vsync) on this Corsair frame.
- **MetalFX costs about 2.6 ms.**
- **About 10 ms does not scale with pixels.** A linear fit gives an intercept of about 10 ms, unattributed, which
  needs per-pass GPU timing.

**CPU, script profile in steady flight.** Rankings only; profiling inflates small functions.
- **Spread across many small callers.** Per frame, `simulation.step` totals 1.6–1.75 ms and `main._process`
  1.7–1.9 ms. Most other callers stay below 0.3 ms.
- **The Mac-only domain guard is the top self function.** It re-encodes the session's `start` dictionary with
  `var_to_bytes` on every tick: `native_macos_domain._start_bytes`, called from `guard_matches`.

**Fly setup costs on the M1** (Fly takes 6–8.5 s), from the same profile's setup frame:

| Cost | Time |
| --- | ---: |
| `native_stage.prepare` | 183 ms |
| `native_macos_domain.screen_session` | 85–95 ms |
| `set_collision_world` | 35–89 ms |
| `collision_world._cache_value_is_safe` (105,570 calls) | 46 ms |
| `native_weather._freeze_containers` (507,000 calls) | 26 ms |

## Transition stalls: attribution and the first repair

**Return to Home.** Real timers in a disposable instrumented copy of the M1 tree timed three returns from a Corsair
flight. The stall was not the flight teardown:
- `remove_child` plus the loading surface took about 53 ms.
- The staged Home world yielded correctly; its largest stage, field vegetation, took 191–194 ms.
- **`HomeScene.finish_construction` took 581–635 ms in one frame.** It splits into the preview build (about 210 ms),
  the mesh analysis (about 190 ms) and the night kit's light-layout trace (about 450 ms when the Home hour needs aircraft
  lights).

**Repair (UI-T2).** A freed Home parks its model on show, with no kit, on a hidden, disabled shelf under the tree
root, and keeps its compact light layout. The next Home adopts it for the same aircraft and livery.
- **Result:** the aircraft step on return to Home went from 581–635 ms to **9.2 ms** in all three cycles. The first
  Home after startup still builds, 937 ms.
- **macOS suites passed:** Home preview cache (125 checks), rebuild (22), preview requests (57), presentation, staged
  routes (12), startup cleanup (29), quit, flight loading (57), Home, aircraft flow and pause.

**Second repair (UI-T3).** The "field vegetation" stage was the runway meadow's plant layout. Home's checkpoint
yields only after 12 ms, so that label also covers the next chunk, Near grass. The layout depends only on the field,
quality and grass masks. The meadow now keeps its last two layouts in packed columns (about 0.3 MB each), keyed on
the exact bytes of those inputs. A repeated build reuses one and plans byte-identical instances.
- **M1, three returns per arm, muted, full screen:** the stage went from 193–196 ms to **31.8–34.6 ms**, and the
  staged Home world from 791–809 ms to 615–636 ms. The first Home after launch still lays out (215 ms). The largest
  remaining gap is a field-scenery step, 86–88 ms.
- **Windows, headless, warm:** the meadow build went from 347–447 ms to 27–75 ms across the three qualities.
- **Runway meadow test, macOS:** 70 checks, including the packed plan against the previous plain-record loop.

**Lighting Apply, warm and with a fresh profile.**
- `apply_visual_conditions` took 5.6–6.8 ms.
- Its follow-up frames peaked at 47–66 ms with an overcast sky.
- Choosing a preset or a sky stayed at or below 48 ms.
- Opening a dialog from Pause took 47–184 ms. Controls cost about 100 ms on every open.

The tour's 0.32–0.65 s lighting-phase frames were not reproduced by these product actions. They belong to the tour's
own settings phase, which runs the whole sequence and the driver's work in one frame.

## Windows mini GOD TEST

**Setup.** `performance-tour --repeats 1 --window-mode borderless --resolution 3840x2160` ran through the managed
queue (job `T-7cafc733`): RTX 3090, Forward+, native backend, vsync off.
- **Not qualified: the window did not reach the requested size.** The Stik ran at 2880×1618, and the jet and Corsair
  at 1920×1078. The desktop also has a 1920×1080 virtual display, and the 4K panel runs at 150% scaling.
- **The queue worker's Python needed psutil 7.2.2.** It had 7.0.0, the tour refused resource sampling and the first
  submission failed. Upgrading psutil fixed it.

**Typical circuit frame (ms):**

| Aircraft | Frame | GPU | `_process` | Physics per tick | Render CPU |
| --- | ---: | ---: | ---: | ---: | ---: |
| Ugly Stik 60 | 2.87 | 1.82 | 1.12 | 0.35 | 0.59 |
| Avanti jet | 2.75 | 1.55 | 1.09 | 0.39 | 0.56 |
| F4U Corsair | 2.85 | 1.58 | 1.24 | 0.42 | 0.53 |

There was 1 tick per frame at about 350 FPS.

**What this shows:**
- **The live tick is about 3× cheaper.** It costs 0.35–0.42 ms, against 1.01–1.28 ms on 24 November
  ([record](2026-11-24-flight-tick-cost.md#cost-of-one-tick)).
- **`_process` is now the largest CPU item per frame.**
- **The CPU has wide headroom.** At 60 FPS (four ticks) the main thread would spend about 3.4 ms of the 16.7 ms frame.

**Stalls (frames above 20 ms).** The transitions repeat the M1's:

| Event | Windows | Phase |
| --- | --- | --- |
| Return to Home | 470–677 ms | `between` |
| Lighting Apply | 343–530 ms | `pre_process` |
| Opening Controls | 203–249 ms | `pre_process` |
| Flight start | 248–266 ms | — |
| In flight (jet, Corsair) | 227–356 ms, 6 and 12 frames | `between` |

The Stik had one in-flight frame above 20 ms. The desktop was shared with queued tests, so the in-flight stalls need
an idle-desktop repeat before attribution.

## Windows: native answers live

A muted 1080p session flew from the runway (Ugly Stik, P-51, Corsair) through the admitted debug bridge.

**Backend.** Every flight reported `physics_backend: native`, requested native, with no fallback reason and an empty
`stage_backend_error`.

**Native answer counters over 3,800–4,900 ticks per flight:**

| Answer (batch) | Count |
| --- | ---: |
| Loaded audio rows (NK-7j) | 1,112–1,405 |
| Approach speeds (NK-7k) | 637–2,571 |
| Wheel rows | 1,112–1,405 |
| Propeller clear (NK-6k) | 2,096–3,037 |

The pre-tick gear-collapse guard (NK-6j) and the hull guard (NK-6l) answered every tick.

**Not observable.** The glow voice's native block render (NK-7l) cannot be confirmed live: the voice lives on the
pump's worker thread, and `GlowAudioPump.stats()` does not publish `native_render_answers`.

**Alternating native audio on/off windows (8 s each), Corsair:**
- **Airborne:** the native audio hooks have no work, because the loaded-row counter stayed at 0 out of reach. Means
  were 80.9 FPS off and 79.1 FPS on, within noise.
- **Taxiing:** about 2,600 rows were answered natively. Native on averaged 54.5 FPS, reference 50.2 FPS, about +8%,
  but only one of three pairs differs clearly.
- **Host noise:** the desktop was shared with queued tests and another agent, and its frame rate wandered between 50
  and 114 FPS for the same scene. These windows confirm activity, not a gain.
