# FPV baseline audit and executed evidence

**Status:** historical evidence, 11 November 2026, for OpenRC `7bff78490f9af5c1664f47c8ba865a92b3430920`. Every design gap found here has since been built. Current code: [drone racing plan](../docs/plans/drone-racing.md#2-code-ownership). The complete original, with probe source, printed output, all 20 numerical results and the per-file hash list, is in Git: `git show 598db79d0:FPV/06_SOURCE_AUDIT_AND_EVIDENCE.md`.

## What the audit found, and what exists now

| Finding at the baseline | Resolution in current code |
| --- | --- |
| **1. Sampled control was not transactional.** `Plant.pre_tick` stored `duties` on the plant object, outside rollback; `prepare_reset` could evaluate loads from those stale commands. | The opt-in `framed-sampled-v1` protocol (DR-16a): [vehicle_model.gd](../app/sim/vehicle_model.gd), `prepare_reset_frame()` in [simulation.gd](../app/sim/simulation.gd). Tests: [test_sf_framed_sampled.gd](../app/tests/test_sf_framed_sampled.gd) |
| **2. Race state must commit with the physics tick.** An observer on `stepped` runs too late. | [race_director.gd](../app/sim/race/race_director.gd) runs inside the composed endpoint and keeps bounded checkpointed state |
| **3. Gamepad sticks were already shaped by cubic expo,** so a rates curve on top would apply expo twice. `RcInput.armed` is device readiness, not motor arming. | [multirotor_input.gd](../app/input/multirotor_input.gd) reads calibrated, pre-expo axes; motor arming lives in the [flight controller](../app/physics/multirotor/flight_controller.gd) |
| **4. A third vehicle type crosses more than the launcher.** `is_rotorcraft` and its negation sent unknown types to airplane code. | A separate multirotor activity and [catalog](../app/app_state/vehicle_roster.gd) route. Tests: [test_mr_activity.gd](../app/tests/test_mr_activity.gd) |

**Kernel facts to remember.**

- `Simulation.step()` does not check `paused`; only `_physics_process` does. A manually stepped session must guard its own holds.
- `last_loads` is the **start-of-tick** load, not an endpoint measurement.
- Endpoint events are appended after located events; the kernel does not sort them by time.
- An accepted publication whose observer fails is a committed observer fault, not a rollback.
- Box proxies rotate by heading only and capsules are vertical, so tilted gates need a new qualified proxy or must be refused.
- Software determinism does not establish physical fidelity.

## E.1 Environment and scope

The existing `test_dr_multirotor_kernel.gd` and its source dependencies were copied unedited into a **73-source minimal headless project** (240 Hz, 12-step cap, compatibility renderer) and run with **Godot 4.8.beta2.official.cafc17a19** through `tools/godot/run_checked.py`. Autoloads, assets, UI and rendering were left out. This was not a full project import, CI pass, physical test or 1080p benchmark.

Verified editor executable SHA-512:

```text
428dca05774fb1b163d13a362bb00d0eb82a447634bf717d24fca9944d9f10e75a8bca30222b648ec87da7125339895d8c6985de0a8767b4df5a44d00de35dc9
```

## E.2 Checked-runner results

| Run | Meaning | Raw log SHA-256 |
| --- | --- | --- |
| dr-existing-kernel-yo9bo4j1 | 15 checks, 0 failed | `9808c4119c4bc770ae9800643fda83ad7a328bb1e3da5e82b4bdb4715f33f3bd` |
| dr-minimal-import-fzo091wh | Minimal source closure imported | `0f2efc4409010571ed4a29bbc5ee05fbad0d2732989f1388285a28b0e767d322` |
| dr-transaction-gap-5b8ol7uw | Known defect reproduced | `55ad32ea25f37ff108bd8170f67ffd5823668c7c4c68df81a51747afbd7f55fc` |

**The reproduced defect.** A nonfinite stage was refused at tick 0. Body, continuous and aux arrays rolled back, but the plant's private duties kept the refused command `[0.1, 0.8, 0.8, 0.1]`. The next `prepare_reset` of the same frame then gave a yaw moment of 0.787007672634271 N·m, against 0 when the duties were primed. This proves the old reset inconsistency only; it says nothing about the later fix, which has its own tests.

## E.3 Reproducing

The kernel test still exists and runs through the [checked runner](../docs/tools/shared.md#one-godot-script). The probe source is in the original file named above and targets the baseline commit; do not adapt it into a success test for current code.

## E.4 Numerical reference suite

Twenty standard-library Python cases passed, twice, with identical JSON. They check Betaflight 4.5.2 Actual rates, the wrench matrix, rotor momentum and work, the shared bus, clearance, FOV, sample phase and units. They are arithmetic checks on synthetic values, not a firmware port or evidence about hardware.

| Artifact | SHA-256 |
| --- | --- |
| `reference_oracles.py` | `628a33a210269feb6db17fde2422089288bd3f7e0089eb7963d6180d7a1571ae` |
| `reference_oracles.json` | `757183c5a71c6d20ac9891d288c40569e2c78b62a3cbf38ec6f1158647303b56` |
| `source_manifest.json` | `74ac306b3a769aac87dc62c272c42c91449c56b2626912082cdb86d647e1e7e0` |

The runnable script, byte for byte, is [reference_oracles.py](../research/drone-racing/DR-03/reference_oracles.py). A newline change alters its hash.

## E.5 Complete numerical result

20 of 20 passed. A retained report and the platform differences are in [DR-03](../research/drone-racing/DR-03/README.md); the report embedded here originally is in the Git copy.

## E.6 Corrections made by the independent review

These became contracts in [02](02_ENGINEERING_CONTRACTS.md):

1. An endpoint motor cut is not equivalent to a cut at the event time. (The code uses the endpoint cut; the located cut is still open.)
2. A body-only reset preparation is not enough for a full controller frame.
3. The input cursor commits with the tick, before observers run.
4. Registered finite state can be guarded; arbitrary captured objects cannot.
5. Recovery evidence is collected without integrating, and commits on the first resumed tick.
6. A gate crossing must match the final accepted endpoint, not only an unfiltered path.
7. Throttle is checked at the exact GO boundary; a failed GO stays inhibited.
8. Tie rules for scoring do not reorder the physics.
9. Record both the sampled command and the cut that overrides it.
10. The whole position uncertainty must clear the aperture, not only the nominal point.
11. A finished attempt enters a bounded checkpointed outbox together with the reset, then is saved with visible failure and retry.
12. Allocation uses the finite torque/thrust coefficient ratio, never 0/0 at a stopped rotor.

## E.7 Source closure

All 73 recorded source hashes match the files at the baseline commit, checked again on 22 December 2026. Reproduce any of them with `git show 7bff78490f9af5c1664f47c8ba865a92b3430920:app/<path> | sha256sum`. The full list is in the Git copy.
