# Guaro3d Twin Porter source pipeline

The [integration plan](../../docs/plans/guaro3d-twin-porter.md) owns the
experimental RC design, its equivalent propulsion limits and open acceptance
gates. The [source record](../../assets/aircraft/guaro3d-twin-porter/README.md)
credits Luis Fernando Corado Granadillo (guaro3d). At intake the asset terms
were unknown. The [asset register](../../ASSET-LICENSES.md#aircraft-and-vehicle-resources)
records the later, limited permission for v0.5.0 distribution, including the
tracked reduced GLBs and GitHub source archives. Broader uses remain unresolved.

## Source and game conversion

The original `PC-6 Twin Porter 1 48.obj` has SHA-256
`d4834593e89a067e459ec12b512456618d99a2aa576e61f5214853ed564b5135` and
154,828,680 bytes. It remains outside Git. Its 40 source groups and inspection
counts are in the [manifest](../../assets/aircraft/guaro3d-twin-porter/source-manifest.json).
The source units and referenced material library were not supplied.

The tracked neutral inspection reduction has SHA-256
`9378c5e1b312b1032f8dc646d212a3a4ac10d6b2c984c6d8890688f728ae2da1`. A
game-input reduction removes exact duplicate `Body673` / `Body1:15` faces before
decimation; it has SHA-256
`98d7ba15cb10cbb9a83384addb36c5dff9b4976c892073f721c799247a583168`.
[`build_game_visual.py`](build_game_visual.py) clips the ailerons to the modeled
outboard span, leaving inboard aft panels and wingtip caps fixed, and separates
the tail tire from its fixed fork. The source mirrors the right propeller; the
script replaces it with a copy of the left one, because one drive turns both the
same way. It adds estimated pivots and section tags and
produces the 147,490-triangle game GLB. Its SHA-256 is
`e5de9f48b8f5bc68aa449c2706350738355ce668caeedb455de8f212ccfdf02f`.
These operations preserve the source UVs. They overlap and repeat, so the skin
kit's three OpenRC 512×512 flat-color paint bases support repeated patterns,
not independent marks everywhere. The missing author material is not recreated.

The chosen uniform conversion gives a 1.60 m RC span; it is not evidence of the
source's units or a physical aircraft's scale. The geometry metadata records the
datum and exact source, revision, pivots and limitations. Two visual
three-blade propellers use separate pivots but follow one virtual drive.

## Reproduce and check

Use Python 3.12 and the pinned Blender 5.2.2 on a native supported host. Keep
the original immutable and use a fresh scratch output/profile on `F:` on the
owner's workstation. Commands run from the repository root. Substitute the
source and tool paths. The visual generator writes a new directory and refuses
to overwrite existing evidence.

```powershell
$TwinSource = 'path/to/PC-6 Twin Porter 1 48.obj'
$TwinPython = 'path/to/python.exe'
$TwinBlender = 'path/to/blender.exe'
$GodotWindows = (Resolve-Path '.tools/Godot_v4.8-beta2_win64_console.exe').Path
$TwinOut = 'F:/OpenRC/twin-porter-new'
New-Item -ItemType Directory -Path $TwinOut
$env:TEMP = $TwinOut
$env:TMP = $TwinOut
$env:PYTHONDONTWRITEBYTECODE = '1'
$env:BLENDER_USER_CONFIG = "$TwinOut/profile/config"
$env:BLENDER_USER_SCRIPTS = "$TwinOut/profile/scripts"
$env:BLENDER_USER_EXTENSIONS = "$TwinOut/profile/extensions"
& $TwinPython research/guaro3d-twin-porter/test_inspect_source.py
& $TwinPython research/guaro3d-twin-porter/inspect_source.py --source $TwinSource --out "$TwinOut/source.json"
& $TwinPython research/guaro3d-twin-porter/measure_geometry.py --source $TwinSource --out "$TwinOut/envelopes.json"
& $TwinPython research/guaro3d-twin-porter/measure_planform.py --source $TwinSource --out "$TwinOut/planform.json"
& $TwinBlender --background --factory-startup --python-exit-code 1 --python research/guaro3d-twin-porter/build_visual.py -- --source $TwinSource --out "$TwinOut/game-input" --deduplicate-overlap
& $TwinPython research/guaro3d-twin-porter/build_game_visual.py --check
& $TwinPython research/guaro3d-twin-porter/build_aircraft.py --check
& $TwinPython research/guaro3d-twin-porter/build_wheel_profile.py --check
```

Compare the new `game-input/guaro3d-twin-porter-inspection.glb` with the tracked
game-input hash before substituting it; a mismatch requires investigation. The
game generator reads the tracked reduced input. Regenerate model, customization
and Workshop records in the [model package sequence](../../docs/aircraft/model-packages.md#regenerate-and-verify)
when their inputs change. Follow the [skin-kit workflow](../../tools/skins/README.md)
for the separately generated starter. Engine checks use the configured test pool
or the checked runner with applicable host admission.

The [planform reducer](measure_planform.py) checks the OBJ hash twice, unions
the selected XZ triangle intervals and compares 3,200 with 6,400 midpoint
stations. It unions an explicitly estimated center fill and rounds the latter
result, 0.31943987 m², to the installed 0.31944 m² reference area. This is not
an aerodynamic measurement. The installed inventory totals 2.0448 kg, including
one 4S 3200 mAh class pack. Its motor-class and propeller estimates, including
[BA-2814-600 specifications](https://innov8tivedesigns.com/pub/propcharts/BA2814-600-Specs.htm)
and the [UIUC three-blade donor data](https://m-selig.ae.illinois.edu/props/volume-2/data/da4052_9x6.75_3b_1084ga_5041.txt),
are recorded in [build_aircraft.py](build_aircraft.py); the larger propeller's
coefficients and RPM/Reynolds behavior are extrapolations.
The BA-2814-600 sample supplies 610 rpm/V and 0.792 A no-load current at
14.8 V per motor. The parallel equivalent uses 0.072 Ω resistance and 1.584 A
no-load current; the 0.144 Ω per-motor resistance used as a DC port proxy is an
unverified interpretation of the [published phase resistance](https://innov8tivedesigns.com/badass-2814-600kv-brushless-motor.html).
The installed reference start speed is 13.0 m/s, not a measured aircraft value.

## Ground balance — 4 December 2026

GTP-07 moves the estimated battery centre 125.0 mm aft, from source station
z 68.75 to z 42.25 (`BATTERY_STATION` in [build_aircraft.py](build_aircraft.py)):
from a forward bay to the cabin floor under the wing leading edge. Its height
and every other input are unchanged; the generator recomputes mass properties,
CG-dependent derivatives, gear load shares and the thrust-line offset. The fit
of a 4S 3200 mAh class pack there is not verified.

Before, `test_prop_strike` found a propeller strike 1.07 s into a full-throttle
runway run. The model's static thrust (about 33 N for both propellers, consistent
with the BA-2814-600 4S data for 12-inch three-blade propellers) acts 0.053 m
above the CG, against main wheels only 0.100 m ahead of it. The tail rose at
1–5 m/s and the aircraft nosed over to −27° with any held elevator. The outboard
propellers do not blow the tail, so the elevator cannot prevent this. Geometry,
propellers, thrust and gear match their sources; the CG was the estimate.

| Quantity | Before | After |
| --- | ---: | ---: |
| CG aft of wing LE | 60.6 mm (27.7% MAC) | 80.8 mm (37.8% MAC) |
| Neutral point aft of wing LE | 106.3 mm (50.6% MAC) | unchanged |
| Static margin | 22.9% of mean chord | 12.8% |
| Main wheels ahead of CG | 100 mm | 120 mm |

The static margin is (x_NP − x_CG) / c, with x_NP = x_ARP − (Cma / CLa)·c from the
model's own coefficients about its aerodynamic reference point and c = 0.19965 m.
The same formula gives 11.6–14.6% for the F4U and both Extra 300s and 7.5% for
the P-51; other fleet data may use different reference conventions.

Full throttle in one step from the runway start, GDScript reference backend,
ideal bus, 480 ticks (minimum propeller-disc clearance / maximum nose-down pitch):

| Battery aft | Elevator −0.3 | Neutral | +0.3 |
| --- | --- | --- | --- |
| 0 mm (before) | strike at tick 172, −27.0° | strike at 187, −27.4° | strike at 218, −27.2° |
| 75 mm | strike at 228, −27.0° | 55 mm, −11.9° | 76 mm, −6.8° |
| 100 mm | 32 mm, −20.1° | 66 mm, −9.3° | 82 mm, −5.1° |
| **125 mm (chosen)** | **40 mm, −16.8°** | **73 mm, −7.3°** | **87 mm, −3.6°** |
| 150 mm | 51 mm, −14.0° | 79 mm, −5.7° | 92 mm, −2.4° |

At elevator −0.3 the strike boundary lies between 75 and 85 mm (85 mm clears by
2 mm), so 40–50 mm of battery travel (6.5–8 mm of CG) remains before a strike;
with neutral elevator it lies between 25 and 50 mm. The finite-pack variant at
125 mm clears by 30 / 73 / 87 mm. Clearance at rest stays 129 mm.

The `ft-card-v5` trim, stall, maximum-speed, roll, pitch, climb, modes,
hands-off, takeoff and landing cases stayed valid for both power sources:

| Simulated result | Before | After |
| --- | --- | --- |
| Power-off stall (ideal / pack) | 9.48 / 9.48 m/s | 9.33 / 9.33 m/s |
| Power-on stall, 50% throttle (ideal / pack) | 9.67 / 9.88 m/s | 9.41 / 9.29 m/s |
| Maximum level speed (ideal / pack) | 26.9 / 28.0 m/s | 26.8 / 27.9 m/s |
| Full-aileron roll at start speed (both) | 286 °/s | 281 °/s |
| Elevator stick to trim at 1.0 / 1.5 × stall (both) | 0.41 / 0.17 | 0.25 / 0.10 |
| Short period at start speed (ideal) | 1.53 Hz, ζ 0.64 | 1.36 Hz, ζ 0.73 |
| Phugoid at start speed (ideal) | 5.3 s, ζ 0.30 | 5.0 s, ζ 0.26 |
| Takeoff liftoff / ground roll (ideal) | 16.1 m/s / 12.8 m | 16.2 m/s / 12.8 m |
| Landing sink / rollout, no bounce (ideal) | 0.44 m/s / 25.6 m | 0.59 m/s / 25.4 m |

The aft CG needs less up-elevator and pitches more readily: the 0.8 Vmax pull
reached 20.7° instead of 12.9° angle of attack, and the 50%-power stall now
drops a wing (53° bank) instead of mushing at the elevator limit. These are
predictions from estimated data, not physical validation or pilot acceptance.
The battery position, real CG and ground handling need a built model or flight
logs. Native parity of the regenerated data remains to be run.

## Presentation efficiency — 30 November 2026

GTP-06 reduces dictionary updates during polar coverage measurement and indexes
the generated blur discs after normal generation. Each material band keeps its
triangle order, positions, normals and vertex colors. The stock GLB, model
manifest, customization slots, Workshop descriptor and physics inputs retain
their previous identities. Lossless GLB compaction was rejected because a new
manifest would invalidate existing saved Workshop variants; appearance rebind
cannot migrate that model pin.

The [optimization evidence](optimization-2026-11-30.json) retains source hashes,
raw component samples, checked-run receipts and capture hashes. For each of the
two Twin Porter rotors:

| Generated disc | Before | Indexed |
| --- | ---: | ---: |
| Vertices | 12,528 | 2,190 |
| Indices | 0 | 12,528 |
| Triangles | 4,176 | 4,176 |
| Logical position/normal/color/index array bytes | 501,120 | 137,712 |

These are 82.5% fewer vertices and 72.5% fewer logical array bytes, including
the new index buffer. They are not measurements of actual RAM, VRAM or frame
rate. On Windows/Ryzen 9 5900X with pinned Godot 4.8-beta2, the median of six
warm attachment samples was 182.933 ms before, 179.449 ms with span aggregation
only and 179.402 ms with both changes. The first of seven samples was excluded
from each warm median. The processes ran in that fixed order without drift
control; this small observed difference does not establish a timing speedup.
No simulation or rendered-frame timing was measured.

Eleven focused scripts passed, including the 178-check propeller test, Twin
Porter bindings, skin handling, model/package/Workshop identities, helicopter
and multirotor visuals. A separate probe matched both Twin Porter discs'
expanded triangle streams and compared material fields exactly, and matched
nonempty main/tail helicopter profiles through the shared fallback. Generator
freshness checks passed. These checks used the current worktree, including
unrelated Extra 300 changes identified in the evidence; required CI remains
pending.

Close quarter captures at 1920×1080 on RTX 3090/Compatibility OpenGL compared
0, 600 and 6,000 RPM. Stopped frames matched exactly; intermediate/full-speed
frames differed in 570/507 pixels by at most one 8-bit channel value. Both
baseline and candidate failed the unchanged strict repeated-frame assertion:
633/469 pixels differed, also by at most one level. The other six capture
checks passed in each run. This is partial visual evidence with the existing
repeatability limitation; no assertion was relaxed.

To reproduce, retain the baseline script outside the checkout, then use the
checked runner below with the pinned engine and a new `F:` output directory.
Run benchmark variants sequentially with no competing engine or Blender work.

```powershell
@'
import pathlib, subprocess, sys
pathlib.Path(sys.argv[1]).write_bytes(subprocess.check_output([
    'git', 'show', '489a50f40641735515857819f5995066ac438134:app/render/propeller_blur.gd']))
'@ | & $TwinPython - "$TwinOut/baseline_blur.gd"
$TwinChecked = 'tools/godot/run_checked.py'
$TwinBench = (Resolve-Path 'research/guaro3d-twin-porter/bench_presentation.gd').Path
$TwinProbe = (Resolve-Path 'research/guaro3d-twin-porter/check_blur_mesh.gd').Path
& $TwinPython $TwinChecked --out-dir "$TwinOut/checks" --label bench-before --timeout 120 --require-text GTP_PRESENTATION_BENCH_OK -- $GodotWindows --headless --path app --audio-driver Dummy --script $TwinBench -- "--out=$TwinOut/before.json" "--blur-script=$TwinOut/baseline_blur.gd"
& $TwinPython $TwinChecked --out-dir "$TwinOut/checks" --label bench-after --timeout 120 --require-text GTP_PRESENTATION_BENCH_OK -- $GodotWindows --headless --path app --audio-driver Dummy --script $TwinBench -- "--out=$TwinOut/after.json"
& $TwinPython $TwinChecked --out-dir "$TwinOut/checks" --label streams --timeout 120 --require-text GTP_BLUR_STREAM_OK -- $GodotWindows --headless --path app --audio-driver Dummy --script $TwinProbe -- "--legacy=$TwinOut/baseline_blur.gd"
```

For span-only timing, copy the candidate blur script into scratch and remove its
single `st.index()` call, then supply that copy through `--blur-script`.
The existing [propeller capture](../../app/tests/capture_propeller_blur.gd)
reproduces the close views with `--aircraft=guaro3d-twin-porter`,
`--rpm=0,600,6000`, `--view=quarter`, a fresh `--out` directory and a native
1920×1080 renderer. For the baseline capture, copy that capture script into
scratch and replace its blur preload with the retained baseline's absolute
path. Original reports and images remain under the scratch root in the evidence.

## Earlier inspection evidence — 30 November 2026

Two Windows Blender 5.2.2 LTS (`d13f752e3b9c`, glTF exporter 5.2.40) runs of
the neutral inspection conversion produced identical GLB bytes: 154,037 exported
triangles and 5,410,052 bytes, after 1,284,009 imported triangles. Maximum
bounding-extremum change was 0.000157 m; local surface deviation was not
qualified. The gross convex wing envelope was 0.3330021 m², distinct from the
later selected planform estimate. Seven inspector rejection/identity/material
tests passed on Windows; native POSIX execution was not tested.

The pinned Godot 4.8-beta2 Windows Creator importer and static preview accepted
that neutral candidate. A 1920×1080 Compatibility/OpenGL preview was rendered on
an RTX 3090. This was a static inspection, not evidence for the later articulated
model, flight physics, native backend, target performance or physical validation.
Current verification and remaining gates are recorded in the integration plan.

## Reference flight checks — 30 November 2026

On Windows, Godot 4.8-beta2 and the GDScript reference backend ran six selected
`ft-card-v5` cases that were valid for both the ideal bus and the finite pack: trim,
power-off stall, maximum speed, roll, takeoff and landing. These are predictions
from this estimated model, not physical validation. The [compact evidence](validation.json)
pins the input data and hashes the original reports and logs, which remain on
the workstation. Current card logs had no warnings; each earlier pre-retune run
logged one NaN-to-null warning for an unavailable +10 m/s value.

| Simulated result | Ideal bus | Finite pack |
| --- | ---: | ---: |
| Power-off stall | 9.48 m/s | 9.48 m/s |
| Maximum level speed | 26.89 m/s | 27.99 m/s |
| Takeoff roll / time / liftoff | 12.8 m / 2.63 s / 16.12 m/s | 12.9 m / 2.55 s / 16.26 m/s |
| Landing rollout / sink at touchdown | 25.6 m / 0.44 m/s | 25.8 m / 0.44 m/s |

Neither landing bounced in its card run. An earlier ideal-bus runway test
crashed at rest because an aft hull point reused a global minimum height from a
different station. The current generator selects actual lower vertices from the
frozen game-input mesh in the relevant regions, without a height offset. This
does not qualify the landing gear or crash geometry against a real aircraft.

The [retained pre-fix baseline](evidence/reference-before-hull-fix.orfl.gz)
has raw SHA-256 `404f7b9dac8c2e918d1a30f2cc64c523c3b4042b2f710bb96a54750e2c83b983`.
Its matching reference-solver replay completed byte-exactly for 241 rows, ticks
0–240. The current finite-pack candidate completed 241 open-loop rows on the
same backend and recorded command tape; tick, time and command columns match.
The candidate combines hull, motor and reference-start changes, so it does not
isolate the motor change. It is not an exact-replay claim for the candidate, a
newly trimmed flight or proof of pilot adaptation. The reports, solver identities
and hashes are in [validation.json](validation.json).

After the motor retune, the physics script passed 71 assertions without engine
errors or warnings. A separate 16-check session test accepted the stock field
and half-throttle reset on runway and airborne routes for both power sources;
its solved speeds were 14.0087 m/s ideal and 15.5471 m/s finite-pack. The
current visual revision passed 74 model assertions before the retune. These are
software checks; their reports do not include per-file source hashes.

A Windows fixture required and verified the native stage. For the current ideal
and finite-pack inputs it tested runway, controlled touchdown and airborne
routes for 96 ticks each against the reference state and contact events. All six
native recordings then replayed 97 samples with complete footers on the same
identified native binary; 101 assertions passed with zero errors or warnings.
The [evidence](validation.json) records the exact binary, lock, source and log
hashes. These short controlled cases are not a full native flight or physical,
pilot or target-hardware acceptance.

A normal finite-pack airborne quick flight then ran headlessly for two seconds,
saved 481 trace rows and identified the native binary. Godot reported one leaked
RefCounted ObjectDB instance at shutdown. This is not UI, rendered-pixel or
performance evidence. A pre-retune attempt was refused during trim; both attempts
are pinned in the evidence.

The broader half-throttle fleet session test passed 92 checks; its Twin Porter
case recorded zero displayed height drift over ten seconds. Seven model, FPV,
Workshop, package-proof, customization, manifest and UI checks also passed on
the current visual revision before the motor-data retune. Data-dependent paths
still need checks on the final source; full CI has not been completed.

A source-model capture of the current visual revision on Windows,
Compatibility/OpenGL and an RTX 3090 wrote
1920×1080 neutral, full-control, spinning-propeller and top views with no engine
warnings or errors. The owner inspected the full-control and spinning views.
The [capture script](capture_model.gd), image hashes and checked log identity
are recorded in the evidence. This isolated model view does not establish the
Home/Workshop/flight presentation, exported package or target performance.

The separate propeller-blur capture passed six of seven checks and failed its
strict byte-identical repeated-frame check. Of 2,073,600 pixels, 527 differed,
by at most one 8-bit value in each RGB channel. The [evidence](validation.json)
pins both repeat images and records the full measured differences. This is a
render repeatability limitation; it does not establish a simulation replay fault.

To reproduce the two selected cards on a compatible admitted host, use the
environment above, a fresh output directory for each run and the pinned engine:

```powershell
$TwinCases = 'trim_sweep,stall_power_off,vmax,roll_rate,takeoff,landing'
& $TwinPython research/flight-test/run.py --godot $GodotWindows --out "$TwinOut/card-ideal" --aircraft guaro3d-twin-porter --only $TwinCases
& $TwinPython research/flight-test/run.py --godot $GodotWindows --out "$TwinOut/card-pack" --aircraft guaro3d-twin-porter --only $TwinCases --data (Resolve-Path 'app/data/aircraft/battery/guaro3d_twin_porter_pack.json').Path
```

The baseline is gzip-compressed losslessly. Decompress it into scratch, then use
the [flight-log replay workflow](../../docs/FLIGHT-LOGGING.md#export-inspect-and-replay):

```powershell
@'
import gzip, pathlib, shutil, sys
with gzip.open(sys.argv[1], "rb") as source, pathlib.Path(sys.argv[2]).open("xb") as output:
    shutil.copyfileobj(source, output)
'@ | & $TwinPython - 'research/guaro3d-twin-porter/evidence/reference-before-hull-fix.orfl.gz' "$TwinOut/baseline.orfl"
& $TwinPython tools/flight_log/flight_log.py replay "$TwinOut/baseline.orfl" --godot $GodotWindows --out "$TwinOut/exact"
& $TwinPython tools/flight_log/flight_log.py replay "$TwinOut/baseline.orfl" --godot $GodotWindows --candidate (Resolve-Path 'app/data/aircraft/battery/guaro3d_twin_porter_pack.json').Path --out "$TwinOut/candidate"
```

Exact replay requires the matching engine and source-tree solver fingerprint in
the evidence record; the recording does not embed that solver. Candidate mode
uses the supplied pack JSON and the recorded post-conditioning commands.

The [10 December 2026 GTP-08/09 rate-moment repair](../../docs/research/guaro3d-twin-porter/GTP-08-09-2026-12-10.md) supersedes this section as evidence for the regenerated aircraft bytes. It records the current ideal/pack identities, a new exact-reference baseline, the data-only candidate comparison and the remaining native and physical validation gaps.
