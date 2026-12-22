# Shadow tools

These tools check, capture and measure shadows in the Godot app, and author and compare the inputs of the standalone C++ shadow lab in [`native/`](../../native/README.md). The [shadow plan](../../docs/plans/shadows.md) and the [native shadow plan](../../docs/plans/native-shadows/README.md) own the open work.

Run the commands from the repository root of an imported checkout with the pinned engine (`app/get-godot.sh`, Godot 4.8-beta2). The PowerShell examples use the same engine on Windows as `.tools/Godot_v4.8-beta2_win64_console.exe`.

| Task | Tool |
| --- | --- |
| Check the projected-shadow code | [Focused tests](#focused-tests) |
| Compare two app versions: masks, scenes, frame cost and physics traces | [`vq04a_verify.py`](#projected-shadow-comparison) |
| Capture cloud shade on the Stik wing | [Cloud shade](#cloud-shade-on-the-stik-wing) |
| Rebuild the reduced shadow casters | [Caster cook](#offline-vehicle-caster-cook) |
| Compare full and reduced aircraft masks | [Aircraft proxy trial](#aircraft-mask-lod-proxy) |
| Compare a changed geometry collector with the old one | [Aircraft](#paired-aircraft-collection-comparison) · [field](#field-collection-comparison) |
| Check the windsock shadow | [Windsock](#windsock-shadow) |
| Measure GPU time per shadow technique | [Shadow cost matrix](#shadow-cost-matrix) |
| Author or verify the native lab's Stik and wreck | [Neutral Stik](#neutral-stik-authoring) · [wreck](#stik-wreck-authoring-and-comparison) · [stock export](#stock-stik-comparison-export) |
| Compare two modes of the native lab | [Native pairs](#native-pair-admission) |
| Check passive session observation | [Session comparison](#passive-session-comparison) |

## Rules for every run

- Masks, images and GPU cost need a real display. A headless run cannot validate them.
- Timings need the GPU to themselves. Follow [host selection](../../docs/tools/test-hosts.md) and [benchmark turns](../../docs/tools/test-hosts.md#benchmark-turns), and never stop another session's process.
- Give each run a new output path, outside the source tree. Most tools refuse an existing one.
- A result applies only to the recorded hardware, renderer, resolution and scene. Image equality does not establish visual quality, so review the full images too.
- The image comparisons need the pinned Pillow: `python -m pip install -r tools/shadows/requirements.txt`.

## Focused tests

Run each test with the [checked runner](../../docs/tools/shared.md#one-godot-script). They work headless; the blur and collection tests also run natively.

| Script in `app/tests/` | Checks |
| --- | --- |
| `test_shadow_blur.gd` | Exact float32 output of the fallback-mask blur, edge weights and image/texture/material independence |
| `test_shadow_collection.gd` | Face order, height thresholds and source isolation in geometry collection |
| `test_field_population_collection.gd` | Triangle-run boundaries, selection and source isolation with a height cutoff |
| `test_aircraft_shadow_proxy.gd` | LOD decoding, bounds, source ownership and session context |
| `test_shadow_deferred.gd` | Deferred cues: snapshot, startup order, overrides and source lifetime |
| `test_windsock_shadow.gd`, `test_field_projected_shadows.gd` | Field-shadow lifecycle, cache and budget |

Construction timings and rejected shortcuts: [blur](../../docs/research/visual-quality-implementation/VQ-01c/loading/shadow-blur/README.md); [collector](../../docs/research/visual-quality-implementation/VQ-01c/loading/shadow-geometry/README.md); [triangle runs](../../docs/research/visual-quality-implementation/VQ-01c/loading/shadow-geometry/triangle-runs-2026-10-21/README.md).

### App switches

Pass these after `--`:

| Switch | Effect |
| --- | --- |
| `--shadow=off` | Turns off the aircraft cue only |
| `--field-shadows=off` | Restores the old field contact/shadow path, for technical comparisons |
| `--aircraft-shadow-proxy=auto\|cooked\|full` | Selects the [aircraft mask geometry](#aircraft-mask-lod-proxy) |
| `--scenery=off`, or `OPENRC_SCENERY=off` | Removes the scenery, which is on by default |

## Projected-shadow comparison

`vq04a_verify.py` compares two complete app folders. The baseline must precede the projected-shadow change (VQ-04a) and otherwise have the same source and assets as the candidate.

```powershell
python tools/shadows/vq04a_verify.py --godot .tools/Godot_v4.8-beta2_win64_console.exe --baseline PATH_TO_BEFORE_APP --candidate app --out NEW_OUTPUT_DIRECTORY
```

| Option | Meaning |
| --- | --- |
| `--profile-seconds` | Length of each timing run (default 5) |
| `--resume` | Continue an interrupted run in the same `--out`. It reuses the frozen, hash-checked captures and completed timing campaigns, and repeats the traces |

The tool copies both inputs into the output directory, imports them and records source hashes. It then:

1. Probes GPU projection against an independent CPU ray-plane calculation ([`vq04a_gpu_probe.gd`](vq04a_gpu_probe.gd)).
2. Captures four aircraft in five attitudes and heights, three scenery views, the flight route and shadow-off parity.
3. Profiles six alternating runs each for the moving aircraft and the static scenery, using `RenderingServer` CPU and GPU viewport timestamps. The time includes the aircraft's offscreen pass, and static field maps finish before the window. Every raw sample is kept.
4. Compares every sample and stable metadata byte of three-second traces for all four aircraft on the reference physics. Trace creation times are ignored. An input-file hash may differ only when the files differ solely in CRLF/LF.

Mask repeats must be exact. Whole-scene repeats allow at most eight pixels that differ by one 8-bit step, and every difference is reported. The allowance covers model-edge quantization, not shadow errors. No image is masked.

On Windows the tool waits for other Godot GPU processes. An overlapped timing attempt is retained as discarded evidence and retried. Keep the capture window visible, because an occluded display can stop rendering and cause a timeout.

[Evidence and limits](../../docs/research/visual-quality-implementation/VQ-04a/README.md).

## Cloud shade on the Stik wing

These captures support [the direct-lighting step](../../docs/plans/shadows.md#s11d--restore-direct-lighting-and-realistic-edges). They need a standalone rendered Linux host with Forward+ on Vulkan, the verified native Stik and the Club scenery. Keep the RC track off to retain native physics, and leave sky experiments and custom paint unset. Set `OUT` to a fresh absolute directory and make every launch from the same checkout.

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

The [capture](../../app/tests/capture_sunbreak_flight.gd) flies a bank reversal and a landing with ground roll, with Hard shadows. Most images are 480 × 480 center crops. Full frames have a second draw at the same tick: the film launch removes only the wing's cloud shade for it, and the stock launches repeat the unmodified view.

The [comparison](compare_sunbreak.py) requires matching flight traces, sources, settings, camera, light, wheel positions and PNG hashes. Its counts cover pixels where any RGB channel changes by more than four 8-bit levels. The isolated counts cover the central half of each axis and keep only pixels where all four stock samples agree with the unshaded film within one level. Their bounds cover the entire frame, to locate unexpected changes.

Check the stock images and their redraws for noise before judging the film. These sparse captures do not measure frame pacing or GPU cost.

### Pilot motion and viewport samples

The [motion capture](../../app/tests/capture_sunbreak_motion.gd) takes 90 consecutive samples per clip on the same two flights, one every eight ticks (three seconds at 30 Hz), after 24 lead-in frames. The pass covers ticks 2,408–3,120 and the rollout 2,648–3,360. Full frames are kept at 2,840 and 3,120.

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

The `lit` launch keeps the experimental material and removes only its cloud shade. The two stock launches show redraw noise.

**Review.** Keep `review.html` beside the four capture directories and open it before you look at filenames or measurements. The [page](sunbreak_review.html) shuffles both bank directions for the two stock flights and the shaded film. Answer from the aircraft's perspective; the timer starts at the freeze. Save the raw responses and the four flight receipt hashes before closing the page, and check the reported skips and display scaling. You can skip the quiz to compare synchronized clips. Repeating a route can teach the answer.

**Counts.** The [comparison](compare_sunbreak_motion.py) checks traces, settings, ticks, camera, light and image hashes, then compares the same 480 × 480 crop. The counts include scenery, so do not attribute differences within stock variation to cloud shade.

| Field | Pixels it counts |
| --- | --- |
| `stock_repeat` | Changed by over four levels between the two stock launches |
| `material` | Changed by over four levels between stock and unshaded film |
| `shade` | Changed by over four levels between unshaded and shaded film |
| `darker`, `brighter` | Changed by shade in the middle 240 × 240 pixels, where both stock flights agree with the unshaded film within one level |

**Viewport cost.** Repeat the flights without image readback on the same device, alone on the GPU. `--profile` cannot be combined with `--unshaded` or `--ranges`.

```bash
capture_stik_motion gpu-stock 0 --profile
capture_stik_motion gpu-film 1 --profile
capture_stik_motion gpu-repeat 0 --profile
python3 tools/shadows/compare_sunbreak_motion.py "$OUT"/{stock,film,lit,repeat} \
    --profiles "$OUT"/{gpu-stock,gpu-film,gpu-repeat} > "$OUT/combined.json"
```

The `viewport` arrays give median and nearest-rank p95 GPU milliseconds and peak video bytes, in launch order, for the whole material change. GPU queries can lag the draw, so compare distributions across a clip. Shared GPU memory can include system RAM. These manually stepped clips do not meet the [performance protocol](../../docs/plans/game-feature-plan.md#decision-after-each-change).

### Bank direction at 50, 100 and 200 m

Use the function above with a fresh `OUT`:

```bash
capture_stik_motion stock 0 --ranges
capture_stik_motion film 1 --ranges
capture_stik_motion lit 1 --ranges --unshaded
capture_stik_motion repeat 0 --ranges
python3 tools/shadows/compare_sunbreak_motion.py "$OUT"/{stock,film,lit,repeat} \
    --review "$OUT/review.html" > "$OUT/ranges.json"
```

Each launch records 12 clips of 24 frames (ticks 2,456–2,640): left and right banks at three distances, with the constant auto zoom and with a fixed 50° field of view. Keep the pilot at the Club station and use the default cloud caches. Fair-Weather Cumulus with seed 1254 shades every route. Only the last frame of a clip is at the named distance, and it keeps the full 1920 × 1080 view.

The comparison requires ready sky and ground cloud caches, a matching film binding, and analytic transmission of 90% or less at a wing vertex. It accepts a final position within 1 m and 1° of bearing −45° and elevation +8°, checks bank against the lower rendered wingtip, and requires the same 3,120-tick trace across zoom modes and materials.

The `center` results repeat the counts in a 64 × 64 square on the aircraft. `above_controls` requires stable darkening and more changed pixels with shade than with either stock repetition or the unshaded material. A weak or absent signal is inconclusive. The review page shuffles 36 trials and scores wrong, unsure and skipped-playback trials separately. Only two poses contribute to each distance, zoom and material group.

`--zoom-pairs` is a separate stock-film mode that compares the constant and large zoom laws and adds a low crossing at 100 m. `compare_sunbreak_motion.py` does not read its `CAM-22-zoom` format.

Run the reducer's own tests with `python3 -m unittest tools.shadows.test_compare_sunbreak_motion`.

## Offline vehicle caster cook

`cook_casters.gd` builds the stock Ugly Stik and the ION R5 quad (`openrc-fpv5-x1`) through their production builders and collects their shadow geometry with the flight articulation tags. It writes one `.res` file per vehicle. Each file maps the SHA-256 of an original carrier's vertex bytes to a reduced, indexed `ArrayMesh` that keeps the original `source_bounds`. Static and articulated carriers stay separate. The cook reloads the saved file and verifies every bound. The game draws the files in `app/assets/shadows/` directly.

`simplify_casters.cpp` welds exact positions and works on each connected component. It keeps these components whole:

- fewer than 64 triangles;
- a shortest axis-aligned dimension below 1% of the longest;
- a line or plane shape, within 2% of the estimated diameter, including inclined rods and sheets.

Other components target half their indices, and stop earlier at a relative error of 0.002. Measure the silhouette error in mask texels with the rendered [proxy trial](#aircraft-mask-lod-proxy).

The only external dependency is [meshoptimizer v0.25, commit `6daea4695c48338363b08022d2fb15deaef6ac09`](https://github.com/zeux/meshoptimizer/tree/6daea4695c48338363b08022d2fb15deaef6ac09), copyright 2016–2025 Arseny Kapoulkine, under its [MIT license](https://github.com/zeux/meshoptimizer/blob/6daea4695c48338363b08022d2fb15deaef6ac09/LICENSE.md). Use a C++17 compiler on a little-endian host with IEEE float32. On Linux:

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

All three paths must be absolute, and `--scratch` and `--dest` must not exist. Inspect the verdict, counts and resources before copying the two `.res` files to `app/assets/shadows/`. To check reproducibility, repeat the cook on the same engine and host and compare the bytes. Elsewhere use that platform's compiler and engine and the [scratch rules](../../docs/TOOLS.md#scratch-and-caches).

## Aircraft mask LOD proxy

Aircraft shadow masks can use reduced geometry. `--aircraft-shadow-proxy=<mode>` after `--` selects it, and overrides `OPENRC_AIRCRAFT_SHADOW_PROXY`. Neither changes saved settings.

| Mode | Geometry |
| --- | --- |
| `auto` (default), `cooked` | Imported LOD indices for the stock Corsair (`midnight` livery) and Extra 300 (default paint); the [cooked casters](#offline-vehicle-caster-cook) for eligible stock Stik and ION R5 sessions |
| `full`, or any unknown value | Full mesh faces |

The LOD path also requires the pinned asset, manifest and engine hash, the Compatibility renderer and a real display. An invalid or unsupported LOD record keeps the full faces. Frame reports record the representation, triangle counts and manifest in `render_settings.projected_aircraft_geometry`, and the native reducer treats them as measurement identity.

Run one rendered process at a time for the binding, image and component-timing trial:

```powershell
$GodotWindows = (Resolve-Path '.tools/Godot_v4.8-beta2_win64_console.exe').Path
$TrialScript = (Resolve-Path 'tools/shadows/aircraft_proxy_trial.gd').Path
python tools/godot/run_checked.py --label aircraft-shadow-proxy --timeout 240 --warnings-as-errors -- $GodotWindows --path app --audio-driver Dummy --rendering-method gl_compatibility --resolution 1920x1080 --script $TrialScript -- --out=C:/ABSOLUTE/NEW_DIRECTORY --cache-controls --profile-frames=240
python tools/shadows/analyze_aircraft_proxy.py C:/ABSOLUTE/NEW_DIRECTORY --out C:/ABSOLUTE/NEW_DIRECTORY/summary.json
```

| Trial option | Meaning |
| --- | --- |
| `--out=<directory>` | New absolute directory |
| `--cache-controls` | Adds three full masks with 0.24° rotations as context for the differences; they are not an error bound |
| `--profile-frames=0..1200` | Times four alternating pairs with 60 warmup frames per batch (default 0) |
| `--lod-distance=<positive>` | Changes the candidate criterion in the trial only; the game keeps its pinned value |

The trial covers seven admission and fallback cases, eleven poses through the real 256² MSAA 4× mask and 1080p receiver, and four initially disabled cues that must match exactly when activated. It sets gear and flaps before collection, because geometry is captured at bind time.

The analyzer verifies PNG hashes, measures mask-alpha and RGB differences, and reports p50, p95 and p99 of the component samples. GPU polls can lag or repeat, setup timings exclude geometry collection, and texture-memory deltas are estimates. A component saving does not establish a whole-flight gain. [Evidence, binding cost and hardware limits](../../docs/research/visual-quality-implementation/VQ-04a/aircraft-proxy-20261109/README.md).

## Paired aircraft collection comparison

`compare_aircraft_collection.gd` compares the current collector with an earlier version: exact mesh arrays, bounds, counts, fallback metadata and CPU cost. Export both earlier files as `.gd` outside `app/` and check their hashes against the intended baseline commit. Passing the current files as the baseline is only a null control. Create the parent of `--out` first; the JSON file must be new.

```powershell
python tools/godot/run_checked.py --timeout 180 --require-text '0 failed' -- `
  .tools/Godot_v4.8-beta2_win64_console.exe --path app --audio-driver Dummy `
  --rendering-method gl_compatibility --resolution 1920x1080 `
  --script "$PWD/tools/shadows/compare_aircraft_collection.gd" -- `
  --baseline-proxy=res://../tmp/shadow-base/aircraft_shadow_proxy.gd `
  --baseline-projected=res://../tmp/shadow-base/projected_shadow.gd `
  --out=C:/captures/shadow-collection-new.json
```

The result is the collector's CPU cost in a warm process, not first interaction, FPS, GPU time or peak memory. `--headless` is enough for a software screen but does not show native rendering performance. [Packed-index qualification and rejected experiments](../../docs/research/visual-quality-implementation/VQ-04a/collection-decoder-20261109/README.md).

### Field collection comparison

`compare_field_collection.gd` does the same for the field casters. It requires `--reference=<earlier field_projected_shadows.gd>`, `--reference-projected=<earlier projected_shadow.gd>` and `--out=<JSON>`. `--candidate=` and `--candidate-projected=` default to the working runtime. Population rows include the static base work, so report the two kinds separately and never add them.

## Initially disabled aircraft cues

`Shadow.create(parent, cue_override)`, the fifth argument of `Shadow.bind_model` and `Shadow.update` accept the same `sun`, `vertical` or `off` override. Without one they follow the saved settings, and the global shadow technique can veto every local cue. The app resolves the initial mode before building the world, including for `--shadow=off`.

A cue that starts disabled skips its fallback texture and defers the projector, viewport, receiver and materials. Three rules keep it correct:

- Binding still captures the geometry immediately. Some visual meshes change in place, so a later capture would change the silhouette.
- The first visible, enabled update with nonzero strength installs the captured shape. A projector that already exists stays cached while hidden.
- A freed source releases the pending shape and cannot leave a ghost shadow. Empty models and unbound carriers create the fallback texture only when displayed.

Until activation the frame metadata reports `representation=deferred` with zero triangles, plus `pending_representation` and `pending_triangles`. The retained mesh still uses memory. [Allocation, image parity and first-enable cost](../../docs/research/visual-quality-implementation/VQ-04a/deferred-startup-20261109/README.md).

## Windsock shadow

The windsock's visible sleeve and basket share their motion with one 512² field map. The capture and the probe need a display. Pass absolute script paths with `--path app`.

| Tool | Use |
| --- | --- |
| `windsock_capture.gd -- --out=<new directory>` | Seven wind/light cases, isolated masks, shadow-hidden controls and a wide low-sun view |
| `windsock_probe.gd -- --out=<JSON path>` | Coverage against independent ray-plane intersections, and alternating dynamic/cached component timings |
| `check_windsock_pack.gd -- <PCK path>` | Run from an empty project: builds the imported caster and shaders from one exported pack |

The timings are fixture evidence, not flight performance. [Evidence](../../docs/research/visual-quality-implementation/VQ-04a/windsock/README.md).

## Shadow cost matrix

`shadow_cost.py` measures GPU time per shadow technique, graphics profile, view and width with the production capture tool.

```powershell
python tools/shadows/shadow_cost.py --godot .tools/Godot_v4.8-beta2_win64_console.exe --out NEW_DIRECTORY --repeats 3
python -m unittest tools.shadows.test_shadow_cost -v
```

| Option | Values (default) |
| --- | --- |
| `--profiles` | `high`, `standard` (both) |
| `--techniques` | `off`, `native`, `projected`, `auto` (all) |
| `--views` | `aircraftground`, `pavilion` (both); also `pilot`, `lake`, `flightline`, `windsock` |
| `--widths` | 1280, 1920, 2560, 3840 (1920) |
| `--repeats`, `--seconds`, `--timeout` | 3 repeats, 8 s of samples, 900 s limit |
| `--renderer` | `profile` (default) uses the product launcher; `gl_compatibility`, `mobile` or `forward_plus` runs the engine directly |
| `--driver` | `opengl3`, `metal`, `vulkan` or `d3d12`, with an explicit renderer |

With `--renderer mobile --driver metal` the tool measures macOS's product Standard. The graphics profile still selects High's settings there, but they apply only on Forward+.

The output has `summary.md`, `summary.json`, `runs/` and `logs/`; the tool exits 1 if any run failed. The summary reports the root GPU median and p95, the change against Off, and the spread between repeats. A change smaller than that spread is not resolved. Offscreen passes (aircraft and field masks, cloud tiles) are listed by their own GPU time. The aircraft view spins the aircraft so that masks and native maps do a flight's work.

Run it alone on the GPU. The change against Off also contains anything else a technique switches, and excludes cold bakes before the warmup. The scenes are static fixtures, not flights.

## Neutral Stik authoring

[`author_stik.gd`](author_stik.gd) writes the native lab's Stik asset from the stock generator and linkage solver. Use the pinned Linux x86-64 engine. First run the [stock comparison export](#stock-stik-comparison-export) in the same shell to create `$work/stock`.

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

The asset includes the normally hidden propeller stubs. The [motion check](check_stik_motion.gd) is independent: with `--broken` it applies [PropBreak](../../app/render/crash/prop_break.gd) before collecting the visible surfaces.

Review any different source hash, part list, order, linkage binding, coverage or numerical result before replacing the installed asset and manifest or changing [the reader](../../native/presentation/include/stik_asset.hpp). Only the neutral asset belongs in Git; the motion files and stock captures are disposable. [Device and error limits](../../native/README.md#neutral-stik-asset).

### Stik wreck authoring and comparison

Use the same checkout and the verified `$work/asset`. The [layout author](author_stik_wreck.gd) writes the wreck layout, and the [observer](observe_stik_wreck.gd) independently starts the stock wreck and reads the visible triangles from its bodies. Neither runs the flight solver.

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

The `ORCWRCK3` layout binds its sources by SHA-256: asset, wreck controller, splitter, aircraft, visual datum, director and frame conversion. C++ computes [mass shares and launch state](../../native/README.md#launch-state) from its boxes, bounds and scatter weights. Regenerate the whole layout when a source changes.

Commit only the reviewed layout. The `ORCWRFX2` reference is disposable; it holds twelve placements and four flat-ground launches, with the engine commit and source hashes. Review any identity or geometry change before updating the pins in the [layout reader](../../native/presentation/include/stik_wreck.hpp) or the [comparison](../../native/tests/shadows/stik_wreck.cpp). [Scope and discrepancies](../../native/README.md#wreck-groups).

## Stock Stik comparison export

The exporter records the unmodified stock Stik in prescribed poses. On Linux, create a fresh input directory and keep the shell open for the steps that use `$work`:

```bash
set -eu
work="$(mktemp -d)"
python3 tools/godot/run_checked.py --timeout 180 -- "$(app/get-godot.sh)" \
  --headless --path app --audio-driver Dummy \
  --script "$PWD/tools/shadows/export_stik_fixture.gd" -- "$work/stock"
```

Check for `STIK FIXTURE`, `stik.json` and `stik.bin`. Keep both files together outside Git, then run the [C++ and Vulkan comparison](../../native/README.md#ugly-stik-comparison). This export does not replace the caster cook and records no pilot input.

### Landing endpoints

With a [qualified native kernel](../../research/native-kernel/README.md#normal-flight-backend-selection), `--landing` exports flights from the [landing driver](../../app/tests/landing_test_driver.gd):

```bash
python3 tools/godot/run_checked.py --timeout 240 -- "$(app/get-godot.sh)" \
  --headless --path app --audio-driver Dummy \
  --script "$PWD/tools/shadows/export_stik_fixture.gd" -- "$work/landing" --landing
```

Require four accepted flights and the final digest. Each 46 s flight must finish with 11,040 native ticks at 240 Hz, at least four native stage calls per tick and the original backend identity.

The [native comparison](../../native/README.md#landing-endpoints) reads the binary alone, and its digest covers only the poses. Keep the manifest for attribution: it records each wheel crossing, the input hash, weather, wind, field and source hashes.

## Native pair admission

`native_pairs.py` checks a completed A/B experiment from the native lab before it computes any difference. Build `shadow_pair_stats` with the [standalone CPU suite](../../native/README.md#build-and-run). The [tests](test_native_pairs.py) run through CTest as `shadow_pair_admission` and include two [examples of misleading summaries](../../docs/research/native-shadows-2026-12-11/internal.md#i11--a-correct-historical-summary-can-give-the-wrong-answer-to-a-paired-question).

```bash
python3 tools/shadows/native_pairs.py plan.json runs.json \
  --stats "$work/cpu/tests/shadows/shadow_pair_stats" --out "$work/pair-result"
```

`--out` must be new. It keeps both original files and `report.json`, which holds the first exclusion on failure. The tool exits 1 when it rejects the runs.

**The plan** (`openrc.shadow.pairs.v1`) must be frozen before launch, and each arm receives the SHA-256 of its exact bytes. It declares:

- variants A and B, and exactly which variant fields differ;
- one common context, with the actual build, shader, workload and pose hashes;
- one channel: `frame_ms`, `cpu_ms` or `gpu_ms`;
- the measured frames, numbered from one after the warmup;
- the ordered pairs, with at least three alternating comparisons.

**The runs** are a JSON array in launch order. Every arm needs its own process session, the declared context and variant, success without fallback, and every scheduled frame with matching pose and camera. All passes of a frame share one increasing completion token. An unavailable timing channel rejects the comparison.

**The report** gives median, p50, p95, p99 and maximum per arm and each B−A change, with order medians, extremes and control changes. A/A pairs use second minus first. The sign stays `unresolved` when controls are missing, the two orders disagree, or control variation reaches the observed change. Shelter reports have the status `diagnostic`; other accepted comparisons are `exploratory`.

### Capture a shelter pair

[`native_capture.py`](native_capture.py) runs two modes (`off`, `hard` or `pcf`) of the same Release [device build](../../native/README.md#device-test-coverage). `prepare` freezes a plan, `collect` runs it, and `replay` rechecks a buffered result. Choose one path at `prepare`; the plan selects it again at `collect`.

| Path | Measured work | Validation |
| --- | --- | --- |
| Default | Three color attachments and diagnostic probe copies | Every submission |
| `--direct` | Final color only, no readback | Every submission |
| `--timing` | Same direct path | Checked and direct image audits only |
| [`--buffered`](#long-offscreen-windows) | Offscreen direct draws with deferred interval output | Same audits as `--timing` |

| Option | Position and meaning |
| --- | --- |
| `program`, `tape` | First arguments: the lab executable and the shelter tape |
| `--out` | Before the action. New directory |
| `--power`, `--clocks`, `--monitors` | Before the action, required. Declare the actual test conditions |
| `--timeout` | Before the action. Seconds per process (default 300) |
| `--device-class` | `prepare`: `discrete`, `integrated`, `virtual`, `cpu` (software Vulkan) or `apple` |
| `--a`, `--b` | `prepare`: two different modes |
| `--warmup`, `--measure` | `prepare`: complete cycles, 1–4,096 each except with `--buffered` |
| `--pairs` | `prepare`: comparisons after the A/A control, 3–999 (default 3). `(pairs + 1) × measure × 19` cannot exceed 1,000,000 |
| `--vk-offscreen` | `prepare`, direct Vulkan paths: renders a private 1920×1080 image without a window, swapchain or display server |
| `--plan`, `--stats` | `collect`: the frozen plan and the `shadow_pair_stats` program |

**Build.** Use `SHADOW_VK_TESTS=ON` for the default path and `--direct`. For `--timing` and `--buffered` use a separate Vulkan build with `SHADOW_VK_TESTS=OFF`, and keep the Khronos validation layer installed for the audits. These two paths refuse to run with `VK_INSTANCE_LAYERS` or `VK_LOADER_LAYERS_ENABLE` set. Remove profilers too. Metal uses one binary for all paths and always runs this fixture offscreen: use `render/device/metal` and `--device-class apple`.

This is a short checked run on an idle Linux discrete GPU with a display. On Xvfb, wrap the whole sequence in one virtual display session and declare it in `--monitors`.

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

For a short direct timing check, use this preparation instead:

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

Review the selected adapter, driver, output, color format and declaration. Keep the plan unchanged, then collect:

```bash
"${capture[@]}" --out "$root/results" collect --plan "$root/discovery/plan.json" \
  --stats "$build/tests/shadows/shadow_pair_stats"
cat "$root/results/report.json"
```

- **Schedule.** Collection starts with A/A, then alternates A/B and B/A, with a fresh process per arm. One 16-pose cycle contains 19 views, so its p95 and p99 both equal the maximum.
- **Image audit.** For the direct paths, `prepare` saves hashes of all 19 images per mode. `collect` reproduces them in separate processes and stops at the first mismatch, before any timed arm. Timed processes read no pixels.
- **Timing.** The [sampler](../../native/render/device/samples.hpp) measures wall time from view preparation through GPU completion. Hashing, logging and pixel checks come later. Windowed Vulkan includes FIFO acquisition and queued presentation. Direct windowed runs record both host calls in nanoseconds inside `frame_ms`; they can block on earlier work, so do not subtract them to infer GPU cost. The two `*_span_ns` fields include gaps between views; per-view samples do not.
- **Identity.** The launcher verifies executable and tape bytes before and after each arm, and records the adapter, driver, shader, OS, CPU and a hashed boot token or host name. Power, clocks and monitors are operator declarations. Physical output is not measured.
- **Evidence.** Keep both directories. A failure keeps the first exclusion and suppresses the paired statistics; investigate, then start a fresh collection.

The [tests](test_native_capture.py) reject altered receipts, a substituted adapter and an altered color hash. Short runs do not qualify the [sustained campaign](../../docs/plans/native-shadows/qualification.md#comparison-design), live event matching or production rendering.

### Long offscreen windows

Use the timing build and its `capture` array. Choose the counts from a separate pilot run on the fastest mode, with headroom, and freeze them before collection. This example suits a fast Vulkan device; buffered Vulkan requires `--vk-offscreen`. For Metal omit `--vk-offscreen`, use `--device-class apple` and at least five comparisons. Reserve the [test host](../../docs/tools/test-hosts.md) for the full comparison and keep the evidence on a scratch volume outside Git.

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

- **Limits.** The `openrc.shadow.cycles.v1` plan holds one cycle and a repetition count. `--warmup` and `--measure` take 1–100,000 cycles each, and `(pairs + 1) × 19 × (warmup + measure)` cannot exceed 12,000,000. The sampler reserves 16 bytes per submission. Allow disk space for the raw streams of every arm and a temporary statistics file.
- **Replay.** Keep the entire results directory. `replay` needs the original color audits, success records, observations and streams. `native_pairs.py` alone cannot admit these runs.
- **Duration.** The `*_active_ns` fields sum preparation through GPU completion. `duration_check` applies the [minimum times and pair count](../../docs/plans/native-shadows/qualification.md#comparison-design) to every arm, including A/A, and lists the short ones. Passing it covers only the fixed tape.
- **Pauses.** `runs.json` counts submissions above 33.333, 50 and 100 ms. `completion_intervals` in `report.json` applies the same thresholds to the gaps between completions, in launch order, with the longest gap. The first interval starts at the first measured submission. The 1% low in views per second is the reciprocal of the mean of the slowest `max(1, floor(N/100))` intervals in seconds. Physical frames, isolated GPU time and simulation rate are not measured.

## Passive session comparison

The [observer](observe_session.gd) runs the same commands in fresh sessions with and without passive signal listeners, and requires identical outcomes ([ONE-4d](../../docs/plans/one-engine-observations.md#one-4d--publish-once-at-the-session-boundary)). It needs imported resources and the qualified airplane and ground native artifacts of the platform it runs on. Run it in its own process with a new output directory outside the source tree.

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

`receipts.json` records source and backend identities, input references, hashes over Godot Variant bytes, return values, callbacks, faults and proposed publication keys. The operation and input counters are local to this test.

- The Ugly Stik sequence covers accepted, held and resumed input, a damaged checkpoint, a paused rewind and a reset. A deliberate observer fault leaves a committed tick with a fault flag.
- The MT8 sequence covers paused readiness, a driven step, manual recovery and a late telemetry refusal. The refusal must restore the previous checkpoint, tapes and samples exactly.

The [offline checker](../../native/tests/shadows/session_trace.py) checks this fixed sequence and five corruptions. Its [C++ consumer](../../native/tests/shadows/session_trace.cpp) checks branch invalidation and stale completions through the same handoff as the synthetic tests. It cannot certify channels, replay an incident or present a frame.
