# Graphics and rendering tools

Tools to capture, compare and measure what the renderer draws. Each entry: purpose · when · command · result · gotchas. Shared runner, suite and flags: [shared](shared.md). [Back to the index](README.md).

The Linux CI capture workflow uses Xvfb with Mesa llvmpipe (software OpenGL, `gl_compatibility`). It checks image contracts, not target-GPU performance. Use the [debug bridge](../../tools/debug/README.md#quick-start) for native 1080p review and report actual viewport dimensions; follow the [resolution policy](../../AGENTS.md#display-resolution-priorities). Headless runs render nothing.

## Visual capture suite

- **Purpose:** render the reference views, field cases, UI screens and registered area checks; check images, readability and a trace. The script owns suite membership; additional tools appear below.
- **When:** CI's complete visual gate, or local verification of a broad visual change or release candidate. During development use the affected [area checker](#area-capture-checkers) or [single capture](#single-capture), and inspect affected 1080p rendering when readability or presentation changes.
- **Command:** `app/capture.sh`
- **Result:** `app/captures/run-manifest.json` exists only when every capture, image check and trace passed. Any failure exits nonzero and prints the failing step; per-area output is under `app/captures/<area>/`.
- **Gotchas:**
  - For one case use an [area checker](#area-capture-checkers) or a [single capture](#single-capture). Experimental checker groups are described below.
  - It holds a lock on `app/captures/`; a second run exits with "another capture run owns …".
  - It sets `OPENRC_SCENERY=off` and `LP_NUM_THREADS=1` so captures repeat byte for byte.
  - Shaders must not read `TIME`; animation uses the `sim_clock` global uniform (`app/test.sh` enforces this).

Interactive UI captures use private preferences with startup sky randomization disabled. Pause and Hint use `--fixed-fps 20` for the live flight before capture. Check the sidecar's `simulation_tick` against 240 for those views and 360 for the quality group's frozen flight. These settings do not change the player's profile or the simulation step.

Each run records phase durations and results in `timings.tsv`. Open `check-times.tsv` for individual flight and UI frames, lighting suites and expensive area checks. Both report elapsed seconds, including failed commands. A full CI run lists failed checks and the ten slowest successful checks in the job summary. Open `capture-diagnostics/index.html` after extraction to compare UI languages, aircraft on/off frames and FPV nose controls. The gallery links to existing images and sidecars and flags missing partners. See [bundle limits](../../tools/ci/README.md#compact-capture-diagnostics).

For a partial local investigation, use `bash app/capture.sh --group GROUP --out /absolute/new/output`; groups are `core`, `ui`, `quality`, `terrain-atmosphere`, `ground`, `vegetation` and `scenario`. Output must be fresh and outside `app/`; grouped runs isolate settings and preserve the checkout capture lock. CI's required visual gate still runs the full suite. Its `captures-app` artifact retains raw evidence; after a successful capture, verified identical L9c unfiltered-project trees may be stored once with a reconstruction helper. Distinct mutations, import logs, renders and summaries remain; [CI artifact reconstruction](../../tools/ci/README.md#capture-artifact-reconstruction) owns that contract. Follow the shared [verification scope](shared.md#verification-scope) for when to repeat local checks.

For an experimental coordinated run, add `--run-id UNIQUE_RUN_ID` to every group invocation. Use one fresh ID for all seven groups (1–128 ASCII letters, digits, dots, underscores or hyphens, starting with a letter or digit). Each successful group writes `capture-group-receipt.json`; a failed or interrupted group cannot finish its receipt. Use independent checkouts with identical source and inputs for concurrent jobs, and only one rendered process per host. Output inside a checkout must be Git-ignored. Keep source and imported configuration unchanged throughout the run; a changed commit or input requires a new run.

After all seven groups finish, supply the expected commit and run ID independently to the reducer, using the producing engine and visual interpreter:

```sh
python3 tools/ci/capture_groups.py reduce --repo "$PWD" \
  --run-id UNIQUE_RUN_ID --expect-commit FULL_COMMIT_SHA \
  --godot /absolute/pinned/godot --visual-python /absolute/visual-venv/bin/python \
  --out /absolute/new/experimental-result.json \
  --parts /absolute/core /absolute/ui /absolute/quality /absolute/terrain-atmosphere \
          /absolute/ground /absolute/vegetation /absolute/scenario
```

The reducer checks all seven distinct groups, ordered checker milestones, expected image IDs, output hashes and matching source/engine/configuration. It refuses stale or changed outputs and existing result files. Its result is explicitly `groups-recorded` with `production_qualified: false`; it never writes the legacy `run-manifest.json` or substitutes for CI acceptance. Receipt mode rejects unsupported rendering environment overrides.

**Hosted shadow comparison (PT1-CI-03).** Only a manual workflow dispatch with the `visual_shadow` boolean enabled runs ground, quality and scenario on one runner and vegetation, core, UI and terrain/atmosphere on a second runner (`visual-groups`) and compares them with the required full job (`visual-shadow`). The split lanes use cold L9c imports as controls for the [private import copies](../../tools/ground/README.md#l9c-surfaces) in the full job. Each side publishes `capture_groups.py inventory`: a SHA-256 for every output, plus a hash of text outputs with the output root path normalized. `compare` requires seven passed receipts and the full inventory for the same run, attempt and clean commit, with the same source inputs, engine, visual interpreter and configuration as the full run. It checks that each inventory matches its receipt and that each output belongs to exactly one group. It then classifies outputs as identical, normalized or different. The declared volatility model in `capture_groups.py` skips import caches/profiles (`.godot`, `.capture-profile`), the regenerable L9c mutation copies and dated `scenario/history`. It strips checked-runner random directory suffixes and drops run-clock/ID/log-digest JSON keys (`created_utc`, `capture_id`, `elapsed_seconds`, `log_sha256`, …) before the normalized hash. For the v14 physics trace it normalizes the creation timestamp. In the sun-alignment report it normalizes valid frame and build durations and keeps the sample count. The cloud probe summary resolves temporary run suffixes only for existing reports with their engine logs. Each report lists that model. Extend it only after examining a reported difference. Image or data differences, missing or extra outputs and overlaps make the run `NOT equivalent`; differing logs/HTML are listed as diagnostics only. The `visual-shadow-comparison-<attempt>` artifact records counts, runner CPU models and capture-phase seconds. The summary reports the longer of the two lane totals, excluding runner setup and transfers. Check `seeded_vs_cold` separately from output equivalence. It requires all three private copies and three cold controls, with no fallback or missing mode logs. To repeat the comparison, rerun all jobs. A partial rerun cannot reuse earlier attempts. These jobs are non-blocking evidence, `production_qualified: false`; the full visual job remains the gate. The opt-in defaults to false: prior hosted comparisons disagreed, so extra runner work is deliberate while qualification remains open. History-dependent behavior and excluded mutation-project trees require separate qualification before promotion.

The `quality` group also renders four lighting pixel suites (skin patterns, segment filtering, physical bulbs and spill receivers) at 1920×1080 through the checked runner, requiring their `N checks, 0 failed` completion lines. The skin and segment suites write required structured metric records under `lighting-pixels/*-metrics.json`; the shell and group inventory reject missing, incomplete, malformed or non-finite values. Their 14 segment and 15 skin measurements include full-precision decimal values and matching little-endian float64 hex; the validator rejects disagreement between them. They are compared as data with zero absolute/relative drift tolerance until matched evidence justifies a wider boundary; run-clock/path/log normalization does not apply inside these records. This compares the named error maxima, color weights and distances, not every unsaved pixel: the near-color assertions still report threshold outcomes. Incidental log wording and timing remain informational. Their headless unit invocations are declared skips, reported as JUnit `<skipped>`. Xvfb/llvmpipe passes do not qualify native GPU/driver output.

Complete assertion inventory and performance qualification remain pending, as does rendered group equivalence until hosted comparisons pass. Fixtures establish scheduling and rejection behavior. Receipts bind the Python executable and requirements source, but do not independently inventory installed Python packages or qualify the GPU/driver. Fresh scenario groups have no prior-run comparison history; the default full suite retains that history behavior. Historical 720p fixtures do not establish 1080p product qualification.

## Single capture

- **Purpose:** render one view to PNG with a fixed simulation time.
- **When:** to see a change, or to make a before/after pair.
- **Command:** reproduce the suite's 720p reference fixture (not 1080p acceptance):
  ```sh
  OPENRC_SCENERY=off OPENRC_SCENERY_BIRDS=off OPENRC_ENGINE_SHADOWS=off LP_NUM_THREADS=1 \
  xvfb-run -a -s "-screen 0 1280x720x24" "$(app/get-godot.sh)" --path app --rendering-driver opengl3 --audio-driver Dummy \
    -- --capture --t=1.5 --out="$PWD/tmp/view.png" [view flags]
  ```
  The environment prefix matches `app/capture.sh` so repeats are byte-identical. View flags:
  - ground, grass, field surfaces: `--look_az=0 --look_el=-15 --hide_airplane` (or `--look_el=0` for the horizon);
  - airplane: `--inspect`; the deflected surfaces add `--roll=1 --pitch=1 --yaw=1`;
  - stock Ugly Stik nose camera: `--aircraft=jensen-das-ugly-stik-60 --view=fpv`;
  - sun and lighting: `--look_az=225 --look_el=25`; top view: `--look_az=0 --look_el=-90 --look_alt=30`;
  - `--scripted` flies the fixed circle; `--autozoom=0` keeps the follow camera at its default distance (mostly sky).
  The ordinary reference views use `shot` lines in [`app/capture.sh`](../../app/capture.sh). Its separate CAM-FPV-02a comparison invokes [`check_fpv_nose_pixels.gd`](../../app/tests/check_fpv_nose_pixels.gd) at 1920×1080; the one-off 720p command above does not run that comparison.
- **Result:** the PNG plus a sibling `.json` manifest (renderer, adapter, identities) and a log line `saved … (error 0) draw_calls=…`.
- **Gotchas:**
  - Use an absolute `--out`. Unknown flags are ignored silently.
  - A fresh checkout or app copy must be imported first (see the [index rules](README.md#rules-for-every-tool)).
  - For a before/after pair, copy `app/` to `tmp/cand/app/` and symlink the repository's `assets/` to `tmp/cand/assets` (the app reads `res://../assets/`); otherwise the copy exits 30 with "authoring source is missing". Run the engine and visual venv from the repository root.

## Lighting reference set

- **Purpose:** show one lighting change at every hour, with numbers beside the images. Three tools: the full scene, a small scene that checks only how night light is stored, and a GPU cost table.
- **When:** before and after a change to a light, a sky, exposure, an unshaded shader or a tone curve.
- **Command:**
  ```sh
  "$(app/get-godot.sh)" --path app --rendering-method gl_compatibility --script res://tests/capture_lighting.gd -- \
    --out="$PWD/tmp/lighting-after" --times=day,night --subjects=field,crash,mt8-bisonte
  "$(app/get-godot.sh)" --path app --rendering-method forward_plus --script res://tests/capture_stored_light.gd -- \
    --out="$PWD/tmp/stored-light"
  "$(app/get-godot.sh)" --path app --rendering-method forward_plus --resolution 1920x1080 \
    --script res://tests/benchmark_lighting.gd -- --out="$PWD/tmp/lighting-cost.json"
  ```
- **Surface check:** [check_cloud_shade.gd](../../app/tests/check_cloud_shade.gd) draws every lit shader and a set of standard materials with the engine's surface model, then with ours for [cloud shade](../LIGHTING.md#cloud-shade-on-every-surface). Run it after an engine update or a new lit shader, on each renderer. It needs a window, and software rendering is enough for Compatibility. `--part=0/3` draws a third, so that three runs share the work.
  ```sh
  "$(app/get-godot.sh)" --path app --rendering-method gl_compatibility \
    --script res://tests/check_cloud_shade.gd -- --part=0/3
  ```
- **Sum of sun and sky:** [test_sun_blend.gd](../../app/tests/test_sun_blend.gd) compares a sunlit scene on Compatibility with [the engine's own correct sum](../LIGHTING.md#sun-and-sky-on-compatibility). Without a window it checks only the values and says so.
- **First start:** [benchmark_first_start.gd](../../app/tests/benchmark_first_start.gd) times the brand intro, the world and its first frames. Use an empty home directory and an empty driver cache for a cold start. After adding many lit shaders, record the [known list](../../app/data/gpu/cloud_shade_shaders.json) again:
  ```sh
  "$(app/get-godot.sh)" --path app --rendering-method forward_plus \
    --script res://tests/benchmark_first_start.gd -- --prime=0 --record="$PWD/app/data/gpu/cloud_shade_shaders.json"
  ```
- **Sparkle:** [benchmark_highlights.gd](../../app/tests/benchmark_highlights.gd) rolls an aircraft slowly at 50 and 100 m, or pans past the fence and the parked cars. It draws each step again through a lens eight times longer, as the truth. [highlights.py](../../tools/graphics/highlights.py) prints how much the normal picture flickers beyond it. Use it before you add a filter for highlights. [First results](../research/dynamic-lighting/phase-d-2026-12-25.md#calmer-highlights)
- **Levels only:** [light_by_hour.gd](../../research/dynamic-lighting/light_by_hour.gd) prints ground light, exposure, grey card and sky for 17 sun heights and all nine sky cards. It runs headless in a few seconds. Use it before you draw anything.
- **Result:** PNG images and `report.json`. For each view it gives the share of near-white and near-black pixels, the mean level and the exposure. `cards` holds grey-card readings in scene units, before the tone curve. The stored-light check exits nonzero if a light source misses the factor.
- **Gotchas:**
  - `--subjects=lamps` draws every kind of installed lamp close up (about three minutes on software). Add `--views=edge,gate` to draw only some of them.
  - `--subjects=review` draws a person, parked aircraft, the wing from four sides, the lake, and the club from 400 m away. `--site=green_paradise` moves the field views to another flying site.
  - `--subjects=air` looks into the distance: ridges, toward and away from the sun, and from 60 m up. `--subjects=smoke` flies a line of show smoke in front of the sun and opposite it.
  - `--subjects=surfaces` shows wheels on the ground, a wing and leaves against the sun, and shining paint. `--aircraft=<id>` flies another model.
  - A time can also be a clock with a sky card, such as `21:55/broken` (15 June 2026), or on another day, such as `09-26@19:20/classic`. Use a named time for `--subjects=field`.
  - The output directory must not exist. [capture_lighting.gd](../../app/tests/capture_lighting.gd) and [capture_stored_light.gd](../../app/tests/capture_stored_light.gd) list every time and option.
  - `OPENRC_NATURAL_LIGHT=off` draws the light before [natural light](../LIGHTING.md#natural-light), for a comparison. `--tone=aces`, `agx` or `agx:1.45` holds one tone curve at every hour.
  - For a comparison, `--shade=0` leaves cloud shade off trees, buildings and vehicles, `--air=0` makes haze grey and removes the mist, `--dusk=0` leaves out the last sunlight by height, `--eyes=0` turns night vision off, and `--through=0` keeps the sun out of film and leaves. `--shadows=native`, `projected`, `shadowcore` or `off` replaces the Automatic shadows.
  - On Mobile the viewport returns a linear image. These tools convert it. A script that saves `get_image()` directly gets a picture that is far too dark.
  - `--sun=2` is the control: it doubles the direct light and the card readings must show it.
  - Each full-scene process needs about 2 GB. On a small machine run two at most; four were killed for lack of memory.
  - [benchmark_lighting.gd](../../app/tests/benchmark_lighting.gd) needs a real GPU and the machine to itself. Discard a row when `steady` is false: the GPU clock moved during it. [First results](../research/dynamic-lighting/phase-0-2026-12-22.md#cost-baseline-lgt-06)
  - Forward+ and Mobile need Vulkan or Metal. Mesa's software Vulkan driver is enough for the small scene (about one minute), not for the full one.

## Compare captures

- **Purpose:** decide whether two capture sets differ.
- **Command:** `"$(app/tests/visual-env.sh)" app/tests/compare_captures.py compare <reference-dir> <test-dir> [--max-bad 50] [--flip 0.1]`. Airplane readability: `… compare_captures.py readability <captures-dir> --require "capture-land-30m.png:-0.40:0.15:30:25"`.
- **Result:** same renderer: SHA-256 must match exactly. Different renderer: fails when more than `--max-bad` pixels exceed the FLIP threshold.
- **Gotchas:** retain the same engine, renderer, driver and capture configuration for byte comparisons. Each PNG needs its manifest `.json`. A matching image does not establish legibility; inspect the actual captures.

## Area capture checkers

- **Purpose:** focused, repeatable A/B and contract checks per rendering area.
- **When:** after changing that area. Check `app/capture.sh` for inclusion; standalone tools are not implied by a passing full capture suite.
- **Command:** `"$(app/tests/visual-env.sh)" tools/<area>/check_<x>.py --app app --godot "$(app/get-godot.sh)" --out tmp/<new-dir>`. The visual venv (`app/tests/visual-env.sh`) installs pinned CPython 3.12 packages on first use.
- **Result:** exit 0 and a `summary.json` in `--out`; exit 1 names the failing image or check.
- **Gotchas:** most need Xvfb (they start it) and a new `--out`. The area READMEs own options and limits; many show PowerShell commands with the Windows engine, so substitute `"$(app/get-godot.sh)"`.

| Area | Entry point | Contract |
| --- | --- | --- |
| Grass placement, seams | `tools/grass/check_grass.py`, `check_grass_seam.py` | [tools/grass](../../tools/grass/README.md) |
| Ground surfaces, stripes, windsock | `tools/ground/check_surfaces.py`, `check_stripes.py`, `check_windsock.py` | [tools/ground](../../tools/ground/README.md) |
| Horizon | `tools/terrain/check_horizon.py` | [tools/terrain](../../tools/terrain/README.md) |
| Sky, clouds | `tools/atmosphere/check_phase6.py`, `check_cloud_probe.py` | [tools/atmosphere](../../tools/atmosphere/README.md) |
| Trees, tree wind | `tools/trees/check_review.py`, `check_wind.py` | [tools/trees](../../tools/trees/README.md) |
| Treeline readability | `app/tests/treeline_readability.py capture` | — |
| Visual-quality cases | `app/tests/visual_quality_cases.py` | [VQ guide](../VISUAL-QUALITY-PLAN.md) |
| Landscape lighting and glare | `tools/landscape/verify_*.py` (not in `capture.sh`) | [tools/landscape](../../tools/landscape/README.md) |
| Projected shadows | `tools/shadows/vq04a_verify.py` (not in `capture.sh`) | [tools/shadows](../../tools/shadows/README.md) |
| Sky, stars, time progression | `tools/world/parity.sh` (not in `capture.sh`) | [tools/world](../../tools/world/README.md) |
| Scenery placement and capture | `tools/scenery/scenario.sh` | [tools/scenery](../../tools/scenery/README.md) |
| Birds (position vs CPU reference, byte repeats) | `tools/scenery/check_birds.py` (not in `capture.sh`) | [tools/scenery](../../tools/scenery/README.md) |
| Engine smoke | standalone project `tools/smoke/` | [tools/smoke](../../tools/smoke/README.md) |
| Audio generation and packs | — | [tools/audio](../../tools/audio/README.md) |
| Gallery and README media | `tools/readme/` | [media workflow](../media/README.md) |
| Propeller blur | `res://tests/capture_propeller_blur.gd` | [VQ-05 contract](../research/visual-quality-implementation/VQ-05/README.md) |
| Trailer, night lighting, transmitter overlays | `tools/trailer/`, `tools/night-lighting/build.py --check`, `tools/ui/build_*_overlay.py` | [trailer plan](../../tools/trailer/history/cinematic-trailer.md); others have no guide |

Layout data generators (`tools/{grass,trees,scenery,terrain,world}/…py --check`) run inside `app/test.sh`; regenerate through them, never by hand.

## Stock finish comparison

Use [fleet previews](../../tools/skins/README.md#inspection-and-previews) for assembled vehicles and per-tier artwork. Use the samples below to isolate light and material response.

The standalone [finish checker](../../app/tests/check_skin_finishes.gd) draws
1920×1080 material samples at two sun angles. Each run needs a fresh absolute
output directory and one of `high`, `medium` or `low`. For a Linux OpenGL check
with the pinned engine and an imported project, run the following from the root.

```sh
scratch="$(mktemp -d)"
for tier in high medium low; do
  LP_NUM_THREADS=1 xvfb-run -a -s "-screen 0 1920x1080x24" \
    python3 tools/godot/run_checked.py --timeout 65 --require-text "Skin finishes: $tier" -- \
    "$(app/get-godot.sh)" --path app --resolution 1920x1080 --rendering-driver opengl3 \
    --audio-driver Dummy --script res://tests/check_skin_finishes.gd -- "$tier" "$scratch/$tier" || exit 1
done
```

Compare the two PNGs and `measurements.json` in each directory. The upper
glass samples use stock Élan and Vitral tints. The controls below them keep
the same opacity and linear luminance. The checker compares gray-card contrast,
highlight position and tint. It also compares the change at matching pixels on
MT8 lacquer and Stik rubber. Values describe display pixels. Use the production
models for overlap, shadow and motion checks, and real hardware for timing.

## Landscape checks

- **Command:** headless: `python3 tools/godot/run_checked.py --timeout 300 -- "$(app/get-godot.sh)" --headless --path app --script res://tests/test_landscapes.gd`. Rendered: omit `--headless`, run under `xvfb-run -a`, and add `-- --capture-landscapes=<absolute-dir>`; inspect both Home and flight images.
- **Result:** test output `N checks, 0 failed`. [Authoring and limits](../LANDSCAPES.md).

## Frame diagnosis

- **Purpose:** CPU/GPU frame timings, memory context, worst frames and budget bursts.
- **When:** performance questions on a machine with a real display and GPU.
- **Command:** add `--frametimes=<new.json> --frame-diagnostics` after the engine's `--`, then `python3 research/performance/frame_diagnose.py --report <json> --log <engine.log> --out <new-diagnosis.json>`.
- **Result:** `openrc-frame-diagnosis` JSON. Headless runs report "no viewport rendering timings".
- **Gotchas:** llvmpipe timings do not qualify any GPU. [Options and limits](../../research/performance/README.md#cpu-gpu-and-memory-diagnosis). Process RAM and disk: [tools/godot](../../tools/godot/README.md#process-ram-io-and-storage-pt1h-r4).

For OFF/Classic/Festival aircraft-lighting comparisons, the existing [flight harness's real-time mode](../../tools/trailer/README.md#real-time-lighting-measurements) supplies bounded controls and profile identities to this collector. Its Movie Maker mode remains a separate visual-evidence route.

## High profile (Forward+)

- **Command:** `python3 tools/graphics/launch.py --profile high [--dry-run]`
- **Result:** starts the selected graphics mode. The separate verification probes write receipts; the launcher itself is not a performance test. [Modes, startup and probes](../../tools/graphics/README.md).
- **Gotchas:** use a compatible native renderer and the actual target resolution. Available settings do not establish hardware qualification.

The current [Windows NVIDIA application](../../tools/graphics/native/README.md#play-with-dlss-dlaa-and-reflex) has a separate build/package workflow for DLSS, DLAA and Reflex; follow that guide rather than the historical candidate preparation commands.

## Native performance experiments

[Session performance tools](../../research/performance/README.md) own CPU/GPU measurement. [Backend tools and older experiments](../TOOLS.md#native-performance-experiments) distinguish current native installation from isolated research candidates.
