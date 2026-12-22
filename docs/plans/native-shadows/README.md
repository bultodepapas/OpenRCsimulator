# Standalone C++ shadow lab

**VQ-04b-S00–S12.** The lab in [`native/`](../../../native/README.md) is an experiment outside the simulator. For what players see, read [game shadows and ShadowCore](../shadows.md). No menu choice, physics extension or ray-tracing option starts the lab. Replacing the game renderer with it needs a separate architecture decision.

**Status.** One Jensen Ugly Stik can take off, fly a circuit, land, crash and recover in a C++20 viewer with hard shadows. No package has passed product acceptance.

**Next.** Prove one live flight from the pilot's input to a confirmed display (1a), and fix the known tail and nose-gear errors (3.1–3.2a) on the same inputs.

[What it does](#what-the-lab-does-today) · [Next work](#next-work) · [Work register](work-packages.md) · [Build and run](../../../native/README.md#build-and-run)

## What the lab does today

A separate producer process, [`stik_stream`](../../../research/one-engine/stik/README.md), owns the 240 Hz flight. The viewer, `shadow_lab`, receives accepted poses and draws on Vulkan or Metal with raster shadow maps.

| Part | In the code | Not in the code |
| --- | --- | --- |
| Flight view | The articulated Stik on flat ground. Hard shadows or Off, fixed at launch. [Keyboard window](../../../native/README.md#keyboard-flight-window), [Club pilot station](../../../native/README.md#club-pilot-station), paused camera and sun edits, moving wreck, recording and replay. | The installed field, clouds, lamps, other vehicles, audio, menus. |
| Test scenes | [Shelter](../../../native/README.md#what-to-inspect) with hard, manual 2×2 PCF, horizon, sector and cascade modes. [Tail, self-shadow and gear](../../../native/README.md#stik-self-shadow) controls. An east or west [D16 projected landing](../../../native/README.md#projected-approach) on Vulkan. | PCSS, ray tracing, temporal filtering, translucent shadows. |
| Frame flow | One slot in flight with a blocking wait. One view per run. | Two slots, several views, device-loss recovery. |
| Settings | Command-line modes only. | Preference import, live switching, rollback. |
| Tests | [CPU tests](../../../native/README.md#cpu-test-coverage) run in hosted Linux and Windows jobs. Device tests run by hand. | Hosted GPU, display or pilot tests. |

## Where the work stands

The [register](work-packages.md) has 31 packages: 6 lab, 10 partial, 13 open and 2 conditional. "Lab" means a control works inside stated limits. A lab pass can reproduce a known defect.

| Question | Evidence | What blocks acceptance |
| --- | --- | --- |
| Does the aircraft shade itself? | Yes in the geometric path. [Removing only the rudder](../../../native/README.md#rudder-shadow-in-flight) changes the elevator at all six sampled wheel contacts. | [Partial reversal at west tick 100](../../../native/README.md#isolated-rays-and-triangle-attribution) misses strict ray results on Vulkan. A larger map can also lose coverage. |
| Does the shadow stay with the aircraft? | [4,035 circuit pairs](../../../native/README.md#complete-circuit-replay), [1,652 approach pairs](../../../native/README.md#club-pilot-station) and a [field-edge crossing](../../../native/README.md#crossing-the-field-map-edge), all offscreen. | The ground is flat. Installed field, continuous wheel contact, transitions and fallback are unqualified. The [D16 projected route](../../../native/README.md#projected-approach) has no self-shadow by design. |
| Can a pilot judge touchdown? | [Matched ground rays](../../../native/README.md#matching-ground-rays-before-resolve) show an offset that averaging hides. | Check geometry and receivers through first nose compression (west tick 2211) and on the opposite approach. |
| Does recovery work? | The M1 "Ángela" [displayed the scripted recovery](../../../native/README.md#pilot-timeline) with a moving wreck. | The [physical keyboard run](../../../native/README.md#restoring-the-metal-window) ended early. [Wreck paths](stik.md#motion-control-for-1a2) differ from the reference. |
| Is it faster or better than the game? | On an RTX 3060 Ti, C++ Hard added 0.583 ms, Godot Auto 0.466 ms and Godot Hard 0.189 ms over each path's own Off ([24-pose GPU sample](../../research/native-shadows-2026-12-16/README.md#gpu-time-on-uranio)). | Materials, filters and timer boundaries differ. No advantage is established. No setup has passed [sustained delivery and pilot acceptance](qualification.md#contact-and-display-acceptance). |

## Next work

**Lead with 1a. Run 3.1, 3.2 and 3.2a on the same flight inputs in parallel.** A new map size, preset or benchmark closes none of these. Work on one aircraft, one installation and one display until 1a closes.

| Order | Deliverable | Evidence to advance |
| --- | --- | --- |
| 1 · 1a.1–1a.3 · Session, platform | From the Club launch, check physical input and display on Ángela: taxi, lift off, circuit, landing, pause, restore, resume. Repeat the crash and recovery after reset. | [One live Stik trace](implementation.md#first-stik-session) with confirmed display and replay, then Off on the recorded inputs. Keep the first missing event or divergent state. |
| Parallel · 3.1–3.2a · Aircraft, rendering | Resolve the [tail and gear cases](stik.md#tail-and-strut-checks) in both directions. Compare the same receivers before resolve. Measure the gap and the longest missing streak. | [Q03–Q06](qualification.md#fixture-register) with separate aircraft → aircraft, aircraft → field and field → aircraft results. Keep the hidden roof, off-camera caster and forced failed fit. |
| Parallel · 2.1–2.3, 3.2a · World, device | Reuse the contact tape on Primis for [L0–L2](gpu-routing.md#raster-first-on-weak-devices): taxi, lift, landing, denied allocation, unsupported routes. | Visibility, real allocation peaks and transition failures per route. Never pass the projected cue off as geometric shadow. |
| Then · 4.1, 5.1 · Field, integration | After 1a and the [world prerequisites](work-packages.md#field-lighting-and-activity-extensions), repeat the flight over installed geometry with one solver and one presenter. | Recheck contact, breakage, recovery, display and all three shadow directions. |

When a check stalls, record the first failing input, expected and observed result, build and next check. Move to an independent row. After correctness, freeze the flight, compare [matched runs](qualification.md#compare-with-the-current-simulator) with Godot Auto and Hard, and profile the largest measured cost first (0.2, 6). Softer edges, optional RT and the fleet wait for their [own exits](work-packages.md#product-integration-measurement-and-rollout).

## Documents

| Question | Page |
| --- | --- |
| Which package owns a change, and what fails it? Cite step and packet together, such as `VQ-04b-S11 (native 1a)`. | [Work packages 0–7](work-packages.md) |
| What crosses a session, frame or device boundary? | [Implementation and ownership](implementation.md) |
| Stik geometry, contacts, tail and gear defects | [Stik protocol](stik.md) |
| Equations and numerical gates A–F | [Math](math.md) |
| Light, material and cloud contract | [Lighting](lighting.md) |
| Fixtures Q01–Q45, comparisons, budgets and display limits | [Qualification](qualification.md) |
| GPU tiers, cost and optional RT (H01–H10) | [GPU routing](gpu-routing.md) |
| Results and research | [Build and device receipts](../../../native/README.md) · [Dated study](../../research/native-shadows-2026-12-16/README.md) · [Source audit and reviews](../../research/native-shadows-2026-12-11/README.md) · [Reference programs](../../../research/native-shadows/README.md) |
