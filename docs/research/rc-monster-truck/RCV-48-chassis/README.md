# RCV-48 · Shared chassis audit, 16 December 2026

The two stock cars use the same mechanical model. The audit found duplicated tick handling and a suspension load owned by the nitro engine adapter. The [common chassis contract](../../../plans/rc-native-dynamics.md#shared-car-physics) now covers both. No vehicle data, mesh, animation, visibility setting, tire iteration limit or clock rate changed.

## What should feel different

The [Bisonte](../../../../app/data/vehicles/ground/mt8_bisonte.json) and [MONSTER CAR 2](../../../../app/data/vehicles/ground/monster_car_2.json) have different parameter estimates. The table uses the normalized model's per-corner convention. Neither setup represents a measured damper or tire curve.

| Input | Bisonte MT8 | MONSTER CAR 2 |
| --- | ---: | ---: |
| Sprung mass, kg | 4.800 | 4.952 |
| Unsprung mass per corner, kg | 0.180 | 0.5186 |
| Spring stiffness, N/m | 900 | 236.55 |
| Damping, N·s/m | 45 | 15.40 |
| Spring preload per corner, N | 0 | 12.14 |
| Tire radius, mm | 100 | 87 |
| Tire stiffness, N/m | 6,500 | 6,000 |
| Front fraction of service braking | 85% | 50% |
| Hull spheres | 6 | 9 |

At nominal gravity the Bisonte spring compresses about 13.1 mm from its unloaded datum. The nitro spring supports the sprung weight at its authored zero. That difference in the travel readout follows from the choice of datum. It does not imply a rigid suspension. The heavier hubs and softer springs also change the actual transient response. Both tires use 0.04 s slip relaxation and a 0.9 friction multiplier. Both models use the same four tire stations in FL, FR, RL, RR order, with installation-specific positions. Hull probe counts describe body shape and remain independent of tire count.

## Corrections and boundaries

- [Suspension](../../../../app/physics/ground_vehicle/vehicle_dynamics.gd) now owns preload during placement, driving, force reporting and energy evaluation. Previously only Nitro injected it after placement. [VehicleData](../../../../app/physics/ground_vehicle/vehicle_data.gd) now admits a nonnegative preload with either motor. The [swap test](../../../../app/tests/test_nitro_dynamics.gd) installs electric drive on the same preloaded chassis, stops the combustion engine and compares dry and immersed motion, contact channels and energy with brake, steering and asymmetric external forces. It checks equivalent applied loads, energy difference, zero versus absent preload, input isolation, malformed quantities and an engaged clutch with a deliberately low electric speed limit.
- [Session](../../../../app/sim/ground_vehicle/session.gd) now hands either power source to the same tick integrator. Nitro retains its clutch, fuel, service, no-reverse behavior and two extra states. The [installed check](../../../../app/tests/test_rcv_native_steps.gd) rejects the second RK stage on each car and requires an unchanged state, tick and control tape. Normal native operation computes the first derivative inside the extension. A trial that always sent this stage through the script boundary cost Nitro about 7–9% on several dry routes and was discarded.
- A dry wall stage had been treating its single cached center like an entire cache of water samples. The first whole-tick trial cost Bisonte about 2% on the technical route. The final path batches remaining dry contacts when only the center is present. Exact stage or initial-center hits still use ordered sampling. A pitched wall fixture forces all four stages through the batch and compares their final bytes to scalar sampling. Wall response completes the private evaluation result before publication, avoiding a deep copy at every stage.
- The two wire layouts retain their original names and sizes. The airfield manifest hashes the dynamics script. Course and solver implementation identities therefore change, including for stock trajectories with identical bytes. Keep old recordings with the matching build. Same-build restoration and replay remain mandatory.

## Loaded suspension correction

The previous zero-preload initializer used the free spring deflection even when that pushed through a bump stop. A terrain fit now admits up to 5 mm beyond nominal travel for either installation. This can admit a previously refused electric start. The separate flat practice initializer keeps its authored altitude adjustment.

The [loaded-stop regression](../../../../app/tests/test_rcv_vehicle_dynamics.gd) uses the supported lab settings of double gravity, half spring and stop stiffness, 1.5 kg ballast at 0.1 m, normal grip and damping. The old Bisonte travel of 68.647 mm left 74.586 N excess restoring force per corner. The new 51.886 mm balances the same load including the stop to within 1e-9 N. Nitro stayed at 36.890 mm. Both reached within 1 mm of their initial front-left travel after 60 neutral ticks in the practice session. This checks spring balance and settling. The authored spawn altitude can still permit a landing transient.

Adding 0.1 m/s downward velocity to each initial state and integrating for 0.1 s gave the following maximum absolute differences over four travel coordinates. The rates above 240 Hz are numerical checks only.

| Car | 240 vs 480 Hz | 480 vs 960 Hz |
| --- | ---: | ---: |
| Bisonte | 0.0673 mm | 0.0129 mm |
| Nitro | 0.2302 mm | 0.0914 mm |

## Recorded drives and timing

The table shows medians of three run means and three p95s on Uranio CT 603, Linux x86-64, using the installed native body and nitro midpoint. Each run records 480 ticks per route on the airfield with lake and 6,231 scenery proxies. The order was control, candidate, candidate, control, control, candidate. Each build contributed 11,520 ticks. The 91 half-second process checks during these six launches detected no competing Godot or compiler job.

| Car and spawn | Mean µs before → after | p95 µs before → after | Mean change |
| --- | ---: | ---: | ---: |
| Bisonte start | 733 → 679 | 893 → 835 | −7.3% |
| Bisonte track start | 709 → 651 | 873 → 813 | −8.2% |
| Bisonte technical | 1,224 → 978 | 2,212 → 1,625 | −20.1% |
| Bisonte rollers | 718 → 657 | 856 → 791 | −8.5% |
| Nitro start | 801 → 793 | 833 → 828 | −1.0% |
| Nitro track start | 861 → 854 | 936 → 928 | −0.9% |
| Nitro technical | 829 → 840 | 888 → 901 | +1.3% |
| Nitro rollers | 833 → 841 | 936 → 945 | +1.0% |

Bisonte encountered wall contact on 21 technical-route ticks. Nitro encountered none. The same start and controls need not bring both models to the same obstacle. No consistent Nitro speedup is established. The 500 µs target remains open.

## Reproduction and limits

Use the [test host procedure](../../../tools/test-hosts.md) and [recorded drive recipes](../RCV-48b-wet/README.md#reproduction). The control's ground sources match `085cf9bb48d8eda56cea0250b460a5febe14c074`. Compare only the four runtime files in [paired.json](paired.json) in control, candidate order. Both sides used the same verified development library on each host, the pinned 4.8 beta 2 editor and isolated headless projects with dummy audio. The native ABI and RK4 kernel remain unchanged. The script hashes version the new initialization and integration behavior.

The parity rows store ticks, immersed ticks, wall-contact ticks, airborne ticks and a SHA-256 digest. Hash a compact UTF-8 JSON object with sorted keys containing the report's `snapshot_sha256`, `control_tape_sha256`, `recording_samples_sha256`, `recording_sample_width`, `final` and `model` from `identities.model`. Compare course identities separately. For the reference comparison remove the ground extension in both disposable projects and change the observation script's backend requirement to `BACKEND_GDSCRIPT_REFERENCE`. Each route checks its own checkpoint after a further tick.

On Uranio and Ángela M1, all 16 native cases per host matched the control on state, telemetry, damage, events, accepted controls, recording bytes and contact counts. These include the eight scenery routes, six 480-tick observations and two 2,880-tick lake entries per build. On Ángela the six observations also matched between builds without the extension. Linux track-start checks retained both trajectory hashes and friction cap counts, including exact nitro replay. Mac background activity precluded a timing claim.

Both hosts passed 17,453 native parity checks, 167 installed native checks, 71 vehicle dynamics checks, 61 nitro and cross-powertrain checks and 34,299 geometry checks. Further focused runs covered session rollback, recovery and replay, checkpoint identity, obstacle and scenery contact, water forces and dispatch, steering, powertrain, passivity, damage, service, the suspension and support benches and all four aircraft golden flights.

The water cell dimensions and damage thresholds remain common estimates. Installation-specific displacement and impact measurements would help validate them. The damage observer also sees changes in flywheel energy during contact. Isolate that contribution in controlled impacts before changing damage calibration. The tank state still tracks fuel consumption without changing chassis mass.

These short headless checks establish software behavior for the measured configurations. Physical calibration, driver acceptance, full CI, Windows, signed exports, rendered frame pacing and GPU cost remain outside this comparison. Apply the [promotion gates](../../../plans/rc-car-performance.md#verification-and-promotion) before generalizing the timing results.
