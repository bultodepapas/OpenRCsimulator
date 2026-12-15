# Cinematic trailer production

Start with the [Trailer 2.0 production index](preproduction/README.md) for the current R7 shooting script, storyboard, shot and title plans, camera recipes, review clips and earlier drafts. Read the relevant local guide directly.

| Task | OpenRC guide | Production references |
| --- | --- | --- |
| Plan shots | [Direction](skills/openrc-trailer-director/SKILL.md) | [Scene breakdown](skills/scene-breakdown/SKILL.md) · [Shot list](skills/shot-list/SKILL.md) |
| Explore compositions | [AI previs](skills/openrc-trailer-ai-previs/SKILL.md) | [Color script](skills/color-script/SKILL.md) |
| Match footage | [Continuity](skills/openrc-trailer-continuity/SKILL.md) | [Cut list](skills/cut-list/SKILL.md) |
| Review an edit | [Editorial review](skills/openrc-trailer-edit-review/SKILL.md) | [Export checklist](skills/export-checklist/SKILL.md) |

Check [host limits and turns](../../docs/tools/test-hosts.md#parallel-work-and-turns) before captures or benchmarks. On the owner's Windows workstation run the examples from a task worktree on the [scratch drive](../../docs/TOOLS.md#scratch-and-caches), including any sibling baseline. `prepare_runtime.ps1` creates checkout-relative `tmp/trailer/runtime`, so changing `TEMP` alone cannot move it.

The [October production history](history/cinematic-trailer.md) and [v9.13 delivery record](history/revision-9-2026-10-29.md) cover the earlier film. TRA-02…07 presentation tools originated with the English film **Every Input Matters** (historical 58-second cut; [2026-10-21 runtime refresh](history/refresh-2026-10-21.md)).
See the [production plan](history/cinematic-trailer.md) and its linked evidence for scope and results.
No tool here edits the simulation kernel, aircraft data, damage assessment or prices.

## R7 cinematic titles and camera recipes

The current [R7 shooting script](preproduction/cinematic-script-r7.md),
[shot plan](preproduction/shot-plan-r7.json),
[storyboard](preproduction/storyboard-r7.md) and
[title plan](preproduction/title-plan-r7.json) describe **150 s / 9,000 frames / 62 cuts**.
The [direction and continuity guide](preproduction/direction-and-continuity.md) explains
the scene entrances, exits and lighting. The signature section is Corsair orbit at 105–115 s,
lake at 115–121 s, Bisonte shore at 121–126 s, imports at 126–141 s and Turbo Lumber at 141–145 s.
Presentation/capture/edit tooling does not establish that a proposed flight can be flown; the actual
gameplay takes, model imports, camera framing, soundtrack and finished film remain unqualified.

### One plan for positions, cards and camera recipes

R5–R7 pin game inputs from `57abea025f62b20233ca281d58d2acbee4ab8b8e`. For example, from the repository root:

```sh
git -c core.autocrlf=false worktree add --detach ../openrc-trailer-baseline 57abea025f62b20233ca281d58d2acbee4ab8b8e
python tools/trailer/shot_plan.py --source-root ../openrc-trailer-baseline validate
```

Pass the same `--source-root` to the shot-plan commands below when running on a newer game checkout. Cinema assembly and the full Python suite use game files in their own checkout. Run those with the consolidated `tools/trailer/` directory in a checkout of the pinned game revision. The November review records retain paths and hashes from the original production branch.

```sh
python3 tools/trailer/shot_plan.py --plan tools/trailer/preproduction/shot-plan-r7.json validate
python3 tools/trailer/shot_plan.py --plan tools/trailer/preproduction/shot-plan-r7.json show R4-40
python3 tools/trailer/shot_plan.py --plan tools/trailer/preproduction/shot-plan-r7.json cards --out tmp/trailer/r7-plan-01/shot-cards.md
python3 tools/trailer/shot_plan.py --plan tools/trailer/preproduction/shot-plan-r7.json map R4-40 --out tmp/trailer/r7-plan-01/lake.svg
python3 tools/trailer/shot_plan.py --plan tools/trailer/preproduction/shot-plan-r7.json camera-recipe R4-01 --out tmp/trailer/r7-plan-01/r4-01-camera.json
python3 tools/trailer/shot_plan.py --plan tools/trailer/preproduction/shot-plan-r7.json camera-recipe R4-03 --out tmp/trailer/r7-plan-01/r4-03-camera.json
python3 tools/trailer/shot_plan.py --plan tools/trailer/preproduction/shot-plan-r7.json camera-recipe R4-40 --out tmp/trailer/r7-plan-01/r4-40-camera.json
```

Every `--out` creates a new file; use a fresh run directory. `cards` regenerates the block between the
`BEGIN/END GENERATED SHOT CARDS` markers in the shooting script. Other commands check that block against
the numeric plan. Cast/catalog/source hashes, 62 cut boundaries, 13-skin order and lake continuity retain
the R5 checks. The parsed plan and exported SHA-256 come from the same byte snapshot. R7 review recipes
are intended at `tools/trailer/preproduction/recipes/r4-01-camera.json`, `r4-03-camera.json` and
`r4-40-camera.json`; regenerate against the final R7 plan and check their hashes before use. Historical
recipes with older plan hashes do not represent R7.

The 10% Workshop trial in R4-37 retains a proposed close `parallel_east` camera at N28.5, D−1.2,
east = actual CG east −1 m and 24° vertical FOV. Its runtime model ID is `workshop-<hash>`, while the
current recipe guard requires the stock model ID. The exporter rejects R4-37; combining that camera
with the real tiny trial needs a separate qualified capture route. These marks do not position or fly it.

The camera exporter accepts stock G-class fixed-wing Club-field shots using `fixed_tracking` or
`parallel_east`. It rejects ground vehicles, rotorcraft, imports, panoramas, UI, inspection and unsupported
camera modes. The current exported lake recipe has this shape (the command supplies the actual plan hash):

```json
{
  "format": "openrc-trailer-camera",
  "version": 1,
  "shot_id": "R4-40",
  "vehicle_id": "f4u-corsair-250",
  "source_plan_sha256": "<SHA-256 of the parsed shot-plan bytes>",
  "target": "presented_cg_water_plane",
  "fov_deg": 34,
  "water_down_m": 0.45,
  "mode": "parallel_east",
  "north_m": 145,
  "down_m": -1,
  "east_offset_m": -8
}
```

This displayed shape is explanatory; do not copy its hash placeholder into a capture. `fixed_world`
recipes use `eye_ned_m: [north,east,down]` instead of the three parallel-rig fields. The regular
`presented_cg` target aims at the actual displayed CG and refuses a water-plane field. The lake's
`presented_cg_water_plane` target keeps the CG's actual north/east and aims at the pinned mean-water
plane D+0.45 m; it requires bounded `water_down_m`. The adapter uses vertical FOV with
`Camera3D.KEEP_HEIGHT`, a perspective camera, zero optical offsets and finite bounded values. It fails
permanently after an invalid runtime target so a later good frame cannot hide the earlier failure.

### Composing the camera with a real flight

Supply the generated recipe to the existing **offline** `capture_flight.gd` workflow:

```text
--aircraft=f4u-corsair-250 --landscape=club_field
--camera-recipe=/absolute/path/to/r4-40-camera.json
```

Retain the actual capture runtime, movie-writer configuration, output directory and qualified pilot
director for the chosen take. `--camera-recipe` adds an independent node at process priority 20, after
the pilot director at 10 and before planar reflection at 100. It reads `Main._last_render_pose.pos`
and changes only Camera3D. The existing director continues to own real pilot inputs. The adapter does
not apply the subject’s proposed marks, select livery, spawn at the lake or supply a lake autopilot.

Capture refuses real-time `--frametimes`, `lighting-pilot`, crash shots, a non-Club landscape,
non-fixed-wing or mismatched selected/loaded vehicles, and an external/non-physics session. It also
rejects paused, faulted, held, crashed or non-advancing capture frames, missing director frame evidence,
a non-current camera, or a camera/target that changed after placement. It requires the camera application
to match the current engine process frame and simulation tick as well as the director's tick, including
when the CG is stationary. The requested duration must be
finite and span at least two source frames. Normal source/renderer/workload admission remains required.

The take manifest retains the exact recipe bytes’ hash, camera-script hash, loaded aircraft identity
and per-frame actual eye, orientation, vertical FOV, aspect mode, actual displayed CG and separate aim
alongside the director’s frame/tick records. Camera evidence includes the application process frame,
simulation tick and water-plane value when applicable.
`source_plan_sha256_claimed` is explicitly the recipe’s declaration: capture does not separately read
the original plan file. Preserve that file and compare its hash when admitting a take.

A successful software test is not a captured lake pass. `external_spawn_airborne` is a pre-tree/tick-zero
external-driver API, not a live pose setter or a drop-in flag for this harness. A flight driver/fixture,
actual source range, shore/prop clearance and reflection still need their own qualification.

### Field-world light and capture settings

The R7 day-part settings use the field-world underscore option, with a blank clock override and frozen
solar time. These are fixed-wing harness fragments; ground capture needs its own qualified sky route:

```text
--time= --time_of_day=morning     --time_scale=0 --sky=clear
--time= --time_of_day=afternoon   --time_scale=0 --sky=clear
--time= --time_of_day=golden_hour --time_scale=0 --sky=clear
--time= --time_of_day=sunset      --time_scale=0 --sky=clear
--time= --time_of_day=night       --time_scale=0 --sky=clear
--time= --time_of_day=blue_hour   --time_scale=0 --sky=clear
--time= --time_of_day=            --time_scale=0 --sky=clear
```

The source defines morning at rising apparent sun +25°, afternoon at setting +35°, golden hour at +6°,
sunset at +0.5° and blue hour at −4°. Night instead searches for a dark-sky, nearly full-moon view.
These are separate prepared sessions, not a claim of an uninterrupted day. The final line selects the
calibrated fixed Day only in a fresh direct session with an empty `session_preset` and legacy lighting;
**do not pass `--time_of_day=day`**, which is not a field-world preset. Explicit `--time=` suppresses
an inherited `OPENRC_TIME`: otherwise that clock wins even over a named preset. The blank
`--time_of_day=` also suppresses an inherited `OPENRC_TIME_OF_DAY` for fixed Day.

Clear `OPENRC_DATE`, `OPENRC_LAT`, `OPENRC_LON` and `OPENRC_UTC_OFFSET` to use the source reference,
or deliberately set and record alternative date/place values. Record the actual resolved preset, date,
place, local hour and time scale; the night preset searches forward for its selected moon view. The
field-world `--time=HH:MM`, `--date`, `--lat`, `--lon` and `--utc_offset` select a specific place/time;
UTC offset is in hours. This interface differs from the separate `--time-of-day` lighting API.

The fixed-wing harness accepts `--sky=clear` or `--sky=electrical_storm` and forwards wind/gust options,
but does not forward arbitrary cloud seed/motion or storm-flash options. The ground-vehicle harness has
its own option plumbing; its shared World can read the field-world time, but do not assume it forwards
`--sky=clear` or provides the five-second Bisonte shore path. Read back actual weather and appearance.
`capture_car_jump.gd` rejects time/sky arguments, starts with classic sky and uses a 46° orbit camera.
It is a reference for R4-02's real jump; the planned morning/clear, 42° composition needs a qualified
manual or adapted route. The dated jump evidence applies to its original settings.
For matching golden orbit and lake takes, preserve the resolved date, place, sky, wind and time scale;
frozen time does **not** freeze view-dependent exposure, so compare the actual images and record exposure.
For the last Lumber shot use a validated `night_radian` aircraft-lighting profile with a readable airframe;
`blue_hour` is the declared alternate if night is too dark. Keep moon options and the displayed date with
the take: a forced moon phase can change that date.

The lake's default reflection probe excludes the moving aircraft. A moving-aircraft reflection requires
the optional `OPENRC_LAKE_REFLECTIONS=planar` route with active High, non-headless Forward+ and a valid
visible-water/camera configuration. The default Compatibility capture route does not establish that
result. Compare real frames and retain an honest unmirrored pass if reflection does not qualify.

### Global-frame film typography

```sh
python3 tools/trailer/title_plan.py validate \
  --plan tools/trailer/preproduction/title-plan-r7.json \
  --shot-plan tools/trailer/preproduction/shot-plan-r7.json
python3 tools/trailer/title_plan.py preview \
  --plan tools/trailer/preproduction/title-plan-r7.json \
  --shot-plan tools/trailer/preproduction/shot-plan-r7.json \
  --out-dir tmp/trailer/r7-type-study-01
```

The retained R7 preview is a **22.75 s / 1,365-frame synthetic typography study**, permanently marked
`TYPOGRAPHY STUDY · NO GAME FOOTAGE`. It samples all three story-title entrances/exits, the Lumber
identifier and the full five-second end card. It creates an MP4, contact JPEG and `study-summary.json`,
then removes intermediate PNGs. The generated and inspected R7 review is under `tools/trailer/preproduction/review/r7/`;
its summary records exact input/output hashes and FFmpeg probe results. The retained [R6 study](preproduction/review/r6/typography-study.mp4)
and [summary](preproduction/review/r6/study-summary.json) are historical evidence for its
18.75 s / 1,125-frame R6 inputs only. Neither study qualifies title/subject/HUD clearance over gameplay.

`cinema_titles.py` reuses the vendored Barlow fonts and SIL OFL license, verifies their pinned digests,
measures glyph ink with pair kerning plus tracking, and rejects missing glyphs, unsafe bounds and
spatial/time collisions. RGBA sequences sample **global frames**, including half-open cue boundaries.
R7 functional labels use 52 px type, with validation allowing 48–56 px. The unchanged story headlines
are `A SKY WITHIN REACH`, `FEEL EVERY INPUT` and `EXPAND YOUR HANGAR`; the last appears at 126–128 s.
The `TURBO LUMBER` identifier is visible at 141–145 s. Required labels have no entrance/exit fades; the Phoenix label stays opaque across all nine Phoenix
cuts and ClearView does the same. The lake interval is text-free. The final trial binds to either
`EXPERIMENTAL TEST FLIGHT · ESTIMATED PHYSICS` or `EXPERIMENTAL TEST FLIGHT · DONOR PHYSICS` only after the
actual eligible model route establishes that basis. A binding is a copy setting, not acceptance evidence.

The static `CINEMATIC SIZE COMPARISON` disclosure is implemented. Model-attached 7.62 m / 1.52 m / 15 cm
labels are still a separate source/tracked-layout requirement; the title renderer does not create them.

### Optional zoom-through-text study

```sh
python3 tools/trailer/text_window_study.py \
  --word FLY \
  --out-dir tmp/trailer/text-window-study-01
```

Use a fresh output directory. This isolated **4 s / 240-frame, 1080p60** synthetic study
starts black, reveals moving graphics inside the word, and enlarges the text mask until
the original picture fills the frame. The picture itself keeps its scale and timing.
It uses the existing verified Barlow font assets, Pillow, FFmpeg and ffprobe.

The generator checks the anchor inside the original glyph raster and requires a fully
transparent black cover at the end. It compares every uncompressed output pixel with
the source for frames 191–239 before adding the permanent study watermark and encoding.
It probes the resulting frame count and performs a full decode with FFmpeg `-xerror`.

The [research note](preproduction/research-text-window-transition-2026-11-22.md)
explains the effect, the After Effects workflow and future assembly considerations.
This tool generates synthetic review material; it is not automatically integrated into the R7 title
plan or assembler and does not demonstrate the effect over actual game footage.

### Binding accepted media

A cinema media manifest adds these top-level fields to the existing media format:

```text
style: "cinema"
shot_plan: path to shot-plan-r7.json
title_plan: path to title-plan-r7.json
trial_basis: "estimated" or "donor", after actual trial qualification
fps: 60
music: path to the selected and properly credited soundtrack
shots: all 62 R4-prefixed IDs in the exact plan order and frame lengths
```

Paths resolve relative to the media manifest. Each ordinary shot retains actual `source`, `kind`,
source start/frame, audio and grade fields. R4-45 uses `kind: "end_card"`; the assembler supplies a
text-free background and all card wording comes from the global title plan. Do not use the old
`end-card` ID, per-shot `graphics`/`features` or picture fades in the cinema mode. New output metadata
requires explicit `title`, `metadata_comment`, `video_description` and `output_filename`.

```sh
python3 tools/trailer/assemble.py --manifest /absolute/path/to/accepted-media.json \
  --ffmpeg /absolute/path/to/ffmpeg --ffprobe /absolute/path/to/ffprobe \
  --out tmp/trailer/r7-export-01 --work tmp/trailer/r7-edit-01
```

`--prepare-only` can prepare available cuts while missing pictures, image-sequence frames or audio are
reported as `AWAITING_SOURCE`. It does not make a finished film. A missing trial-basis binding blocks a
normal cinema export; other capture, destination and final-visual gates remain production requirements.
`--graphics-only --manifest ...` produces the new cinema card for a cinema manifest; with no manifest, graphics-only retains
the historical card behavior.

Cache identities include the master start frame, exact parsed title/shot plans, selected image-frame
content, fonts/license/provenance, Pillow/FreeType/raqm and FFmpeg, as well as source media/audio/editor
code. Cache receipts check both encoded outputs by SHA-256; an interrupted encode invalidates the old
receipt first. Each newly encoded picture clip is checked for its exact 1080p60 frame count. Full-film
probe, decode and audio checks remain in the existing final export path. Keep one writer per edit work
directory and start a fresh directory for a new production run.

### Focused checks and measured scope

```sh
python3 -B tools/trailer/test_shot_plan.py
python3 -B tools/trailer/test_camera_recipe.py
python3 -B tools/trailer/test_cinema_titles.py
python3 -B tools/trailer/test_title_plan.py
python3 -B tools/trailer/test_cinema_assembly.py
python3 -B tools/trailer/test_r7_direction.py
```

The assembly test encodes synthetic cuts through FFmpeg and checks both sides of the source-label cut;
it is not a gameplay capture. R7 passed 60 focused Python tests with Pillow 13.0.0, FreeType 2.14.3, raqm 0.11.0 and
FFmpeg/ffprobe 7.1.5. The R7 audit records exact inputs and limitations; actual gameplay remains pending.

Use the configured test pool for compatible Godot checks, or the checked local runner when no pool is
configured, with the repository’s pinned Godot and any required admission. The standalone
`test_planned_camera.gd` exercises Camera3D in a minimal project with a fake flight owner/director and
real adapter; it does not load an aircraft or prove flight physics. Optional repeated
`--exported-recipe=/absolute/path.json` arguments add file/hash checks for actual exported recipes.
R7 passed 230 headless camera checks and 18 actual field-world resolver checks in `test_capture_time.gd`.
The optional `--check-post-draw` camera probe needs an actual rendering route: the bounded headless
probe emitted no draw callback and did not qualify it. That gap and the successful production-dependency
parse are recorded in the [R7 audit](preproduction/script-audit-r7-2026-11-22.md).
The [R6 audit](preproduction/script-audit-r6-2026-11-22.md) retains its historical counts.

## R6 cinematic titles and camera recipes

The [R6 shooting script](preproduction/cinematic-script-r6.md),
[shot plan](preproduction/shot-plan-r6.json) and
[title plan](preproduction/title-plan-r6.json) remain historical inputs. Its earlier
software and typography-study results are scoped in the R6 audit above; current production commands
and R7-specific camera behavior are in the preceding section. Select an older plan explicitly when
reproducing a historical study.

## R5 shot plan and livery finish

Historical foundation: the [Trailer 2.0 R5 shooting script](preproduction/cinematic-script-r5.md) and
[shot plan](preproduction/shot-plan-r5.json) retain a 150-second, 62-cut master.
R5 added offline blocking tools and an opt-in final-livery hold to the existing flight director.
The older capture recipes below retain their dated qualification; R5 does not requalify their footage.

From a complete repository checkout, Python's standard library is sufficient:

```sh
python3 tools/trailer/shot_plan.py --plan tools/trailer/preproduction/shot-plan-r5.json validate
python3 tools/trailer/shot_plan.py --plan tools/trailer/preproduction/shot-plan-r5.json show R4-40
python3 tools/trailer/shot_plan.py --plan tools/trailer/preproduction/shot-plan-r5.json export --out tmp/trailer/r5-plan-01/shot-plan.json
python3 tools/trailer/shot_plan.py --plan tools/trailer/preproduction/shot-plan-r5.json map R4-40 --out tmp/trailer/r5-plan-01/lake.svg
python3 tools/trailer/test_shot_plan.py
```

For a sparse documentation worktree, append `--source-root /absolute/path/to/the/source-checkout`.
The tool reads those local files only; it never fetches, launches the game, imports models or changes
simulation state. It checks the storyboard, source hashes/assertions, stock catalog bindings to data,
visual family and selectable status, skin IDs/default-selection rules, exact R5 livery order and
45×12+60-frame rhythm, and final-skin continuity. Source membership is not flight eligibility.
It converts NED positions to render coordinates and calculates nominal lake-polygon intersections;
NE surface markers are never converted into an aircraft CG. Maps accept Club-field world blocking,
not unrelated panoramas, UI or studio origins. Truck maps include the pinned tabletop footprint/deck;
source context is named only when shown in the focused view. `show` and `export` produce JSON; `map` produces SVG.
Every explicit output is created exclusively; an existing file is refused. Use a fresh run directory.

The supported ten-second orbit's requested driver options are:

```text
--aircraft=f4u-corsair-250 --shot=corsair-orbit --seconds=10
--livery-cycle=midnight,p40,japan,luftwaffe,italy,scarlet,thunderbirds,blueangels,chrome,carbon,spectrum,splash,three_tone
--livery-from=0.75 --livery-every=0.75 --livery-hold-last
```

Supply these through the existing capture workflow, with its required output/runtime/renderer setup.
`--livery-hold-last` is a **bare opt-in flag**; without it, the existing modulo cycle repeats.
It changes presentation mesh selection only. The requested 12 × 0.75 s + 1 s edit would otherwise
wrap to `midnight` at simulation time 9.75 s. This option keeps `three_tone` after the final change.
The director uses **simulation time**, while capture frame zero can occur later: inspect each
frame's `sim_time_s` and `presented_livery` before claiming exact presented 45/60-frame holds.
The plan's camera/subject marks are not automatically consumed by this capture harness.

Run the focused schedule check with the pinned engine through the existing checked runner:

```sh
python3 tools/godot/run_checked.py --label trailer-livery-schedule --timeout 60 \
  --require-text 'TRAILER_LIVERY_SCHEDULE checks=31 failures=0' -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script res://../tools/trailer/test_livery_schedule.gd
```

The check exercises actual selection/mesh swapping across all 13 identities, final boundaries,
legacy looping and empty/single palettes. It does not render the GLB liveries or accept a flight.
The [R5 audit](preproduction/script-audit-r5-2026-11-21.md) records the actual verification scope.

## Capture

Use the repository's pinned official Godot, Compatibility/OpenGL, and its existing imported assets.
The historical capture recipes used **4.8-beta1**; R5's narrow headless schedule check used the current
**4.8-beta2**. These instructions and that test do not establish a new paired rendered trailer qualification.
Run `prepare_runtime.ps1` first. It creates `tmp/trailer/runtime/app` with a copied project configuration
whose startup viewport is 1920×1080. Its directories are junctions to the working repository: this is
an isolated capture configuration, **not a frozen source checkout**. Do not recursively delete its
junction targets. Retain the source identities with each production export.

`render_flights.ps1` captures the six ordinary fixed-wing shots serially. The flight driver supplies
pilot commands through the real session and observes the resulting state; it does not keyframe a
flight trajectory. `capture_vehicles.gd` uses the production application routes and normal keyboard
events for the helicopter and both cars. Keep captures focused: the production app can pause on
focus loss. A successful process exit alone is insufficient; inspect the capture manifest and logs.

Launch real-session captures with `--fixed-fps 60 --write-movie <absolute.avi>` and the isolated
project. Godot initializes the movie writer before a script can change window dimensions, so a
later `root.size` assignment or `--resolution` alone does not establish native 1080p recording.
Movie Maker provides synchronized 48 kHz PCM audio. Trim the recorded startup frames using each
manifest, not one shared offset: the accepted flight captures have 3 lead frames; vehicle routes
have their own measured offsets.

`capture_flight.gd --director-script=<absolute.gd>` selects a shot-specific command/camera driver.
The capture manifest retains that path, resolved world conditions and native lighting settings.
`extra_rolls_director.gd` supplies normal pilot commands for the six-second roll sequence and
records aircraft attitude, inputs and framing. `lumber_dusk_director.gd` changes only the camera
for a closer front-quarter sunset view. Its accepted take uses native field lighting with
`--time=21:51` (the world's reference location/date, not the computer's local timezone).
Use `--movie-only` with Movie Maker and inspect extracted AVI frames; optional viewport PNGs
can inherit a decorated window's client size even when Movie Maker records native 1920×1080.
Create the `--write-movie` parent directory before launching Godot: Movie Maker opens its file
before the capture script runs, so the script's output-directory creation is too late for that file.

**Mobile renderer:** production worlds and the magnifier require HDR viewport precision at night.
The pinned engine's RGBAH Movie Maker conversion writes incorrect pixels, so this harness rejects
Mobile `--write-movie` captures. Omit `--write-movie` and `--movie-only`, keep `--fixed-fps 60`, and
capture the PNG sequence instead. PNG readback is converted from linear HDR to sRGB before
8-bit quantization; it is not an artistic brightness adjustment. Encode a complete sequence with
the existing FFmpeg: `ffmpeg -framerate 60 -i frame_%05d.png -c:v libx264 -crf 18 -pix_fmt yuv420p review.mp4`.
Do not use `--sample-every` when creating a continuous movie. The manifest records root/inset HDR
flags and PNG color space. Sparse PNG captures are inspection samples, not full motion-video proof.

For RGB acceptance captures, `capture_flight.gd --lighting-preset=<id>` freezes an ordinary
Workshop trial from the chosen stock aircraft and built-in preset (`classic_rc`, `night_radian`,
`neon_rgb`, `night_aerobatics`, `festival`, `custom`). It does not save a build or modify physics.
Pass `--time= --time_of_day=night` to the capture process for the existing moonlit world, with the
date/place inputs and actual readback retained as above. `--shot=lighting-pass`
uses neutral flight controls with the existing trimmed throttle plus 0.08 and a moving close camera;
`--shot=lighting-pilot` uses the same controls with the production pilot camera, auto-zoom off and
the magnifier on. No previously recorded `.orfl` tape is replayed by these shots.

Select either existing world with `--landscape=club_field|green_paradise` (default `club_field`).
The harness validates the catalog ID and passes it to Main's normal landscape loader. Its manifest
records the requested/resolved ID, actual field path and field-file hash. Keep the same landscape
for paired cost or preset comparisons; a Green Paradise run cannot establish Club scenery cost.

Lighting trials have **no smoke by default**: `--smoke-pump=on` cannot activate an empty profile.
Add `--lighting-smoke=stock` to include the aircraft's existing authored stock source/show outlets
in either a preset or custom lighting capture. The harness freezes the ordinary Workshop profile
and verifies identical physical trial identity/data before and after adding smoke. Unsupported
aircraft refuse the request; no outlet or smoke source is inferred. `--lighting-smoke=off` is the
default. The manifest records the resolved stock preset and production smoke allocation/status;
RGB frame records expose it as `smoke_effects` (the older `smoke` field describes legacy exhaust).

The real-time mode also accepts this explicit stock-smoke workload and samples its production
status/allocation once per second beside the RGB counters. Compare OFF/Classic/Festival with
the **same** smoke option; the option changes presentation identity, not physical identity.
The default `--lighting-flight=workshop` route freezes the same detached trial used by Workshop;
companion options remain unavailable there. For the normal stock-aircraft workload, use
`--lighting-flight=normal --lighting-preset=festival --lighting-smoke=stock` and optionally
`--companions=3 --companions-seed=1`. Normal mode admits the six immutable choices (including
OFF), requires a preset, and rejects custom profile files. Both routes default smoke to `off`.
The harness starts ordinary Main, preserves its companion admission, then installs the approved
render rig through the existing API. Main owns its clock, mode, magnifier tags, resets and disposal.
Tick/time/float64 state/aux are checked around installation; this instantaneous guard does not
replace matched-flight physics evidence.

The manifest records the route, applied lighting profile hash, smoke profile/status and actual
companion counts/source identity. Missing/faulted/crashed companions invalidate the requested
workload at startup, every observed frame and completion. Stock smoke must resolve to a live
production renderer; unsupported aircraft fail explicitly. `--companions-record` remains refused;
use the dedicated companion recorder separately. A current qualification mismatch fails through
Main's ordinary admission and leaves an incomplete manifest. Never re-pin accepted profiles to
make a lighting measurement run. A full companion/field/smoke qualification still requires valid
companion source acceptance and its own uncontended timing evidence.

For a custom Workshop lighting draft, `--lighting-profile=<absolute.json>` accepts one bounded
data-only `openrc-aircraft-lighting` v1 profile (at most `LightingProfile.MAX_PROFILE_BYTES`).
The existing LightingProfile validator and `Trial.freeze()` build the detached Workshop trial;
the manifest records the input file SHA-256 and frozen Workshop presentation identity. This option
is mutually exclusive with `--lighting-preset` and is offline-capture only; `--frametimes` remains
preset-only. For a moving two-roll trail check, use the existing Extra director with
`--aircraft=gp-extra-300s-60 --director-script=<absolute path to extra_rolls_director.gd>
--shot=extra-roll --seconds=6`. The focused profile check can optionally write its admitted Night
Aerobatics trail fixture with `--trail-profile-out=<new absolute path>`; see
[`test_lighting_capture_profile.gd`](test_lighting_capture_profile.gd). The capture refuses an
input profile path that aliases its output `manifest.json`.

For full-airframe roll inspection, use that same Extra director with
`--shot=extra-roll-inspection --seconds=6`. It preserves the flight commands and moves the
camera rail 1.7 times farther away; the original `extra-roll` trailer framing is unchanged.
Each record includes `camera.inspection_framing` and the existing projected mesh-AABB bounds.
Those conservative bounds support a framing check; they are not measured lit-pixel coverage,
wing span or pilot readability. Keep source clips and inspect the complete motion as well.

For a continuous ground/departure lighting take, use
`--aircraft=jensen-das-ugly-stik-60 --start=runway --shot=lighting-takeoff --seconds=12`
with `--director-script=<absolute path to takeoff_director.gd>` and a lighting preset/profile.
This adapter reuses `app/scenery/takeoff_pilot.gd` through production Main: idle, throttle ramp,
rotation and climb, with ordinary pilot commands and a close chase camera. It is an estimated
Stik test scenario, not a general autopilot or an approach controller. Other aircraft, shots and
airborne starts are refused. Both catalog landscapes remain available.

Its `runway_departure` fields describe the accepted tick endpoint, explicitly labeled with
`state_sample` and `state_tick`; the base frame's visual pose remains interpolated. Records retain
pilot phase/time, speed, altitude, heading error, gear compression/support/clearance, hull contact
and the pilot-source hash. Wheel support uses positive gear compression; hull contact is a separate
crash predicate. Generic capture completion does not certify liftoff: check the recorded wheel
clearance, phase progression and advancing climb alongside the source movie.

For a synthetic-entry approach lighting take, use
`--aircraft=jensen-das-ugly-stik-60 --start=airborne --shot=lighting-approach --seconds=12`
with `--director-script=<absolute path to approach_director.gd>`. This adapter reuses
`app/sim/landing_maneuver.gd`, limited to its calm, wash-off Stik condition. It stages the
existing test's eastbound entry at 12 m/s and 6 m CG altitude, 94 m before the runway end,
then resets once before capture and delegates all subsequent motion to the live session.
The fixture selects reference-speed trim, sets altitude before solving it, and verifies that
reset preserved the exact declared state. Unsupported starts, aircraft and weather are refused.

The first frame's `approach_fixture` records initial state, solved trims and controller/session
source hashes. `continuous_from_runway=false` explicitly distinguishes this fixture from a
complete circuit. Per-frame/tick `approach` observations retain accepted endpoint phase,
speed, CG sink/height, gear support, minimum wheel-reference runway margin and maximum
wheel-reference sink including body rotation. These endpoints are not the interpolated visual
pose; the first image follows the initial reset by several accepted ticks. Hull contact remains
separate from wheel support. The 12-second take covers approach, flare and early rollout;
it does not prove a stopped or physically validated landing. Report the existing landing test's
0.5 m margin separately from actual runway containment, and retain failures rather than
retuning the controller or moving the entry to hide them.

An external director may expose `configuration_error() -> String`. A nonempty result after
`configure()` rejects the capture before the director enters the scene, writes a zero-frame
incomplete manifest and uses the normal scene/audio teardown. Directors should validate before
changing input/camera state. Existing directors without this optional method retain their route.

Each RGB frame records the actual rig allocation counters and world exposure. Pilot captures also record the visible
inset's dimensions, camera and AA mode. The main view uses 4× MSAA; the production inset uses 2×.
The manifest retains physical/presentation trial identities and capture/director/main/registry hashes.
The prepared runtime uses source junctions; those hashes do not make a shared checkout immutable.
These are offline moving-image checks,
not real-time GPU benchmarks or pilot acceptance. Respect the renderer's distance/quality limits:
the active pilot magnifier can improve aircraft-specific VFX birth detail and distance fading when
its projected view is more useful, while fixed scene-wide grant caps and main-view spill distance
rules remain unchanged. Every `--lighting-preset` or `--lighting-profile` capture, including a
custom director such as `extra_rolls_director.gd`, receives live RGB allocation and world-exposure
fields from the harness. Its director must append
exactly one record for the current frame and simulation tick; missing or inconsistent evidence
fails the capture. The existing Extra director uses `--shot=extra-roll --seconds=6` for its ordinary
two-roll maneuver, so it can inspect `--lighting-preset=night_aerobatics` without a second controller.
Lighting shots and all explicit lighting-preset/profile captures reject pauses, faults, crashes or a stalled tick counter, retaining an incomplete
manifest with the reason. This includes the simulator's normal pause on focus loss; a rendered
movie with repeated frozen frames is not a completed moving-flight take.

The capture disposes its director and production scene before exit, then observes a post-stop audio
mix through the supported mix-age clock and permits a subsequent main-loop cleanup. A two-second
watchdog fails the command and marks the manifest incomplete if teardown is not observed; elapsed
time alone cannot establish success. `FLIGHT_CAPTURE_AUDIO_DRAIN` records observed frames/wall time.
Cleanup frame count is variable (`movie_writer_cleanup_frames_expected = -1`). Retain measured
AVI frame counts rather than assuming every encoded frame belongs to the requested flight interval.
Unmodified AVI is the source; an optional
MP4 review copy must retain its own identity and must not be used for source-pixel comparisons.

### Real-time lighting measurements

The same `capture_flight.gd` accepts `--frametimes=<new absolute JSON path>` to run a native
director-controlled flight through Main's existing `FrameSamples` and `FrameDiagnostics` collectors.
It uses the built-in `lighting-pass` or `lighting-pilot` shot, requires a lighting preset, and also
accepts `--lighting-preset=off` as an explicitly disabled presentation profile. `--lighting-quality`
selects `low`, `standard` (default), or `high` without saving user preferences. Warmup defaults to
10 seconds and collection to 60 seconds; `--warmup` and `--t` use the existing collector bounds.
The FW-RGB-13 acceptance protocol requires an explicit **30-second warmup** and at least
60 measured seconds; the shorter default is useful for workload checks only.

For a **separate workload audit**, add `--lighting-workload-audit=on` to that same real-time
command. It observes RGB counters after every presented frame, including warmup, and retains
bounded maxima with first peak tick/frame/time, positive-frame counts and rising edges. This
catches brief Festival events that can fall between the ordinary one-second snapshots. The
manifest records the helper source hash and cumulative audit observer time, and explicitly marks
the run **ineligible for timing qualification**. Keep this audit's command, source, camera and
profile matched to the timing set, then omit the option (default `off`) for the timed repeats.
Never subtract observer time to manufacture corrected frame timings. Counts distinguish CPU live
states from GPU capacity; they do not prove visible pixels, field-light overlap, smoke allocation
peaks or companion coverage. The existing smoke snapshots remain once per second. A missing rig,
invalid metric, skipped observation index, reversed clock or tick invalidates the audit.

Run `prepare_runtime.ps1` after changing root application files such as `main.gd`: those files
are copies, while the runtime's directories are junctions. For reproducible comparisons, prepare
from an isolated source snapshot and retain its identities. Complete the [native Windows setup](../../docs/TOOLS.md#developer-setup)
to verify the pinned engine and set `$GodotWindows`. Use a fresh output/profile for each run:

```powershell
$RgbRun = Join-Path $PWD 'tmp/rgb-performance-festival-new'
$env:APPDATA = Join-Path $RgbRun 'profile'
python tools/godot/run_checked.py --label rgb-performance-festival --warnings-as-errors --timeout 180 -- $GodotWindows --path tmp/trailer/runtime/app --audio-driver Dummy --rendering-method gl_compatibility --fullscreen --disable-vsync --max-fps 0 --script "$PWD/tools/trailer/capture_flight.gd" -- "--out-dir=$RgbRun" "--frametimes=$RgbRun/frametimes.json" --lighting-preset=festival --lighting-quality=standard --time= --time_of_day=night --time_scale=0 --shot=lighting-pass --warmup=30 --t=60
```

This mode performs no image readback or movie encoding, and disables the director's full tick/frame
record arrays. Main retains its normal per-frame timing, GPU and resource metrics; the harness
samples RGB budgets at most once per wall second. These are **instrumented** measurements; retain
the diagnostic observer cost. The frame report uses `route=director-flight`, since ordinary manual
input is disabled while the director supplies commands. The companion manifest pins the frame
report and Workshop physical/presentation identities. Its `seconds` includes the harness loop and
warmup; use the frame report's `actual_sample_s` for the measurement interval. The two output paths
must differ. `complete` records successful collection and continuous flight, not hardware acceptance.

Native 1920×1080 is checked at runtime. Pauses, faults, crashes, backward ticks or more than 250 ms
without tick progress reject the run, including during warmup. Normal repeated ticks between 240 Hz
simulation steps are allowed at uncapped render rates. Movie Maker is rejected through
`Engine.get_write_movie_path()`. **Also verify the checked runner's full command contains no
`--fixed-fps`: Godot removes processed engine flags from `OS.get_cmdline_args()`, so the script
cannot certify their absence.** [Godot OS API](https://docs.godotengine.org/en/stable/classes/class_os.html#class-os-method-get-cmdline-args),
[Engine movie path](https://docs.godotengine.org/en/stable/classes/class_engine.html#class-engine-method-get-write-movie-path).

Reduce each report with the existing [frame diagnosis tool](../../research/performance/README.md#cpu-gpu-and-memory-diagnosis),
using its exact checked engine log path. Compare OFF, Classic and Festival with the same aircraft,
source snapshot, camera, quality, world, resolution and command program; retain at least three
repeats per case and alternate their order. Run without competing Godot/Blender jobs or other
heavy workloads; discard a run if another task starts. A short smoke test, a valid reducer result,
or one full run cannot establish tier budgets, fleet worst cases or pilot readability. The manifest
leaves qualification explicitly unverified until the command, contention and acceptance evidence
are reviewed. The director's common inputs/physical identity do not constitute an exact ORFL replay.

`capture_formation.gd` renders 420 PNGs using the production Stik models, field, smoke and propeller
blur. Four render actors follow authored paths. Its manifest records camera framing and separation.
It deliberately has no simulation session and is always labeled as a cinematic formation in the edit.

## Edit and rebuild

The export folder contains `timeline.json`, `sources/`, `evidence/`, `licenses/`, and an `editor/`
snapshot. Source paths in the timeline are relative to that JSON. Each shot specifies source start,
exact frame count, game-audio source/gain, and English graphics. Duration is the sum of shot frames
divided by 60; revision 6 and the current refresh contain 3,480 frames. Older one-minute manifests remain supported.
The formation is stored as a lossless FFV1 source; ordinary takes retain their original MJPEG/PCM AVI.

The tested editor uses Python, **Pillow 12.3.0** and **FFmpeg/ffprobe 9.0.2 essentials**. Barlow Condensed
fonts and their SIL Open Font License are retained under `assets/fonts/`. No code-video framework,
paid music, generative-video service, or additional skill installation is required.

```powershell
python tools/trailer/assemble.py --manifest '<export>/timeline.json' `
  --ffmpeg '<ffmpeg.exe>' --ffprobe '<ffprobe.exe>' `
  --out '<export>' --work 'tmp/trailer/edit'
```

The editor preserves normal-speed simulation footage, applies a restrained grade, and adds titles.
For selected HUD-free flights, `remove_empty_ui_marker` removes only the empty 20×16 panel left in
the upper-left corner by the current UI. It never removes report qualifications or flight data.
The control/report shots keep their native UI. The disclosed formation uses a crossfaded engine
bed from the captured Stik. Music remains separate and replaceable.

Revision 2 opens with the full formation and uses manifest-level constant `music_gain` / `game_gain`
settings. No music reductions depend on obsolete scene timestamps. The music renderer
`audio_pipeline/revise_music.py` analyzes Uprising and produces a continuous 60-second cue with
a mild tempo adjustment, startup de-click and final one-beat fade. Its measured environment uses
NumPy **2.4.6** and Matplotlib **3.11.1**. Preserve `analysis.json` and the cue hash: onset proximity
and a fitted pulse do not establish subjective musical phrasing or a listening review.

Revision 3 retains that exact music stem. It opens with source seconds 2–7 of the formation and
gives the Extra six seconds at 13–19 s for two continuous rolls with a climbing exit. The Turbo Lumber Evolution
twilight insert remains at 22–25 s and bypasses the generic grade to preserve native sunset color.
The current [revision evidence](history/revision-3-2026-10-17.md)
records the accepted takes, measurement limits and output identity.

Revision 4 replaces only the 34–38 s MONSTER CAR 2 insert with a real ramp jump.
`capture_car_jump.gd` uses the production ground activity, supported `track_start` spawn and ordinary
accelerator input, with a side-quarter tracking camera. The accepted source has a measured +3 frame
offset between saved previews and AVI frames; its four surplus AVI frames are not all startup frames.
Use the retained frame-match evidence and timeline trim, not the original estimated offset.
The [revision-4 evidence](history/revision-4-2026-10-17.md) records the
launch, airborne interval, native landing and alignment to the unchanged score.

Revision 5 adds cinematic feature cards through each shot's `features` array. Each cue has
`headline` (one or two lines), optional `kicker` and `detail`, local `start`/`end` times,
and optional `xy`/`size`. Text bounds must fit the title-safe upper frame. A negative
start carries a card from the preceding shot without replaying its entrance; an end
beyond the shot duration preserves it through the cut. `graphics.compact` moves vehicle
labels to the lower right and the persistent formation disclosure to the lower left.
The [revision-5 evidence](history/revision-5-2026-10-17.md)
owns the feature wording, claim audit and cue sheet. It retains revision 4's media trims.

Revision 6 removes the reset/retry insert and the reset frames hidden at the end of the report
source. The clean report preserves source frames 0–175 and holds frame 175 for 14 additional
frames, then passes directly to the end card. `fade_in_frames` and `fade_out_frames` apply after
all graphics, allowing a short dip to black without leaving a title floating over black.
The last fade-out frame reaches black. The title card begins at 54 2/3 seconds; the film ends
at 58 seconds. See the [ending evidence](history/revision-6-2026-10-17.md).
`output_filename` can name the export; otherwise the editor derives its duration in the filename.
Supply a music stem with the corresponding duration and intended ending fade.

The 2026-10-21 refresh reruns every simulator picture scene and the formation on the current source tree, retaining revision 6's 58-second timeline. The current crash happens later than the old take; derive its approach, impact and report cuts from the new capture instead of copying old source offsets. Detect the report's first visible and first reset frames in the decoded AVI before making the clean FFV1 source. The [refresh evidence](history/refresh-2026-10-21.md) records the accepted boundaries and delivery.

TRA-09 (revision 8) adds presentation-only options. `capture_formation.gd --mix` renders five distinct
airframes with colored show-smoke tints (600 frames, still labeled cinematic). `capture_flight.gd` accepts
`--workshop-scale=<ratio>` (with a lighting preset; freezes the ordinary Workshop `virtual_similarity_v1`
recipe) and `--livery=<id>`. `flight_director.gd` adds `corsair-pass`, `x8-pass`, `mini-pass`, `giant-pass`,
`companions` (frames the first live AI companion and its nearest neighbor) and `corsair-roll`: wings-level
altitude hold at full throttle for 9 s, then full aileron held. Identical inputs give the same flight for every
livery, so the edit can cut between livery takes on one clock. `assemble.py` reads an optional
`end_card_detail` line and `video_description`. A timeline with `"style": "crystal"` renders cues with
`crystal_titles.py`: animated titles in the interface's green palette. Cue keys `align: "center"`,
`lower: true` (no scrim; lower safe area) and `credit` serve the end card. `capture_brand.gd` renders the
production brand intro as PNG frames for a `frames` shot. `capture_flight.gd` now detaches any connected gamepad/radio from the session after
startup (`FLIGHT_CAPTURE_CONTROLLER_DETACHED`): a desk controller otherwise froze takes at tick 3 while the
manifest still read `complete`. Check that the logged tick advances, not only `complete`. The same tick-3 pause
also occurs intermittently with no controller attached (two of eight TRA-10 revision 9.3 takes); an identical
rerun advances, so retry when `FLIGHT_CAPTURE_FRAME 60` still logs `tick=3`.

TRA-10 (revision 9) adds the shot `corsair-orbit`. It is a low pass at `--alt`, with full-throttle altitude hold
(climb damping and integral trim) and a light left bank, while the camera makes one eased 360° orbit in the
heading frame. Run it with `--wind-speed=0 --gust-speed=0 --gust-up=0` so the air is calm.

`--livery-cycle=a,b,... --livery-from=<s> --livery-every=<s>` swaps the visual paint scheme in flight. It only
replaces `MeshInstance3D` resources from each livery GLB of the same airframe, never physics. Every frame record
carries `presented_livery`; check `meshes_swapped` there.

Revision 9.4 splits the helicopter into two shots:

- `capture_hx700_mechanism.gd` films the advanced HX-700 inspection mechanism: servos, swash, nine rods and grips.
  - Scripted demand: collective rise, a 7° cyclic circle inside the 10° ring, then a tail kick.
  - Presentation: canopy hidden, imported materials, rotor at the inspector's 12 rpm. A macro camera stays under the
    blade plane.
  - It is presentation-only inspection kinematics, not the flight session. The manifest counts rejected steps
    (must be 0).
- `capture_vehicles.gd --vehicle=xcell-60-research --heli-shot=flight` records 7 s of the playable route.
  - Keyboard input: forward cyclic, a right bank, then a flare.
  - Each frame sets the production orbit boom at a fixed angle to the nose. It sweeps from a front quarter to
    the side, closing from 3.4 m to 2.3 m.
  - Without the flag, the original hover-turn shot is unchanged.

Revision 9.6 adds `capture_formation.gd --sizes`, which writes 480 PNG frames.

- Three Ugly Stiks at the Workshop's Giant, Original and Tiny sizes (500 %, 100 %, 10 %) fly line abreast at one depth, with tight wingtip gaps.
- A near-frontal camera starts wide on all three, then closes to 1.9 m between the Original's wingtip and the Tiny.
- The models are presentation-scaled with no smoke. The scene is labeled cinematic choreography, not Workshop flight physics.
- Encode the frames losslessly: `ffmpeg -framerate 60 -i %05d.png -c:v ffv1 -level 3 -pix_fmt bgr0 sizes-trio.mkv`.

Crystal cues accept optional `entrance_s`, `kicker_size`, `detail_size`, `scrim` and `shadow` (drop-shadow alpha). A shot's `grade` may be an FFmpeg filter string instead of true/false. Without these keys, the
cues render exactly as in v8.

Two capture options serve widget shots:

- `capture_flight.gd --overlay-preset=<id>` shows a production widget preset on any shot, for example `player`, `instruments` or `cockpit` (the classic dials). The manifest records `overlay_preset_applied`.
- `--look-drop=<m>` lowers the director's look target, so the aircraft sits higher in frame, clear of bottom-centre dials. It is presentation only, and 0 (the default) leaves every existing take unchanged.

`corsair_deck_director.gd` (`--director-script`, `--shot=corsair-deck --start=runway`) films the F4U from parked to climb-out. It uses only the production pilot actions and normal stick and throttle:

- **Actions:** wing fold [O], canopy [U], flaps, and gear.
  - Gear goes up through `set_gear_down(false)`, retried while airborne. A [G] toggle retry would cycle the gear back down, because `gear_state()` reads the solver one tick late.
  - Requests are admitted only for the duration of each call, because the director disables live devices.
- **Camera:** a low orbit around the parked aircraft that becomes an orbiting chase through the takeoff.
- **Evidence:** events print as `DECK_EVENT`.
- **Pause retry:** the intermittent pause can also strike mid-take (one froze at 18.4 s). Retry when the manifest ends with `simulation_paused`.

Revision 9.7 adds placement and tracking keys:

- `align: "right"` ends the block at the right title-safe margin.
- `low: true` lets a scrimmed cue sit in the lower frame, down to the 10 % title-safe bottom margin.
- A cue with `callouts` draws tags pinned to tracked screen points: `[{label, value, track: [[x, y, clear], ...], below}]`, one track row per shot frame.
  - The leader starts `clear` px from the point, so it never covers the subject.
  - Tags fade in from `start` and fade near the title-safe edges.
  - Use points the capture recorded, such as the `--sizes` manifest's `poses[].screen` (`camera.unproject_position`). Image shots accept `zoom: {center: [x, y], to: <factor>}`, an eased push-in.
`capture_brand.gd --frames=600` gives the longer end card.

Output checks cover resolution, 60 fps, the manifest's frame count/duration, full decode and decoded AAC true peak.
`render-manifest.json` retains source/output hashes and audio measurements. These checks do not
replace listening review, prove physical realism, or establish exact replay equivalence.

For a localized edit, translate the timeline's feature text, callout labels and
`video_description`; translate `end_card_detail` when using a generated still end card.
`graphics.cinematic_label` replaces the formation disclosure text;
top-level `title` and `metadata_comment` set MP4 metadata. The source footage can retain
in-simulator UI in its original language; state that limit in the localized delivery.

Keep `VIDEO-DESCRIPTION.txt` with the film: it includes the required Scott Buckley music attribution,
license link, edit note and formation disclosure. Delivery does not upload or publish the film.
