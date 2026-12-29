# Soundscape tools

## Club boats

RCB-07 uses [four moving loops and two contact players](../../app/audio/boat_audio.gd) per active boat. The existing lake ambience follows the scenery audio option. The radio-controlled boats have distinct electric motor and two-stroke sounds. The Sprint drives a two-blade propeller. Both Mantas drive three blades. The nitro engine can fire while its clutch is open. A wet stern can still make noise after power cuts. The stationary pilot view uses the shared Doppler model. Follow views suppress relative movement from camera cuts.

[generate_boat.py](generate_boat.py) synthesizes the seven original mono PCM files at 32 kHz. Pitch references are 12,000 RPM for the drives and 400 Hz for blade pass. Tone, levels and distance curves are artistic estimates. The [servo clips](../../app/assets/audio/mechanical/LICENSE.txt) and [edited Peludo entries](../../app/assets/audio/cars/LICENSE.txt) reuse CC0 recordings. The [original splash sources](../../app/assets/audio/water/LICENSES.md) retain their credits.

Run `python3 tools/audio/generate_boat.py --check` to compare against the bank (generated with NumPy 1.26.4). Omit `--check` to rebuild. Preserve the PCM import sidecars and run the pinned import after changing samples. Use the [checked runner](../../docs/tools/shared.md#one-godot-script) for `test_boat_audio.gd`, `test_boat_activity.gd` and `test_manta_activity.gd`.

On an [available rendered host](../../docs/tools/test-hosts.md), set `out` to a fresh absolute scratch directory with room for the PNG sequence. Capture the mix without sending audio to speakers.

```sh
mkdir "$out"
OPENRC_TELEMETRY_DISABLE=1 python3 tools/godot/run_checked.py --timeout 180 -- \
  "$(app/get-godot.sh)" --path app --fixed-fps 60 --write-movie "$out/drive.png" \
  --script "$PWD/tools/audio/boat_bench.gd"
```

[The bench](boat_bench.gd) writes `drive.wav` through Movie Maker. It isolates the chase mix with simulated waves, scenery off and the visible wake disabled. Listen for Sprint steering and acceleration from 0 s, the buoy at 6 s, the bank at 7.5 s, Manta Electric at 9.5 s and Manta Nitro at 16 s. Compare the logged backend, RPM and incident modes before comparing audio. This measures the offline mix. Check device latency, speaker balance and lake ambience separately in gameplay.

## Servo and retract mechanisms

AUD-16 uses licensed recorded RC servo movements and recorded air textures. See the [implementation and limitations](../../docs/servo-retract-audio-implementation.md) and [source/attribution ledger](../../docs/audio-asset-sources.md). Reproduce offline from retained originals with the pinned recording dependencies:

```sh
python -m pip install -r tools/audio/requirements-recordings.txt
python tools/audio/import_mechanical.py --check
godot --headless --path app --audio-driver Dummy --script res://tests/test_mechanical_motion.gd
godot --headless --path app --audio-driver Dummy --script res://tests/test_mechanical_configuration.gd
godot --headless --path app --audio-driver Dummy --script res://tests/test_mechanical_audio.gd
godot --headless --path app --audio-driver Dummy --script res://tests/test_mechanical_integration.gd
godot --display-driver headless --audio-driver WASAPI --max-fps 60 --path app --script /absolute/repo/tools/audio/mechanical_probe.gd -- --fps=60 --out=/absolute/new/output/mechanical
python tools/audio/check_mechanical_capture.py /absolute/new/output/mechanical --out=/absolute/output/mechanical-checks.json
```

Use the checked runner around each Godot command, as described below. The mechanical probe requires a new output directory, rejects Dummy, and saves native WAVs plus `report.json` for all four combinations of the two servo and two retract settings. Its stimuli cover slow/small and fast/large travel, simultaneous surfaces, retract reversal/interruption/endpoint, distance, masks, pause/reset/rewind/detach/reconfiguration. It drives the audio contract directly: it does not simulate a whole flight or establish perceptual realism. Runs at 30, 60 or 144 requested FPS are supported. Run native benches sequentially.

For controller CPU comparisons, `mechanical_benchmark.gd` requires Dummy and times only `update_sound`, excluding snapshot setup and diagnostics. It measures idle, simultaneous four-servo/retract movement, pause, distant sources and repeated accepted ticks after warmup. Reports include source hashes, median/p95/max, voice counts and Godot object-count growth. This is a script microbenchmark, not a native mixer deadline, allocation profiler or rendered frame-time qualification. Use the same binary, iteration counts and quiet host for before/after comparisons.

Add `--observe-accepted` to enable GP-19 endpoint capture and time `observe_accepted` separately. This fixture delivers one accepted snapshot per render update; it does not reproduce the flight's ticks-per-frame ratio. Capture timings exclude `FlightAudio` snapshot construction and signal dispatch. Reports retain capture refusals, queue overflow and the observer law, alongside the existing playback timings. The default mode retains the original direct playback benchmark.

```sh
godot --headless --path app --audio-driver Dummy --script /absolute/repo/tools/audio/mechanical_benchmark.gd -- --out=/absolute/new/benchmark.json --iterations=10000 --warmup=1000
```

After deliberately rebuilding the bank, run editor import, then `python tools/audio/import_mechanical.py --fix-import-settings`, then **editor import again**. This last step is necessary to rebuild imported samples as PCM after replacing Godot's default QOA settings. `--check` validates source/output hashes and sidecars; `test_mechanical_audio.gd` validates the loaded resource format.

For the production flight adapter, add `--mechanical-review` to `gameplay_probe.gd`. It adds small pitch/yaw corrections and captures accepted RPM, mechanical voice/culling/masking diagnostics every 0.1 s, and separate mechanical update timing. The regular throttle, pause, camera and reset sequence remains in force. The general capture checker retains its older 4 m close-view and 0.5 ms total-adapter gates; record failures honestly when testing a different aircraft/camera combination.

Both native probes identify their source hash and count captured, flushed and overflowed frames. Checkers require finite positive `capture_wall_seconds`, PCM within 120 ms of that duration, and balanced capture counters; older artifacts missing these fields cannot pass the current checks. Mechanical capture bulk-appends PCM during timed stages and defers waveform analysis/encoding until capture has stopped, with a 60-second retained-PCM limit. Gameplay rejects nonfinite captured samples and safely reports short captures as incomplete. Run the checker regressions with `python tools/audio/test_capture_checks.py`.

## Menu feedback

UI-28 uses downloaded CC0 wood and soft impacts. [Source mapping and interaction contract](../../assets/ui-audio/README.md) own the bank. `menu_probe.gd` records the native mixer at 35%, 100% and mute, then exercises the actual committed-Quit tail at time scales 1, 0 and 16 with a test quit callback. It also inserts 100 ms of completed main-thread work immediately before one Quit to detect frame-delta contamination. It requires a new output directory and rejects Dummy. The WAV order is listed in the report's `cues` array. It checks sequence output, mute and headroom; logical cue acceptance does not establish individual cue audibility. Quit captures stop at the production quit seam and require one callback, locked input, elapsed wall time within −20/+120 ms of the requested delay and at least 15 ms of trailing digital silence. These qualify mixer timing, not hardware output latency or speaker preference. `--quit-only` skips the three cue sequences.

```sh
python tools/godot/run_checked.py --timeout 90 -- godot --display-driver headless --audio-driver WASAPI --path app --script /absolute/repo/tools/audio/menu_probe.gd -- --out=/absolute/new/output/menu
```

Focused routing checks: `test_menu_audio.gd`, `test_ui_settings_integration.gd`, `test_ui_pause.gd` and `test_ui_quit.gd`, through the checked runner with `--audio-driver Dummy`.

## Flight soundscape

2026-10-11 · **Status: implemented.** Scope and results: [AUDIO-PLAN](../../docs/AUDIO-PLAN.md), [AUD-04](../../docs/research/audio/AUD-04/README.md), [AUD-05 wildlife](../../docs/research/audio/AUD-05/README.md). Godot is pinned to official 4.8-beta2; [GDU-06 native compatibility checks](../../docs/research/engine-upgrade/GDU-03/audio/README.md) record the bounded WASAPI evidence. Python generator/checker dependency is `numpy==2.4.6`.

Run from the repository root. Replace `godot` below with the pinned binary. Windows native output uses WASAPI. Bare `--headless` selects Dummy; explicitly request a native driver and verify the report's actual driver. The capture matrix uses `--display-driver headless --audio-driver WASAPI` for audio without graphics; the Windows profiler uses `--headless` followed by the explicit WASAPI override.

```sh
python -m pip install -r tools/audio/requirements.txt
python tools/audio/generate.py --check
python tools/audio/generate_wildlife.py --check
godot --headless --editor --path app --import
godot --headless --path app --script res://tests/test_soundscape.gd
godot --headless --path app --script res://tests/test_wildlife.gd
godot --headless --path app --script /absolute/repo/tools/audio/check_environment.gd -- --scenery=on --weather=gusty --time-of-day=23:00
godot --headless --path app --script /absolute/repo/tools/audio/check_parity.gd -- --soundscape=off --audio-seed=4102026 --report=/absolute/output/parity.json
godot --headless --path app --script /absolute/repo/tools/audio/check_parity.gd -- --soundscape=off --audio-seed=4102026 --electric-demo=4s --report=/absolute/output/parity-electric.json
godot --path app --audio-driver WASAPI --script /absolute/repo/tools/audio/gameplay_probe.gd -- --fps=60 --duration=35 --audio-seed=4102026 --out=/absolute/output/review
python tools/audio/check_captures.py /absolute/output/review --out=/absolute/output/checks.json
```

The probe flies the actual physics scene with keyboard-rate throttle commands, then pauses, resumes, switches camera and restarts. Standard aircraft, weather, time-of-day and scenery arguments pass through. It captures stereo mix output after the limiter, event timestamps, source/listener distances, dropped frames and adapter timing; rendered runs also save a PNG. Use `--fps=30/60/144` in separate runs. These requested frame caps are not measured render-frame guarantees.

`make_bus_layout.gd` generates `app/default_bus_layout.tres` (AUD-12): Master ends in one `AudioEffectHardLimiter`, ceiling −1 dBFS, release 2 s, after every per-scene bus. Edit its constants and regenerate (`godot --headless --path app --script /absolute/repo/tools/audio/make_bus_layout.gd`); `-- --check` fails on a stale or hand-edited layout and runs in `app/test.sh`.

`fleet_loudness.py <prefix>...` tabulates full-power and idle K level at 100 m per aircraft from source-level sweeps (`--engine-only --audio-delay=off --audio-absorption=off`), relative to the Stik, and marks stages with a crash or pause as invalid.

The Movie Maker bench (`bench.sh`, usage in its header) adds a `crash` scenario (full-power dive into the ground) and `--view=chase` for a listener near the aircraft. `bench_analyze.py` reports a 4× oversampled true peak (dBTP) and the count of full-scale samples, since the integer capture clips above 0 dBFS.

`check_parity.gd` pairs every fixed-wing catalog aircraft through `main.tscn` with audio off and on, and requires identical full checkpoints each tick. It updates the full production adapter, including engine and ground contacts. Its input tape drives the four primary controls and keeps any extra channels (gear, flaps, smoke) at their accepted start values. Each pair is judged by its own checks. Rotorcraft use another route and are listed under `skipped` in the report, not silently passed.

`check_environment.gd` inspects live wind/sun values and suppression of the old scenery bed. Repeat with `--scenery=on --soundscape=off`, then with `--soundscape=legacy`, to check routing compatibility.

`profile_native.py --help` describes the Windows thread-CPU probe. Named thread CPU deltas are average work, not a per-buffer deadline or hardware latency measurement. A missing thread name or zero/unavailable counter must remain unqualified. Avoid simultaneous native audio probes and isolate preferences for parallel full suites (`XDG_DATA_HOME` on Linux).

For longer wildlife listening, add `--wildlife-review --duration=130`; this holds neutral controls in the real trimmed flight and keeps the pilot camera. Add `--time-of-day=23:00` for owls/crickets. The optional harness-only `--resume-focus` explicitly resumes focus-loss pauses only when no fault, crash or session hold exists; it never changes production focus behavior. Reports record these resumes and final physics tick/paused state. The checker rejects a wildlife review that did not sustain the flight. No species is forced for a listening review.

Export verification uses `godot --headless --editor --path app --export-pack Windows /absolute/output/audio.pck`, then runs `check_pack.gd` with that PCK as the sole user argument from an empty project. It checks 33 original/ambience WAVs plus six powertrain loops, four contact clips and 17 mechanical cues, PCM format and sample count, manifests, bank definitions and MIT/CC0/CC BY notices. This is resource-pack qualification, not a full installer/release smoke test.

AUD-14 adds real wind/fabric recordings. Source downloads and hashes are in `research/audio/AUD-14/recordings/environment/`; exact pinned editing dependencies are separate from the synthetic generators. The importer decodes the retained MP3 previews, trims, crossfades, filters and normalizes them into long mono PCM loops. Versioned `.wav.import` files keep `compress/mode=0`; Godot's QOA default cannot use the PCM wrap guard. Reproduction and focused checks:

```sh
python -m pip install -r tools/audio/requirements-recordings.txt
python tools/audio/import_wind_recordings.py --check
godot --headless --path app --script res://tests/test_recorded_audio.gd
godot --display-driver headless --audio-driver WASAPI --path app --script /absolute/repo/tools/audio/wind_probe.gd -- --fps=60 --out=/absolute/output/wind
```

`wind_probe.gd` is a staged presentation bench for calm, light/strong wind, gusts and reversal, pause/resume, and listener distance. It captures Master plus an isolated fabric bus, reports the actual audio driver, source identities, peaks, capture-buffer discards, measured wall update rate and update times, and checks native pause/bus cleanup. Settled measurements exclude the first 0.5 s per stage; digital silence reports a finite -240 dBFS floor. Compare captured duration with wall time as well as the discard counter. It does not qualify acoustic realism or replace a flight test. See [AUD-14](../../docs/research/audio/AUD-14/README.md) for results and limitations.

Live gameplay defaults to audio on. Use `--soundscape=off` for silence, `--soundscape=legacy` for the retained G3b engine, `--audio-seed=<integer>` for a reproducible ambience sequence, `--audio-delay=off` to hear the aircraft without propagation delay, and `--audio-absorption=off` to remove air absorption for source-level calibration ([AUD-11](../../docs/research/audio/AUD-11/README.md)). The new runtime requires no external audio middleware. Source WAVs, import settings, provenance and license are under `app/assets/audio/soundscape/`.

AUD-15 adds installed powertrain banks and landing-gear contacts. The current behavior and source-fit limits are in [AUDIO-PLAN](../../docs/AUDIO-PLAN.md), with [engine provenance](../../docs/research/audio/AUD-15/sources.md), [ground provenance](../../docs/research/audio/AUD-15/landing-gear.md) and [validation](../../docs/research/audio/AUD-15/validation.md). Both importers reproduce from retained licensed previews without network access:

```sh
python tools/audio/recorded_powertrains.py --check
python tools/audio/import_landing_gear.py --check
godot --headless --path app --script res://tests/test_powertrain_audio.gd
godot --headless --path app --script res://tests/test_ground_audio.gd
godot --display-driver headless --audio-driver WASAPI --max-fps 60 --path app --script res://tests/test_glow_audio_pump.gd
```

The glow-pump test deliberately blocks the main thread for 600 ms, then checks native PCM duration, source skips and pause/restart lifecycle. Its worker owns the procedural voice and a 50 ms queue. Dummy-driver checks cover lifecycle only; they do not qualify continuous native output. Run the native test separately from other Godot workloads.

`pump_stress_probe.gd` extends that check to 125 seconds with five near/far phases, levels down to −92 dB, and a 600 ms busy GDScript stall in each phase. It checks native driver identity, worker state, source skips, capture drops, and PCM duration within 120 ms of wall time. Its detached constant-RPM source isolates audio scheduling; it does not qualify a loaded flight scene or acoustic fidelity.

```sh
godot --display-driver headless --audio-driver WASAPI --max-fps 60 --path app --script /absolute/repo/tools/audio/pump_stress_probe.gd -- --out=/absolute/output/pump-stress.json
```

The worker uses the documented [AudioServer lock](https://docs.godotengine.org/en/4.7/classes/class_audioserver.html#class-audioserver-method-lock) for playback ring access. In the audited 4.7.2 baseline, the [WASAPI mixer](https://github.com/godotengine/godot/blob/4.7.2-stable/drivers/wasapi/audio_driver_wasapi.cpp) holds that lock during mixing, while the [generator playback](https://github.com/godotengine/godot/blob/4.7.2-stable/servers/audio/effects/audio_stream_generator.cpp) has ordinary ring indices. The [4.8 native stress check and bounded source audit](../../docs/research/engine-upgrade/GDU-03/audio/README.md#version-scoped-workarounds) retain the existing ownership and workaround policies. Do not move synthesis inside the lock or access a live playback from the worker without it.

`fleet_sequence.gd -- --list` lists the supported fleet. Its capture report distinguishes accepted live physics from explicit approach resets and harness engine-latch stimuli. Stage names alone do not establish successful takeoff, landing or a continuous full flight; consult the recorded outcomes.

```sh
python tools/audio/check_fleet_sequence.py --out-dir tmp/audio-aud15/fleet
python tools/audio/check_fleet_sequence.py --out-dir tmp/audio-aud15/fleet --analyze-only
godot --display-driver headless --audio-driver WASAPI --max-fps 60 --path app --script /absolute/repo/tools/audio/contact_mix_probe.gd -- --out=/absolute/output/mix.json
```

The wrapper resolves a nonempty, unique live catalog instead of requiring a historical fleet count. Repeated `--aircraft` selections qualify only the requested captures. The report separates `all_requested_*` success from the `catalog_coverage_complete` and `all_*` flags, which need every catalog aircraft.

Run native captures sequentially on a quiet host. The fleet wrapper accepts repeated `--aircraft=<catalog ID>` arguments for targeted reruns. Phase boundaries use accepted simulation ticks; PCM and event timestamps use elapsed wall time. Session epochs preserve the tick history across explicitly marked fixture resets. Compare sample duration, capture discards, accepted simulation ticks and observed contact events. `--wall-timeout=360 --timeout=420` bounds stalled sessions and the containing Godot process.

For a continuous fixed-wing lifecycle, use `--continuous-straight`. It reuses the research FT-card-v5 pilot laws for runway takeoff, climb, a straight approach, touchdown on terrain ahead, and rollout. It does not return to the departure runway. `--continuous-helicopter` uses the existing HELI-20 X-Cell spool/hover/land/coast/disarm law. Neither mode resets the session after capture begins. A completed phase schedule alone is insufficient: contact, route health, source identity, native PCM timing and signal gates remain separate.

```sh
python tools/audio/check_fleet_sequence.py --aircraft=turbo-lumber-evolution --continuous-straight --post-landing-soak=130 --out-dir tmp/audio-aud15/turbo-continuous
python tools/audio/check_fleet_sequence.py --aircraft=xcell-60-research --continuous-helicopter --out-dir tmp/audio-aud15/heli-continuous
```

The optional `--post-landing-soak` adds accepted simulation time after a settled rollout to test a longer session. The older `--continuous` option retains the experimental Stik circuit pilot; its current failed-route evidence does not qualify a full flight. Live capture stores whole PCM buffers and frame counters; concatenation, finite-sample checks and waveform measurements run after the capture interval. Reports retain the capture-clock lag series and glow worker status. Fixed-wing identity records both input and semantic data hashes; rotorcraft uses its existing exact-input, model-law, lifecycle-law, weather and pad contract.

`contact_mix_probe.gd` separately measures engine, ground and their sum at an 8 m listening distance. It stages off/idle/full-power rolling, 2 m/s taxiing, stationary contact, touchdown, airborne release and pause/resume for the six installed engine families. The helicopter uses skid impacts without wheel roll. For the closest-distance headroom check, append `--distance=3 --exhaust-angle=30 --full-rpm-ratio=1 --full-load=1`; the default full-power fixture uses 91% rated RPM and 88% load. Reports include the actual driver, capture durations/discards, pre-master peak and glow-generator underruns. These detached snapshots qualify presentation behavior only; source fidelity and successful live flights require separate evidence.


## Accepted hull-friction review

The opt-in `gameplay_probe.gd --hull-scrape-review` runs the actual Main/Session/
Director route using declared initial-condition resets followed by existing
physics. The primary fixture uses the default club field; its configured lake
is preserved, and the force owner's authoritative samples must qualify dry
contact. `--landscape=green_paradise` provides the existing no-lake control.
Only the Jensen Stik and Stik .61FX fixture IDs are currently declared. These
fixtures are not pilot-achieved landings, complete flights or acoustic calibration.

```sh
godot --display-driver headless --audio-driver WASAPI --path app --script /absolute/repo/tools/audio/gameplay_probe.gd -- --hull-scrape-review --aircraft=jensen-das-ugly-stik-60 --fps=60 --duration=12 --out=/absolute/new/hull/review
python tools/audio/check_captures.py /absolute/new/hull/review --out=/absolute/new/hull/checks.json
```

Use a fresh absolute output prefix and a released quiet host. Requested frame
caps of 30/60/144 are supported; they are not measured frame guarantees. This mode
captures the existing **CrashFX bus after its local limiter**, sent to Master;
it excludes Soundscape and does not measure the combined Master mix. Default,
wildlife and mechanical review capture targets/tapes remain unchanged.

The report retains selected source/asset/aircraft/field/lake hashes before and
after capture, explicit fixture epochs, accepted-step versus pause/fixture
boundary observations, loaded hull IDs and instantaneous tangent power, queue
and native tagged-player state, callback timing, phase/frame PCM intervals and
complete native capture counters. There is no force reconstruction or heat/work
integral. Geometric zero-load overlap, airborne/pause/reset silence, loaded
brush observations and exclusive actual terminal handoff are separate factual
gates. A phase name, an emission counter or completion of the schedule alone
proves neither physical contact nor audible PCM grains. The checker separately
requires measured nonzero CrashFX PCM and actual native tagged-player state in
the loaded brush interval; it does not identify a waveform grain or replace
human listening. It rejects premature crash/fault, unsupported observations,
source changes, missing phase data, queue loss, nonfinite PCM and unbalanced
captured/flushed/discarded frames. Historical camera 4 m and adapter 0.5 ms gates
remain for their original gameplay tape; this different bus/fixture reports
its timings without claiming a new hardware budget.

The existing generic scrape sample retains its original synthesis provenance;
no asset or calibration is added. Cue expiry uses 0.25 accepted simulation
seconds, not a wall-clock latency limit. The new mode does not qualify target
1080p rendering, combined headroom, all aircraft, real airframe compliance or
material acoustic efficiency. Run checker regressions with
`python tools/audio/test_capture_checks.py` before changing the contract.


The hull checker binds complete contiguous accepted/render index partitions to
phase descriptors, matching epochs/generations and monotone wall/frame clocks.
It refuses reassigned, reordered, duplicated or unowned samples. One observed
Session lifecycle boundary is explicit: `Session.reset()` calls the existing
commit owner, whose reset notification precedes Simulation's committed tick0;
after that call returns, the public wrapper advances `statistics_generation`.
The trace therefore permits only one leading phase5 old-generation
`accepted_step` at tick0, immediately followed by the new-generation post-return
`fixture_boundary` at tick0. Prior/new generations must match neighboring phase
descriptors, and further old rows fail. These records are neither renumbered nor
treated as arbitrary mixed generations. This is physical commit before separate
bookkeeping, not a trial or nested preparatory step; no runtime ordering changes
are made by the probe/checker.
