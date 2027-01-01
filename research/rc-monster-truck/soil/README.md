# RCV-33.6 · Closed soil tray

This is a numerical experiment for [phase 6](../../../docs/plans/rc-surface-interaction/README.md#phase-6--calibrate-the-physical-soil-in-isolation). It runs outside the game. No profile here is calibrated for driving.

## Repeat the focused comparison

Run from the repository root on a little-endian host with a C++17 compiler, the pinned Godot and the [checked runner](../../../docs/tools/shared.md#one-godot-script). Each run needs a fresh trace path. Keep the trace out of Git.

```sh
mkdir -p tmp
set -eu
d=$(mktemp -d "$PWD/tmp/soil-check-XXXXXXXX")
echo "$d"
c++ -std=c++17 -O0 -ffp-contract=off -Wall -Wextra -Werror -pedantic research/rc-monster-truck/soil/test_soil.cpp -o "$d/run"
"$d/run" "$d/cpp.bin"
python3 tools/godot/run_checked.py --timeout 45 --require-text 'RCV_SOIL_REFERENCE pass' -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script "$PWD/research/rc-monster-truck/soil/test_reference.gd" -- "$d/cpp.bin"
```

[The C++ checks](test_soil.cpp) cover known loads, irreversible settlement, elastic rebound, repeated loading without slip, bare bed support, reversed slip, dry mass, shear dissipation, cutting work, lip capacity, checkpoint continuation and refused inputs. They print the support change at the same intrusion after a cut and the rut depth after 1/60 s with 240, 480, 960 and 1920 Hz subdivisions. Only the experiment changes interval length.

The native executable writes 48 command and result rows followed by all 2,048 final cells as uncompressed float64. The second block contains 20 four-wheel steps with six results per wheel and a second complete tray. [The Godot check](test_reference.gd) runs [the reference](reference.gd) from a fresh tray for each block. It requires byte agreement for all six output channels and both final state channels per cell. Both completion markers must appear, `RCV_SOIL_NATIVE pass` and `RCV_SOIL_REFERENCE pass`.

## Four wheels in one transaction

The second fixture moves the patches 20 mm per tick with 320 mm between axles and ±1.5 m/s of outward scrub. At tick 16 each rear patch reaches the first front cut. Both rear supports must fall below the corresponding front supports at the same imposed 6 mm intrusion. The test also reverses wheel enumeration, checks dry mass and rejects malformed fourth inputs without publishing any force or soil changes.

One to four patches can share a step. All use the same interval. The native implementation reads one initial tray and commits one candidate. The reference runs the existing patch law on private copies. To keep this ordering independent, the entire one-cell margin around each patch must be disjoint from every other patch and margin. Even two footprints that only share a potential lip are refused.

## Assumptions and units

[The native law](soil.hpp) uses a level hard bed with a mobile layer. Each command places an axis-aligned rectangular tread patch at integer north and east indices with a one-cell margin. Prescribe normal intrusion relative to the initial top surface, positive down, and slip velocity of the tread relative to the ground. The admitted input ranges are −100 to 60 mm intrusion, ±40 m/s on each axis and a positive step up to 1/240 s. These bounds keep the bench finite. They do not describe a vehicle's operating limits.

| Quantity | Value | Kind and source |
| --- | --- | --- |
| Tray | 64 north × 32 east cells, 20 mm spacing | Proposed storage trial in [RCV-33](../../../docs/plans/rc-surface-interaction/physics.md#transaction-and-storage) |
| Contact area | 40 × 80 mm | Estimated two-row by four-column footprint for this fixture |
| Tire stiffness | 6,500 N/m | Borrowed estimate from [Bisonte's data](../../../app/data/vehicles/ground/mt8_bisonte.json), distributed by patch area |
| Soil depth, lip limit | 40 mm, 16 mm above initial grade | Estimated for a closed tray with shallow layer and restricted deposition |
| Loose density, plastic strain limit | 1,200 kg/m³, 0.25 | Estimated to bound packed density at 1,600 kg/m³ |
| Yield and elastic moduli | 80 and 300 kPa | Estimated to exercise both plastic loading and stiffer rebound at RC loads |
| Contact friction limit, soil cohesion, tangent of friction angle | 0.75, 400 Pa, 0.45 | Estimated to exercise both load-limited and soil-limited shear |
| Slip for full shear strength | 0.05 m/s | Estimated linear transition from zero sliding force |
| Cutting energy per loose volume | 24 kJ/m³ | Estimated to exercise partial and saturated transport in the test domain |

Each cell stores the loose depth equivalent of its dry mass and the depth lost to compaction. Permanent height above the bed is their difference. Tire and recoverable soil compliance act in series under a common pressure. A linear yield branch increases the permanent depth loss until its cap. Unloading leaves the compacted depth in place. The normal test independently prescribes an intrusion for each target load, then checks the resulting support.

Slip work bounds the excavated loose volume. Separate north and east lips receive shares in proportion to absolute slip components. If a lip would overfill, all contributing cells reduce their requests proportionally. Unspent solids remain in the source column. A pure compression therefore never raises a berm. The trial state is private until validation succeeds.

## Open work

The inputs are synthetic. No measured tire footprints, moisture series or held-out tests are available here. The experiment lacks slope relaxation, diagonal footprint rotation, subcell interpolation and interacting contact patches. Its shear law describes sliding only. The work checks cover shear, excavation and irreversible compaction. A coupled vehicle still needs an energy audit including recoverable energy, transport, gravity and moving contact. Full-tray copies and scans are intentional for this test.

Keep these limits explicit before [runtime integration](../../../docs/plans/rc-surface-interaction/physics.md#transaction-and-storage). The game still needs its own solver identity, accepted state, replay and rollback, collision and mesh agreement, validation against physical measurements and hardware qualification.

## Re-enter a frozen rut

[The re-entry test](test_reentry.gd) applies a synthetic 3 mm intrusion and 1.5 m/s longitudinal slip for one step. It bilinearly samples the resulting height and slope under the left front tire of a Bisonte at rest. The same initial state and controls go to the production reference solver on the original and cut surfaces. The test checks isolated load loss, suspension response, repeatability and an unchanged tray. During this second encounter the survey is frozen and the vehicle solver supplies the entire contact force. This isolates the effect of changed geometry. It does not validate simultaneous yielding, traction, dynamic patch orientation or replay.

```sh
python3 tools/godot/run_checked.py --timeout 15 --require-text 'RCV soil reentry ok=true' -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script "$PWD/research/rc-monster-truck/soil/test_reentry.gd"
```
