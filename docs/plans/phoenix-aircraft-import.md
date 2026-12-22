# Phoenix aircraft import

**AC-PX · In progress.** A player can select a stock Phoenix `.mod` file from their own installation and get a local Workshop draft with its appearance, moving parts and, for eligible aeroplanes and gliders, an estimated test flight. Community packages, an installation browser, saved or Home flight and flight qualification remain open.

Start with the [priorities](#72-priorities-after-the-installation-audit). Use the [format and runtime contracts](phoenix-aircraft-import/contracts.md) when you add a reader, change storage or write acceptance tests. [Imported aircraft quality](imported-aircraft-quality.md) owns the IAQ steps for appearance, handling and the Workshop.

## Current behavior

| Stage | What exists | Main limits |
| --- | --- | --- |
| Read | GDScript readers for the encoded `.mod` container (Lua 5.0 data, never executed as a script), `.geo` meshes, wrapped textures and airfoil polars. All 220 stock models decode and convert. [Formats](../research/aircraft-creator/phoenix-stock-format-2026-11-20.md) · [readers](../../app/workshop/creator/phoenix/) | One `.mod` at a time through the file dialog. Readable community `.mod` text, PKG, PHX and `.var` files have no app route. |
| Appearance | A generated GLB passes the ordinary Creator admission. Shared textures, glass, alpha and plain BMP repaints work. | A texture name that lookup cannot find is skipped without a message. Two visual nodes with the same name can lose one part. Zero-length normals stay zero. Paint schemes cannot be selected. |
| Motion | Ailerons, elevator, rudder and the first propeller are bound from the source hinges. | At most two parts per role. Flaps, elevons, extra propellers, retracts and doors stay static. |
| Flight | [Packages derived from the model's own data](../decisions/aircraft-import.md#phoenix-aeroplanes-fly-on-packages-derived-from-their-own-data) on the `gdscript_reference` backend. On 23 November, 110 of 114 fixed-wing and glider definitions compiled and 91 had at least one admitted start: 91 airborne, 62 runway, 13 hand launch. [Start matrix](../research/aircraft-creator/phoenix-workshop-starts-2026-11-23.csv) | These are start checks, not completed flights. Several engines fly as one centreline unit, unpowered gliders get an estimated launch motor, and retracts stay extended. |
| Save | Drafts save and reopen. | Publication and Home flight are refused. The original source files are not kept. |

Players convert only their own local files. Converted stock content stays in the player's profile and is never bundled or redistributed ([rights](../research/aircraft-creator/phoenix-stock-format-2026-11-20.md#5-public-sources-and-rights)). Public availability or a discontinued product does not grant redistribution rights, so test fixtures in Git must be original or expressly licensed.

The import runs inside OpenRC. Blender and Phoenix Builder are developer tools, not player requirements. An author's OBJ export is a separate recovery route for that one aircraft and does not supply hinges or flight data.

## Ownership

Format code lives in `app/workshop/creator/phoenix/`, its tests in `app/tests/test_creator_phoenix_*.gd` and its probes in [research](../../research/aircraft-creator/phoenix/README.md). [Aircraft Creator](aircraft-creator.md) owns admission, authoring and the numerical gate. [Aircraft Workshop](aircraft-editor.md) owns the host, trials and Store. Physics owners keep the [aircraft contract](../AIRCRAFT_CONTRACT.md).

Coordinate shared capture, provenance and storage work with [ClearView](aircraft-creator.md#clearview-import) and [Flight Simulator import](flight-simulator-aircraft-import.md). New mechanisms belong in the existing capability tracks. Phoenix does not need its own authoring system, force evaluator or kernel branch. Landscape conversion stays with [L-PX](phoenix-scenery-import.md).

<a id="7-work-packages-and-acceptance"></a>
## Work packages

| Step | Deliverable | Status and open work |
| --- | --- | --- |
| AC-PX-00 | Pinned corpus, stage matrix and rights record from at least two creator workflows, with an unsupported case | [Corpus catalog](../research/aircraft-creator/phoenix-corpus-catalog-2026-11-17.md) and audits recorded. Permission and corpus qualification open. |
| AC-PX-01 | Bounded capture and ZIP/PKG/tree reader with member receipts and candidate selection | Open. Research probes only. |
| AC-PX-02 | Non-executing `.mod` parser with exact locations and read-only observations | Encoded stock files have an app reader. Readable community files have a research parser only. Dispatch and field semantics open. |
| AC-PX-03 | Geometry decoded and checked independently for topology, frame and materials | Stock conversion delivered. Selected community GEOs parse in research. Independent community geometry and rendered acceptance open. |
| AC-PX-04 | Correct images, schemes, alpha and UVs. Thumbnails are never used as paint. | Stock textures rebuilt exactly (365/365, corrected 25 November). Drafts imported earlier keep the old visual until re-imported. A matched Phoenix comparison, community PNG/TGA/JPEG and scheme selection open. |
| AC-PX-05 | Neutral, endpoint, sign and mirror proof with stable part identities | Conventional surfaces and first propeller delivered. Other roles, repeated names and endpoint qualification open. |
| AC-PX-06 | In-app route with receipts, overrides, guards and recovery | Selection, placement, guarded setup and trials delivered. Family identity, input closure, browsing, field-level overrides and community files open. |
| AC-PX-07 | Exact candidate and backend pass their numerical and capability gates | Estimated trials on admitted starts. Numerical, pilot and release qualification open. |
| AC-PX-08 | Kept source closure, exact saved revision, quota and missing-source behavior | Proposed, open. |
| AC-PX-09 | Clean exported Windows, Linux and macOS profiles with measured limits | Proposed, open. |

Delivery slices: **PX-R1** readers, **PX-R2** installed-model import and **PX-R3** fixed-wing moving parts were delivered on 20 November ([evidence](../research/aircraft-creator/phoenix-stock-format-2026-11-20.md#4-corpus-results)). **PX-R4** (installation browser) is open. **PX-R5** (flight) is delivered only as the estimated trial above. These names are unrelated to the acceptance cases PX-R01…20.

<a id="72-priorities-after-the-installation-audit"></a>
## Priorities

Test with the Apprentice S 15e (trainer), EasyStar (rudder-steered pusher), Piper Cub (paint and taildragger), Habu 2 (EDF) and Thermal Soarer (unpowered). Use a Blade helicopter as the appearance-only control and Queen Wasp as the readable community package. Keep the same revisions between phases. The [23 November audit](../research/aircraft-creator/phoenix-import-audit-2026-11-23.md) records inputs, findings and limits.

| Phase and owners | Work, in delivery order | Evidence to advance |
| --- | --- | --- |
| **0. Establish what a player can fly.** AC-PX-00/06/08, IAQ-00, AC-11 | **0a.** Carry family and visual-only eligibility through conversion, old and new drafts, reopen, trial, publish and Home. **0b.** Record source revision, MOD/GEO/images, selected polar files, compiler/derivation version, final placement scale, visual span, compiled wing span and actual backend. **0c.** Take the test aircraft through the real picker, save/reopen, available starts and return to Workshop. Recount the stock corpus by family and distinct start mode. | One row per revision with decode, visual admission, bindings, compile, airborne, hand, runway and completed-flight fields. Count models with at least one start once. Give a reason for each refusal or estimate. A rotorcraft stays on its declared route and a failed import keeps the last draft. |
| **1. Fix visible discrepancies.** AC-PX-03/04/05, IAQ-01/02/07 | **1a.** Compare the Beech glazing and a labelled asymmetric UV/alpha fixture with the source. Use the Yak's zero normals and a nondegenerate BA609 face to verify normal repair. Report missing images and ambiguous parts. **1b.** Preserve part occurrences through grouping, retain movable parts when simplifying, and bind flaps to their actual deflection and both propellers where supported. **1c.** Resolve base paint, thumbnail and selected scheme independently. | Matched 1920×1080 views at the same pose, camera and lighting in the original viewer and in OpenRC. Check silhouette, decal side, alpha edges, neutral and both motion endpoints, near and at circuit distance. Every visible triangle is kept or has a recorded reason for removal. Validate the emitted GLB. A paint-only edit leaves compiled physics bytes unchanged. |
| **2. Improve handling of admitted aircraft.** AC-PX-07, IAQ-04/T5–T9, AC-12, physics/input owners | **2a.** Map low/high throws, expo and servo speed. Start with the Apprentice and measure stick → commanded surface → actual surface. **2b.** Compare source span and wing loading with the flown values. Reproduce the 17 trim refusals that request more throttle, and check source power and balance before adjusting start policy. Separate powered and unpowered glide, EDF spool, takeoff and hand launch. **2c.** Investigate one bounded discrepancy at a time: stall/polar, electric propeller wash and low-speed authority, or roll/spiral damping. | At the same mass, CG, wind and start, measure trim speed/throttle, stall and recovery, roll rate and bank decay, glide sink, throttle-step response and ground roll as applicable. Register expected intervals and uncertainty before tuning. Keep Phoenix manoeuvres, independent RC measurements and pilot observations separate. Prove complete trial recording and replay on its matched backend, then compare one change on the same ticks and commands. Re-test rates/expo with a live radio. [Flight logging](../FLIGHT-LOGGING.md) |
| **3. Admit community packages and make them discoverable.** AC-PX-01/02/04/06/08, AC/AE/UI | **3a.** Once Phase 0 records the baseline, route ZIP → PKG → binary MOD (Yak) or readable MOD (Queen Wasp) through an in-memory member tree. Reuse the GEO reader. Decode and re-encode the selected paint within the size limits and Workshop PNG profile, preserving colour and alpha. Resolve the BMP thumbnail independently. **3b.** Add a cancellable installation/package browser with explicit model, revision and scheme. **3c.** Keep unresolved, opaque and variant-only inputs actionable, with source and override identities across reopen. | Take Queen Wasp from the original ZIP to a rendered local draft. Check SU-35 and Queen Wasp paints containing `sBIT` and the AW109 paint containing `iCCP`. Check AW109's family restriction. Resolve the Dominator's shared white material. Report the Su-37 GEO and Goblin PHX refusals at the correct stages. Check multi-candidate archives, missing dependencies, case ambiguity and cancelled second selections. Reopening restores the revision and scheme. |
| **4. Expand the set that can fly.** AC-PX-07, IAQ-06, vehicle/energy/ground owners | **4a.** Qualify motorless flight and supported launch methods, then represent multiple propulsors and moments on the Beech 58. **4b.** Address remaining refusals by class: canards, retracts, mixed surfaces or EDF energy. **4c.** Route one conventional helicopter and one multirotor into their own vehicle models. Treat tiltrotor and autogyro as separate capabilities. | Each new class gains at least one end-to-end flight on its own supported physics. Compare sink rate for a sailplane, asymmetric response for twins and hover/control response for rotorcraft. Repeat domain, numerical, reset and rollback checks. Count gains by family and start mode on the Phase 0 corpus. |
| **5. Qualify the player experience.** AC-PX-08/09, AC-12, platform and release owners | **5a.** Confirm reference/native selection and parity for each production domain, including its replay contract. **5b.** Verify clean exported desktop builds, local library recovery and repeat flight. **5c.** Measure import duration, cancel latency, peak RAM/VRAM and visible quality on named hardware at the project's display targets. | A stage-by-stage matrix of named revisions, measured errors, admitted starts, actual backend and outstanding limits. |

For the first pilot comparison, fly the Apprentice with the same calibrated transmitter, rates, camera, weather and mass in both simulators. Repeat a shallow bank and release, a throttle step in level flight and a constant-speed approach into the flare. Record stick position, response delay, overshoot and corrections. Repeat with the Habu 2 to separate servo response from EDF spool-up. Use one known stock OpenRC field so scenery calibration does not change the handling baseline.

## Known defects to fix first

- **Rotorcraft lose their family restriction.** A converted helicopter or multirotor shows an appearance-only note, but `source_installation.gd` returns no provider for it, so the wizard treats it as an ordinary GLB and a fixed-wing configuration can be authored. Its receipt does hold `model_type`. An aeroplane without a usable decoded layout has the same gap. (Phase 0a)
- **Inputs are not fully identified.** MOD, GEO, textures and polars are read at different times. The receipt hashes the first three but not the polar files behind the derived physics. (Phase 0b)
- **Silent losses.** Unresolved texture names and same-name parts disappear without a diagnostic. (Phase 1)
- **Cancellation is reported as an invalid source** by the converter. (Phase 3b, case PX-P08)

## Decisions that bind new work

- **Record support per specimen and stage.** Keep archive wrapper, PKG framing, PKG header label, model `revision`, `.mod` `formatVersion` and `minProgramVersion`, Builder version and tested simulator version as separate facts. A file extension or version label proves none of them. The catalog's 1,289 directory candidates are not a count of aircraft or imports.
- **Keep the capabilities separate:** inspected, visual, moving, authored, trial-eligible, saved and qualified. A failed later stage leaves the earlier result usable. A visual-only import never creates a default trainer with an implied Phoenix flight model.
- **Decoded values are source claims.** They enter OpenRC as derived or estimated values with a named source. `Fine_tuning` multipliers for lift, controls, thrust and engine power are [applied by decision](../decisions/aircraft-import.md#phoenix-aeroplanes-fly-on-packages-derived-from-their-own-data). Phoenix inertia factors and stall settings remain observations. `Engine` can name a sound rather than a power plant.
- **Match identity by structure, not by name.** Repeated `AILERONS` or `RUDDER` labels, a mesh used for both visual and collision, and empty visual lists all occur in real files. Identical PNG bytes do not merge two aircraft.
- **Say what a trial represents.** Handling is not a reproduction of Phoenix. A matched Phoenix comparison and calibrated RC fidelity each need their own evidence.
- **Preserve failed numerical results.** A revised domain needs its own criteria, set before the run. A valid compile or trim is not a passed campaign. G05/AC-12 owns numerical acceptance.

### Multi-engine jets and the Freewing SU-35

The community SU-35 v23 declares `EDF LEFT` and `EDF RIGHT` (`type = "turbine"`), retractable gear with nose linkage and doors, and conventional surfaces. The released file does not establish thrust vectoring. The [first investigation](../research/aircraft-creator/phoenix-2026-11-17.md) holds its provenance, and the separate Su-37 is an independent fixture.

- The aircraft contract flies one propulsion unit. Independent EDFs need propulsion and energy owners. An equivalent centreline unit must stay labelled.
- Thrust vectoring needs nozzle axes, travel and rates, mixing, force direction and moment arms, visual coupling, and reset, checkpoint, log and replay support. A moving nozzle mesh is presentation only.
- The simulator has retractable-gear laws and an F4U rig. Creator binding and this aircraft's own contacts still need AC-21/25.

## Player flow to complete

1. **Choose files.** One package, ZIP or installed folder. Show the aircraft found, their source, completeness and supported stages.
2. **Review appearance.** Show the model and its schemes, or a concrete reason when geometry is missing or unsupported.
3. **Review moving parts.** Show proposals and omissions, with neutral and end poses that can be corrected in place.
4. **Review aircraft data.** Show established values with their source next to unresolved ones. Ask only what fills a real gap, and keep earlier answers.
5. **Save or test.** Save a truthful draft. Offer an experimental flight only when its actual domain and guards permit it.

Keep offsets and parse details in a separate report. Cancelling leaves no partial record, and recoverable errors keep the selected aircraft and edits.

## Acceptance and stop conditions

Parser work needs original adversarial fixtures. Visual work needs an independent source or viewer reference. Physics checks belong to the exact authored configuration, and resource claims need exported builds. The [contracts page](phoenix-aircraft-import/contracts.md#acceptance-cases) lists the PX-H, PX-C, PX-D, PX-G, PX-R, PX-F and PX-P cases.

Stop the affected stage on an unknown encoding, ambiguous identity, missing mandatory dependency, unsupported expression, inconsistent units or frame, or failed numerical gate. Keep the report and any draft stage already admitted.

## Evidence

- [Installation and community audit, 23 November](../research/aircraft-creator/phoenix-import-audit-2026-11-23.md)
- [Stock formats](../research/aircraft-creator/phoenix-stock-format-2026-11-20.md) and [decoded flight model](../research/aircraft-creator/phoenix-flight-model-2026-11-20.md)
- [First investigation](../research/aircraft-creator/phoenix-2026-11-17.md), [source inventory](../research/aircraft-creator/phoenix-source-inventory-2026-11-17.json) and [robustness follow-up](../research/aircraft-creator/phoenix-hardening-2026-11-17.md)
- [Plan audit](../research/aircraft-creator/phoenix-plan-audit-2026-11-18.md) and [port audit](../research/aircraft-creator/phoenix-port-audit-2026-11-18.md), which reproduce the research-tool boundary cases
- [Decisions](../decisions/aircraft-import.md#phoenix-aeroplanes-join-the-declared-estimated-configuration-route) and [research tools](../../research/aircraft-creator/phoenix/README.md)
