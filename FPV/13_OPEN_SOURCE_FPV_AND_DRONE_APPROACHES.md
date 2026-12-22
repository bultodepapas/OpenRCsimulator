# 25 open-source FPV and drone projects

**Status:** source inspection from 11 November 2026. Nothing here was built, flown, benchmarked or integrated. Exact commits, licenses, file links and user reports: [15](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md). Rules for external code and the comparison packages P25/P26: [05 §8](05_VALIDATION_AND_IMPLEMENTATION_BACKLOG.md#external-code-rules).

**Main finding.** Keep OpenRC's own transactional kernel, and use open projects as comparison tools, references and log viewers. None is a drop-in replacement: the complete backends own their plant, clock and firmware state.

**Observed** means the code path was read at the linked commit. It does not mean that the feature works in a built product.

**Shared origins.** These are not 25 independent physics checks. libfpv uses SimITL and Betaflight; several front ends reuse Betaflight; Gazebo's motor model credits RotorS; RPG Quadrotor Control plugs into RotorS; FlightGoggles uses multicopterDynamicsSim.

## FPV front ends

### OSS-01

**KwadSim — A Godot-native racing/practice shell.** [GPLv3 text; assets separate; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-01).

**Observed.** The inspected Godot 3.2 code has local input, PID, mixer, motor and drag paths, plus lap/checkpoint handling and simulator packet structures. It is useful evidence that a compact Godot FPV game can separate its flight, race and presentation responsibilities. The local Kwad.gd path must not be described as automatically running Betaflight.

**OpenRC.** Study its scene layout only. Godot 3 code; do not port it.

### OSS-02

**FlowState — Checkpoint metadata and editable-track goals.** [GPLv3 text; historical snapshot; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-02).

**Observed.** Readable Python utilities in the inspected UPBGE repository assign checkpoint identifiers and initialize camera tilt, rate, radio-calibration and track/lap settings. Much of the game lives in a Blender file; its full flight implementation was not audited. This is a 2018 public snapshot whose relationship to the currently distributed product is unverified.

**OpenRC.** Ideas for offline practice and editable checkpoints (P23/P24).

### OSS-03

**WebFPVSimulator — Real flight firmware compiled to WebAssembly.** [GPLv3-or-later code; NOTICE exclusions; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-03).

**Observed.** The C simulation path consumes timestamped input, runs a firmware bridge and advances a plant at a 1 ms schedule; the project targets Betaflight 4.5.1 compiled to WASM. The repository also supplies a verification harness. Its reported test outcomes and physical-fidelity ambition were not independently reproduced here.

**OpenRC.** Reference for timestamped input and browser packaging. NOTICE excludes some media.

### OSS-04

**ShramkoGSFPV — Scanned scenes with explicit collision and configurable scale.** [MIT code; NOTICE/content exceptions; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-04).

**Observed.** The TypeScript source separates a fixed 1 ms model, a timestamped runner, calibration stages and voxel collision queries. VoxelContactWorld searches swept spheres; transformCollision applies a uniform scale/translation with explicit file-space conventions. The flight model uses a Y-up rendering frame and semi-implicit translation, unlike OpenRC’s NED/FRD RK4 core.

**OpenRC.** Optional scanned-world study (P24). Needs scan rights, metric scale and a collision hash.

## Firmware and complete backends

### OSS-05

**SimITL — A complete firmware-plus-plant backend.** [GPLv3 text; submodules separate; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-05).

**Observed.** The audited loop runs gyro updates, Betaflight or open-loop motor commands, and its own physical update at an 8 kHz substep. Its motor/physics source includes a battery, motors, thrust, gravity and rotor effects. The output boundary therefore belongs to a complete simulated aircraft, not just a flight-controller algorithm.

**OpenRC.** Optional separate comparison backend. Never combine its aircraft motion with an OpenRC plant.

### OSS-06

**libfpv — An engine-facing C API with explicit timing modes.** [GPL-3.0-or-later; dependency audit needed; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-06).

**Observed.** The public header exposes a default threaded timing mode, manual fpv_step(), host-provided static collision surfaces and render-facing drone/camera data. Its runner starts a native simulation thread. It packages SimITL/Betaflight for host integration, so it shares that backend lineage rather than supplying an independent aerodynamic validation.

**OpenRC.** Only in a separate comparison program, if a need appears. Manual stepping is not proof of checkpoint and restore.

### OSS-07

**OpenFPVSim — A headless experiment server with a Godot client.** [GPL code; font and part-data terms separate; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-07).

**Observed.** Rust source defines a multi-rate scheduler, float64 FRD/NED physics, a separate Betaflight SITL bridge and a Godot-facing session architecture. Translation uses semi-implicit Euler and rotation midpoint RK2. The bridge warns that resending the initial UDP packet can add a firmware tick; its validation guide labels the thrust-stand example synthetic.

**OpenRC.** Strong comparison candidate once parameters, timing and disabled effects are aligned.

### OSS-08

**Betaflight — The racing flight-controller behavior reference.** [GPL-3.0-or-later default; per-file scope; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-08).

**Observed.** The inspected PID, RC and SITL platform code separates radio/rate processing, control/mixing and simulated IMU/motor boundaries. This is flight-controller firmware, not a rigid-body world or racing game. Its current development snapshot is distinct from the 2026.6.2 settings target already pinned in documents 07–09.

**OpenRC.** Settings and reference vectors now; a controller-only bridge is P26. Its development snapshot is not the 2026.6.2 settings pin in [09](09_SETTINGS_EVIDENCE_AND_REFERENCE_PROBE.md).

### OSS-09

**INAV — Mode and simulated-receiver semantics for broader RC use.** [GPLv3 root; inspected PID allows later; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-09).

**Observed.** The audited receiver simulation exposes channel values and frame status; PID and mixer sources supply a second concrete controller implementation. Navigation-oriented product scope does not mean those modes are already implemented in OpenRC, and a simulated receiver path alone is not a complete supported simulator bridge.

**OpenRC.** Separate settings reference at the 9.1.0 pin. Navigation modes are out of scope.

## Dynamics and research

### OSS-10

**RotorPy — Interpretable aerodynamic wrenches and wind experiments.** [MIT; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-10).

**Observed.** The inspected scalar model uses first-order motor dynamics and an RK45 integration path. Body airspeed derives from velocity relative to wind; local rotor flow includes the hub’s rotational velocity. The code includes parasitic drag, rotor hub drag and optional flapping/lift effects. Its ground handling is a clamp/leveling policy, not a general contact solver.

**OpenRC.** **First choice** for P25: a matched subset with its ground clamp off. Do not add its drag to OpenRC's.

### OSS-11

**gym-pybullet-drones — Explicit control rates, physics modes and research actions.** [MIT project code; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-11).

**Observed.** BaseAviary requires an integer ratio between physics and control rates, holds controls through substeps and supports distinct dynamics/physics modes. Per-motor thrust uses RPM-squared coefficients; optional paths add ground effect, drag or downwash. Its direct dynamics path and PyBullet contact path are different experiments.

**OpenRC.** Clock, motor and frame fixtures. Its URDF and RPM model are not an OpenRC racer.

### OSS-12

**Flightmare flightlib — Independent physics and rendering with a transport boundary.** [MIT repository code; Unity separate; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-12).

**Observed.** The source separates quadrotor dynamics, control, exponential motor response, RK4 integration and a rendering bridge. The world-box constraint resets selected state rather than supplying general collision response. Its code license does not license the Unity engine or automatically license separately downloaded scenes and renderer binaries.

**OpenRC.** Isolated motor-response check for P25.

### OSS-13

**multicopterDynamicsSim — Standalone rotor mechanics and angular-momentum checks.** [MIT; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-13).

**Observed.** The independently licensed FlightGoggles dynamics submodule implements configurable motor transforms, thrust/torque, rotor acceleration reaction, rotor angular momentum, drag, RK4/Euler stepping and seedable process noise. This is a useful mechanics reference with its own exact license, distinct from FlightGoggles’ modified root grant.

**OpenRC.** **Second main reference** for P25. Reconcile spin, frame, inertia and reaction torque; disable drag and noise first.

### OSS-14

**Gazebo Sim (gz-sim) — Plugin lifecycle, simulation clocks and selectable contact engines.** [Apache-2.0 project code; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-14).

**Observed.** The runner distinguishes simulation/wall time and phases systems through PreUpdate/Update/PostUpdate. The physics system delegates to a selected physics engine. Its multicopter motor plugin includes filtered command, thrust, drag and reaction torque, and explicitly credits RotorS lineage.

**OpenRC.** Reference for lifecycle and clock discipline. Not a second runtime physics owner.

### OSS-15

**Webots — Propellers with axial-flow terms inside a contact simulator.** [Apache-2.0 source; ODE terms separate; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-15).

**Observed.** WbPropeller applies force at a thrust center and torque through ODE. Its model includes speed-squared and axial point-velocity terms, offering a concrete alternative to a speed-only propeller law. This is not evidence that the supplied coefficients describe the selected OpenRC propeller.

**OpenRC.** Its axial-velocity term is a candidate for the advanced rotor law (DR-04). A richer equation is not a validated fit.

### OSS-16

**Data-Driven MPC for Quadrotors — Learn residual aerodynamics around an explicit nominal model.** [GPL-3.0-or-later in inspected source; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-16).

**Observed.** The source clips direct thrust commands, advances a lightweight RK4 model and supports body-frame drag and GP augmentation in the optimization path. It studies corrections to a nominal model rather than supplying an electrical motor/pack simulation or a ready-made human FPV product.

**OpenRC.** Only after selected-build data exist (P16). Dataset and weight rights are separate from the code license.

### OSS-17

**RPG Quadrotor Control — An autonomous trajectory controller as a reproducible test pilot.** [MIT; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-17).

**Observed.** The inspected position controller computes acceleration, attitude/collective and rate or attitude references, with an optional drag-compensated path. Its RotorS interface is an integration layer. This is a controller family, not another independent flight-physics solver or Betaflight implementation.

**OpenRC.** Possible scripted test pilot. Not Betaflight and not an independent physics check.

## Control and interoperability

### OSS-18

**PX4-Autopilot — An explicit simulated-sensor and actuator bridge.** [BSD-3-Clause code; docs CC BY 4.0; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-18).

**Observed.** SimulatorMavlink serializes armed actuator output and handles HIL sensor messages with conditional lockstep behavior. The rate controller maps manual inputs into rate/torque setpoints. Build flags, time handling and thread scheduling matter; the existence of lockstep code is not a general determinism guarantee.

**OpenRC.** Reference for a sensor and actuator boundary. Optional, after local racing.

### OSS-19

**ArduPilot — External flight dynamics through a deliberately asymmetric protocol.** [GPL-3.0-or-later inspected SITL; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-19).

**Observed.** The external JSON FDM path sends binary servo/PWM packets containing a frame count and rate, then receives JSON sensor records. It validates mandatory fields, has timeout/re-send behavior and supports a no-lockstep option. A separate built-in multicopter model also exists; these are distinct authority choices.

**OpenRC.** Reference for bridge diagnostics. A retry is not proved to be free of extra controller steps.

### OSS-20

**MAVLink — Versioned wire messages with explicit units and field presence.** [MIT XML/generated C; generator/other outputs separate; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-20).

**Observed.** Common message definitions specify manual control, HIL actuator output and HIL sensors, including timestamps, flags and units. The generator, message definitions and generated headers have distinct grants. A message schema specifies an interchange format; it does not provide an estimator, clock guarantee, plant or RF model.

**OpenRC.** Optional telemetry adapter. A message format is not a plant, a clock or an RF model.

### OSS-21

**MAVSDK — Typed asynchronous automation outside the simulation transaction.** [BSD-3-Clause; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-21).

**Observed.** The SDK supplies connection paths, telemetry handlers and offboard setpoint scheduling. The inspected offboard path requires a setpoint before starting and repeatedly sends configured commands. It is a client of a compatible vehicle, not a flight controller or simulation core.

**OpenRC.** Optional automation outside the physics tick.

## Pilot input and diagnostics

### OSS-22

**QGroundControl — Joystick calibration data and separate guided sensor workflows.** [Apache-2.0 OR GPLv3; Qt notice applies; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-22).

**Observed.** The joystick code stores calibration/deadband settings and adjusts raw axis ranges; separate sensor-calibration code drives visible progress/state. The project documents a license choice and Qt conditions, so copying the desktop application brings more obligations than borrowing its UX requirements.

**OpenRC.** Calibration diagnostics worth matching in Godot. Do not add a ground-control program for a USB radio.

### OSS-23

**EdgeTX — Transmitter shaping and USB channel assignment as upstream input state.** [GPLv2 inspected mixer; fonts separate; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-23).

**Observed.** Transmitter-side source captures calibration midpoints/extrema, applies input expo and declares USB joystick axis/button assignments. Consequently the game may receive already-shaped and remapped channels. A USB connection alone does not reproduce radio-link behavior.

**OpenRC.** The radio may already shape and remap channels. Show that possibility; avoid double expo.

### OSS-24

**ExpressLRS — Separate input delivery quality from radio propagation.** [GPLv3 text; variant/file audit needed; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-24).

**Observed.** The inspected code implements seeded frequency-hop sequences, a rolling received-period link-quality statistic, and OTA packet packing/CRC. These mechanisms describe protocol behavior; they are not a geometry-aware RF propagation model or an end-to-end latency measurement.

**OpenRC.** Any link-loss model must be labeled synthetic, never "ELRS emulation". Packet rate is not measured latency.

### OSS-25

**Betaflight Blackbox Explorer — Readable tuning evidence with aligned signals and honest graph scales.** [GPLv3 text; formats/media separate; exact pin and source evidence](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md#oss-25).

**Observed.** The parser decodes frame encodings/predictors, the flight-log layer assembles time series and the spectrum path can apply a Hann window to selected data before an FFT when that option is enabled. This is an analysis tool, not an OpenRC replay engine. Its pinned README announces a feature freeze/move into the Betaflight App and a future archive date, so do not assume long-term standalone development.

**OpenRC.** Use it for real firmware logs. `.orfl` stays OpenRC's own record.

<a id="reuse-by-capability"></a>

## Reuse by capability

| Need | Look first at | Limit |
| --- | --- | --- |
| Motor response, rotor drag, body wrench | RotorPy, multicopterDynamicsSim, Flightmare | Offline only; pinned source and parameters |
| Control and plant clocks | gym-pybullet-drones, Gazebo Sim | Does not repair OpenRC's own sampling |
| Firmware behavior | Betaflight, INAV | Math references now; a bridge is a separate study |
| Complete alternative backend | SimITL, libfpv, OpenFPVSim | One plant per session; its own solver identity |
| Radio calibration | QGroundControl, EdgeTX, ShramkoGSFPV | Godot input stays the adapter |
| Link impairment | ExpressLRS, WebFPVSimulator input queues | Synthetic and seeded; not measured RF |
| Logs and tuning | Blackbox Explorer, free plotting tools | No invented Blackbox compatibility |
| Telemetry automation | MAVLink, MAVSDK, PX4, ArduPilot | Never required for local flight or racing |
| Scenes and collision | ShramkoGSFPV, Gazebo, Webots | Visual, solid and scoring geometry must agree; scene rights are separate |
| Scripted flights | RPG Quadrotor Control, data_driven_mpc | A test pilot, not the Acro controller |

## What the user reports change

| Need | Records in 15 | Consequence |
| --- | --- | --- |
| Know why a radio does not calibrate | UE-04/05/06 | Show raw axes, range, center, reversal, mapping, device and output |
| Know whether a bridge works | UR-01/03, UE-01/03 | Separate process, transport, message, sensor, controller and actuator state |
| Know which control boundary is used | UR-04/05 | Name controller-only, direct action and complete plant apart |
| See gate scale and trust timing | UR-02, UE-09, UM-01 | Metric collision views and kept crossing evidence |
| Compare noise honestly | UE-10 | Shared fixed axes, units, aligned time, labeled processing |
| Trust failsafe tests | UE-02/07/08 | Inject and record the failure at one named boundary |
| Reach a focused practice session | UR-06/08 | Check the exported route, restart, saved settings and local practice |
| Extend research separately | UR-07 | Optional headless adapters; no swarm or autonomy requirement |

Most of these are requests or complaints, not satisfaction data.
