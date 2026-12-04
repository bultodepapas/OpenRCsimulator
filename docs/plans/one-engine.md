# One engine: a single vehicle runtime with options

**Status:** adopted on 2026-12-04; the owner delegated the open choices to the lead, who made them ([Decisions](#decisions), [record](../decisions/runtime-lifecycle.md#one-vehicle-runtime-with-family-adapters)). Nothing here is implemented yet. **Track:** ONE.

OpenRC already has one simulation kernel. It does not yet have one game runtime: every vehicle family, and often every airframe, carries its own session, activity, recorder, native bridge and special cases. This plan makes the runtime single and moves the differences into data and small family adapters, so that a feature is built once and every vehicle gets it.

## What is fragmented today

Measured on `main` at `42a2d31c3`.

| Layer | Today | Consequence |
| --- | --- | --- |
| Kernel | One: [`Simulation`](../../app/sim/simulation.gd) steps one installed [`VehicleModel`](../../app/sim/vehicle_model.gd), float64, 240 Hz, atomic tick. All five families use it. | Sound. Keep it. |
| Session | Five classes, 13,790 lines: fixed wing 8,093, ground 2,301, helicopter 1,444, multirotor 1,305, airship 647. | Pause, reset, restore, fault handling, contact, statistics hooks and recording exist five times with different rules. |
| Activity | `main.gd` (4,400 lines) for fixed wing, `helicopter_main.gd` (712), and three scene scripts under `app/vehicles/` (3,990). | HUD, camera, audio and menu behavior are rebuilt per family. |
| Recorder | Four: `flight_log.gd`, `multirotor/flight_log.gd`, `airship/flight_log.gd`, `rotorcraft_recorder.gd`. | Replay tools and evidence rules differ per family. |
| Native | The aircraft kernel serves fixed wing and the helicopter. The ground evaluator is a second library with its own ABI, lock, builder and receipts. Multirotor and airship have no native path. `native_stage.gd` branches on a family string in 23 places. | The December optimization round (NK-11, NK-13) reached fixed wing only. The helicopter still makes 97 engine allocations per tick installing its context. |
| Vehicle data | Fixed wing uses `openrc-aircraft v2` with capabilities and modules. Every other family owns a separate schema. | No shared way to say "this vehicle has a finite pack" or "retractable gear". |
| Special cases | 72 runtime scripts outside tests and data name a vehicle by id; `flight_session.gd` asks "glow, liquid, turbine or electric?" 93 times. | Adding an airframe means editing render, audio, statistics, telemetry and the Mac admission list by hand. |
| Tracks | One step family per airframe (US, EX, AV, P51, TT, F4U) beside the family tracks. | Work is planned per airframe, so it is built per airframe. |

## Decision

1. **Keep the kernel and the laws.** `Simulation`, `VehicleModel`, float64, the 240 Hz clock, the atomic tick, checkpoint and rollback, and each family's physics stay as they are. This plan does not rewrite physics.
2. **One runtime around the kernel.** One session shell, one activity shell, one recorder, one input gate and one native bridge, shared by every family.
3. **Differences are options, not branches.** A family supplies an adapter with a fixed, small interface. A vehicle supplies data: capabilities and modules. Runtime code never names a vehicle id, and asks for a capability instead of a family.
4. **Strangle, do not rewrite.** Each step extracts one service from the fixed-wing session, which is the most complete, moves a second family onto it, and deletes that family's copy. A step that does not delete code is not finished.
5. **One rule for new work.** From adoption on, a feature lands in the shared layer, or behind a declared capability. A per-vehicle exception in runtime code is refused in review.

## Target

```mermaid
flowchart TD
    Shell["App shell and menus"] --> Activity["Activity (one)"]
    Activity --> Session["Vehicle session (one)"]
    Session --> Services["Shared services: lifecycle, input gate, world and contact, recorder, statistics, presentation facts, native bridge"]
    Services --> Adapter["Family adapter: fixed wing, rotorcraft, multirotor, airship, ground"]
    Adapter --> Model["VehicleModel and its laws"]
    Model --> Kernel["Simulation kernel"]
    Data["Vehicle data: capabilities and modules"] --> Adapter
    Data --> Services
```

A family adapter answers a closed set of questions: build the model from data; map conditioned inputs to commands; say when the vehicle is ready, armed and safe to resume; name its state slots for recording and statistics; give the native bridge its binding table; supply its view components. Everything else belongs to the shared layer.

## Steps

Each step is one reviewable change set with its own proof. Exact replay of recorded tapes on the matching engine and backend is required for every family a step touches; a step that moves solver sources follows the [candidate workflow](../FLIGHT-LOGGING.md) instead of forging identity.

| Step | Deliverable | Done when |
| --- | --- | --- |
| ONE-0 | Baseline and guard. Golden tapes per family. A CI check that fails on a vehicle id literal in runtime code outside the registry and data, with an allowlist that may only shrink. The table above, regenerated by a script. | The check runs in CI with today's 72 files allowlisted; tapes replay exactly on all five families. |
| ONE-1 | Harvest the code of [pull request 27](https://github.com/bultodepapas/OpenRCsimulator/pull/27): shared ORFL packet transport, the native control packet encoding and the shared statistics label. | Those three bodies exist once on `main`; the recorders and adapters use them; replay bytes are unchanged. |
| ONE-2 | The family adapter interface, one registry and the conformance suite. `VehicleRoster` becomes the single place that maps a vehicle to its family, schema, adapter and view. The interface carries a version. One test suite, parametrized by family, states what every adapter must do: build, refuse invalid data, start, pause, reset, restore, fault, record and replay. Fixed wing implements the adapter with no behavior change. | No script outside the registry asks which family a vehicle id belongs to; fixed wing passes the conformance suite; a family is admitted to the shared runtime only by passing it. |
| ONE-3 | One recorder: a shared container and transport with a family payload. | Four recorder bodies become one plus four payload descriptions; the replay tools read every family through one reader. |
| ONE-4 | One lifecycle: prepare, start, reset, restore, pause, fault and disposal as one transaction service, extracted from `flight_session.gd`. Helicopter adopts it first, then airship, multirotor and ground. | Each adopting session loses its own copy; refusal, committed fault and reset order are characterized by a test before and after. |
| ONE-5 | One input gate: readiness, arming and resume rules expressed as data per family, evaluated by one authority. The controls work of pull request 27 belongs here. | Continue, restart and device loss go through one path for all families; each family's documented rule still holds. |
| ONE-6 | One activity shell with family view components for HUD, camera and audio. | `main.gd`, `helicopter_main.gd` and the three scene scripts share one shell; a pause-menu change is made in one file. |
| ONE-7 | One native bridge. The family branches of `native_stage.gd` become an adapter-supplied binding table. The ground evaluator joins the kernel's lock, builder, receipt and gate roster as one library. The tick context, the guards and the clear marker of NK-11 serve every family that qualifies. | One native library and one toolchain lock; the helicopter's context installation allocates nothing on a steady tick; each family's rows are in the [cost ledger](../research/native-kernel/NK-10/README.md). |
| ONE-8 | Options in data. Render mounts, audio profiles, statistics profiles, the telemetry contract and the Mac admission list read capabilities and generated tables instead of id literals. One vehicle contract: a shared envelope (identity, family, capabilities, modules, provenance) around a family section. The fixed-wing section is `openrc-aircraft v2` unchanged, so no aircraft file is migrated by hand; shared modules such as battery, engine and gear are referenced by every family that has them. Invalid data still cannot fly. | The ONE-0 allowlist is empty. Adding an airframe touches data and assets only. A new family is added by one section schema, one adapter and a pass of the conformance suite. |
| ONE-9 | Retirement. Delete replaced bodies, merge the per-airframe step families into family tracks, update [STACK](../STACK.md) and the [track registry](../TRACKS.md). | The fragmentation table above shows one of each layer. |

Order: ONE-0 and ONE-1 first. ONE-2 gates everything else. ONE-3, ONE-4 and ONE-7 are independent of each other after ONE-2 and can run in parallel with separate owners. ONE-5 and ONE-6 follow ONE-4. ONE-8 proceeds file by file from ONE-2 on. ONE-9 closes.

## Rules for every step

- **Two real consumers.** An extraction is admitted only when two families use the shared body in the same change set or the next one. A helper with one caller is not consolidation.
- **Net deletion.** Report lines removed and added per step. The session and activity layers must shrink.
- **Behavior repairs are separate.** A step either moves code or changes behavior, never both. Where two families differ, decide whether the difference is a rule (it becomes adapter data) or an accident (it becomes a separate repair, with its own test).
- **No performance loss.** A step that touches the tick is proven with the [switch harness](../../research/native-kernel/ledger/README.md) or pristine rows on the affected families; the [admission rule](native-kernel-roadmap.md#admission-rule) applies to anything claimed as a gain.
- **One family at a time, reversible.** Each adoption sits behind a switch until its family's replay, tests and device checks pass; then the switch and the old body are deleted together.
- **Evidence scope.** Software checks, physical validation, pilot acceptance and target-hardware performance stay separate claims, as the [repository rules](../../AGENTS.md) require.

## What stays per family

Physics laws and their validation; the family section of the vehicle data; control mixing; the family's readiness rules, expressed as data; view components that are truly different (a collective gauge, a race gate). These are the adapters. They are expected to stay.

## Relation to pull request 27

[Pull request 27](https://github.com/bultodepapas/OpenRCsimulator/pull/27) (`audit/vehicle-system-unification-2026-11-22`) is an external audit with a 481-line plan (VRC-00 to VRC-11), a source inventory of ten unification findings and seventeen repository findings, forty control acceptance cases, and three small extractions with tests.

- **Adopted.** Its inventory and findings as evidence. Its protected contracts: the kernel, float64, the atomic tick, replay identity and honest results. Its rule that an extraction must remove a duplicated body from real consumers. Its three code extractions (ONE-1).
- **Overruled.** It declines a common API, a capability registry and shared readiness, treats "retain the current code" as a valid outcome of each step, and orders all work behind one fixed-wing pause-menu consumer. That preserves five runtimes. This plan sets one runtime as the target and measures each step by code deleted.
- **Not merged.** Its plan document is not adopted; its research files stay on the branch as evidence. Its control cases feed ONE-5.

## Measures of success

| Measure | Today | Target |
| --- | ---: | ---: |
| Session classes with their own lifecycle | 5 | 1 shell and 5 adapters |
| Lines in the session layer | 13,790 | under 9,000 |
| Recorder implementations | 4 | 1 |
| Activity shells | 5 | 1 |
| Native libraries, locks and receipt chains | 2 | 1 |
| Runtime scripts naming a vehicle id | 72 | 0 |
| Places to edit for a cross-family feature, shown by one pilot feature | up to 5 | 1 |

## Risks

- **Replay identity.** Moving solver sources changes fingerprints. Mitigation: the candidate workflow, golden tapes per family, one family per step.
- **False sameness.** Families differ for reasons. Mitigation: the rule-or-accident decision is written down per difference, with the family owner.
- **A framework without users.** Mitigation: the two-consumer rule and net deletion.
- **A long branch.** Mitigation: every step lands on `main` behind a switch; no step waits for another family.
- **Fixed-wing regressions**, since extraction starts there. Mitigation: its native gates, the installed checks and the full native test suite run on every step that touches `app/sim`.

## Decisions

Made by the lead on 2026-12-04 under the owner's delegation, choosing what is most robust for the project's future. Each can be revisited with evidence; none is reversible for free once code depends on it, so they are fixed before ONE-2.

1. **This plan is the authority for consolidation.** Pull request 27 is closed as evidence once ONE-1 has harvested its three extractions; its control cases feed ONE-5 and its research stays on its branch.
2. **Family order: helicopter, airship, multirotor, ground.** The helicopter is first because it already shares the aircraft kernel, the world and the contact path with fixed wing, so it tests the shared services with the least new surface. The airship is second: the smallest session (647 lines) and a second, very different vehicle, which exposes a bad abstraction cheaply. The multirotor is third: its race wrapper commits gate and plant state together, the hardest transaction. Ground is last: the largest session, its own damage and course rules and a second native library, which ONE-7 has to fold in first.
3. **One vehicle contract with a shared envelope and family sections**, not the helicopter squeezed into the fixed-wing schema. Families differ in their quantities; they agree on identity, provenance, capabilities and shared modules. The envelope is what the runtime reads; the family section is what the adapter reads. Existing `openrc-aircraft v2` files stay valid as the fixed-wing section.
4. **Airframe step families cover data only, from now.** US, EX, AV, P51, TT, F4U and the like remain valid for an airframe's assets, source pipeline, generated data and validation. A change to runtime code is filed under the shared track that owns the layer (ONE, SF, NK, FL, the input and UI tracks) and must serve every vehicle with the capability. The registry is updated in ONE-9; the rule applies today.
5. **Admission by conformance.** A family, present or future (gliders, EDF jets, boats), joins the shared runtime by passing the ONE-2 conformance suite. There is no other route, and no family is exempt once it has adopted.
6. **One native library, honest about coverage.** Every family goes through the same bridge. A family or configuration without native support runs the reference and reports it as reference; the bridge never implies native coverage it does not have. Native ports of further families follow the [admission rule](native-kernel-roadmap.md#admission-rule), not this plan.
7. **Switches are temporary.** An adoption switch exists to compare and to roll back. It is deleted with the old body in the same change set once the family's replay, tests and device checks pass; a switch older than two landed steps is a defect.
