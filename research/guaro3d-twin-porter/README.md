# Guaro3d Twin Porter source pipeline

The [integration plan](../../docs/plans/guaro3d-twin-porter.md) owns the
experimental RC design, its equivalent propulsion limits and open acceptance
gates. The [source record](../../assets/aircraft/guaro3d-twin-porter/README.md)
credits Luis Fernando Corado Granadillo (guaro3d) and records unknown asset
terms. The owner requested experimental inclusion; this is not a grant of
modification or redistribution rights.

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
the tail tire from its fixed fork. It adds estimated pivots and section tags and
produces the 147,490-triangle game GLB. Its SHA-256 is
`e81250213b998ff82d6fb03e7d0868cadee4fc70af0fea4d4ea3738dd0909e61`.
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
