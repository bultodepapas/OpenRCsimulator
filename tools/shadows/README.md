# Projected-shadow validation (VQ-04a / VQ-04a-F1)

DT-11a fallback mask generation hoists repeated pixel clamping while preserving
the two-pass box filter's exact sum order. Run `res://tests/test_shadow_blur.gd`
with the pinned engine, headless or native, for complete float32 parity, edge
weights and independent image/texture/material checks. [Mask/carrier construction
evidence](../../docs/research/visual-quality-implementation/VQ-01c/loading/shadow-blur/README.md)
records native timings; no regeneration or cache invalidation is needed.

DT-11a collection uses native packed-vector transforms and directly appends faces
when no height cutoff is configured. The original bounds scan and static-caster
height test remain. `res://tests/test_shadow_collection.gd` checks exact face order,
thresholds and source isolation; run it with the pinned engine, with or without
`--headless`. [Construction measurements and rejected bounds shortcut](../../docs/research/visual-quality-implementation/VQ-01c/loading/shadow-geometry/README.md)
are separate from visual acceptance below.

DT-11a cutoff collection also appends contiguous accepted triangle runs in native
code. `test_field_population_collection.gd` checks run boundaries, selection and
source isolation. `compare_field_collection.gd` accepts `--reference=<frozen field
collector>`, `--reference-projected=<frozen projected collector>` and `--out=<JSON>`;
candidate scripts default to the working runtime. Population rows include static
base work, so report the two kinds separately. [Measurements and reproduction](../../docs/research/visual-quality-implementation/VQ-01c/loading/shadow-geometry/triangle-runs-2026-10-21/README.md)
record the exact-output and visual checks.

Use the pinned official Godot 4.8-beta2 Compatibility engine for new native runs.
Dated validation and timing evidence retain their recorded engine scope.

Install the pinned offline analysis dependency with `python -m pip install -r
tools/shadows/requirements.txt`. Use the pinned Godot console executable and a
display; headless rendering cannot validate masks or GPU cost.

```powershell
python tools/shadows/vq04a_verify.py --godot .tools/Godot_v4.8-beta2_win64_console.exe --baseline PATH_TO_BEFORE_APP --candidate app --out NEW_OUTPUT_DIRECTORY
```

The baseline must precede VQ-04a, with the same unrelated source/assets as the
candidate. The tool copies both inputs into a new output directory, imports
resources, records source hashes, probes GPU projection against an independent
CPU ray-plane oracle, and captures four aircraft at five attitudes/heights plus
three scenery views. It also exercises the actual flight route and shadow-off
parity, profiles six alternating runs each for moving aircraft and static scenery,
and compares every sample and stable metadata byte in three-second traces for
all four aircraft. Trace creation timestamps are excluded. Exact input-file hash
differences are excluded only after confirming that the input differs solely in
CRLF/LF encoding; semantic input hashes must still match.

Aircraft mask repeats must be exact. Whole-scene repeats allow at most eight
pixels differing by one 8-bit channel step; every nonzero difference is reported.
This allowance concerns opaque model edge quantization, not shadow correctness.
No masks or excluded regions are applied to images. Compare full images manually
as well; automated image equality cannot establish visual quality.

Profiling uses `RenderingServer` CPU/GPU viewport timestamps, includes the moving
aircraft's offscreen pass, and retains every raw sample. Static field maps finish
before the measurement window. Windows runs wait for other Godot GPU processes;
they never stop another developer's process. A display that stops rendering when
occluded may cause a timeout; keep the capture window available. Results apply
only to the recorded hardware, resolution and scene, not minimum hardware.

`--resume` reuses frozen, hash-checked captures and completed profiling campaigns
after an interrupted run. An overlapping profile attempt is retained as discarded
evidence and retried; it never enters the accepted timing summary.

`--field-shadows=off` restores the old field contact/shadow path for technical
comparisons. The existing aircraft `--shadow=off` remains independent. Scenery
is on by default; use `--scenery=off` or `OPENRC_SCENERY=off` for an explicit
scenery-free comparison. See the [scenery tools](../scenery/README.md).

Evidence and limits: [VQ-04a](../../docs/research/visual-quality-implementation/VQ-04a/README.md).

## Cloud shade on the Stik wing

For [S09](../../docs/plans/shadows.md#s11d--restore-direct-lighting-and-realistic-edges), use the pinned editor, a rendered Forward+ display and the verified native Stik with Club scenery installed. On a standalone Linux host with a fresh absolute output root in `OUT`, run three launches from the same imported checkout. Keep the RC track off to retain native physics. Leave sky experiments and custom paint unset.

```bash
set -eu
export OPENRC_GRAPHICS_PROFILE=high OPENRC_SCENE_DETAIL=high OPENRC_RC_TRACK=off
for arm in stock film repeat; do
    export OPENRC_STIK_CLOUD_FILM=0
    if [ "$arm" = film ]; then export OPENRC_STIK_CLOUD_FILM=1; fi
    python3 tools/godot/run_checked.py --timeout 900 --require-text 'captures, errors []' -- \
        "$(app/get-godot.sh)" --path app --audio-driver Dummy --rendering-method forward_plus \
        --rendering-driver vulkan --resolution 1920x1080 --script res://tests/capture_sunbreak_flight.gd \
        -- --out="${OUT:?}/$arm"
done
python3 tools/shadows/compare_sunbreak.py "$OUT/stock" "$OUT/film" "$OUT/repeat" > "$OUT/comparison.json"
```

The [capture](../../app/tests/capture_sunbreak_flight.gd) uses two independent practice starts. One flies a bank reversal, the other uses the existing landing pilot through ground roll. It verifies Automatic fallback, switches to Hard for all samples, then restores Automatic. Each native tick contributes accepted inputs, state and auxiliary state to a trace hash. Pilot images include 480 × 480 center crops. Full frames have a second draw at the same tick. The film launch disables only the wing's cloud strength for this draw. The stock launches repeat the unmodified view.

The [comparison](compare_sunbreak.py) requires the pinned Pillow above. It checks matching traces, sources, settings, camera, light, wheel positions and PNG hashes. Review the two stock images and their redraws for noise. Counts use any RGB channel changing by more than four 8-bit levels. The isolated counts cover the central half of each axis and keep pixels where all four stock samples agree with the unshaded film within one level per channel. Their bounds include the entire frame to locate unexpected changes. The analytic sample at one wing vertex is context only. Inspect the images before judging bank visibility. These sparse captures do not measure frame pacing or GPU cost.

### Pilot motion and viewport samples

The [motion capture](../../app/tests/capture_sunbreak_motion.gd) shares the two flight paths above. It advances the pilot rig every eight accepted ticks from the practice start, draws 24 lead-in frames, then takes 90 consecutive samples per clip. The airborne pass covers ticks 2,408–3,120 and the separate rollout covers 2,648–3,360. Each clip lasts three seconds at 30 Hz. The pilot camera stays in place. Full frames at 2,840 and 3,120 preserve scale. Other frames retain the center 480 × 480 pixels.

Use a fresh absolute directory in `OUT` on a standalone rendered Linux host. Follow [host turns](../../docs/tools/test-hosts.md#benchmark-turns) for the separate viewport runs. The third visual launch keeps the experimental material and removes cloud shade only from that material. The two stock launches show redraw noise.

```bash
set -eu
export OPENRC_GRAPHICS_PROFILE=high OPENRC_SCENE_DETAIL=high OPENRC_RC_TRACK=off
capture_stik_motion() {
    local name="$1" film="$2" expected='VQ-04b-S09-motion 180 captures, errors []'
    shift 2
    if [[ "${1:-}" == --ranges ]]; then expected='VQ-04b-S09-ranges 288 captures, errors []'; fi
    OPENRC_STIK_CLOUD_FILM="$film" python3 tools/godot/run_checked.py --timeout 900 \
        --require-text "$expected" -- \
        "$(app/get-godot.sh)" --path app --audio-driver Dummy --rendering-method forward_plus \
        --rendering-driver vulkan --resolution 1920x1080 --script res://tests/capture_sunbreak_motion.gd \
        -- --out="${OUT:?}/$name" "$@"
}
capture_stik_motion stock 0
capture_stik_motion film 1
capture_stik_motion lit 1 --unshaded
capture_stik_motion repeat 0
python3 tools/shadows/compare_sunbreak_motion.py "$OUT"/{stock,film,lit,repeat} \
    --review "$OUT/review.html" > "$OUT/motion.json"
```

Open `review.html` alongside the four directories. The [review](sunbreak_review.html) shuffles both bank directions for the two stock flights and the experimental flight. Each direction uses a randomly selected endpoint with at least 10° of bank. All three flights use the same endpoints and each trial shows 24 frames. Answer from the aircraft's perspective. The timer starts at the freeze. Save the responses and the four flight receipt hashes after the last trial. A viewer can skip the quiz to compare synchronized clips. Check reported skips and display scaling. Repeating the same route can teach the answer.

The [reducer](compare_sunbreak_motion.py) checks exact traces, settings, frame ticks, camera and light, then verifies each image hash and size. It compares all images at the same 480 × 480 crop. `stock_repeat`, `material` and `shade` count changes over four levels in any channel between stock launches, stock and unshaded film, and unshaded and shaded film respectively. The darker and brighter counts use only the middle 240 × 240 pixels where both stock flights agree with the unshaded film within one level in every channel. These counts include scenery. Do not attribute differences within stock variation to cloud shade.

For a separate diagnostic on the same device, repeat the two paths without image readbacks. The timing switch excludes the unshaded control.

```bash
capture_stik_motion gpu-stock 0 --profile
capture_stik_motion gpu-film 1 --profile
capture_stik_motion gpu-repeat 0 --profile
python3 tools/shadows/compare_sunbreak_motion.py "$OUT"/{stock,film,lit,repeat} \
    --profiles "$OUT"/{gpu-stock,gpu-film,gpu-repeat} > "$OUT/combined.json"
```

The viewport arrays report median and nearest-rank p95 GPU milliseconds and peak renderer-reported video bytes in launch order. The comparison measures the whole material change. GPU queries may lag the draw, so compare distributions across a clip. Shared GPU memory can include system RAM. These short, manually stepped clips do not measure live frame pacing or meet the [performance protocol](../../docs/plans/game-feature-plan.md#decision-after-each-change).

### Bank direction at 50, 100 and 200 m

Use the same exports and Bash function above with a fresh absolute `OUT`. Keep the pilot at the Club station. The range trials use the normal constant auto zoom and a fixed 50° vertical field of view. Each pair repeats the same native 12 m/s eastbound flight. Both roll directions start from trim at the same tick. Only the last frame targets the named distance. Use the default cloud caches. Fair-Weather Cumulus seed 1254 shades all routes. The reducer requires matching ready sky and ground caches, a matching film binding in both experimental launches and analytic transmission of 90% or less at a wing vertex.

```bash
capture_stik_motion stock 0 --ranges
capture_stik_motion film 1 --ranges
capture_stik_motion lit 1 --ranges --unshaded
capture_stik_motion repeat 0 --ranges
python3 tools/shadows/compare_sunbreak_motion.py "$OUT"/{stock,film,lit,repeat} \
    --review "$OUT/review.html" > "$OUT/ranges.json"
```

Each launch records 12 clips of 24 frames from ticks 2,456–2,640, after 12 lead-in draws. The final frame retains the full 1920 × 1080 view. The reducer checks the pilot eye against the accepted center of gravity, with final tolerances of 1 m in distance and 1° each in bearing (−45°) and elevation (+8°). It checks actual bank against the lower rendered wingtip and the 3,120-tick flight trace across zoom modes and materials. Projected tip separation includes foreshortening. Changing zoom also changes the background visible in the crop.

Open the review before inspecting filenames or measurements. The 36 shuffled trials cover both stock launches and the shaded film. Scores separate wrong, unsure and skipped-playback trials. Save the raw responses before closing the page. The final comparison pairs both zoom modes on the same stock flight. Only two poses contribute to each distance, zoom and material group. A repeat can teach the answer.

The `center` results repeat the threshold comparisons above in a 64 × 64 square centered on the aircraft. `above_controls` requires stable darkening and more changed pixels with shade than with either stock repetition or unshaded material substitution. This square includes background. A weak or absent signal leaves the shade comparison inconclusive. Review the full clip before interpreting any pilot response. Run the [range control tests](test_compare_sunbreak_motion.py) with `python3 -m unittest tools.shadows.test_compare_sunbreak_motion`.

## Offline vehicle caster cook

`cook_casters.gd` builds the stock Ugly Stik through `Airplane.build` with its
default propeller diameter, and builds the imported ION R5 quad through the
prepared `openrc-fpv5-x1` data and production visual adapter. It applies the
flight articulation/rotor tags, then uses `Projected.collect` with its normal
caster filtering. Each static or articulated carrier stays separate. The saved
compressed resources under `app/assets/shadows/` map the SHA-256 of each original
carrier's nonindexed `PackedVector3Array.to_byte_array()` to an indexed
`ArrayMesh` with its original `source_bounds`. The cook reloads the saved
file and verifies every bound. The game draws the prepared meshes directly.

The offline C++ tool uses position-only exact welding, separates connected
components and conservatively keeps components with fewer than 64 triangles or
an axis-aligned shortest dimension below 1% of their longest. It also estimates a
diameter and preserves shapes within 2% of that diameter from a line or plane,
including inclined rods and sheets. Other components target half their indices.
Meshoptimizer stops earlier if it reaches its relative error limit of 0.002 per
component. The tool compacts and indexes the result. Measure silhouette error
in mask texels with the rendered checker.

The sole external cook dependency is [meshoptimizer v0.25, commit
`6daea4695c48338363b08022d2fb15deaef6ac09`](https://github.com/zeux/meshoptimizer/tree/6daea4695c48338363b08022d2fb15deaef6ac09),
copyright 2016–2025 Arseny Kapoulkine, under its [MIT license](https://github.com/zeux/meshoptimizer/blob/6daea4695c48338363b08022d2fb15deaef6ac09/LICENSE.md).
Use a C++17 compiler on a little-endian host with IEEE float32 and 32-bit indices.
From the repository root on Linux, this stages fresh outputs outside the checkout:

```sh
OPENRC_SHADOW_WORK="$(mktemp -d /tmp/openrc-shadow-cook.XXXXXXXX)"
git clone --no-checkout https://github.com/zeux/meshoptimizer.git "$OPENRC_SHADOW_WORK/meshoptimizer"
git -C "$OPENRC_SHADOW_WORK/meshoptimizer" checkout --detach 6daea4695c48338363b08022d2fb15deaef6ac09
test "$(git -C "$OPENRC_SHADOW_WORK/meshoptimizer" rev-parse HEAD)" = 6daea4695c48338363b08022d2fb15deaef6ac09
c++ -std=c++17 -O2 -I "$OPENRC_SHADOW_WORK/meshoptimizer/src" \
  tools/shadows/simplify_casters.cpp \
  "$OPENRC_SHADOW_WORK/meshoptimizer/src/indexgenerator.cpp" \
  "$OPENRC_SHADOW_WORK/meshoptimizer/src/simplifier.cpp" \
  "$OPENRC_SHADOW_WORK/meshoptimizer/src/vcacheoptimizer.cpp" \
  "$OPENRC_SHADOW_WORK/meshoptimizer/src/vfetchoptimizer.cpp" \
  -o "$OPENRC_SHADOW_WORK/simplify_casters"
python3 tools/shadows/test_simplify_casters.py "$OPENRC_SHADOW_WORK/simplify_casters"
python3 tools/godot/run_checked.py --out-dir "$OPENRC_SHADOW_WORK/checks" \
  --timeout 300 --require-text 'SHADOW COOK: complete' -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/tools/shadows/cook_casters.gd" -- \
  --scratch="$OPENRC_SHADOW_WORK/scratch" --dest="$OPENRC_SHADOW_WORK/output" \
  --simplifier="$OPENRC_SHADOW_WORK/simplify_casters"
```

Inspect the checked verdict, counts and generated resources before copying the
two `.res` files to `app/assets/shadows/`. Both destination and scratch must be
new directories. Repeat the cook into another fresh destination and compare the
bytes on the same engine and host when reproducibility matters. Other platforms
need their native compiler/engine and the owner's scratch-storage rules. The
focused synthetic test checks small and thin components, including inclined
sheets and rods, and rejects malformed and nonfinite inputs.

## Aircraft mask LOD proxy

Ordinary stock Corsair and Extra 300 flights can reuse imported LOD indices for
their shadow masks. Admission checks the asset, manifest, stock livery, pinned
engine and Compatibility renderer. The Corsair uses `midnight` and the Extra uses
its default paint. Invalid or unsupported LOD records retain full mesh faces.

Use `--aircraft-shadow-proxy=full` after `--`, or
`OPENRC_AIRCRAFT_SHADOW_PROXY=full`, for the full-geometry comparison. CLI takes
precedence. The default `auto` and explicit `cooked` select the offline casters
for eligible stock Stik and ION R5 sessions. Both also use the qualified
imported LOD path for the Corsair and Extra. Unknown values select full.
This switch does not change saved settings. Frame reports record the actual
representation, triangle counts and manifest in
`render_settings.projected_aircraft_geometry`; the native reducer treats these
as measurement identity.

Run the focused `res://tests/test_aircraft_shadow_proxy.gd` through the checked
runner for decoder, bounds, source ownership and session-context checks. For
native binding, image and component-timing evidence, use a display and a fresh
absolute output directory. Run one rendered process at a time:

```powershell
$GodotWindows = (Resolve-Path '.tools/Godot_v4.8-beta2_win64_console.exe').Path
$TrialScript = (Resolve-Path 'tools/shadows/aircraft_proxy_trial.gd').Path
python tools/godot/run_checked.py --label aircraft-shadow-proxy --timeout 240 --warnings-as-errors -- $GodotWindows --path app --audio-driver Dummy --rendering-method gl_compatibility --resolution 1920x1080 --script $TrialScript -- --out=C:/ABSOLUTE/NEW_DIRECTORY --cache-controls --profile-frames=240
python tools/shadows/analyze_aircraft_proxy.py C:/ABSOLUTE/NEW_DIRECTORY --out C:/ABSOLUTE/NEW_DIRECTORY/summary.json
```

The trial exercises seven production `Shadow.bind_model` admission/fallback
cases and eleven poses through the actual 256² MSAA 4× mask and 1080p receiver.
It also checks four initially disabled routes (master Off, Native, saved cue Off
and explicit local Off). These use one precomputed full shape to isolate setup
allocations, then require exact eager/deferred mask and receiver PNG parity on
activation. Renderer texture-memory deltas are estimates; setup timings exclude
geometry collection and are not full-flight benchmarks.
Gear/flaps are set before collection, matching the existing bind-time geometry
contract. `--cache-controls` adds three fresh full masks at 0.24° local-axis
perturbations; these are sampled context, not a universal error bound.
`--profile-frames=0..1200` collects four alternating pairs after 60 warmup frames
per batch. Each frame changes roll enough to redraw. `--lod-distance=<positive>`
changes the isolated candidate criterion; production admission still uses its
pinned criterion. This is not the full-flight 10-second/60-second qualification.

The analyzer verifies PNG hashes, measures mask-alpha and maximum RGB-channel
differences, and reports interpolated p50/p95/p99 component samples. GPU polls
can lag or repeat. Retain the raw report and captures for review; a component
triangle saving or timing difference does not establish a whole-flight gain.
[Dated source, visual and timing evidence](../../docs/research/visual-quality-implementation/VQ-04a/aircraft-proxy-20261109/README.md)
records the extra binding cost and current hardware limits.

## Paired aircraft collection comparison

`compare_aircraft_collection.gd` compares prior proxy/projected sources against
the current collector, including exact mesh arrays, bounds, counts and fallback
metadata. Export both prior files as `.gd` outside `app/` and check their hashes
against the intended baseline commit. The tool binds the baseline proxy to the
supplied baseline projected collector in memory; passing current files as the
baseline establishes only a null control. Create the output parent first:

```powershell
python tools/godot/run_checked.py --timeout 180 --require-text '0 failed' -- `
  .tools/Godot_v4.8-beta2_win64_console.exe --path app --audio-driver Dummy `
  --rendering-method gl_compatibility --resolution 1920x1080 `
  --script "$PWD/tools/shadows/compare_aircraft_collection.gd" -- `
  --baseline-proxy=res://../tmp/shadow-base/aircraft_shadow_proxy.gd `
  --baseline-projected=res://../tmp/shadow-base/projected_shadow.gd `
  --out=C:/captures/shadow-collection-new.json
```

The JSON path must be new. Five gear/flap fixtures each run five alternating
ABBA/BAAB groups after untimed setup/shape checks. Every timed shape is compared
outside timing, and selected source hashes are checked before/after. Run without
competing measurements. This measures warm-process collector CPU cost; it does
not measure first interaction, FPS, GPU pass time or peak memory. Add `--headless`
for software-only screening; that cannot establish native rendering performance.
[Packed-index qualification and rejected experiments](../../docs/research/visual-quality-implementation/VQ-04a/collection-decoder-20261109/README.md).

## Initially disabled aircraft cues

`Shadow.create(parent, cue_override)` and the optional fifth argument to
`Shadow.bind_model` accept the same `sun` / `vertical` / `off` override as
`Shadow.update`. Defaults follow saved settings; the global technique can veto
all local cues. Main resolves the initial mode before building the world and
passes it to creation and binding, including direct `--shadow=off` launches.

An initially disabled cue skips its fallback texture and defers the projector,
256² viewport, receiver and shader materials. Binding still captures geometry
immediately: some visual meshes mutate in place, and collecting later would
change the existing bind-time silhouette. A weak source reference guards the
pending shape; expired sources release it on the next policy process frame.
Visibility and tree-entry events replay the latest request for static owners.

The first visible, nonzero enabled update installs the captured shape. An
already-created projector remains cached while hidden for quick toggles. Empty
models and unbound legacy carriers create their canonical fallback texture only
when displayed. Freed bound sources cannot produce a generic ghost shadow.

Frame metadata reports `representation=deferred`, zero instantiated mask
triangles, and `pending_representation` / `pending_triangles` for the retained
geometry. It restores the selected representation when activated. This does
not mean the retained mesh buffers consume no memory. Geometry collection,
Home's precomputed cache and field-shadow resources remain separate costs.

Run `res://tests/test_shadow_deferred.gd` through the checked runner for snapshot,
startup-order, override and source-lifetime checks. The existing cue, projector,
blur, ownership, settings and Home-geometry suites cover affected consumers.
[Dated native allocation and activation evidence](../../docs/research/visual-quality-implementation/VQ-04a/deferred-startup-20261109/README.md)
records exact image parity and the first-enable setup cost.

The [VQ-04a-F2 windsock follow-up](../../docs/research/visual-quality-implementation/VQ-04a/windsock/README.md) shares the visible sleeve deformation and basket yaw with one 512² field map. Run `test_windsock_shadow.gd` and `test_field_projected_shadows.gd` headless for lifecycle/cache/budget checks. Native `windsock_capture.gd -- --out=<new directory>` saves seven wind/light cases, isolated masks, shadow-hidden appearance controls and a wide low-sun view. `windsock_probe.gd -- --out=<JSON path>` checks coverage against independent ray-plane intersections and records alternating dynamic/cached component timings. These native tools require a display and absolute script paths when run with `--path app`; timings are fixture evidence, not full-flight performance qualification. `check_windsock_pack.gd` accepts one exported PCK path as its sole user argument from an empty project and constructs the imported caster and shaders.

## Shadow cost matrix

`shadow_cost.py` (VQ-04b SA-25) measures GPU time per shadow technique, renderer, view and width with the
production graphics producer, and attributes offscreen passes (aircraft and field masks, cloud tiles) by their own
GPU time. The aircraft view draws the production planar cue and spins the aircraft so masks and native maps do a
flight's work. Runs alternate technique order in each repeat; the summary reports the root GPU median and p95, the
delta against Off and the spread between repeats (a smaller delta is not resolved).

```powershell
python tools/shadows/shadow_cost.py --godot .tools/Godot_v4.8-beta2_win64_console.exe --out NEW_DIRECTORY --repeats 3
python -m unittest tools.shadows.test_shadow_cost -v
```

`--renderer mobile --driver metal` (or `forward_plus`, `gl_compatibility`) runs the engine directly with that rendering
method instead of the product launcher, for example macOS's product Standard (Mobile on Metal); the graphics
profile still selects High's settings, which apply only on Forward+.

Run it alone on the GPU. The root delta contains native shadow passes plus anything else a technique switches;
cold bakes before the warm-up are excluded. Results apply to the recorded hardware, renderer, resolution and
static fixture, not to moving flights or minimum hardware.

## Neutral Stik authoring

The [author](author_stik.gd) calls the stock generator and linkage solver without starting a flight or loading a comparison capture. Run from an imported checkout with the pinned Linux x86-64 engine and the admission rules in [the checked runner guide](../../docs/tools/shared.md#one-godot-script). For the independent motion check, first use the [stock comparison recipe](#stock-stik-comparison-export) to create `$work/stock` in the same shell.

```bash
python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" \
  --headless --path app --audio-driver Dummy \
  --script "$PWD/tools/shadows/author_stik.gd" -- "$work/asset"
cmp "$work/asset/stik.asset" native/assets/stik.asset
cmp "$work/asset/stik.json" native/assets/stik.json
python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" \
  --headless --path app --audio-driver Dummy \
  --script "$PWD/tools/shadows/check_stik_motion.gd" -- "$work/motion.bin"
python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" \
  --headless --path app --audio-driver Dummy \
  --script "$PWD/tools/shadows/check_stik_motion.gd" -- "$work/broken.bin" --broken
cmake -S native -B "$work/geometry" -DCMAKE_BUILD_TYPE=Release \
  -DSHADOW_AUTHOR_ROOT="$PWD" -DSHADOW_STIK_FIXTURE="$work/stock/stik.bin" \
  -DSHADOW_STIK_MOTION="$work/motion.bin" -DSHADOW_STIK_BROKEN_MOTION="$work/broken.bin"
cmake --build "$work/geometry" --target shadow_asset
ctest --test-dir "$work/geometry" -R '^asset_' --output-on-failure --no-tests=error
```

The author includes the normally hidden stubs. The independent check calls [PropBreak](../../app/render/crash/prop_break.gd) before collecting visible surfaces in four poses. Review any different source hash, roster, order, linkage binding, coverage or numerical result before replacing the installed asset and manifest or updating [the reader](../../native/presentation/include/stik_asset.hpp). Only the neutral installation belongs in Git. The [motion witnesses](check_stik_motion.gd) and stock captures are disposable reference data. See the [device and error limits](../../native/README.md#neutral-stik-asset).

### Stik wreck authoring and comparison

Use the same imported checkout and verified `$work/asset` from [neutral authoring](#neutral-stik-authoring). Use new output paths. The [layout author](author_stik_wreck.gd) checks the inventory sources and follows prepared members and splits. `ORCWRCK3` binds the asset, wreck controller, splitter, aircraft, visual datum, director and frame conversion by SHA-256. It stores the 20 model-frame inventory boxes, per-member bounds and each group’s scatter weight after the volume split. C++ computes [mass shares and launch state](../../native/README.md#launch-state) from these inputs. Regenerate the whole layout on a source change. The [observer](observe_stik_wreck.gd) starts the stock wreck independently and reads visible triangles from its bodies. Neither step runs the flight solver.

```bash
python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" \
  --headless --path app --audio-driver Dummy \
  --script "$PWD/tools/shadows/author_stik_wreck.gd" -- "$work/asset" "$work/stik.wreck"
cmp "$work/stik.wreck" native/assets/stik.wreck
python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" \
  --headless --path app --audio-driver Dummy \
  --script "$PWD/tools/shadows/observe_stik_wreck.gd" -- "$work/wreck.bin"
cmake -S native -B "$work/wreck-test" -DCMAKE_BUILD_TYPE=Release \
  -DSHADOW_AUTHOR_ROOT="$PWD" -DSHADOW_WRECK_REFERENCE="$work/wreck.bin"
cmake --build "$work/wreck-test" --target shadow_stik_wreck shadow_asset
ctest --test-dir "$work/wreck-test" -R '^(asset_admission|stik_wreck|stik_wreck_reference)$' \
  --output-on-failure --no-tests=error
```

Keep only the reviewed layout alongside the neutral asset. The disposable `ORCWRFX2` reference includes twelve independent placements and four flat-ground launches. It records the engine commit and SHA-256 of the model, controller, splitter and observer. Review any identity or geometry change before updating the [layout](../../native/presentation/include/stik_wreck.hpp) or [comparison](../../native/tests/shadows/stik_wreck.cpp) pins. See [scope and discrepancies](../../native/README.md#wreck-groups).

## Stock Stik comparison export

VQ-04b-S04/S11. Use the pinned engine in an imported checkout and follow [runner admission](../../docs/tools/shared.md#one-godot-script). From the repository root on Linux, create a fresh disposable input directory.

```bash
set -eu
work="$(mktemp -d)"
python3 tools/godot/run_checked.py --timeout 180 -- "$(app/get-godot.sh)" \
  --headless --path app --audio-driver Dummy \
  --script "$PWD/tools/shadows/export_stik_fixture.gd" -- "$work/stock"
```

Check for `STIK FIXTURE`, `stik.json` and `stik.bin`. Keep both files together outside Git. Continue with the [C++ and Vulkan comparison](../../native/README.md#ugly-stik-comparison) in the same shell. The exporter observes the unmodified stock builder in prescribed poses. It neither replaces the projected caster cook nor records pilot input.

### Landing endpoints

In the same checkout with a [qualified native kernel](../../research/native-kernel/README.md#normal-flight-backend-selection), run the [landing driver](../../app/tests/landing_test_driver.gd) through the exporter's card. Keep the comparison artifacts together outside Git.

```bash
python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" \
  --headless --path app --audio-driver Dummy \
  --script "$PWD/tools/shadows/export_stik_fixture.gd" -- "$work/landing" --landing
```

Require four accepted flights and the final digest. Each 46 s flight must finish with 11,040 native tick answers at 240 Hz, at least four native stage calls per tick and the original backend identity. The card records a SHA-256 of successive accepted binary64 input vectors and checks each wheel crossing against the driver's sequence and endpoint tire report. The manifest includes both ticks, signed clearances, ordinal, installed contact ID and compression for each crossing. The [native comparison](../../native/README.md#landing-endpoints) reads the binary alone. Keep the manifest for attribution, including weather, observed wind, field and source hashes. The binary digest covers the pose payload only.

## Native pair admission

VQ-04b-S11, packet 0.2. Build `shadow_pair_stats` with the [standalone CPU suite](../../native/README.md#build-and-run). This offline reader handles one timing channel from a fixed lab tape. The [sample generator](test_native_pairs.py) defines a small synthetic schedule, A/A variation, two [I11 examples](../../docs/research/native-shadows-2026-12-11/internal.md#i11--a-correct-historical-summary-can-give-the-wrong-answer-to-a-paired-question) and mutations. Run it through CTest as `shadow_pair_admission`.

```bash
python3 tools/shadows/native_pairs.py plan.json runs.json \
  --stats "$work/cpu/tests/shadows/shadow_pair_stats" --out "$work/pair-result"
```

- Freeze the `openrc.shadow.pairs.v1` plan before launch. It declares A and B, exactly which variant fields differ, a common context, one channel (`frame_ms`, `cpu_ms` or `gpu_ms`), measured frames and ordered pairs. Supply the digest of the exact plan bytes to each arm. Use the actual build, shader, workload and pose hashes. Use one-based frame numbers after the declared warmup count.
- Supply a JSON array of completed runs in launch order. Every arm requires a unique process session, actual context and variant, success without fallback, and every scheduled presentation with matching pose and camera. Each sample maps all expected passes to the same monotonically increasing frame completion token. An unavailable timing channel rejects that comparison. Use a new output directory. The reader preserves both original files and the first exclusion on failure.
- The C++ reducer reports per-arm median, nearest-rank p50, p95 and p99, maximum and each B−A change. The report retains order medians, extrema and control changes. A/A pairs use second minus first. Missing controls, conflicting order effects and control variation spanning the observed change leave the sign unresolved. A schedule requires at least three alternating comparisons. The shelter reports are diagnostic. The generic reader labels other accepted comparisons exploratory.

### Capture a shelter pair

[native_capture.py](native_capture.py) freezes two modes of the same Release [device build](../../native/README.md#device-test-coverage). Choose one path at `prepare`. The plan selects it again at `collect`.

| Option | Measured work | Validation |
| --- | --- | --- |
| Default | Three color attachments and diagnostic probe copies | Every submission |
| `--direct` | Final color only, no readback | Every submission |
| `--timing` | Same direct path | Checked and direct image audits only |
| [`--buffered`](#long-offscreen-windows) | Offscreen direct draws with deferred interval output | Same audits as `--timing` |

For all direct paths, preparation saves checked SHA-256 hashes of all 19 complete BGRA images per mode. Collection first reproduces them with the single-output shader in separate processes. The first mismatch stops the run before any timed arm. Keep both directories. These checks cover every distinct view on the tape. The timed processes do not read pixels.

Use `SHADOW_VK_TESTS=ON` for default and `--direct`. For `--timing` and `--buffered` use a separate Vulkan build with `SHADOW_VK_TESTS=OFF` and keep the Khronos validation layer installed for the audits. Metal uses the same binary for all paths. The collector requests the debug layer only for validated launches. Remove external layer overrides and profilers for timing.

The [sampler](../../native/render/device/samples.hpp) measures wall time from view preparation through GPU completion. Hashing, logging and pixel inspection follow the timer. Windowed Vulkan includes FIFO acquisition and queued presentation. Direct runs record both host calls in nanoseconds inside `frame_ms`. They can block on earlier work. Do not subtract these durations to infer GPU cost. For direct Vulkan add `--vk-offscreen` to render to a private 1920×1080 image without a window, swapchain or display server. Metal always runs this fixture offscreen.

From the repository root, on an idle Linux discrete GPU with a suitable display, use the following short check. On Xvfb wrap the whole sequence in one virtual display session and declare it in `--monitors`. Set the three operator fields to the actual test conditions. For Apple Silicon use the Metal build, `render/device/metal` and `--device-class apple`. Software Vulkan requires `--device-class cpu`.

```bash
build="$work/vk"
ctest --test-dir "$build" -R '^shelter_writer$' --no-tests=error
root=$(mktemp -d)
capture=(python3 -B tools/shadows/native_capture.py
  "$build/render/device/vk/shadow_lab" "$build/shelter.bin"
  --power AC --clocks dynamic --monitors single-1080p)
"${capture[@]}" --out "$root/discovery" prepare --device-class discrete \
  --a hard --b pcf --warmup 1 --measure 2
cat "$root/discovery/plan.json"
```

For a short direct timing check instead, use a fresh directory and the same collection step below.

```bash
build="$work/timing"
cmake -S native -B "$build" -DCMAKE_BUILD_TYPE=Release -DSHADOW_DEVICE=vk -DSHADOW_VK_TESTS=OFF
cmake --build "$build" --config Release
ctest --test-dir "$build" -R '^shelter_writer$' --no-tests=error
root=$(mktemp -d)
capture=(python3 -B tools/shadows/native_capture.py
  "$build/render/device/vk/shadow_lab" "$build/shelter.bin"
  --power AC --clocks dynamic --monitors none-1920x1080-private)
"${capture[@]}" --out "$root/discovery" prepare --timing --vk-offscreen \
  --device-class discrete --a off --b hard --warmup 180 --measure 600 --pairs 5
```

Review the selected adapter, driver, output, color format and declaration before collection. Keep the prepared plan unchanged.

```bash
"${capture[@]}" --out "$root/results" collect --plan "$root/discovery/plan.json" \
  --stats "$build/tests/shadows/shadow_pair_stats"
cat "$root/results/report.json"
```

- **Schedule.** Choose two of `off`, `hard` and `pcf`. Except with `--buffered`, warmup and measurement each take 1–4,096 complete cycles. One 16-pose cycle contains 19 views, so its nearest-rank p95 and p99 both equal the maximum. Discovery runs separately. Collection starts with A/A then alternates A/B and B/A for `--pairs` comparisons (default three). Each arm launches a fresh process. Set `--timeout` before the action for longer runs.
- **Identity.** The launcher verifies executable and tape bytes before and after each arm. The renderer records the Vulkan device class, UUID and driver properties or the Apple GPU registry ID and loaded AGX driver version. It identifies the selected fragment program, filter and [embedded shader payload](../../native/render/device/embed.py) before the digest declaration. The launcher records OS, CPU and a hashed boot token on Linux and macOS or a hashed Windows host name. Power, clock policy and monitors are operator declarations. Physical output remains unmeasured.
- **Evidence.** Keep both directories. The collector preserves the exact plan, process commands, output, errors, exit codes and accepted observations. Each arm echoes the plan digest and a unique launch ID. Every view needs a fresh completion, matching draw counts, filter, camera and pose, including warmup. The two `*_span_ns` fields include gaps between views. Per-view samples exclude those gaps. A failure retains the first exclusion and suppresses paired statistics. Start a fresh collection after investigation.

The [tests](test_native_capture.py) mutate receipts, exercise both filters, reject a substituted adapter and stop on an altered color hash. The short checks do not qualify the [sustained campaign](../../docs/plans/native-shadows/qualification.md#comparison-design), live event matching or production rendering. Keep historical `shadow_cost.py` reports under their original definition.

### Long offscreen windows

Use the [timing build](#capture-a-shelter-pair) and its `capture` array. Select counts from a separate pilot run on the fastest mode, allow headroom and freeze both counts before collection. The example is for a fast Vulkan device. For Metal omit `--vk-offscreen`, use `--device-class apple` and choose at least five comparisons. Choose a [test host](../../docs/tools/test-hosts.md) and reserve it for the full comparison. Keep the evidence on a scratch volume outside Git.

```bash
root=$(mktemp -d)
"${capture[@]}" --timeout 420 --out "$root/discovery" prepare --buffered --vk-offscreen \
  --device-class discrete --a off --b hard --warmup 12000 --measure 68000 --pairs 3
cat "$root/discovery/plan.json"
"${capture[@]}" --timeout 420 --out "$root/results" collect --plan "$root/discovery/plan.json" \
  --stats "$build/tests/shadows/shadow_pair_stats"
python3 -B tools/shadows/native_capture.py replay "$root/results" --tape "$build/shelter.bin" \
  --stats "$build/tests/shadows/shadow_pair_stats" --out "$root/recheck"
```

- **Limits.** The `openrc.shadow.cycles.v1` plan holds one cycle of 19 measured views and the repetition count. Each phase takes 1–100,000 cycles. Include the control in `(pairs + 1) × 19 × (warmup + measure) ≤ 12,000,000`. The sampler reserves 16 bytes per submission. Allow space for both arms of every pair, raw streams and a temporary statistics file.
- **Checks.** The first warmup cycle records every pose and camera hash. On each repeat the sampler checks the same immutable frame, view, camera bytes, filter, draws and next completion. It writes subsequent intervals after the last GPU wait. Keep the entire results directory. Replay requires the original direct color audits, success records, observations and streams bound to the plan. The generic JSON reader alone cannot admit these runs.
- **Clocks.** The per-arm `*_active_ns` fields sum preparation through GPU completion. `duration_check` applies the [minimum times and pair count](../../docs/plans/native-shadows/qualification.md#comparison-design) to every arm, including A/A. Short windows stay visible. Even a passing duration check only covers a fixed tape.
- **Pauses.** `runs.json` counts submissions above 33.333, 50 and 100 ms. In launch order, `report.json` also reports `completion_intervals` with these thresholds and the longest gap between submissions. Measure the first interval from the first measured start and later intervals from the previous completion. The 1% low in views per second is the reciprocal of the mean of the slowest `max(1, floor(N/100))` such intervals in seconds. Physical frames, isolated GPU time and simulation rate remain unmeasured.

## Passive session comparison

VQ-04b-S01, packet 1a.1 and [ONE-4d](../../docs/plans/one-engine-observations.md#one-4d--publish-once-at-the-session-boundary). Use [checked local execution](../../docs/tools/shared.md#one-godot-script) when applicable, with the pinned engine, imported resources and qualified airplane and ground native artifacts. Run the [observer](observe_session.gd) in a separate process. Keep output outside the source tree.

```bash
set -eu
work="$(mktemp -d)"
python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" \
  --headless --path app --audio-driver Dummy --script "$PWD/tools/shadows/observe_session.gd" \
  -- "$work/observed"
cmake -S native -B "$work/cpu" -DSHADOW_DEVICE=none \
  -DSHADOW_SESSION_TRACE="$work/observed/receipts.json"
cmake --build "$work/cpu" --config Release
ctest --test-dir "$work/cpu" -C Release -R '^shadow_session$' --output-on-failure --no-tests=error
```

The script runs the same commands in successive fresh sessions with and without passive signal listeners. It checks exact outcome bytes after removing the listener records. The JSON keeps source installation and actual backend identities, input references, hashes over Godot Variant bytes, return values, callbacks, faults and proposed publication keys. Operation and input counters are local to this test. Use a new directory per run.

- The Ugly Stik accepts one packet, refuses a held packet, accepts that command on resume, refuses a damaged checkpoint, rewinds while paused and repeats the step. A deliberate observer fault leaves a committed tick with a fault flag. A reset produces one tick-zero signal.
- The MT8 accepts neutral readiness while paused. A driving step emits the kernel result then the combined family state. Manual recovery records a same-tick event and sample. The next driven step injects a late telemetry refusal. Require exact rollback of the previous physical checkpoint, damage, telemetry, control and event tapes and recorded samples. Keep the recording interruption and the pause and fault signals.

The [offline checker](../../native/tests/shadows/session_trace.py) checks this fixed sequence and five corruptions. Its [C++ consumer](../../native/tests/shadows/session_trace.cpp) compares state equivalence, branch invalidation, pending leases and stale completions through the same handoff as the synthetic tests. A committed fault preserves its physical identity. The consumer has no authority to certify channels, replay an incident or present a frame. Repeating the Linux capture on another platform requires that platform's own engine and qualified artifacts.
