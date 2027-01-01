# RC vehicle research tools

To use the integrated Bisonte, start with [Drive and experiment](#drive-and-experiment). For acceleration, use the [pinned native build guide](native/README.md). The [2026-10-15 behavior audit](../../docs/research/rc-monster-truck/RCV-audit-2026-10-15/README.md) records current fixes and verification; initial integration captures remain in the [runtime evidence](../../docs/research/rc-monster-truck/RCV-runtime/README.md).

The [RCV plan](../../docs/plans/rc-monster-truck.md) owns vehicle integration and remaining steps. This directory contains runnable research tools; dated results cover the [quarter car](../../docs/research/rc-monster-truck/RCV-04a/README.md), [four-corner support](../../docs/research/rc-monster-truck/RCV-04b/README.md) and [MT8 visual intake](../../docs/research/rc-monster-truck/RCV-14a/README.md).

The second selectable car, **MONSTER CAR 2**, uses the supplied nitro Blender delivery. Select it in Home's RC car selector and open the garage, or launch with `-- --vehicle=monster-car-2`. Its [integration guide](monster-car-2/README.md) owns source reproduction, nitro behavior and verification.

## Wheel contact on all ground vehicles

Bisonte, MONSTER CAR 2, Sendero and Névé 360 share [the truck solver](../../app/physics/ground_vehicle/vehicle_dynamics.gd). Aircraft and truck wheels use the same [field rectangle lookup and damping ramp](../../app/physics/ground_contact.gd). Each truck retains its own suspension, tire rates and powertrain.

Ground solver v8 brings tire damping up to full strength at half the estimated static tire compression. The reference load uses one quarter of the sprung mass plus one wheel assembly at standard gravity. The lab gravity slider leaves that reference unchanged. The damping ramp also applies to tire contact with barriers, where damping acts only during approach.

A fast wheel approaching the road can request up to eight internal steps per 240 Hz tick. The estimate uses the starting velocity of each moving hub and the surface beneath it, including the raised bridge deck. It can miss an abrupt change later in the tick. Each integration stage samples the road at the actual hubs. [Touchdown checks](../../app/tests/test_rcv_touchdown.gd) exercise all three models, including a 40 mm drop. These parameters remain estimates.

Rebuild the [native ground extension](native/README.md) to use v8 acceleration. Earlier builds fall back to the script solver. Use the matching older build for v7 recordings and checkpoints.

## Sendero 318 crawler

Select **Sendero 318** in Home. Choose **Cumbre 318** in the paint picker for the pickup, or **Graphite & bronze** or **Cobalt anodized** for the open chassis. Press **Drive**. The garage **Body** button lifts the pickup off and puts it back. A direct launch with `-- --vehicle=sendero-318` uses the open chassis.

Press **L** or use the garage to switch the bumper lights. The pickup shares the same circuit for its headlights and roof bar. Brake and reverse lights work independently. Release the throttle to engage drag braking. Use Space for full braking. On loose ground the crawler can still slide.

The [Blender source](sendero-318/rest_pose.py) reconstructs the bare chassis from the owner’s multi-view reference set. The [SCX10 PRO kit](https://www.axialadventure.com/product/axial-1-10-scx10-pro-4x4-kit/AXI03028.html) supplies the 318 mm wheelbase reference. Wheel centres are 212 mm apart across the rig and tire diameter is 116 mm. The game datum is 20 mm above the neutral axle line. The source contains no photos, studio or demonstration animation.

The [Cumbre generator](sendero-318/build_cumbre.py) builds an original single-cab shell in that datum. RC4WD's [Mojave II pickup photos](https://www.rc4wd.com/ProductImages/PDFs/Z-RTR0101_2020_V3.pdf#page=4) informed the cab, grille and contrasting stripe. The [long-wheelbase detail photos](https://www.rc4wd.com/ProductImages/PDFs/Z-K0058_V19.pdf#page=4) informed the mirrors, latches and ribbed bed. All geometry, lettering and graphics are original. The shell shares the crawler's mass, handling and collision probes. The roof, aerial and accessories can pass through obstacles during a rollover.

The [model adapter](../../app/vehicles/ground/sendero_318_model.gd) draws the axles from mean travel and left/right height differences. The links fit the displayed pin positions. The [vehicle data](../../app/data/vehicles/ground/sendero_318.json) estimates the mass, tire, suspension, drive and brake parameters for the existing four-contact solver. Equal wheel torque and independent hub paths approximate a crawler. Axle roll, shaft and spur reduction are visual. Locked differentials and rigid suspension constraints remain unmodelled. Water response uses the shared truck approximation.

The simulated electronic speed controller samples mean wheel speed at 240 Hz. Throttle sets a target in the selected direction. The controller adds motor voltage under load and applies proportional braking above target. Near neutral, braking eases off as throttle rises. The existing wheel solver limits braking by torque and available grip. All three controller settings are estimates. The input tape keeps the driver's commands.

### Rebuild the crawler

Run from the repository root with Blender 5.2.2 and an isolated Python 3.13 environment. Use a scratch directory outside the checkout for the intermediate export. Leave off `--check` to write the optimized mesh and refresh the source and mesh hashes in the authored vehicle data.

```sh
python -m pip install numpy==2.3.3 meshoptimizer==0.2.30a0
src=research/rc-monster-truck/sendero-318
scratch="$(mktemp -d)"
blender --background --threads 2 --factory-startup --disable-autoexec --python-exit-code 1 --python "$src/rest_pose.py" -- "$scratch/Ruedas.glb"
OPENBLAS_NUM_THREADS=1 python "$src/build_vehicle.py" "$scratch/Ruedas.glb" --check
```

Import the GLB with the pinned engine. [Sendero activity checks](../../app/tests/test_rcv_sendero.gd) exercise Home, direct launch, ride height, articulation, driving and replay. [Crawler drive checks](../../app/tests/test_rcv_crawler_drive.gd) cover the tabletop climb, restart, descent, grip loss and timestep refinement. [Native step checks](../../app/tests/test_rcv_native_steps.gd) compare the installed ground backend with the reference.

Rebuild the pickup separately with Blender 5.2.2. Omit `-- --check` to write the GLB. With `--check` the generator compares bytes, reimports both meshes and checks for contact with each rotating tire envelope, padded by 1 mm. It samples left and right axle travel independently from −10 to +26 mm and front steering every 3° up to ±21°. The check covers the undamaged body at those poses.

```sh
blender --background --factory-startup --disable-autoexec --python-exit-code 1 --python research/rc-monster-truck/sendero-318/build_cumbre.py -- --check
```

## Optional RC bodies

In Home, select **Sierra 74** for Bisonte MT8 or **Manta 09** for Monster Car 2 in the paint picker. Select any previous finish to restore the original body. The [Blender generator](build_shells.py) creates both shells, including original geometry, stencil lettering and number panels. The [stock registry](../../app/data/vehicle_paints.json) supplies each `body_scene` path and coordinates the wheel and suspension colours. The builders install the replacement before the material, lamp, damage and grime passes. Home rebuilds the parked model when crossing between bodies.

The Sierra uses the MT8 Body datum and lamp surfaces. The Manta uses the nitro shell datum, body posts and named light groups. The replacement shells share each truck's existing handling, mass and collision probes. The rack and wing have no separate contact shapes and can pass into the ground in a rollover.

From the repository root with Blender 5.2.2, omit `-- --check` to regenerate both GLBs.

```sh
blender --background --factory-startup --disable-autoexec --python-exit-code 1 --python research/rc-monster-truck/build_shells.py -- --check
```

## RCV-14a MT8 visual inspection

The standalone inspector loads the original delivery. Open **Bisonte MT8** in the app to see the revised truck. [build_visual.py](build_visual.py) verifies the owner's files and runs the [pickup generator](bisonte_shell.py). The [runtime GLB](../../app/assets/vehicles/mt8-bisonte/MT8_Bisonte.glb) adds a sculpted pickup shell, integral lamp lenses, split-spoke wheels with directional tread and paired steering links. The [suspension generator](bisonte_suspension.py) replaces the solid towers and eight dampers, adds post supports and covers the differential housings. The lettering, suspension pivots, frame rails and collision proxies retain their delivered geometry.

The [Maxx](https://www.astramodel.cz/en/catalog/traxxas/traxxas-maxx-1-8-4wd-rtr-p84269.html), [BIG ROCK](https://www.astramodel.cz/en/catalog/arrma-1-7-big-rock-6s-4x4-blx-monster-truck-rtr/ara7612-p96953.html) and [LMT](https://www.astramodel.cz/en/catalog/lmt-4wd-solid-axle-monster-truck-rtr/los04021-p79606.html) galleries informed the hood stripes, open bed braces and racing graphics. The [paint generator](../../tools/skins/build_vehicle_paints.py) prints the original Bisonte decals on [mt8_trim.png](../../app/assets/vehicle-paints/rc-trucks/mt8_trim.png). Rebuild with `--only mt8_trim` when changing the print. The pickup generator owns the matching UV rectangles.

**L** switches the front projectors, amber markers and twelve brow lights together. Only the two front clusters project low beams. The light housings and reflector rings stay rigid with their lenses during [shell deformation](../../app/vehicles/ground/ground_damage_view.gd). The brow peaks at 239.5 mm above the body datum, below the 240 mm reach of the [roof contact probe](../../app/data/vehicles/ground/mt8_bisonte.json) when inverted on level ground. The bar has no independent collision shape.

The [electric installation](bisonte_electric.py) uses two 160 mm trays, a longitudinal motor, a front receiver enclosure and a rear speed controller. The [E-Maxx Brushless chassis overview](https://www.astramodel.cz/manualy/traxxas/traxxas-39087-1.pdf#page=6), [battery retainers](https://www.astramodel.cz/manualy/traxxas/traxxas-39087-1.pdf#page=12) and [component photographs](https://www.astramodel.cz/en/catalog/traxxas-e-maxx-1-8-brushless-wp-rtr/tra39087-1-p36982.html) informed the layout and the slotted bumper faces. The bumper envelopes preserve the [front camera mount](../../app/vehicles/ground/ground_camera.gd). These original meshes share the existing vehicle rig. The packs, wiring, motor and cooling fan are visual parts. The [electric 4WD estimate](../../app/data/vehicles/ground/mt8_bisonte.json) still specifies torque at the wheels without a battery or electrical model.

The [T-Maxx chassis photograph](https://www.rc4max.com/pliki/traxxas/dokumenty/ZP4568_KC2892-R02-49077-3-T-Maxx-TQi-Owners.pdf#page=5) and [shock mounting diagram](https://www.rc4max.com/pliki/traxxas/dokumenty/ZP4568_KC2892-R02-49077-3-T-Maxx-TQi-Owners.pdf#page=23) informed the direct-acting pairs and spare holes. Only the centre holes carry the MT8 upper pins. The holes are visual details. The [Revo rocker layout](https://traxxas.com/media/productattach/C-53097-3/2/53097-3-revo33-owners.pdf#page=38) uses a different load path.

The [MT8 dimensions](../../app/assets/vehicles/mt8-bisonte/mt8_spec.json) give 148.335 mm between eyes at full bump. The 132.3 mm nose would enter a solid seat at 18 mm by 1.965 mm. The recessed seat floor at 13.5 mm leaves 2.535 mm axial clearance to the nose. At full droop the 70.9 mm shaft still enters the barrel by 15.019 mm. The rig scales each spring axially, including the wire. These are visual dimensions. The wheel-level spring and damping estimates are unchanged.

The [model adapter](../../app/vehicles/ground/mt8_model.gd) rolls the telescoping shaft halves after the [rig](../../app/vehicles/ground/mt8_rig.gd) places them. Each front tie rod connects a knuckle extension to a 37 mm horn. The adapter solves the horn angle from the wheel pose to keep the rod length fixed. The horns can move as the suspension travels even with constant steering. This visual approximation does not model servo torque or bump steer. The [render audit](../../app/tests/test_rcv_render_audit.gd) sweeps steering and opposite wheel travel for joint closure and continuity.

The [T-Maxx reference](https://planet-rc.ch/Explosionszeichnungen/Traxxas/T-Maxx%203.3-49077-3/KD1753-R00-49077-TMaxx33-box-140602.pdf) informed the open arches and visible paired shocks. The [T-Maxx parts catalog](https://www.rc4max.com/pliki/traxxas/dokumenty/49_49077-3_parts.pdf#page=4) shows the split-spoke and rim protector options. The [Revo parts list](https://resources.lprcs.com/manuals/traxxas/revo-3.3_tra53097-3/parts/53097-3_parts.pdf) illustrates the separate pushrod and rocker layout seen on Monster Car 2. Both OpenRC installations retain their own dimensions and experimental parameters.

Run from the repository root. Omit `--check` to regenerate. The [Blender check](check_bisonte_clearance.py) checks the electric installation against the shell and sweeps the shell, bumpers, chassis, electronics and shocks against the rotating tread envelope with 1 mm padding at 5 mm travel and 2° steering intervals. At each travel step it also checks each damper against the arms and fixed assemblies, the shaft and cup against the barrel, and the coil against both parts. It allows 0.01 mm of contact at each spring seat. The sweep samples mesh intersections and does not establish strength or handling.

```sh
python3 research/rc-monster-truck/build_visual.py --check
blender --background --factory-startup --disable-autoexec --python-exit-code 1 --python research/rc-monster-truck/check_bisonte_clearance.py
```

From the repository root on Windows:

```powershell
& ./research/rc-monster-truck/visual/preview.ps1
# Optional: -Language en -Pose cross -HideBody -ShowProxies
# Supply -Godot C:/Tools/Godot_v4.7.2-stable_win64_console.exe if needed.
```

The renderer needs a display. Drag the model to orbit; scroll to zoom. Use Tab/arrows/Space or the mouse for controls. FL/FR/RL/RR mean front-left/front-right/rear-left/rear-right as seen by a driver looking forward. Travel is in millimetres, positive for compression; positive steering turns left. The optional wheel animation shows the forward spin sign and does not move or drive the truck. The proxy toggle shows the six body/roof/side/bumper boxes; tire envelopes are not included. Reset restores camera, pose and wheel phase; visibility toggles remain as selected.

The inspector positions each posed truck just above its display floor. This is visual staging, not a gravity/contact solution. Its controls exercise the author's travel limits: −70 to +50 mm and ±30° steering. These are geometry limits, not calibrated physical parameters. The existing support bench has different synthetic dimensions and is deliberately not connected to this asset as if it were measured MT8 mechanics.

The inspection scripts remain outside `app/`; the game consumes its reviewed, bundled copy and adapter rather than resolving the authoring directory at runtime. Linux/native Godot can launch the same inspector using an absolute script path:

```sh
GODOT="$(app/get-godot.sh)"
"$GODOT" --path app --audio-driver Dummy --script "$PWD/research/rc-monster-truck/visual/preview.gd" -- --lang=en --pose=cross
```

Save a screenshot and exit with `preview.ps1 -Capture C:/captures/mt8.png` or `--capture=/absolute/existing/directory/mt8.png`. The directory must already exist and the output filename must be fresh. Capture requires a real renderer; `--headless` is only for tests. The CLI refuses empty, duplicate or unknown options.

The canonical `app/test.sh` runs intake freshness, Python mutation tests, visual articulation and both inspector languages. Focused native commands (PowerShell):

```powershell
python -B research/rc-monster-truck/asset_intake.py --check
python -B research/rc-monster-truck/test_asset_intake.py
$RcvGodot = (Resolve-Path '.tools/Godot_v4.7.2-stable_win64_console.exe').Path
& $RcvGodot --headless --path app --audio-driver Dummy --script (Resolve-Path 'research/rc-monster-truck/visual/test_mt8_visual.gd').Path
& $RcvGodot --headless --path app --audio-driver Dummy --script (Resolve-Path 'research/rc-monster-truck/visual/test_preview.gd').Path
```

[asset_intake.py](asset_intake.py) inventories source hashes, geometry, articulation, materials and remaining handoff findings. Generate its JSON with the same command without `--check` only after reviewing a changed delivery. [mt8_visual.gd](visual/mt8_visual.gd) separately pins the reviewed GLB/spec/rig bytes before loading the author rig; a changed file refuses preview until explicitly reviewed and repinned. `.gitattributes` preserves those delivery bytes across checkouts. The adapter maps accepted source node names directly; no source pivots are renamed. It accepts complete four-corner poses, rejects invalid/nonfinite/out-of-range input before changing any node, and converts positive forward spin to the delivered negative local-X angle.

## RCV-04a suspension bench

Implemented: a float64, two-mass vertical quarter-car model, strict quantity/provenance validation, an independent matrix-exponential reference, and headless CSV/JSON experiments. It does not depend on Blender. It is not a selectable truck, the full ground-vehicle data contract, a checkpoint format, or a calibrated RC vehicle.

| File | Role |
| --- | --- |
| [quarter_car.gd](../../app/physics/ground_vehicle/quarter_car.gd) | Equilibrium, forces, derivative, energy and two-substep RK4 |
| [suspension_bench_data.gd](../../app/physics/ground_vehicle/suspension_bench_data.gd) | Executable strict `openrc-suspension-bench`, version 1 contract |
| [suspension_bench.json](suspension_bench.json) | Hand-authored synthetic input; every quantity carries value, unit, kind and source |
| [generate_suspension_reference.py](generate_suspension_reference.py) | Independent standard-library Python matrix exponential; source of the generated fixture |
| [suspension_reference.json](fixtures/suspension_reference.json) | Generated damped/undamped reference and oracle consistency checks; never edit by hand |
| [run_suspension_bench.gd](run_suspension_bench.gd) | Standalone release, drop and moving-road experiments |
| [test_rcv_suspension.gd](../../app/tests/test_rcv_suspension.gd), [CLI tests](../../app/tests/test_rcv_suspension_cli.py) | Numerical, input-contract and real-process export checks |

State order is `[z_s, z_u, v_s, v_u]`: sprung and unsprung heights in upward metres, then upward velocities in m/s. This local test coordinate is deliberately distinct from the aircraft NED/FRD convention. Parameters entering the kernel must have passed the loader; direct kernel calls assume four finite state values, finite road heights, positive finite `dt`, and a deterministic road callback. No engine vector types hold simulation state.

For masses `m_s,m_u`, spring rate `k_s`, damping `c_s`, rest separation `L`, tire stiffness `k_t`, radius `R`, gravity `g`, and prescribed road height `h(t)`:

```text
spring compression = L - z_s + z_u
F_s = k_s (L - z_s + z_u) + c_s (v_u - v_s)
tire compression = max(R + h - z_u, 0)
F_t = k_t max(R + h - z_u, 0)
m_s a_s = F_s - m_s g
m_u a_u = F_t - F_s - m_u g

static z_u = R + h - (m_s + m_u) g / k_t
static z_s = z_u + L - m_s g / k_s
```

The suspension spring is bilateral; the tire force is unilateral. The spring rate and damping are effective vertical wheel rates, not shock rates or Blender dimensions. There is no tire damping, friction, spin, steering, suspension travel stop, linkage geometry, variable chassis inertia or body collision. Do not use these equations to infer rollover or whole-vehicle jump behavior.

Energy includes both masses' kinetic and gravitational energy, spring energy and compressed-tire energy. For this model, `dE/dt = F_t * dh/dt - c_s * (v_s-v_u)^2`. A moving road supplies energy. Stationary-road energy conservation applies only with zero damping; damped motion must lose energy, with separately bounded contact-crossing integration error.

Each public tick contains **two fixed equal RK4 substeps**, each evaluating road height at all four stage times. The shared integrator's `axpy` is reused; its quaternion-normalizing finalizer cannot process this four-value state. At 240 public Hz the internal RK4 rate is 480 Hz. This bounded choice passed the synthetic fixture; arbitrary user parameter combinations are not automatically numerically qualified.

## Run on Windows

From the repository root with the [pinned engine](../../docs/TOOLS.md):

```powershell
$GodotRcv = (Resolve-Path '.tools/Godot_v4.7.2-stable_win64_console.exe').Path
$RcvRunner = (Resolve-Path 'research/rc-monster-truck/run_suspension_bench.gd').Path
New-Item -ItemType Directory -Force .tools/rcv | Out-Null
& $GodotRcv --headless --path app --audio-driver Dummy --script $RcvRunner -- --scenario=drop --hz=240 --duration=2 --out=../.tools/rcv/drop.csv
```

The script path is resolved before launching Godot. `--out` and an optional `--profile` are resolved relative to **`app/`**, unless absolute or `res://`/`user://` paths. The output directory must exist. `--out` must end in `.csv`; its companion replaces that extension with `.json`. Neither path may replace the input profile. Existing output files are replaced.

| Option | Values / behavior |
| --- | --- |
| `--scenario` | `release` (default): raise sprung mass 10 mm from equilibrium; `drop`: raise both masses 50 mm; `bump`: prescribed 5 mm sine-squared road lift between 0.25 and 0.45 s |
| `--hz` | 240 (default), 480, 960, 1920 public ticks and output samples per second |
| `--duration` | Default 2 s; positive, at most 30 s, and a positive integer number of ticks |
| `--profile` | Optional `openrc-suspension-bench` v1 JSON; default is the synthetic profile beside this guide |
| `--out` | Required CSV path; absolute paths are recommended for external automation |

The `bump` scenario is a moving vertical support input. It does not implement a wheel rolling horizontally over an obstacle or establish obstacle-envelope contact. All quantities are experimental, except the explicitly chosen conventional gravity. The runner exports every public tick including time zero, so a one-second 240 Hz run has 241 rows. CSV includes both positions/velocities, spring/tire forces and compressions, damper power, mechanical energy and boolean contact. JSON records model/run format, input-byte SHA-256, output SHA-256, completion, public rate/substeps, counts and ranges. Profile validation consumes the same byte snapshot used for its hash.

Malformed inputs or non-finite execution exit with status 1; success exits 0. A runtime or write failure can leave partial output. Consumers must require exit 0, `complete: true`, the expected sample count and a matching CSV hash; a previous summary alone does not prove a new run succeeded. This research CLI is not a transactional vehicle session.

## Verify or regenerate

```powershell
python research/rc-monster-truck/generate_suspension_reference.py --check
& $GodotRcv --headless --path app --audio-driver Dummy --script res://tests/test_rcv_suspension.gd
$env:OPENRC_TEST_GODOT = (Resolve-Path '.tools/Godot_v4.7.2-stable_win64.exe').Path
python app/tests/test_rcv_suspension_cli.py
& $GodotRcv --headless --path app --audio-driver Dummy --script res://tests/test_golden.gd
```

Regenerate the independent fixture with `python research/rc-monster-truck/generate_suspension_reference.py` only after reviewing an intentional oracle/input change. The Python generator has no third-party dependencies and uses `exp(A*t)` by scaling, Taylor series and squaring, independently of the GDScript RK4. Its linear solution is valid only while contact persists; dense contact checks are included. The GDScript test independently verifies its parameter values match the profile.

The canonical Linux/CI [app/test.sh](../../app/test.sh) runs fixture freshness, CLI tests, source guards, script parsing and all `test_*.gd` scripts. No aircraft golden data is regenerated by this track. Passing this bench is software verification; measuring a real truck and qualifying a complete vehicle tick remain future work.

## RCV-04b four-corner support

The [four-corner kernel](../../app/physics/ground_vehicle/four_corner.gd) couples sprung-body heave, roll and pitch to four independently moving vertical hub masses: seven coordinates and seven rates in `PackedFloat64Array`. It is a small-angle vertical test rig. It does not implement horizontal driving, yaw, full rigid-body rotation, suspension linkage transport, travel stops, friction, wheel spin, body collision or rollover. It is not the production truck mechanical-state decision.

Coordinates are **x forward, y left, z up**, with corners **FL, FR, RL, RR**. Positive roll raises the left side; positive pitch lowers the nose. This bench frame differs from the aircraft body FRD frame and the model's Godot rendering frame. The state is:

```text
[body_z, roll, pitch, hub_z_FL, hub_z_FR, hub_z_RL, hub_z_RR,
 body_vz, roll_rate, pitch_rate, hub_vz_FL, hub_vz_FR, hub_vz_RL, hub_vz_RR]
```

Linear/angular coordinates use m/rad and rates use m/s or rad/s. At corner `i`, the body mount height is `z + y_i*roll - x_i*pitch`; its speed uses the same linear mapping. Each corner uses the quarter-car force laws. A suspension force contributes `[F_s, y_i*F_s, -x_i*F_s]` to the three body generalized loads and `-F_s` to its hub. Tire load acts on the hub once. The body mass and four hub masses are disjoint; fixed roll/pitch inertias belong only to the constrained sprung assembly. No full-vehicle angular-momentum claim follows from these linearized equations.

The [support profile](support_bench.json) has its own strict [loader](../../app/physics/ground_vehicle/support_bench_data.gd), `openrc-support-bench` version 1. The sprung mass is **total**, while unsprung mass, spring/damper/tire coefficients, radius and rest separation are **per corner**. Additional quantities are roll/pitch inertia, front/rear axle x stations relative to the sprung CG, and half track. All four corners currently share constitutive parameters. Arbitrary nonempty profile IDs identify separately named experiments; the source-byte hash distinguishes exact recipes. Unknown fields and invalid quantities fail closed.

`equilibrium` solves the coupled three-coordinate support system, then reconstructs the four hub heights. Under positive gravity it requires four positive tire loads; it refuses a saddle/road geometry whose four-contact solution needs a tensile ground force. This is not an active-set solver for three-wheel parking. With exactly zero gravity, a planar road permits a neutral pose with uncompressed tires/springs; a nonplanar road cannot satisfy that neutral condition and is rejected. The loader also refuses full-radius tire compression and inverted spring mounts in the default flat pose. Extreme ill-conditioned geometry can fail the pivoted solve.

The two equal RK4 substeps per public tick are retained and separately qualified by the [14-state independent reference](fixtures/support_reference.json), generated by [generate_support_reference.py](generate_support_reference.py). The generator builds mass, stiffness and damping matrices from the elastic-energy Hessian; its generalized matrix exponential reuses scalar matrix primitives from the earlier Python oracle. Symmetric heave reduces to the earlier quarter-car implementation. Changing axle stations relative to the CG is a synthetic rig experiment, not a physically consistent real ballast move; actual ballast must also update the full mass/inertia inventory later.

## Run four-corner experiments

From the repository root:

```powershell
$GodotRcv = (Resolve-Path '.tools/Godot_v4.7.2-stable_win64_console.exe').Path
$RcvSupport = (Resolve-Path 'research/rc-monster-truck/run_support_bench.gd').Path
New-Item -ItemType Directory -Force .tools/rcv | Out-Null
& $GodotRcv --headless --path app --audio-driver Dummy --script $RcvSupport -- --scenario=front_left_bump --hz=240 --duration=2 --out=../.tools/rcv/support-run01.csv
```

The runner accepts `--scenario=heave|roll|pitch|front_left_bump|drop`; `--hz=240|480|960|1920`; `--duration` (default 2 s, positive integer tick count, maximum 30 s); optional `--profile`; required `--out`; and `--timing=true|false` (default false). Path resolution follows the quarter-car runner. **Choose a fresh output basename:** this runner refuses an existing CSV or JSON sidecar, avoiding stale success metadata after a failed new run. Runtime failures can still leave a partial CSV with no success summary; require exit 0, completion, expected row count and matching CSV hash.

| Scenario | Initial condition / support input |
| --- | --- |
| `heave` | Raise the sprung body by 5 mm from equilibrium |
| `roll` | Add 0.01 rad positive roll |
| `pitch` | Add 0.01 rad positive pitch |
| `front_left_bump` | Prescribe a 5 mm sine-squared vertical lift at the FL support between 0.25 and 0.45 s |
| `drop` | Raise body and all hubs by 30 mm |

These are stationary rig experiments, including a moving support input, not a truck driving over a spatial obstacle. The runner stops if a sampled state is nonfinite or absolute roll/pitch exceeds 0.1 rad. It does not clamp angles or right the body. That bound protects this runner's declared small-angle scope; it is not a validated physical envelope or an internal-stage peak detector.

CSV contains all 14 states, four road heights, per-corner tire/spring force and compression/contact, total energy and damper loss. The versioned JSON sidecar identifies input/CSV hashes, model/state layout, rate/substeps, **public-tick sampled** force/angle peaks and contact counts. Internal-stage peak contact loads remain a future production trace requirement.

Optional timing warms a separate state for 240 ticks, resets to the original initial condition, then measures each `Rig.step`: both substeps and all road callbacks. It reports nearest-rank median/p95/p99/max and costs of steps whose contact flags differ at the next public sample. It excludes telemetry, output, rendering, session, tires' tangential mechanics and obstacle queries. Timing does not change simulation time/state or CSV output. These diagnostics cannot establish the plan's complete-truck 500-microsecond budget.

```powershell
python research/rc-monster-truck/generate_support_reference.py --check
& $GodotRcv --headless --path app --audio-driver Dummy --script res://tests/test_rcv_support.gd
$env:OPENRC_TEST_GODOT = (Resolve-Path '.tools/Godot_v4.7.2-stable_win64.exe').Path
python app/tests/test_rcv_support_cli.py
```

The new generator uses only the Python standard library. Regenerate its fixture with the same command without `--check` after an intentional reviewed oracle change. The canonical test runner includes both fixture-freshness and CLI suites, and discovers the numerical GDScript test automatically.

## RCV-05+ full vehicle runtime experiments

The first ground-vehicle activity is now connected to the app. This research README is the canonical operating and experiment guide for the experimental Bisonte path. The dated [runtime evidence record](../../docs/research/rc-monster-truck/RCV-runtime/README.md) preserves garage, laboratory and drive captures, bounded checks, isolated package results and integration findings without duplicating operating commands.

### Drive and experiment

From Home, open **Settings → Graphics → Details → Vehicle dirt and tracks** and select **Off**, **Low**, **Medium** or **High**. Choose **Keep** before opening the garage. This setting starts at Off and affects appearance only. Direct `--vehicle` launches skip player preferences and use Off.

The garage shows the active level beside **Clean vehicle**. Drive temporarily limits software rendering to Low, known integrated GPUs to Medium and Compatibility to Medium. Integrated GPUs running Compatibility use Low. These conservative limits are estimates pending hardware tests. The saved preference stays intact.

On the electric Bisonte, hold the opposite direction to brake and then drive the other way. Above 0.20 m/s of opposing longitudinal speed, the live controls apply braking in proportion to the keyboard or trigger demand. The threshold is a control estimate to tolerate creep. Each tick uses the previous accepted body speed. Recordings store the resulting commands. Scripted drives and replay supply commands directly. The nitro truck uses the reverse input for braking only.

The estimated drivetrain provides 5.2 N m per wheel and a 120 rad/s torque-fade endpoint. Its four curves imply 624 W peak mechanical power; tire grip still limits acceleration. The lower estimated CG and 85/15 front/rear brake allocation improve launch and stopping stability. Reduce speed before bends and ramps; large steering inputs can still produce a skid or rollover. See the [current driving comparisons, physical assumptions and optimization evidence](../../docs/research/rc-monster-truck/RCV-handling/README.md).

Select **Bisonte MT8** in Home's RC car selector, then **RC cars · Open garage** at the lower right. The truck starts paused on the aircraft runway, in the same airfield used by Home and flight. The garage's **Driving controls** selector chooses a recognized gamepad when available, otherwise keyboard. Release the controls, wait for **Controls ready**, then select **Drive**, press Enter or the gamepad's Menu/Options button. Alternatively, launch the project with `-- --vehicle=mt8-bisonte`. This entry preserves the saved aircraft selection and carries Home's lighting and sky into the drive. The supplied Blender model and scripts are authorized by their owner for inclusion and modification.

| Action | Keyboard / mouse | Xbox / PlayStation |
| --- | --- | --- |
| Forward / reverse | W / S, or up / down arrows | RT / R2 forward; hold B / Circle + RT / R2 for reverse |
| Steer | A / D, or left / right arrows | Left stick |
| Brake | Space | LT / L2; overrides acceleration |
| Continue / garage | Enter / Esc | Menu / Options toggles |
| Camera | C cycles chase, operator, orbit and circuit overview; right-drag and wheel adjust the close view | X / Square while driving, or garage camera button |
| Recover and repair | R | Y / Triangle while driving, or garage recovery button |
| Reset run | Garage reset button | View / Share or Create while driving |
| Headlights | L or garage lights button | LB / L1 while driving, or garage lights button |
| Auxiliary lights (nitro car) | Garage auxiliary lights button | RB / R1 while driving |
| Record / stop and export | F9 or garage recording button | Garage recording button |

The garage selection belongs only to this car session; it does not change aircraft profiles or saved flight/menu devices. Choose **Keyboard** there to drive without the gamepad. Only the selected driving pad can issue driving shortcuts; a separately selected menu pad may use Menu/Options to open the garage or continue. A newly connected gamepad never takes over an active session. Raw radios, unmapped joysticks and steering wheels do not yet have a car mapping; their presence does not block keyboard driving. The car uses the fixed driving scheme above rather than aircraft channel/action remaps. Prompts follow the recognized device family. Reset returns to the garage and requires explicit Continue with neutral driving controls. A button held through the garage transition cannot trigger a driving shortcut until released and pressed again.

Steering and triggers have matching neutral/output deadzones (12% and 4%); input above the deadzone retains proportional control and reaches full travel. Focus loss, disconnection and invalid samples pause the activity; returning focus never resumes automatically. After a disconnect, choose a connected gamepad or **Keyboard** in the garage, release its controls, then continue explicitly. The click samples the current controls, so a newly held trigger cannot reuse a previous neutral sample. Recovery marks the run as assisted. Reset starts a new valid run. Neither operation silently qualifies a landing or experiment. [Controller audit, native captures and verification](../../docs/research/controller-support-2026-10-14/README.md#rcv-05-r1-car-controller-audit).

Choose **Free drive** or **Physics lab**. The location selector provides the runway center/end and, in the default field, circuit entries for ramps, the wall slalom and rollers. The operator camera uses the field's pilot station. Lab changes apply by an explicit reset: gravity 0–2×, grip 0.15–2×, spring rate 0.5–2×, damping 0.25–2×, and 0–1.5 kg ballast at 0.03–0.35 m height. Ballast updates mass, CG and inertia together. The body toggle exposes the suspension; contact markers and travel plots are read-only views of the accepted simulation state.

Before the first untouched run, choosing a start places the car immediately. Once the run has meaningful state, a different location is a proposal: **Restart at…** saves any recording before replacing the run. **Keep current run**, Esc or the selected menu pad's Back cancels the proposal; **Drive** continues the current run. The camera button names the selected driving camera and explains when it applies. Circuit overview also works while paused and explicitly returns to Chase. [Restart and camera verification](../../docs/research/rc-monster-truck/RCV-runtime/README.md#staged-start-and-camera-feedback-rcv-2018-r1-2026-11-07).

**Review saved setup** inspects the saved run without changing the current run or its recording. It distinguishes an absent save, unreadable data and incompatible setup, and identifies an in-memory save, checkpoint file or recovery backup. Verified experiment values can be matched manually in Physics lab before Restore; slider steps may limit exact matches. Restore retains the vehicle, course, solver and experiment compatibility checks. It saves a recording only after finding a compatible candidate, and a failed save still vetoes restoration. A successful lab Apply identifies the effective experiment and states that the run restarted.

The production activity reuses `FieldLoader`, `World`, `GroundSurfaces` and `GroundTerrain`, including the resolved lake bed. The default runway is short grass, not asphalt. Terrain heights/normals and surface factors come from the aircraft field; truck tire coefficients remain estimates. The default field now has a dirt obstacle circuit north of the runway, connected by an access lane at E=-10 m. Its two banked bends, two tabletops, three rollers and five wall boxes share authored geometry with the RC contact sampler and renderer. The initial spawn remains on the runway. Custom fields do not receive this fixed layout. Select **Circuit overview** to locate the loop; enter **Circuit · Ramps** for the eastbound jump straight, **Circuit · Rollers** for the westbound rhythm straight, or **Circuit · Wall slalom** for the infield branch. Approach the ramps straight and release throttle before landing; start the wall slalom slowly. Geometry, sources and checks are in the [track evidence](../../docs/research/rc-monster-truck/RCV-track/README.md). The course belongs to the RC activity; it does not alter aircraft flight/contact equations. Decorative scenery does not become a truck collision solid.

With the lake enabled, choose **Lake · Shallow shore** in the garage to stage on dry ground facing the north shore. Drive slowly ahead through the muddy margin into shallow and then deeper water. The truck receives buoyancy, translational/rotational water resistance and reduced mud traction; deeper immersion can sink it. The HUD distinguishes wading and submersion; **R** returns to the selected spawn, repairs the truck, keeps attached dirt and marks the run assisted. The aircraft-runway default remains unchanged. Splash/ripple pools, wet sheen, mud clods and gradual grime wash are cosmetic. Fully submerged wheels do not throw surface spray or ballistic mud. The [water evidence and limits](../../docs/research/rc-monster-truck/RCV-water/README.md) document the estimated displacement/drag/soil parameters; this is not a measured model of waterproof electronics, soft-soil sinkage, hydrodynamic planing or a sealed floating hull.

The synthetic `practice.json` course remains a research fixture through `Session.prepare_default()` and the explicit `use_practice_fixture` test seam. Existing jump, bump and friction campaigns keep their original terrain and identities; it is no longer the player's default environment or a menu destination.

With vehicle dirt enabled, moving tires raise dust on dirt and grass. Dry dust leaves a thin coat. Wet earth sticks to treads, suspension and bodywork. Drive from the muddy bank onto grass to leave a diminishing trail. A short dip can leave a visible coating. Sustained immersion washes the tread, then the exposed panels. Sheltered mud lasts longest. Each Névé belt carries deposits between its two stations while the suspension collects mud locally. Medium and High add clumps on the suspension and stains from landing clods.

**Clean vehicle** removes the vehicle deposits and leaves the ground marks in place. Reset, restore and switching Off clear both. Ground marks fade within 30 seconds and can disappear sooner as new tracks replace them. Ruts in Drive are visual. The [physical soil experiment](soil/README.md) runs separately.

Headlights follow Home's lighting and can be toggled with **L**; brake and reverse lamps follow the controls independently. The laboratory lists each wheel's travel in millimetres alongside normal load and slip. These render effects do not alter accepted physical state.

Impacts can dent the private body mesh, move the bumpers inward and reduce propulsion. The HUD reports condition and remaining drive authority. Severe suspension bottoming is recorded as estimated damage, but does not change spring/damper parameters or detach wheels. **R** recovers and repairs the truck while marking the run assisted. Reset starts an intact valid run. See [effects, damage and suspension evidence](../../docs/research/rc-monster-truck/RCV-effects/README.md) for scope, assumptions and captures.

**Save state / Restore** uses `user://rcv/checkpoint.json` for the Bisonte and a vehicle-specific filename for other rigs. Version 4 checkpoints preserve physical state, damage, contact episodes and applied controls. Restore requires the matching vehicle, course, experiment, solver, water model and backend build. A successful restore pauses the run and clears cosmetic dirt and particles.

**After a build change**, saving a new run can leave the previous checkpoint in a sibling `.previous` file. The garage reports its location. Keep that file. To resume the older run, open the original build with the same vehicle, course and experiment. Use **Review saved setup** and **Restore**. A compatible backup can be read when the new primary belongs to another build. Changing the graphics tier alone leaves save compatibility unchanged.

Version 4 recordings export CSV plus JSON identity/event metadata under `user://rcv/`, including damage, requested/applied controls and water/mud diagnostics. The ten-minute recording limit pauses with the data retained. Export failures retain the recording and prevent a destructive reset, parameter change, restore or exit until saving succeeds.

The [strict RC audit](../../docs/research/rc-monster-truck/RCV-audit/README.md) corrects contact-damage attribution, interrupted-recording provenance, save recovery, landing scoring and render-input/setup failures. Damage snapshot version **2** retains 19 float64 values but changes impact classification; earlier damage-version checkpoints are refused, so start a new run. Failed checkpoint replacement preserves the previous file; if rollback also fails, the garage shows its backup path and Restore can discover compatible backups after restarting. Fault-interrupted recordings remain exportable and are explicitly marked invalid. No power-loss or concurrent multi-process save guarantee is claimed.

The optional native evaluator supports Windows/Linux x86_64 and Apple Silicon source checkouts. A fresh checkout uses the GDScript reference until the pinned build is installed. The macOS export uses the reference evaluator. [Native build and installation](native/README.md) The reference backend exceeds the 240 Hz tick budget. Recent native Session measurements also exceed the 4.167 ms P95 budget in some runs; sustained target-machine qualification and the stricter 500 µs target remain open. See the [current timing scope and values](../../docs/research/rc-monster-truck/RCV-handling/README.md).

The research-only [runner](run_experiments.gd) uses the same strict vehicle/course loaders and 240 Hz dynamics kernel as the activity: one RK4 substep on ordinary dry terrain, with steps capped at 1/480 s near water. Regression and step-refinement checks passed; target-machine performance qualification remains open. It injects controlled initial states directly because the interactive Session intentionally has no state-injection API. `braking` records four matched trials in one CSV (asphalt, gravel, grass and slippery); `bump` starts at the synthetic bump lane; `drop` starts 0.45 m above the supported start pose; `rollover` records neutral releases at 35°, 55° and 75° about the right-side tire line. The 35°/55° pair straddles a fixed-ground-edge `atan2(half_track, CG_height)` comparator. A second approximate spherical tire-center normal-moment estimate is derived from the tire radius and static compression; the 55°/75° pair brackets that estimate. Neither reference is a compliant-truck acceptance bound. The runner records per-wheel contact loss, per-probe hull contact, roll and slip. The [Python analyzer](analyze_recording.py) verifies source and recording hashes, independently checks sprung-plus-hub system center-of-mass ballistic motion with air drag before contact, reconstructs analytical bump heights and both rollover geometry references from raw profile data, and reports ideal constant-friction braking distances alongside the observed traces. The sprung chassis alone can depart from free-fall motion because suspension forces transfer motion internally.

Run a deterministic scenario from the repository root on Windows:

```powershell
$RcvGodot = (Resolve-Path '.tools/Godot_v4.7.2-stable_win64_console.exe').Path
$RcvOut = (New-Item -ItemType Directory -Force '.tools/rcv/experiments').FullName
$RcvRunner = (Resolve-Path 'research/rc-monster-truck/run_experiments.gd').Path
& $RcvGodot --headless --path app --audio-driver Dummy --script $RcvRunner -- --scenario=braking --duration=3 --output="$RcvOut/braking.csv"
python -B research/rc-monster-truck/analyze_recording.py "$RcvOut/braking.csv" --output "$RcvOut/braking.analysis.json"
& $RcvGodot --headless --path app --audio-driver Dummy --script $RcvRunner -- --scenario=rollover --duration=3 --output="$RcvOut/rollover.csv"
python -B research/rc-monster-truck/analyze_recording.py "$RcvOut/rollover.csv" --output "$RcvOut/rollover.analysis.json"
```

The runner accepts only `--scenario=braking|bump|drop|rollover`, required `--output=<fresh .csv>`, and optional `--duration=<seconds>` (default 3 s, maximum 15 s). Duration must represent a whole number of 240 Hz public ticks. The output directory must already exist; the runner refuses to replace either CSV or JSON sidecar. The CSV stores the full 31-value state and wheel/hull contact diagnostics at each public tick. The JSON sidecar binds the run to exact vehicle and course identities and the CSV hash. The analyzer requires `complete: true`, complete sample counts, monotonic tick times and matching bytes before producing a report.

The separate [activity jump driver](drive_jump_landing.gd) uses the actual activity, supported `jump_start` location and accepted driver controls, without state injection or recovery. Launch it as an external Godot `--script` with `-- --throttle-ticks=300 --output=<absolute-fresh.json>`; the existing parent directory is required and throttle duration must be 1–1200 ticks. Optional `--gravity-scale=0..2` applies the same explicit laboratory experiment and records its distinct identity. The driver records the actual accepted control tape and its hash, backend/model/course identities, wheel contacts, AIR-to-ground HUD transition and 120 settling ticks after the first landing. Its success gate additionally requires the existing landing toast, which needs more than 0.08 s airborne. The observed first hops were shorter and therefore correctly fail that additional gate; inspect the outcome instead of treating any written trace as success or extrapolating that window to later jumps.

The run inputs are all estimates where the original delivery supplied geometry only. Surface friction, masses, spring/damper values, motor/brake torque and inertias are not measured. The drop oracle applies only to the complete sprung-plus-hub center of mass before first contact. The bump check verifies that renderer/course geometry matches the analytic road function; it does not validate point-probed obstacle enveloping. The braking reference is ideal constant-friction kinematics and does not establish real stopping performance. The rollover experiments show only how this estimated model responds to the 35°/55° balance comparison and 75° over-center release; they do not validate a real rollover threshold, recovery or handling. The interactive R key performs a manual recovery that invalidates the run; natural self-righting qualification remains open.

### Cost and backend check

The aircraft native kernel and the [ground-vehicle evaluator](native/README.md) are separate installations. Source checkouts without the latter run both trucks in GDScript reference mode, even when aircraft use native physics. Install matching verified artifacts using the native guide before interpreting a native performance result.

On an admitted source host, run the checked synthetic practice-course benchmark for each vehicle. Replace the vehicle ID with `monster-car-2` for the nitro car:

```sh
python3 tools/godot/run_checked.py --out-dir tmp/rcv-cost-checks --timeout 180 -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/rc-monster-truck/bench_runtime.gd" -- \
  --vehicle=mt8-bisonte --require-native
```

`--require-native` refuses a reference fallback before driving. Unknown/repeated options and unknown vehicle IDs fail. The report distinguishes the actual composite and body backend identities, runs with and without recording, and requires all 300 accepted ticks plus 301 samples for the recording run. The unchanged `Cost.measure()` source call defaults to Bisonte for the package verifier. This fixture excludes the airfield, rendering and scene listeners; use the production-airfield probes and a rendered God Test for those costs. Mean/p95 real-time gates and the 500 µs target are separate from successful execution.

The [11 December diagnosis](../../docs/research/rc-monster-truck/RCV-44/README.md) records the missing native installation, CPU attribution, matched trajectory hashes and blocked GPU control. Run the cost-tool admission/recording regression on the pinned editor into a fresh directory with `python3 research/rc-monster-truck/test_bench_runtime.py --godot "$(app/get-godot.sh)" --out tmp/rcv-cost-tool-tests`.

The [prepared native geometry follow-up](../../docs/research/rc-monster-truck/RCV-45/README.md) measures the production airfield path for both cars. It prepares terrain and track data once per detached session road, following the aircraft's prepared-configuration approach. The synthetic practice-course check above does not exercise this acceleration. Geometry byte parity and complete-road isolation/fallback checks live in `native/geometry_parity.gd`; the [native guide](native/README.md#prepared-airfield-geometry) owns its runtime contract.

### Bounded Windows runtime and package verification

Run the bounded Windows runtime and package evidence tools into a fresh evidence directory. Use the regular Godot executable for the Python-managed subprocesses; the timeout controller must own the actual process. The runtime verifier retains one log per check and a JSON receipt. The package verifier copies the current working-tree app without its import cache, includes the existing aircraft export plugin's external authoring proofs, and writes a Windows export, logs and a receipt.

```powershell
$RcvGodotApp = (Resolve-Path '.tools/Godot_v4.7.2-stable_win64.exe').Path
$RcvEvidence = Join-Path $env:TEMP ("openrc-rcv-" + [guid]::NewGuid().ToString("N"))
python -B research/rc-monster-truck/verify_runtime.py --godot $RcvGodotApp --out (Join-Path $RcvEvidence 'runtime')
python -B research/rc-monster-truck/verify_package.py --godot $RcvGodotApp --out (Join-Path $RcvEvidence 'package')
```

Add `--include-menu` to the runtime verifier to also run the broad Home and Home-layout regressions. The truck menu transition test always runs. To verify RC independently when another aircraft's export proof blocks the shared application export, use `--isolated-rc --require-native` with a new package output directory. This changes only the disposable snapshot entry point and does not qualify the full application release. A separate `--isolated-rc --reference-backend` run verifies the compiled GDScript fallback without generated native artifacts.

The package verifier embeds its cost entry in the disposable project before exporting. Official Godot 4.7 release templates disable path overrides, so passing an external `--script` to a release executable would not prove that the benchmark ran. Successful cost evidence must identify `debug_build: false` and the expected backend. Package startup success and the two performance gates are reported separately.

Each runtime check has a 300-second timeout; package import, export and startup steps have 360-second timeouts. A timeout is a failed check even if a report was written. Inspect each receipt's status and check exit codes. The package report is a fresh copy of the current working-tree app plus required export proofs; it is not a clean Git clone or evidence for other operating systems. These bounded checks do not establish physical validity or target-machine frame pacing.

Run the generator freshness/mutation checks and process-level experiment tests with:

```powershell
$RcvGodot = (Resolve-Path '.tools/Godot_v4.7.2-stable_win64.exe').Path
$env:OPENRC_TEST_GODOT = $RcvGodot
python -B research/rc-monster-truck/build_vehicle_data.py --check
python -B research/rc-monster-truck/test_vehicle_data_generator.py
python -B research/rc-monster-truck/test_experiments.py
```

These tools verify deterministic software behavior, not the remaining gates in the [active RCV plan](../../docs/plans/rc-monster-truck.md). Do not mark the vehicle calibrated, physically validated, roll-qualified or performance-qualified from these synthetic experiments.
