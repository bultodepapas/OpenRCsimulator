# ONE · Cross-family physics experiments

**11 December 2026** · [Plan and migration order](../plans/one-engine-physics.md) · [Runtime audit](one-engine-2026-12-11.md) · [Source snapshot](https://github.com/bultodepapas/OpenRCsimulator/tree/301e6af08f68f54e6c9c1e1b3b2ca1c0472332df)

**Main result.** The truck mass solver can reproduce the coupled result for a one-wheel airplane pitch problem where the legacy wheel and body calculation leaves a 1.5 W imbalance under the fixture’s coupled kinetic-energy model. Sharing the kinematics alone would leave this error in place. The immediate candidates for reuse are the force projection, the compatible mass solve and the associated energy tests. Production adoption still needs multi-contact, steering, braking, shaft, moving-mass and time-integration evidence.

## Reproduce

Run from the repository root with Python 3 and GCC on Linux x86-64. The [runner](../../research/one-engine/physics_probe.py) builds the [C++ experiment](../../research/one-engine/physics_probe.cpp) in a temporary directory. It reads the repository lake data, compiles against the two source trees and removes the executables on exit. No engine install, project import or change to an installed library is involved.

```sh
python3 -B research/one-engine/physics_probe.py --mutation
ASAN_OPTIONS=detect_leaks=0 python3 -B research/one-engine/physics_probe.py --sanitize
```

Observed on Linux x86-64 with GCC 14.2.0, C++17, no fast math, contraction off. The optimized run used `-O2`. The second run used `-O1`, AddressSanitizer and UndefinedBehaviorSanitizer. Both completed. LeakSanitizer could not inspect this traced environment, so leak detection was disabled for the second command. Omit that override where supported. No leak verdict, rendering, timing, hardware, GDScript parity or release qualification follows from these checks.

```text
wheel: 5 matched slips, prescribed +0.2 Nm / -8 W, passive Fx=0.620689655172
pitch: stock residual=1.5 W, coupled power=-1 W
rotation: 144 matched free solves, standstill free=-4.72222222222 vs held=0 rad/s^2
moving hub: 4 corner slots, rotated row and transpose agree
air: 250 matched wrenches, max component delta=5.3290705182e-15, spanwise Fy=0 vs -8 N
lake: water D=0.434201229979, bed D=5.45, D=0.10 zero wind, D=0.30 refused
mutation: rejected wheel arithmetic order
mutation: rejected airplane tire force
```

The last two rows belong to the optimized run only. Scalar checks use `2e−12 × (1 + abs(expected))` on the stated SI values, rejecting nonfinite results. The reassociation check compares bits. These small synthetic ranges and bounds apply only to this experiment. For a port, use the original parity limits and the [release checks](../plans/one-engine-qualification.md#release-and-rollback).

## The wheel and body must exchange momentum

Reproduced the [GP-09 carrier witness](../../app/tests/test_wheel_coupling.gd) using [airplane wheel evaluation](../../research/native-kernel/src/nk_wheels.hpp) and [native rigid-body differentiation](../../research/native-kernel/src/nk_tick.hpp). The contact point is 0.05 m down, the datum is 0.04 m above the ground, forward speed is 2.95 m/s and pitch rate is 1 rad/s. The carrier contributes +3 m/s at the patch and relative wheel spin contributes −3 m/s there, giving zero slip. The normal load passes through the datum axis. Gravity is disabled. Apply −1 N·m about body Y. This constructed fixture isolates the carrier coupling, away from tire slip and translation work.

Use locked pitch inertia 1 kg·m², wheel axial inertia 0.1 kg·m², radius 0.2 m and axle along negative Y. With relative spin σ = 15 rad/s, locked inertia already includes the wheel. In the coordinates [pitch rate, σ], the mass matrix and instantaneous balance are

```math
M=\begin{bmatrix}1&-0.1\\-0.1&0.1\end{bmatrix},\quad
v=\begin{bmatrix}1\\15\end{bmatrix},\quad
Q=\begin{bmatrix}-1\\0\end{bmatrix},\quad
\dot T=v^T M\dot v=-0.5\dot v_1+1.4\dot v_2.
```

| Route | Pitch acceleration, relative spin acceleration (rad/s²) | Mechanical power | Residual against −1 W |
| --- | --- | --- | --- |
| Stock native wheel and body, evaluated against coupled kinetic energy | −1, 0 | +0.5 W | +1.5 W |
| [Truck factor and solve](../../research/rc-monster-truck/native/src/ground_vehicle_kernel.hpp) with the two active coordinates | −1/0.9, −1/0.9 | −1 W | Zero to fixture precision |

The truck solver receives the two-by-two block at pitch and first spin, padded with uncoupled unit diagonals and zero forcing. It preserves absolute axial speed in the unforced wheel. No truck geometry, full truck stage, live P-51 data or measured energy loss is involved. The [GP-09 wheel reference](../../app/physics/wheel_coupling.gd) already solves this case. The [multi-rotor coupling system](../../app/physics/rotor_coupling.gd) extends the reference to several rotating components. This experiment independently exercises its limiting case through another family's C++ solve. Keep this as a versioned legacy witness when the default changes. A new default must satisfy the coupled balance.

## One rotating coordinate across three implementations

Compared the [fixed-axis shaft helper](../../research/native-kernel/src/nk_rotor_coupling.hpp), [helicopter geared response](../../research/native-kernel/src/nk_helicopter_stage.hpp) and the truck factorization on the same free-spin problem. Use a unit locked inertia tensor, one rotor with unit axis a, axial inertia I, relative speed Ω, unit gear ratio and momentum coefficient `b = I a`. Use body rates (0.3, −0.7, 1.1) rad/s and external moment (0.25, −1, 0.625) N·m. Place b in the truck matrix's body rotation to first spin block. Supply the gyroscopic term on the right-hand side. The truck routine solves a prepared system and does not construct a helicopter.

For unit locked inertia, the gyroscopic term is perpendicular to a. With generalized shaft torque Q and external body moment M, the analytic spin acceleration is `(Q/I − a·M)/(1 − I)` in this normalized fixture. Sweep eight signed axes, two inertias, three positive speeds and three torques, including braking. All 144 cases matched this expression. The returned body accelerations and shaft reaction also satisfied the same balance.

At rest a negative free demand produced −4.72222222222 rad/s² in the unconstrained helper and zero under the helicopter unilateral stop. This compares helper semantics. It makes no claim that a stock airplane actually reverses its shaft. Use one free solve, with explicit stop, breakaway and reverse policies at the installation boundary. Preserve the zero-speed event and checkpoint state. Qualify non-unit gearing, several rotors, a non-diagonal body inertia and moving axes separately.

## Slip, torque and work

| Measured or checked | Inputs and oracle | Scope |
| --- | --- | --- |
| Five longitudinal speeds | Level wheel, 0.05 m radius, relative spin −20, 0, 20, 60, 100 rad/s at 3 m/s. Expected slip 4, 3, 2, 0, −2 m/s. Lateral speed +0.2 m/s to the right. | Airplane diagnostic velocity minus rim speed agrees with the truck's contact row applied to rates. |
| Airplane force | 10 N normal load, μ = 1, no anchor, brake or rolling resistance. Effective rim mass 0.012 kg, relaxation 0.03 s. Longitudinal force equals −0.4 times slip. At 20 rad/s expect −0.8 N and +66⅔ m/s² rim acceleration. | An independent force check precedes passing those loads into the truck projection. Truck tire force generation is outside this comparison. |
| Prescribed force | Separately apply −4 N at +2 m/s slip. Translation gives −12 W and torque +0.2 N·m gives +4 W. Net −8 W. | Validates the direction of spin work. The stock pitch load includes an additional spin reaction. |
| Moving hub | All four truck corner coordinate slots for one geometry, nonidentity rotation, nonzero body rates, travel speed and wheel spin. Check all 14 force entries against the scaled row and an independently expanded point velocity. | Covers the virtual-work identity. The prescribed steering-rate term is zero in this fixture. |
| Combined slip | Mobility rows (4,1), (1,2), requested force (1,2), slip (3,4), 10 N cap. Projected force (18/29, −27/58) N has zero total power. | A rule requiring each longitudinal and lateral component to dissipate independently would reject this valid boundary case. |

**Negative controls.** The existing `NK_MUTATION` changes the grouping of point velocity. With 1 and two equal products of 10⁻¹⁶, the original is the double immediately below 1 and the regrouped value is 1. The second build changes only a disposable header copy, suppressing longitudinal traction upstream of both force and rim acceleration. Each build must fail for its specific reason. A compile error or unrelated failure earns no credit.

## Drag and relative flow

The [airplane air-data helper](../../research/native-kernel/src/nk_aero.hpp) rotates world wind (1,2,3) through the inverse of quaternion (½,½,½,½). With body velocity (5,7,1) the relative air velocity is (3,4,0) m/s. At density 1 kg/m³ the dynamic pressure is 12.5 Pa. Adding the same world velocity to the vehicle and wind leaves all three components invariant.

Compare [fully extended airplane gear](../../research/native-kernel/src/nk_retractable.hpp) with an [isotropic helicopter fuselage](../../research/native-kernel/src/nk_helicopter_aero.hpp), zero fin areas and unit effective drag areas. Use arm (0.5, −0.25, 0.75) m, rates (1, −2, 3) rad/s and two perturbation conventions giving the same local relative velocity. The helicopter subtracts a wake, the airplane adds the negative of that vector as a local ambient correction. They represent different causes. Only the resulting velocity is matched.

For densities 0.8 and 1.225 kg/m³, sweep the Cartesian product of five values per velocity axis. Each of 250 cases checks all six loads using an independently formed velocity, Euclidean norm and the truck's rigid force transport. Also check relative power and the work of the wake. Maximum absolute difference between airplane and helicopter components was 5.33 × 10⁻¹⁵ in the respective SI units. Exact equality cannot be inferred. The truck helper only transfers a supplied force.

**Counterexample.** A pure 4 m/s spanwise flow gives zero for the horizontal section and −8 N lateral for the unit-area hull at density 1 kg/m³. An analytically evaluated [quad component law](../../app/physics/multirotor/airframe.gd) at (3,4,0) gives (−4.5,−8,0) N, compared with (−7.5,−10,0) N for full-speed drag. These distinctions affect handling even when all components call the same point-flow routine.

## Lake boundary

At [the authored lake](../../app/data/fields/lake.json) center N = 110 m, E = 125 m, time zero, the Python runner evaluates the two wave terms from [the water law](../../app/physics/lake_surface.gd) with full shore fade. The aircraft [native terrain sampler](../../research/native-kernel/src/nk_terrain.hpp) evaluates the authored bed on an empty dry table. The separate [native spatial sampler](../../research/native-kernel/src/nk_spatial_weather.hpp) uses a synthetic nonzero free-air control and the [default flat-site domain](../../app/physics/wind_spatial_config.gd). These are direct inputs to functions. The combination has not been demonstrated in an admitted gameplay session.

| Point, positive down | Height above instantaneous water | Observation |
| --- | --- | --- |
| −10 m | 10.4342 m | The synthetic free-air control returns 4 m/s north. |
| −0.50 m | 0.9342 m | The bed is 5.95 m below the point. Both clearances follow directly from the sampled heights. |
| +0.10 m | 0.3342 m | Spatial wind is exactly zero. |
| +0.30 m | 0.1342 m | Spatial sample refuses. The +0.25 m limit accepts, the next representable deeper coordinate refuses. |

[Fixed-wing ground effect](../../app/sim/flight_session.gd) samples dry terrain when in reach. [Native fixed-wing](../../research/native-kernel/src/nk_stage.hpp) passes an empty lake. [Helicopter height over radius](../../app/sim/helicopter_flight_session.gd) queries composed ground beneath the hub through [the environment](../../app/sim/environment.gd). Its weather admission separately refuses spatial wind. The [truck water model](../../app/physics/ground_vehicle/vehicle_environment.gd) uses mean level supplied by the course. Test these paths separately before changing any default. An airborne force station can be clear of water while outside the flat wind domain. This is a boundary-definition issue, with no demonstrated crash, trajectory error or physically calibrated overwater correction.

## Source identity hazard

Both [aircraft](../../research/native-kernel/build.py) and [truck](../../research/rc-monster-truck/native/build.py) builders hash top-level C++ sources and headers in their own source directories. A shared header outside both roots would escape those particular digests. The truck [reference identity](../../app/physics/ground_vehicle/vehicle_dynamics.gd) hashes its own script or remapped bytecode. The [airfield course](../../app/physics/ground_vehicle/airfield_course.gd) enumerates additional inputs separately. Extend dependency tracking before moving a shared calculation. Prove an edit to the common source invalidates every affected receipt and preserves unrelated eligibility. See [first delivery](../plans/one-engine-physics.md#delivery-order).
