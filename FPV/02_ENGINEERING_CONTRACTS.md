# FPV engineering contracts: rules the code cites and the reasons behind them

**Status:** the quad is implemented. The code is the contract; this file keeps the reasons, the sections that source comments cite (§6 and §8) and the parts that are still not built. Current status and open work: [drone racing plan](../docs/plans/drone-racing.md). Accepted decisions: [quad control and races](../docs/decisions/drone-racing.md). The full November 2026 proposal is in Git (`git show 598db79d0:FPV/02_ENGINEERING_CONTRACTS.md`).

It also holds the decision reasons of the former master plan (file 01).

## 1. Invariants

1. One session installs one `VehicleModel` in the existing `Simulation`. The kernel has no quad branch and no racing rule.
2. A stage evaluation is pure. It cannot advance a filter, consume input, move a race timer, use randomness or write a cache.
3. A refused candidate keeps the whole last accepted frame and the command cursor. The kernel may still set its fault and pause.
4. Reset and restore are prepared against the complete candidate before anything is replaced.
5. Exact replay is a promise for the same build and platform only. Cross-platform agreement is tested separately.

## 2. Pure sampled feedback — DR-16a

**Implemented** as `framed-sampled-v1` in [vehicle_model.gd](../app/sim/vehicle_model.gd), with full-frame preparation in `Simulation.prepare_reset_frame()` ([simulation.gd](../app/sim/simulation.gd)). [Kernel decision](../docs/DECISIONS.md#closed-loop-control-samples-the-accepted-frame-through-an-opt-in-protocol)

Reason: the laboratory plant kept motor duties on an object outside the kernel transaction, so a refused tick left them changed. A controller there would have spread the same fault to its integrals, filters and arming. [The probe that showed it](06_SOURCE_AUDIT_AND_EVIDENCE.md)

One limit remains true: the guard compares listed state. It cannot find every change to a captured object, so no authoritative state may live in a closure.

## 3. Tick ordering

One control sample per accepted 240 Hz tick, from the start-of-tick frame. The sample resolves source, arm and mode, applies one rates mapping, filters, computes torque, allocates, and stores the next integrator state with anti-windup. Every stage reads the held command. The endpoint then applies impacts and the race, and the whole result commits together. [flight_controller.gd](../app/physics/multirotor/flight_controller.gd) · [session.gd](../app/sim/multirotor/session.gd)

The anti-windup order matters: the torque request uses `I_k`, and `I_(k+1)` is stored with the command. A stage must not recompute the PID from `I_(k+1)`.

## 4. State layout and identities

The layouts are the `C_*` constants of [controlled_plant.gd](../app/physics/multirotor/controlled_plant.gd) and the `AUX_*`, `MODE_*` and `IN_*` constants of [flight_controller.gd](../app/physics/multirotor/flight_controller.gd). The product law has 12 continuous values: four shafts, charge, two energy integrals, the cut latch and four prop health factors. The controller block has 31 values.

- Give every changed physical law a new identity. A first-order speed law and an electromechanical shaft are not interchangeable because both expose four RPM values.
- New filters, delays or noise need a new layout version. Never hide memory in a node, static variable or closure.
- Pilot throttle is absolute `[0, 1]` or rate `[-1, 1]` under a declared policy. Never reinterpret one as the other.

## 5. Strict multirotor data — DR-10…13

**Implemented** in [multirotor_data.gd](../app/physics/multirotor_data.gd) with the [generator](../research/drone-racing/openrc-fpv5-x1/README.md).

- Check the real hub and rotor geometry. A square-X diagonal formula does not cover stretched, dead-cat or staggered layouts.
- An uneven build can have unequal hover forces, so solve constrained equilibrium instead of the symmetric formula.
- A manufacturer's number is not a measurement made by this project.

## 6. Input and motor lifecycle — DR-14/15/18/20

**Implemented**, with one [open guided-recovery flow and rates UI](../docs/plans/drone-racing.md#open-work).

| Transition | Rule |
| --- | --- |
| Reset | Prepared pad state, motors disarmed, latch cleared. A held-high switch is not a fresh request. |
| Arm | Ready source, low throttle and OFF seen in this source generation, then ON. A refusal gives a reason. |
| Disarm | Zero drive from that sample, regardless of idle or airmode. Shafts coast or brake under the law. |
| Hold or device loss | Physics, controller, pack, race and virtual throttle all freeze. Reconnection is not permission to arm. |
| Crash or depletion | Motor cut, then a pad reset. An ordinary rearm cannot clear it. |

### Recovery without a hold/rearm deadlock

A centered-stick (rate) throttle can be frozen above zero during a hold. If the input source changed during that hold, resuming first resets the virtual throttle to zero; `_rate_reset_needed()` in [multirotor_scene.gd](../app/vehicles/multirotor/multirotor_scene.gd) applies this. A plain pause of the same source resumes at the frozen throttle, because zeroing it would drop a hovering quad. An absolute radio throttle must really be low.

The recovery action travels with the first resumed sample (`ACTION_THROTTLE_RESET`, `ACTION_RECOVERY`), so a failed tick leaves the old state unchanged and the replay tape holds the decision.

## 7. Continuous events and contacts — DR-09b/18/19

**The code differs from the proposal.** The proposal asked for located sub-tick events. The shipped law decides crash, prop strike and depletion on the accepted endpoint, so the drive cut starts at the end of the detecting tick. The terminal cut latch exists as `C_CUT_LATCH`: exactly 0 or 1, zero derivative, cleared only by a prepared reset.

Still open, if a located policy is built (DR-09, DR-16 and SF-04b):

- One whole-tick policy must own its subintervals, roots, simultaneous events and limits. Two step owners cannot be combined.
- A rejected negative shaft speed cannot be repaired by clamping the endpoint.
- Keep the held command as evidence after a cut. Record the cut time separately, and restart stage evaluation after the event.
- Refuse when a work limit is exceeded. Never drop a stop, collision or crossing silently.

## 8. Race-state composition — DR-23…26

**Implemented** in [race_director.gd](../app/sim/race/race_director.gd) as ruleset `openrc-local-race-v1`. Race state is a bounded suffix of the checkpointed frame, and one endpoint transition emits one ordered event list. A `stepped` listener must never be the scoring authority.

### Concrete first local race rules

- Ready needs the pad, a complete track and valid controls. The countdown lasts exactly `3 × 240 = 720` ticks, and a pause freezes it. Motor drive is inhibited during it. This is a simulator start aid, not a federation rule.
- GO is the **start** of the interval after tick 720. That sample checks the fresh throttle *before* the inhibit, the source and the arm state. A refused kernel tick commits neither GO nor its event. High throttle or a bad source refuses GO.
- Gates run in order, and the last one is the finish. The first lap starts at GO. The race ends after three valid laps.
- A missed gate is retried. Out-of-order, wrong-way and exact-edge crossings do not score.
- A terminal crash, a pad reset or a rule change ends the whole **attempt**. Its result is kept as incomplete.
- A paused race is practice evidence. There is no ranking or compliance claim.

A changed start, reset or tie rule needs a new ruleset version and new fixtures.

### Accepted path and event order

The proposal asked for a segment receipt with located roots. The code uses path policy `openrc-chord-path-v2`: the straight chord of one accepted tick, with a declared bound of `A·dt²/8`. A crash or depletion voids that tick's crossings, because its time inside the tick is unknown. Unresolved crossings are counted and never score.

If a located receipt replaces the chord, it must cover the whole tick, match the final endpoint, bound its size, and refuse instead of falling back to a chord. Never sweep an impact correction or a pad teleport.

## 9. Recording, replay and result persistence — DR-17/26

**Implemented** in [flight_log.gd](../app/sim/multirotor/flight_log.gd), the session envelope and [race_records.gd](../app/vehicles/multirotor/race_records.gd). Reasons to keep:

- Exact replay means a complete log, matching identities, `solver_changed=false` and equal state on every tick. A parser saying `exact=true` is not enough.
- Test a controller change with the **pilot tape**. Replaying motor duty bypasses the feedback being tested.
- A recording failure after a commit marks the log incomplete. It never rewinds accepted physics or erases a valid finish.
- Attempt validity, recording completeness, saving and comparability are four separate facts. Show them separately.

Open: a crash-durable result queue (DR-26a).

## 10. Rendering and routing boundaries

Presentation reads one interpolated pose. Discs, sound and OSD follow achieved rotor speed, not commanded duty. Quality settings cannot change the timestep, laws or scoring. Node names are `airframe_root`, `motor_1…4`, `propeller_1…4` and `camera_mount`.

## 11. Decisions carried over from the master plan

| ID | Decision and reason |
| --- | --- |
| D-DR-A | One pure control transaction. Built (§2). |
| D-DR-B | Stay at 240 Hz and test it against faster loops. Extra RK stages do not add feedback. Passed, with yaw feed-forward off. |
| D-DR-C | Keep three identities: the historical software fixture, an exact published research aircraft, and the selected product build. The 152 mm fixture has about 107.48 mm hub spacing, so 127 mm props overlap. No generator may turn it into a catalog racer. The variant ID must name the real assembly, and a changed assembly needs a new physical hash. |
| D-DR-D | Start with a transparent shared-bus energy law. The shipped law adds a damped, regenerating bridge that the first proposal excluded. |
| D-DR-E | Device readiness is not motor arming. |
| D-DR-F | Race state commits inside the accepted endpoint. |
| D-DR-G | Rigid FPV with full roll, no hidden leveling and an explicitly horizontal FOV. Tilt and FOV are product defaults, not a calibration. |
| D-DR-H | Versioned settings with honest support states. Firmware PID integers never become SI gains. [Settings](08_SETTINGS_SCHEMA_IMPORT_AND_TESTS.md) |
| D-DR-I | Reliable practice comes first: visible radio setup, a readable field, complete recovery and comparable local results. [Approaches](10_FPV_SIMULATOR_APPROACHES.md) |
| D-DR-J | One authoritative plant per session. External simulators are separate references. [Rules](05_VALIDATION_AND_IMPLEMENTATION_BACKLOG.md#external-code-rules) |
