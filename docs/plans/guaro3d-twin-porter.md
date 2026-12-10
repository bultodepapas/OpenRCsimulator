# Guaro3d Twin Porter integration

**Owner:** aircraft authoring, AS-VF / GTP-01…06. The owner requested an
`EXPERIMENTAL` flyable RC adaptation of Luis Fernando Corado Granadillo's
fictional PC-6 Twin Porter model.
[Source and credit](../../assets/aircraft/guaro3d-twin-porter/README.md) ·
[Generators and source evidence](../../research/guaro3d-twin-porter/README.md)

The [flight-realism plan](guaro3d-twin-porter-flight-realism.md) owns GTP-08…14:
primary aircraft and RC comparisons, physical gaps, priority, implementation
seams and acceptance for a more credible twin-engine flight model.

## GTP-01 — Source and permission

The supplied print-optimized OBJ contains 40 named source groups and 1,284,042
triangles. The original file remains in the owner's Downloads folder; its size,
hash and missing material library are recorded in the
[source manifest](../../assets/aircraft/guaro3d-twin-porter/source-manifest.json).
Source units, RC specifications and the author's material library were not
supplied. The [asset register](../../ASSET-LICENSES.md#aircraft-and-vehicle-resources)
records the project owner's confirmation of permission for v0.5.0.

## GTP-02 — Estimated RC installation

The generated [aircraft data](../../app/data/aircraft/guaro3d_twin_porter.json)
uses a chosen 1.60 m span, 2.0448 kg inventory mass and 0.31944 m² wing reference
area. The default finite-energy variant has one 4S 3200 mAh class pack; an ideal
bus variant is also available. Component locations, inertia, airfoil behavior,
control travel, gear and powertrain are estimates, not measured RC specifications.
The battery sits under the wing leading edge so a full-power ground run does not
nose over onto the propellers; the [ground-balance record](../../research/guaro3d-twin-porter/README.md#ground-balance--4-december-2026)
gives the shift, margins and flight-card changes.
The [planform reducer](../../research/guaro3d-twin-porter/measure_planform.py)
unions selected projected source triangles at 3,200 and 6,400 midpoint stations,
then adds an explicitly estimated center fill. This does not establish an airfoil
or measured aerodynamic area. Tail areas use gross convex envelopes.

The estimated motor class and the extrapolated three-blade propeller donor are
identified in the [physical generator](../../research/guaro3d-twin-porter/build_aircraft.py).
The [BA-2814-600 motor specification](https://innov8tivedesigns.com/pub/propcharts/BA2814-600-Specs.htm)
and [UIUC propeller measurements](https://m-selig.ae.illinois.edu/props/propDB.html)
are engineering context, not identification or qualification of an actual
installation. The motor sample supplies 610 rpm/V and 0.792 A no-load current
at 14.8 V per motor. The estimated DC resistance proxy uses 0.144 Ω per motor;
the equivalent pair uses 0.072 Ω and 1.584 A. That conversion is not measured
for this installation. The reference start speed is 13.0 m/s. Stall, trim and
handling predictions require independent evidence.

## GTP-03 — Equivalent propulsion boundary

The existing single-centerline electric law approximates two identical
co-rotating drives at equal RPM, duty and axial inflow. Within the donor table's
represented range, the configuration doubles propeller Ct and Cp, halves the
equivalent motor resistance, and doubles no-load current and rotating inertia.
The shared pack is evaluated once for the combined load. Outboard axis cant,
independent engine failure or thrust, separate wakes and independent propeller
strikes are not modeled. The equivalent centerline collision is not a pair of
outboard rotor contacts. Current limiting and motor/ESC thermal behavior are
also absent. Extrapolation and the single-law coefficient floor do not establish
general two-rotor equivalence.

A future repeated-installation capability would need separate shaft state,
locations, wakes and contacts, coupled shared-energy behavior, native/reference
parity, rollback and replay identity. It must not silently change the semantics
of this single-installation record or establish twin-engine acceptance by itself.

## GTP-04 — Model and product integration

The game GLB derives from the reduced source. Exact source overlap was removed
before reduction; the generated model clips the ailerons to the modeled outboard
span, leaving inboard aft panels and wingtip caps fixed, and separates the
connected tail tire from its fixed fork. The conversion retains
source CAD UVs, which repeat and overlap; the three 512-pixel flat-color OpenRC
paint bases support a limited starter kit, not a unique atlas. Each visible
three-blade propeller has its own pivot, driven by the common equivalent shaft.
The source geometry, runtime bindings, wheel profile and generated model are
identified by the [pipeline](../../research/guaro3d-twin-porter/README.md).

The experimental catalog record, finite-pack route, Workshop and skin-kit
identities, telemetry ID and author credit accompany the model. Landing statistics
remain unreviewed; physical wheel data alone does not establish landing credit.
Natural Random remains a separate admission. Cost estimates and game allowances
are identified in the existing economy records; unknown prices are not filled in
as measured costs.

## GTP-05 — Verification and qualification

The pinned headless Godot checks passed 71 physics assertions after the motor
retune and 74 model assertions on the current visual revision, without reported
engine errors or warnings. A 16-check session test accepted half-throttle trim
and field reset for both power sources and both start routes. Six selected
flight-card cases were valid for each current power source. A Windows native
fixture passed 101 assertions across six short parity cases and complete native
replays. The checks and their limits are recorded in the
[validation evidence](../../research/guaro3d-twin-porter/validation.json).
The skin kit passed its offline integrity and image-package round-trip checks.
None establishes physical validation, pilot acceptance, complete native flight
qualification or asset rights.

After the motor retune, a normal airborne finite-pack quick flight ran for two
seconds with the native backend and saved 481 trace rows. Godot reported one
leaked RefCounted ObjectDB instance at shutdown. This headless result does not
qualify UI, rendered pixels or performance; investigate the shutdown warning.

An isolated 1920×1080 model capture completed on Windows/RTX 3090. A separate
propeller-blur capture passed six checks but failed strict byte-identical repeat:
527 of 2,073,600 pixels differed by at most one 8-bit level per channel. This
remains a visual repeatability limitation, not a simulation replay result.

An initial runway case crashed immediately because a global minimum fuselage
height had been placed at the wrong aft station. The generator now derives each
belly probe from the frozen source vertices in its own region, without a height
offset. A retained pre-fix recording completed an exact reference replay; the
current finite-pack candidate then completed an open-loop replay with matching
tick and command tape. Its changes combine hull, motor and reference start; it
does not isolate the motor or establish exact candidate replay. The
[pipeline record](../../research/guaro3d-twin-porter/README.md#reference-flight-checks--30-november-2026)
retains the baseline and identifies both runs.

Complete the affected generator, loader, model/package proof, catalog, audio,
telemetry, Workshop, UI and skin checks on the stable candidate, followed by the
required CI, which has not been completed. Extend native/reference parity,
numerical checks and fault/rollback coverage as required. Retain and replay a compatible baseline on
its matching engine/backend before later tuning; follow the
[flight-log contract](../FLIGHT-LOGGING.md).

Separately inspect Home, Workshop and flight, neutral/full control travel, both
rotors, gear and collision alignment at verified 1920×1080; validate an exported
package and measure target-hardware performance. Extend the selected
[flight-test card](../../research/flight-test/README.md) where needed, then assess
pilot and physical acceptance against independent measurements. Software,
physical, pilot and hardware results are separate gates.

## GTP-06 — Presentation efficiency

Reduce coverage-measurement dictionary operations and share identical vertices
within each generated propeller-blur material band. Preserve stock asset,
Workshop and skin identities and all simulation inputs. The
[dated efficiency record](../../research/guaro3d-twin-porter/README.md#presentation-efficiency--30-november-2026)
owns measurements, compatibility tradeoffs, reproducers and remaining checks.
