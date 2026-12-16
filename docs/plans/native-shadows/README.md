# Native C++ shadows for OpenRC Simulator

**VQ-04b-S00–S12 · Flight integration and standalone experiment · Reviewed 16 December 2026**

**[ShadowCore in Club](../shadows.md#shadowcore-in-club) is the first in-game integration.** The simulator can use independent C++ light-space fits for the player aircraft and nearby Club scenery with Godot GPU passes. Qualify moving contact and performance in the game before tuning. The menu keeps Automatic as the default.

**One Jensen Ugly Stik can also fly in a separate C++20 viewer.** The [ONE-4d producer](../../../research/one-engine/stik/README.md) owns the 240 Hz session. The viewer consumes accepted poses and draws the articulated aircraft and a flat runway on Vulkan or Metal. Flight uses hard shadows or Off. Manual 2×2 PCF runs in the [procedural shelter](../../../native/README.md#what-to-inspect).

The simulator's [Native setting and NK-8 helpers](../shadows.md) stay in Godot. Neither the physics extension nor [engine ray tracing](../optional-ray-tracing.md) selects this viewer. Keep the current flight package available. Replacing its renderer requires a separate architecture decision.

[Next work](#next-work) · [Work register and exits](work-packages.md) · [Build and run](../../../native/README.md#build-and-run) · [Project priority](../../../ROADMAP.md#graphics-landscape-and-readability)

## Where the work stands

**The standalone milestone is a complete Stik flight at the pilot station.** A [calm Club session](../../../native/README.md#club-from-the-ground) now connects a runway start, circuit, landing, stop and a separate crash after reset. Hard and Off replayed the same commands in a virtual Linux window. Separate tests cover taxi and both renderers offscreen. Metal display evidence still comes from a shorter rehearsal. We still need one live flight that connects the pilot's actions, the accepted state and what actually reached the display.

The [work register](work-packages.md) covers **31 packages** as of the [reviewed build](work-packages.md#regression-coverage-for-03) (`d5c38392b`). Six have bounded lab controls, eleven are partial, twelve are open and two are conditional. A lab pass can reproduce a known defect. Package counts measure neither time remaining nor release readiness.

| Question | Evidence | What prevents acceptance |
| --- | --- | --- |
| Does the aircraft cast a shadow on itself? | **Yes, in the geometric path.** [Omitting just the rudder](../../../native/README.md#rudder-shadow-in-flight) changes elevator lighting at all six sampled wheel contacts. | [Partial reversal at west tick 100](../../../native/README.md#isolated-rays-and-triangle-attribution) misses strict witnesses on Vulkan. A larger map can also lose coverage. |
| Does the shadow stay with the aircraft? | [4,035 circuit pairs](../../../native/README.md#complete-circuit-replay) and [1,652 approach pairs](../../../native/README.md#club-pilot-station) exercise Hard and Off offscreen. [Moving grids](../../../native/README.md#crossing-the-field-map-edge) preserve the aircraft across a synthetic field boundary. | The pilot view uses a flat runway. The installed field, continuous wheel contact, transitions and fallback under pressure are unqualified. The [D16 Projected trial](../../../native/README.md#projected-approach) deliberately excludes self-shadow. |
| Can a pilot judge touchdown? | [Matched ground rays](../../../native/README.md#matching-ground-rays-before-resolve) reveal displacement hidden by averaging. The nose is still airborne at west 2163. | Test geometry and receiver identity through first nose compression at 2211 and on the opposite approach. Qualify each visible part independently. |
| Does recovery work? | [Ángela displayed the scripted recovery](../../../native/README.md#pilot-timeline), including the moving wreck and restored intact flight. | The [physical keyboard run](../../../native/README.md#restoring-the-metal-window) ended early. [Wreck trajectories](stik.md#motion-control-for-1a2) still diverge from the reference. Display confirmation alone cannot establish motion fidelity. |
| Can we switch the simulator? | [Hosted CPU checks and focused device runs](work-packages.md#regression-coverage-for-03) protect the independent lab. | The live provider, field, product window, settings, device coverage, release and rollback gates remain open. No speed or quality advantage has been established for a complete flight. |

## Next work

**In game, prioritize the [Club check](../../../app/tests/check_shadow_core_club.gd) and moving contact with the existing aircraft.** Verify the wheel and tail cases through taxi, takeoff and landing. Repeat the menu transition with a saved profile before expanding coverage. Keep the standalone gates below separate.

**In the viewer, lead with 1a. Run 3.1, 3.2 and 3.2a against the same flight inputs in parallel.** A new map size, preset or benchmark does not close any of these exits. Use the [Stik flight protocol](stik.md#build-the-comparison) and [publication contract](implementation.md#admission-of-a-live-producer). The first demonstration is bounded to one installation and one display. It does not close general 1a or authorize product migration.

| Order and owner | Deliverable | Evidence to advance |
| --- | --- | --- |
| 1 · Session and platform · 1a.1–1a.3 | Use the Club launch. Check physical input and display on Ángela, then taxi, lift off, fly a circuit, land, pause, restore and resume. Repeat the damage and recovery sequence after reset. Check for delayed poses and missed transitions. | [One live Stik trace](implementation.md#first-stik-session) with confirmed display and replay. Repeat with Off from launch on the recorded inputs. Keep the first missing event or divergent state. |
| Parallel · Aircraft and rendering · 3.1–3.2a | [Resolve the tail and gear cases](stik.md#tail-and-strut-checks) in both directions. Verify the same receivers before resolve, magnify tiny features and measure the gap and longest missing streak. | [Q03–Q06](qualification.md#fixture-register) with separate aircraft → aircraft, aircraft → field and field → aircraft evidence. Preserve the hidden roof, off-camera caster and forced failed fit through the fade. |
| Parallel · World and device · 2.1–2.3, 3.2a | Reuse the contact tape on Primis for [L0–L2](gpu-routing.md#raster-first-on-weak-devices). Cover moving taxi, lift and landing. Exercise denied allocation and unsupported routes. | Report visibility, actual allocation peaks and transition failures per route. Reject an unsupported tier. Never substitute the projected cue for geometric aircraft shadows. |
| Then · Field and integration · 4.1, 5.1 | After the applicable [1a and world prerequisites](work-packages.md#field-lighting-and-activity-extensions), repeat the flight over installed geometry with one solver and one presenter. | Recheck contact, breakage, recovery, display and the three shadow directions with final cameras and surfaces. Fleet and other activities retain their own gates. |

**When a check stalls**, record the first failing input, expected and observed results, build and next discriminating check with its owner. Advance an independent row on a free [host](../../tools/test-hosts.md). Keep CPU, offscreen, physical display and pilot assessments separate.

**After correctness**, freeze the flight. Compare [matched runs](qualification.md#compare-with-the-current-simulator) against Godot Auto and Hard. Profile the largest measured CPU or GPU cost first under 0.2 and 6. Recheck contact, frame tails, memory and rollback before adopting a change. Defer softer edges, optional RT and fleet expansion to their [own exits](work-packages.md#product-integration-measurement-and-rollout).

## What the measurements show

The [Uranio circuit experiment](../../research/native-shadows-2026-12-16/README.md#gpu-time-on-uranio) measured an added **0.583 ms** for C++ Hard, **0.466 ms** for Godot Auto and **0.189 ms** for Godot Hard against each path's own Off. This was a 24-pose GPU sample. Rendered materials, filters and timer boundaries differ. Neither the [four-host response](../../research/native-shadows-2026-12-16/README.md#serialized-viewer-response) nor the full offscreen replay establishes simulator FPS.

Keep [shelter timings](work-packages.md#direct-shelter-timing-for-02) and [short approach response](work-packages.md#short-flight-response-for-02) separate. Only the latter includes the flight handoff. The M1 shelter filtering cost changed sign with run order. No configuration has passed [sustained delivery and pilot acceptance](qualification.md#contact-and-display-acceptance).

## Documents

| Question | Authoritative source |
| --- | --- |
| Which package owns the change and what would fail it? | [Work packages 0–7](work-packages.md), including 1a. Use the product step and local packet together, e.g. `VQ-04b-S11 (native 1a)`. |
| What crosses a session, frame or device boundary? | [Implementation and ownership](implementation.md) · [Stik geometry and landing protocol](stik.md) |
| Which equations and checks apply? | [Visibility and numerical gates A–F](math.md#numerical-gates-af) · [Light and material contract](lighting.md) · [Independent reference programs](../../../research/native-shadows/README.md) |
| How is a claim accepted? | [Fixtures Q01–Q45, budgets and display limits](qualification.md) · [GPU routing and cost](gpu-routing.md) · [Optional RT design H01–H10](ray-tracing.md#implementation-subphases) |
| Where are the original results? | [Build and device receipts](../../../native/README.md) · [Producer protocol](../../../research/one-engine/stik/README.md) · [Dated source audit, derivations and reviews](../../research/native-shadows-2026-12-11/README.md) |

Update the owning row with the control, failure, tested scope and remaining exit. Keep measurements tied to their build and rerun affected comparisons when inputs change.
