# RCV-33 · Mud, tire tracks and deformable ground

**Experimental in Drive on rigid ground. Physical soil remains in the laboratory.** Part of [RCV-33](../rc-monster-truck.md#11-execution-order-and-reviewable-steps). RCV owns the ground vehicles. Landscape owns the ground and plants, SF owns simulation transactions, NK owns native parity, VQ and UI own presentation and settings. The [roadmap](../../../ROADMAP.md) still sets priorities.

See the [runtime checks and outstanding work](../../research/rc-monster-truck/RCV-33-runtime-2027-01-01.md) and the [Drive instructions](../../../research/rc-monster-truck/README.md#drive-and-experiment). The phase tables below describe the full target. The current implementation uses an accepted-tick observer, estimated geometry and bounded visual history. The presence of a quality setting does not imply hardware qualification.

**Start with one left wheel.** Drive the Bisonte through a strip of sticky soil with the right tires on clean ground. The left tread fills, throws a fan into the wheel well, packs the gap behind the wheel and lays increasingly faint prints across mown grass. Stop. The flattened grass starts to lift while the brown smear stays. Drive through shallow water. The tread and exposed sill rinse first. A lump behind the suspension survives until deeper or repeated splashes dislodge it. Return across the same rut at an angle. On a deformable course the suspension must respond to the groove and ridge even when decorative effects are off.

This is a sequence of observable tests. A splash montage cannot establish that the soil, car and grass agree.

| Open only what the current step needs | What it settles |
| --- | --- |
| [Native contact and deformable soil](physics.md) | Existing solver, accepted samples, contact patch, work, state ownership and replay |
| [Mud, vehicle materials and HD grass](presentation.md) | Source review, transfer model, adhesion, wheel wells, splash, wash, surface rendering and turf integration |
| [Test cards and promotion gates](qualification.md) | Counterexamples, measurement protocol, numeric targets, tools, hardware and handoff |
| [Research log](../../research/rc-monster-truck/RCV-33-2027-01-01.md) | Game techniques, GitHub projects, engineering literature, engine documentation and tools |

## Player contract

Offer exactly **Off / Low / Medium / High** under Graphics → Details → Vehicle dirt and tracks. Default to Off during qualification. Save the requested tier. Show any reduced effective tier and the reason. Keep Ground detail, Meadow, the enhanced grass preview, 3D runway grass, lens effects and sound independent. No automatic opt-in.

A graphics switch cannot change traction, replay or the shape supporting a wheel. Keep the existing rigid course as the default. Offer a **deformable course** through Drive as a separate, explicitly identified session once qualified. Its physical ground and the minimum mesh showing that ground belong to the course at every graphics tier. Changing course requires the normal restart and recording safeguards. No separate soil quality slider.

| Choice | Rigid course | Deformable course | Intended hardware |
| --- | --- | --- | --- |
| **Off** | Clean vehicle, no optional wheel marks, soil spray, wash or grass disturbance | Same clean presentation. Still show the actual supporting ground, including physical ruts | Baseline and fallback |
| **Low** | Swept tire or belt prints, grass lay and fading mud transfer, regional dirt, wetness, rinse and a few visible splashes | Same, following the rut surface | Integrated graphics, including Compatibility |
| **Medium** | Add individual tread detail, locally hit panels, visibly filled arches, plant bending and dirt, separate water fans and clods | Add finer shading of cut edges and squeezed soil | Mainstream desktops and qualified Mobile/Metal |
| **High** | Add close-up tread cavities, torn turf, clumps with thickness, breakup, streaks, fine mist and secondary impacts | Add close ridge detail and wet depressions where water is actually present | Qualified Forward+ desktops |

**Migration in Drive.** Off disables optional grime, dust, droplets and tracked prints, including the earlier versions. Keep today's effects available as the development comparison until the new Low passes. Report this visible change in release notes. Preserve lamps, damage, exhaust, dedicated lens settings and splash audio. Never disable the entire effects node to implement Off. An unmodified rigid course with Off must allocate and schedule zero new dirt work. [Budgets and live switching](presentation.md#quality-and-lifecycle) apply per activity.

**Scope.** Deliver on all three wheeled vehicles and the two-belt Névé first. Share observation formats with other families only when they can supply equivalent evidence. Aircraft wheel and float extensions have separate gates. No persistent edits to field assets, global weather simulation, player vehicle damage from mud, multiplayer synchronization, granular fluid solver or full-field excavation in this plan. A cosmetic clump has no mass or brake torque in the chassis solver. [Physical effects of retained mud](physics.md#later-physical-coupling) need independent evidence.

## How to execute the plan

Each lettered row is one reviewable task. Use the full ID, for example **RCV-33.2b**, in the change and evidence. Finish its check before taking the next row. Work in order within a phase. A dependency on a phase means its last check passed. Leave experiments disabled outside their fixture until the relevant exit. If a check fails, isolate the failing row, retain the failing input and keep the last accepted path available.

```mermaid
flowchart LR
    B[Base course and installed tires] --> C[Native or reference contact]
    S[Committed soil] --> C
    C --> K[Kernel step and soil transition]
    K --> A{Session accepts}
    A -->|No| R[Restore previous body and soil]
    A -->|Yes| S
    S --> M[Required course mesh]
    A -->|Yes| O[Detached wheel observations]
    O --> V[Optional C++ mud transport]
    Q[Graphics tier] --> V
    V --> H[Body deposits and spray]
    V --> T[Field tracks and grass]
```

Version each changed interface **when first introduced**. Regenerate the appropriate ground build receipts whenever native inputs change. Preserve rigid-course compatibility checks. A solver change requires its own identity before any tape is recorded, even in a fixture. Phase 7c closes the player save and export work.

| Milestone | Dependencies | Deliverable |
| --- | --- | --- |
| 0 → 1 | Start here | Reproducible baseline and trustworthy wheel data |
| 2 → 3 | 1 | First end-to-end left-wheel drive on rigid ground, then complete Low |
| 4 → 5 | 3 | Local mud, convincing water, HD plant integration, Medium and High |
| 6 → 7 | 1 for the offline bench, 3 and 6 for runtime | Physical soil and replay in a bounded course |
| 8 | 5 and 7 | Combined course, fleet and cross-activity checks |
| 9 | 8 | Hardware, packaged builds and owner acceptance |

The offline soil tests can proceed alongside the visual work. A failed soil gate still allows a separately qualified **cosmetic** delivery on rigid ground. Keep the physical milestone open and describe that limitation to players. Do not advertise physical deformation from a shading comparison.

## Phase 0 · Baseline and instruments

| ID | Bounded change | Finish when |
| --- | --- | --- |
| 0a | Record the [reference drives](qualification.md#reference-drives) with unchanged code. Capture working revision, pending grass changes, model, course, native receipts, controls, camera and weather. | A second run reproduces the accepted state and identifies which effects, road and grass paths actually ran. |
| 0b | Inventory dimensions, tread, material slots, optional bodies, exposed parts and spaces behind each wheel. Start with Bisonte and MONSTER CAR 2. Add a printable scale reference and measured versus estimated flags. | An overlay shows local axes and receivers through full steer, bump and droop. Missing geometry is reported. |
| 0c | Add a development comparison switch and counters for old grime, spray, prints, audio and lens triggers. Record Off migration and the course split in the fixture brief. | The unmodified arm is reproducible and a deliberately duplicated splash is detected. No public menu or solver edit yet. |

## Phase 1 · One accepted contact stream

Read [the contact contract](physics.md#accepted-contact-contract) only. No new forces in this phase.

| ID | Bounded change | Finish when |
| --- | --- | --- |
| 1a | Extend the installation loader and generators with validated wheel width, tread pitch, void fraction, belt geometry and part identifiers. Add surface response profiles and a split-surface test strip. | Invalid dimensions refuse the capability with a field name. Legacy sessions still run with their original identities where supported. |
| 1b | Export contact frames and signed motion from the existing endpoint evaluation in the script reference, then mirror in the ground C++ extension. Use packed rows. | Load, position, normal, deck ID, slip sign, wet depth and wheel order agree for both trucks. No additional solve or force change. |
| 1c | Publish only after session acceptance. Add a bounded consumer and generation breaks. Exercise zero, one and multiple ticks per frame. | Rejection, replay, restore, unload and overflow tests pass. Disconnecting leaves no extra copies, jobs or samples. |

## Phase 2 · One dirty wheel from pickup to rinse

Use one controlled strip and one Bisonte wheel. Avoid general material conversion, articulated clumps and landscape edits here.

| ID | Bounded change | Finish when |
| --- | --- | --- |
| 2a | Implement [tread storage and transfer](presentation.md#transfer-and-washing) in C++ with a small scalar test oracle. Log source, retained solids, water, releases and losses. | A stationary tire cannot mine the ground. Rolling onto clean grass leaves a finite sequence of diminishing deposits. |
| 2b | Draw one swept impression, one arch region and one sill region. Add one swept ballistic packet and a water entry source. | One packet hits the near shield before the far panel. Reversing the wheel changes the impact location. A debug view identifies each parent release. |
| 2c | Add exposure-based wash, drainage and drying. Drive the left-wheel card at different display rates. | The exposed region rinses progressively, the protected patch remains and a clean opposite wheel stays clean. Accepted state matches the baseline. |

## Phase 3 · Complete the portable Low path

| ID | Bounded change | Finish when |
| --- | --- | --- |
| 3a | Expand to four independent contact paths, surface clipping and [bounded field pages](presentation.md#tracks-and-field-storage). Add a hard-surface skid and carried mud as distinct marks. | The crossing, bridge, stationary spin and one-tick bounce cards pass with no gaps on continuous load and no false joins. |
| 3b | Bind field and track turf, dry dirt, wet bank and water. Render matte grass lay and smear even when all plant geometry is disabled. | Smear crosses the shoulder continuously, tapers on clean ground and never repeats with a texture tile. |
| 3c | Replace overlapping legacy visuals behind the switch. Split audio and lens activity from pool visibility. Add Low and Off lifecycle, preview, cancel, save, restore and translations in the existing settings framework. | Switching off retires resources. Clean, recovery, reset and pause have distinct tests. Lamps and entry sound survive. Keep unavailable tiers out of public builds. |
| 3d | Repeat on the nitro truck and the low-end host. Profile before adding richer graphics. | Low passes its resource gate or stays experimental. Exact controls produce unchanged rigid-course physics. |

## Phase 4 · Chassis impacts, trapped mud and water

| ID | Bounded change | Finish when |
| --- | --- | --- |
| 4a | Generate receiver charts, proxy shapes, clearance envelopes and exclusions. Add per-part debug colors and animation checks. | The same UV on two doors cannot dirty both. No paint, lamp, glass, overlay or detached-part ownership violations. |
| 4b | Implement moving-part collision, incidence-based sticking, wheel-to-liner packing, compression, shedding and local masks. | A rotating wheel carries dirt with it. A clump remains anchored in the gap through steering, then releases on the prescribed spin or bump without bridging moving parts. |
| 4c | Split displacement, tread fling and body splash. Add waterline rings, splash-driven wash and muddy runoff. | Entry, wading, full immersion, exit and reverse show distinct behavior. Every counted secondary transfer spends a parent budget. |
| 4d | Wire Medium into the selector first. Then add High detail, secondary breakup and thin surface films one at a time. Keep both experimental through phase 5. | Matched clips and disabled-component controls show a visible benefit for each addition within its cap. Preview, Keep, cancel and fallback report the right tier. |

## Phase 5 · HD grass and turf

Follow the [binding review](presentation.md#hd-grass-and-turf-review). Keep all existing vegetation options independently usable.

| ID | Bounded change | Finish when |
| --- | --- | --- |
| 5a | Share field coordinates and disturbance samples between turf, imported clumps, procedural blades, track vegetation and Meadow. Prove each receiver with a diagnostic stamp first. | Each eligible material sees the same mark once. Missing layers cost nothing. Stones, trunks and excluded areas stay clean. |
| 5b | Add root-anchored bending, delayed recovery, shear wear, localized dirt on blades and lateral smear from a sliding tire. | A grass blade rises while retaining a brown tip. Repeated loaded scrubs expose soil. Dry rolling leaves no invented mud. |
| 5c | Verify the experimental runway layer, wind, prop wash, other fields, lighting, scene caches and toggles. | Flight retains its eligibility, cutoff and baseline behavior. Both RC vehicles pass the seam and moving-view tests. Reject sampler overflow or changed inactive pixels. |

## Phase 6 · Calibrate the physical soil in isolation

| ID | Bounded change | Finish when |
| --- | --- | --- |
| 6a | Build the [measurement fixture](qualification.md#physical-calibration). Fit footprint and load curves on a rigid plate before fitting soil. | Tire compression and soil sinkage can be measured separately. Estimated parameters carry an explicit domain. |
| 6b | Implement the small [soil bench](physics.md#soil-law) in the reference and native C++. Add normal yield, unloading and compaction first. | Static support converges. The bed stops further sinkage. Repeated passes and the volume balance pass independent checks. |
| 6c | Add longitudinal and lateral shear, slip excavation, ridge placement and resistance. Compare withheld loads, speeds, moisture and tire sizes. | The work check, refinement series and holdouts pass. Uncalibrated profiles stay in laboratory fixtures. |

## Phase 7 · Accept, save and drive over a rut

| ID | Bounded change | Finish when |
| --- | --- | --- |
| 7a | Prove a small fixed soil state through [kernel endpoint and restore](physics.md#transaction-and-storage). Include injected faults before optimizing. | A refused step, observer failure or invalid restore cannot leave a changed cell. Complete tick costs are known. |
| 7b | Integrate the finite patch and a single bounded zone in all road paths. Include support, hull, water, native preparation and the reference. | The second crossing changes body response on soil. Rigid and invalid zones remain protected. No double grip, support or water drag. |
| 7c | Carry the solver, course, ABI and state identities into versioned checkpoints and recordings. Exercise mid-run recording, replay, recovery and a rejected save. | A fresh process repeats the same rut and trajectory. Incompatible identities fail before mutation. |
| 7d | Render the mandatory mesh, publish matching normals and attach all decorative layers. Expand storage only after profiling. | Measured ground and wheel support agree at Off through High, including seams, water and shadows. The same tape gives identical physical results at every tier. |

## Phase 8 · Fleet and session integration

| ID | Bounded change | Finish when |
| --- | --- | --- |
| 8a | Apply the measured bindings to Sendero, then Névé. Check slow articulation, both belt directions, pivot turns and all admitted body variants. | Short wheels are visible above soil, no spinning wheel stamps under a belt, and each installed body receives the correct dirt. |
| 8b | Author limited Club dirt, shoulder, sacrificial grass and lake-bank zones from the shared field description. Expose the qualified course in Drive. | One continuous route covers soil → grass → water → re-entry. Geometry resets on a new run. Home, flight, quad, boat and a second vehicle session remain isolated. |
| 8c | Exercise the installed adapters on clean and damaged vehicles, dashboard, garage, lights, camera modes, recording, settings transitions and exports. | The [integration matrix](qualification.md#integration-matrix) passes. Cap unsupported combinations visibly and retain the portable route. |

## Phase 9 · Qualify and release

| ID | Bounded change | Finish when |
| --- | --- | --- |
| 9a | Run [paired benchmarks](qualification.md#hardware-and-cost) and long drives. Resolve the largest attributable overrun first. | Each supported tier has real-device evidence. Disabled work, bounds, thermal behavior and frame tails pass. |
| 9b | Run numerical, replay, shared-field, paint, full-suite and packaged checks. Compare captures and real RC footage with drivers. | Report software, physical, visual, pilot and hardware verdicts separately. A missing gate stays open. |
| 9c | Document controls, known approximations and tested limits. Update the owning plans, approved decisions, provenance and release notes. | A fresh agent can reproduce the cards and disable the new feature without losing a save. Remove the development comparison only after acceptance. |

## Later vehicle families

For a follow-up, start with passive tire dirt and turf marks on the Ugly Stik and Extra. Require their own consecutive accepted wheel contacts, true widths, reverse and liftoff tests, [aircraft grass rules](../grass-quality.md#interactive-runway-grass) and unchanged flight replays. Skids can supply sliding patches. Floats and hulls can supply water exposure and rinse through their existing water observers. They have no tread source. Keep their wake, spray, aircraft laws and session identities with their owners. A deforming surface shared with aircraft would require GP wheel and swept hull support on the same accepted field revision before admission.
