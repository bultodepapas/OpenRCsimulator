# FPV camera, input and gate-scoring specification

**Status:** written 2026-11-11 and now implemented. The code cites §1, §2 and §3, so the numbers stay. Current behavior and open work: [drone racing plan](../docs/plans/drone-racing.md). Shared FPV for other vehicles: [Universal FPV](../docs/plans/universal-fpv.md).

## 1. Camera: exact ownership and projection

**Implemented** in [multirotor_camera.gd](../app/vehicles/multirotor/multirotor_camera.gd). The activity computes one interpolated pose per frame and gives that same pose to the airframe, rotors and camera. Nothing in the camera writes to physics or scoring. Godot propagates a parent's interpolated transform to its children even when a child turns interpolation off, so the moving branch must not be interpolated twice.

`p_N` is the CG in NED metres, `R_NB` the body-to-NED attitude, `r_B` the mount offset from the CG in FRD metres, and `C(N,E,D)=(E,-D,-N)`. For upward tilt `θ`:

```text
p_camera_world = C (p_N + R_NB r_B)
f_camera_world = C R_NB (cos θ, 0, -sin θ)
u_camera_world = C R_NB (-sin θ, 0, -cos θ)
```

At level attitude, 40° tilt gives body forward `(0.7660, 0, -0.6428)` and up `(-0.6428, 0, -0.7660)`. At 90° roll the picture rolls with the craft; there is no horizon lock.

The user value is **horizontal** FOV. With `KEEP_HEIGHT`, `vfov = 2 atan(tan(hfov/2)/aspect)` from the actual picture size. At 120° horizontal that is 88.5072° at 16:9 and 104.8218° at 4:3. A 4:3 picture inside 1920×1080 is 1440×1080 with 240-pixel bars and must use its own aspect. **There is no 4:3 mode yet.**

The 40° tilt and 120° FOV are product defaults, not a calibration. Real lenses are not pinholes: the [RunCam Phoenix 2 SP](https://shop.runcam.com/runcam-phoenix-2-sp/) lists 4:3 H122°/V92° and 16:9 H122°/V68°. Never read a maker's diagonal angle as horizontal FOV.

The interpolated picture is about one 4.167 ms tick behind the ideal simulation clock. That is scheduling, not measured latency. Do not add hidden smoothing or video delay.

Checks still worth running in a real renderer: edge rays at 60° for a 120° view at 1080p; near clipping and depth fighting at several tilts; and history reset on respawn, so the camera does not sweep across the track.

Sources: [Camera3D](https://docs.godotengine.org/en/latest/classes/class_camera3d.html), [CameraAttributesPhysical](https://docs.godotengine.org/en/latest/classes/class_cameraattributesphysical.html), [advanced interpolation](https://docs.godotengine.org/en/latest/tutorials/physics/interpolation/advanced_physics_interpolation.html), [reset order](https://docs.godotengine.org/en/latest/tutorials/physics/interpolation/using_physics_interpolation.html).

## 2. Controls, radio setup and latency

**Implemented** in [multirotor_input.gd](../app/input/multirotor_input.gd) and the shared controller profiles. Physical radio and gamepad sessions are [open](../docs/plans/drone-racing.md#open-work).

Calibrate a centered axis as `x=(raw-center)/(max-center)` above center and `(raw-center)/(center-min)` below, invert if configured, and clamp to [-1,1]. Normalize absolute throttle between its endpoints to [0,1].

**Check:** endpoints `(-0.9, 0.1, 0.8)` map the center to 0, raw 0.45 to +0.5 and raw −0.4 to −0.5 before inversion.

- Calibration and one selected deadzone feed **one** rates curve. The quad skips the gamepad cubic expo. Shaping done inside the radio cannot be recovered from the received axis, so state it as a setup assumption.
- Expected signs: roll right gives positive roll rate, stick forward gives nose down, yaw right gives positive yaw, throttle up increases 0–1.
- `RcInput.armed` means the device is ready. Motor arming is separate and needs OFF, then ON, at low throttle.
- A USB receiver can stay listed while the transmitter is off. A static axis does not prove an RF failure.
- Do not guess channel order from a device name. [EdgeTX USB joystick](https://manual.edgetx.org/color-radios/model-settings/model-setup/usb-joystick) output is configurable.

**Latency method.** The [F6 marker](../docs/FIRST-LAUNCH.md#8-film-stick-to-screen-latency-f6a) measures stick to marker, not aircraft response or radio-link delay. Stick to first visible scene change is a second, different measurement. For each, use at least 30 transitions per direction and report median, p95, range, camera timing error, radio, link, OS, GPU, display and mode. One tick is 4.167 ms of sampling granularity, not a latency budget. Never call a callback gap a USB poll rate, or a submitted frame a displayed one. No FPV latency has been measured.

Sources: [Godot Input](https://docs.godotengine.org/en/latest/classes/class_input.html), [EdgeTX joystick report](https://manual.edgetx.org/edgetx-how-to/joystick-mapping-information-for-game-developers), [Betaflight setup](https://betaflight.com/docs/wiki/getting-started/setup-guide).

## 3. Race scoring and atomic publication

**Implemented** in [gate_crossing.gd](../app/sim/race/gate_crossing.gd) and [race_director.gd](../app/sim/race/race_director.gd). Rules: [02 §8](02_ENGINEERING_CONTRACTS.md#concrete-first-local-race-rules).

**Swept rectangular gate.** A gate has center `c`, unit normal `n` in the allowed direction, in-plane axes `u,v`, and half sizes `w,h`. For an accepted piece `p0` at `t0` to `p1` at `t1`:

```text
d0 = n·(p0-c)   d1 = n·(p1-c)      directed crossing needs d0 < 0 and d1 >= 0
λ = -d0/(d1-d0)   q = p0+λ(p1-p0)   t_cross = t0+λ(t1-t0)
inside      |u·(q-c)|+ε < w  and |v·(q-c)|+ε < h
outside     |u·(q-c)|-ε >= w or  |v·(q-c)|-ε >= h
unresolved  otherwise
```

With `ε=0`, the exact aperture edge is outside. An endpoint on the plane counts for the piece that ends there, never for the next one. Starts on the plane, coplanar pieces and wrong-way travel do not score. The scoring point is the CG. Hull and rotor contact is separate and can happen before or after the crossing.

This is exact only for a straight segment. A path can cross and return between endpoints, so endpoint signs alone cannot prove that no crossing was missed.

**Numerical fixture:** `n=(1,0,0)`, `u=(0,1,0)`, `v=(0,0,1)`, `c=0`, `w=h=0.75 m`, `p0=(-0.05,0.25,0.4) m`, `p1=(0.1166666667,0.25,0.4) m`, 40 m/s, `Δt=1/240 s`. Then λ≈0.3, the crossing is 1.25 ms after the tick starts, and it is inside. Changing the `u` coordinate to 0.75 m gives no score. A common rotation must not change the outcome.

**Curvature bound.** With normal acceleration at most `A`, a chord deviates by at most `A h²/8`. For `A=100 m/s²` and one tick that is 0.217 mm, or 0.217 ms of timing at 1 m/s and about 0.0054 ms at 40 m/s. So a straight-line test does not prove accuracy for a grazing pass. The code declares its own envelope in `race_director.gd`.

**Difference from the proposal.** The proposal kept a crossing that came clearly before a crash in the same tick. The code voids every crossing on a crash or depletion tick, because the event time inside the tick is not located. A located event policy could reduce those false voids.

A listener on `stepped` must not own the score: it could publish a race state from a different tick and could not roll back. Local rules are not FAI or MultiGP compliance ([FAI rules index](https://www.fai.org/page/documents-and-rules), [MultiGP UTT](https://www.multigp.com/universal-time-trial-utt/)).

## 4. Performance, pacing and latency

Budgets and current results are in the [racing plan](../docs/plans/drone-racing.md#11-acceptance). Method:

- **Physics cost:** record raw per-tick time around the whole transaction on a named idle host and exported build. `Simulation.step_usec` is smoothed and cannot give p95. Include ground contact, low voltage and near-gate cases. Report p50/p95/p99, maximum, ticks over 4.167 ms, and simulated time over wall time. Below roughly 20 frames/s the 12-tick catch-up cap can make simulation slower than real time.
- **Frame pacing:** a warmed native run of at least 60 s at 1920×1080 with raw timestamps, counts above 1.5 and 2.5 refresh periods, and stalls listed apart. A 59.94 Hz mode has a 16.683 ms period. A p95 of 16.67 ms still allows about three late frames per second. Proposed screen for a fixed 60 Hz display: p95 ≤1.05 periods and p99 ≤1.10.
- **Latency:** §2, in the same configuration. Any limit is a product decision.
- Headless and software-rendered runs do not qualify a target GPU.

## 5. Firmware-style settings workspace

Not built: there is no rates or settings screen, and `Rates.import_cli()` is called only by tests. The design and its limits are in [08](08_SETTINGS_SCHEMA_IMPORT_AND_TESTS.md).
