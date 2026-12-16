# Native C++ shadows for OpenRC Simulator

**VQ-04b-S00–S12 · Standalone experiment · Reviewed 16 December 2026**

**One Jensen Ugly Stik can fly in a separate C++20 viewer. Product integration has not started.** The [ONE-4d producer](../../../research/one-engine/stik/README.md) owns the 240 Hz session. The viewer consumes accepted poses and draws the articulated aircraft and a flat runway on Vulkan or Metal. Flight uses hard shadows or Off. Manual 2×2 PCF runs in the [procedural shelter](../../../native/README.md#what-to-inspect).

The simulator's [Native setting and NK-8 helpers](../shadows.md) stay in Godot. Neither the physics extension nor [engine ray tracing](../optional-ray-tracing.md) selects this viewer. Keep the current flight package available. Replacing its renderer requires a separate architecture decision.

[Next work](#next-work) · [Work register and exits](work-packages.md) · [Build and run](../../../native/README.md#build-and-run) · [Project priority](../../../ROADMAP.md#graphics-landscape-and-readability)

## Where the work stands

The [31 work packages](work-packages.md) include **6 lab controls, 11 partial packages, 12 open packages and 2 conditional experiments**. A lab control answers a bounded question on recorded inputs. None qualifies a shipping configuration. The rows differ in scope and cost, so the counts cannot estimate time to release.

| Packet · VQ-04b steps | What the evidence supports | Remaining decision or test |
| --- | --- | --- |
| [0 · S00/S11](work-packages.md#reference-and-device-controls) | Independent rays, M01–M17, [paired shelter captures](../../../tools/shadows/README.md#capture-a-shelter-pair) and [hosted CPU checks](work-packages.md#regression-coverage-for-03) | Time matched live events and confirm actual presentation and power conditions. |
| [1 · S00/S01](work-packages.md#reference-and-device-controls) | Tape admission, rigid mesh cook, hard depth, shelter PCF and injected failures | Test material and deformation recipes, packed device precision and asynchronous readback. |
| [1a · S11 / ONE-4d](implementation.md#admission-of-a-live-producer) | [First wreck pose and replay](../../../native/README.md#first-impact-transfer), [delayed group releases](../../../native/README.md#classified-wreck-transfer) on Vulkan and Metal, [moving wrecks with optional mesh support](../../../native/README.md#posed-mesh-floor), [paused camera and sun edits](../../../native/README.md#paused-camera-and-sun), Windows and POSIX input tests, [offscreen recovery](work-packages.md#regression-coverage-for-03) on three systems | **Blocks 5.1 and fleet expansion.** Complete the same session with physical input and final wreck ownership. |
| [2 · S03/S06/S07](work-packages.md#world-and-actor-depth) | Procedural receiver cuts, up to four fitted layers on CPU, sector culling and two device layers with [oblique perspective and zoom](../../../native/README.md#perspective-zoom) | Extend [Club tracking](../../../native/README.md#club-pilot-station) to other cameras, filter reach and installed terrain. |
| [3 · S04/S05/S07](stik.md) | Stik flex, [rudder shadow and sampled strut occlusion](stik.md#tail-and-strut-checks), moving fade with separate grids and an off-camera caster, [six gear contributions](../../../native/README.md#moving-gear-contributions) and [wheel separation at first compression](../../../native/README.md#visible-wheel-separation) | Resolve missing contact detail through moving fade on a weak device. No second aircraft yet. |
| [4 · S06/S08/S09](work-packages.md#field-lighting-and-activity-extensions) | Flat Club turf, weather at two sites and an isolated lighting test | All eight integrations remain open, including populated fields, water, foliage, other activities and companions. |
| [5 · S01/S02/S10](work-packages.md#product-integration-measurement-and-rollout) | Relocatable diagnostic, launch-time Off and limited Metal recovery | After 1a, prove one integrated flight with independent presentation. Settings migration, previews and supported packages remain open. |
| [6 · S03/S10/S11](work-packages.md#product-integration-measurement-and-rollout) | Buffered input, held redraw and long offscreen shelter trials | Attribute CPU and GPU cost, peak memory and sustained delivery on matched workloads. |
| [7 · S11/S12](work-packages.md#product-integration-measurement-and-rollout) | Release criteria only | Qualify each platform, device, activity and fallback. Prove upgrade and rollback before removing any producer. |

## Next work

**Finish one Stik flight with correct hard shadows and a working Off path.** Run the camera and contact checks alongside the session work. Keep collecting regression timings, but defer optimization, soft edges and optional RT until the relevant hard-shadow controls pass. The [work register](work-packages.md) retains all package exits.

| Order and owner | Next deliverable | Evidence to move on |
| --- | --- | --- |
| 1 · Aircraft / 3.1, 3.2a | Keep [tail and strut checks](stik.md#tail-and-strut-checks) in regression. Repeat on accepted poses as the camera and field land. | Isolate rudder depth from the fin and linkage. Separate hidden parts from lost samples before adjusting bias. |
| 2 · Rendering / 2.1–3.2 | Check the [pilot silhouette resolve](../../../native/README.md#pilot-silhouette-resolve) through grid changes, westbound nose compression and the horizon. Repeat the [changing field span](../../../native/README.md#crossing-the-field-map-edge) with different lights and receivers. Keep both headings, the roof and the off-camera case. | Q03–Q06 subsets distinguish aircraft → aircraft, aircraft → field and field → aircraft. Force fit failure through the fade and verify the complete fallback without a gap or double shadow. |
| 3 · Landing / 3.2a | Match subpixel receivers before resolve at [west tick 2163](../../../native/README.md#changing-the-flight-light-grid) and neighbouring poses. Use the six-part controls to freeze [visible contact limits](qualification.md#contact-and-display-acceptance). Run [L0–L2 raster cases](gpu-routing.md#raster-first-on-weak-devices) on Primis during taxi, lift and touchdown in both directions. | Record missing and extra coverage, signed wheel gap and longest loss at each lift. Keep unsupported tiers open. Repeat after 4.1 and 5.1. |
| Parallel · Session / 1a.1–1a.3 | Extend the [scripted pilot timeline](../../../native/README.md#pilot-timeline) to [physical input and presentation](implementation.md#admission-of-a-live-producer), final camera, light, damage, paused restore, resume and [interrupted replay](../../../research/one-engine/stik/README.md#recover-an-interrupted-recording). Retain the [seven-frame control](work-packages.md#regression-coverage-for-03), [eleven-frame articulated comparison](../../../native/README.md#articulated-runway-recovery) and [ten keyboard Hard/Off pairs](../../../native/README.md#keyboard-checkpoint-replay). | One Q17/Q29 trace binds accepted commands, [wreck motion](stik.md#motion-control-for-1a2), late device callbacks and observed display. Separate scripted passes leave 1a open. |
| Then · Integration / 4.1, 5.1 | After 1a, prove one live standalone Stik flight with the installed field, one solver, one presenter and one product window. Exercise Hard and Off, pause, reset and recovery. | Match accepted events through visible output. Recheck the landing and all three shadow directions with the final views. Keep the existing simulator available. |

**When a check stalls**, save the first failing pose, expected result, actual result, build and next discriminating test in the owning row. Keep that exit open and advance an independent row. A missing display need not delay CPU geometry or offscreen coverage. Use separate free [hosts](../../tools/test-hosts.md) for Vulkan, Metal and CPU work. Run [0.3](work-packages.md#regression-coverage-for-03) on a stable candidate while other work proceeds. Reserve each benchmark host exclusively and capture images afterward.

**Once the flight works**, freeze the passing inputs. Profile depth, receiver shading, uploads, waits and presentation separately under 0.2 and 6.1–6.2. Change the largest measured cost first. Recheck the same shadows, contact, frame tails and memory before keeping a change. Compare softness and stability separately against hard shadows and [Godot Auto](qualification.md#compare-with-the-current-simulator). Expansion, settings, additional activities and [release qualification](work-packages.md#product-integration-measurement-and-rollout) remain separate.

## What the measurements show

| Evidence | Engineering consequence |
| --- | --- |
| [Offscreen shelter timing](work-packages.md#direct-shelter-timing-for-02) on the RTX 3060 Ti added 0.025 ms per view for hard shadows and a further 0.013 ms for 2×2 PCF. On the M1 the PCF result changed sign with launch order. | Keep the M1 shelter cost unresolved. Measure display waits separately. |
| [Short flight response](work-packages.md#short-flight-response-for-02) on a fixed approach. Hard added 0.77 ms on RTX and 2.25 ms on M1 at 1080p in the paired median. | The interval includes host work. M1 results varied between collections. Keep this approach separate from the circuit and live display tests. |
| [Stik circuit](../../research/native-shadows-2026-12-16/README.md) · Uranio GPU increments were +0.583 ms for C++ Hard, +0.466 ms for Godot Auto and +0.189 ms for Godot Hard. [Four-host response](../../research/native-shadows-2026-12-16/README.md#serialized-viewer-response) includes host work. | Different timer boundaries and silhouettes preclude a simulator FPS claim. The [4,035-pair replay](../../../native/README.md#complete-circuit-replay) checks continuity. Preserve the [five occluded strut views](../../research/native-shadows-2026-12-16/README.md#captures-and-missing-evidence). |
| [CPU suite](../../../native/README.md#cpu-test-coverage) and [producer comparison](../../../research/one-engine/stik/README.md#clocked-terminal-input) | Require both history footers and match command keys to endpoints and submissions. A strike can change the roster at the same tick. |
| [Independent grids](../../../native/README.md#independent-apron-grids) preserve shadows through 22 forced fallbacks per sweep, including a hidden roof and an aircraft outside the camera. | The [perspective replay](../../../native/README.md#reciprocal-approaches-through-the-fade) now varies the accepted pose and lens together. The [field edge control](../../../native/README.md#crossing-the-field-map-edge) keeps the aircraft shadow beyond the world map. Test more lights. |
| [Nose tire](../../../native/README.md#nose-tire-edge-check) and [runway projection](../../../native/README.md#runway-projection) | The hard-map test passes by reproducing a known gap. CPU refinement still leaves ambiguous samples. The GPU projection handles one flat receiver at pixel centres. Q03 stays open. |
| [Low-sun depth correction](../../../native/README.md#low-sun-in-flight) reduced disagreements from 40 to one in a 1080p RTX 3060 Ti view. | The depth correction improved covered samples. Missing texels remained missing. Measure the added fragment cost separately. |
| [Metal window checks](../../../native/README.md#restoring-the-metal-window) covered withdrawal and idle recovery. The [articulated test](../../../native/README.md#articulated-runway-recovery) confirmed 11 presentations after two discarded attempts. The earlier keyboard trial stopped at 274. [Four short M1 runs](../../../native/README.md#flight-timing) exceeded two 60 Hz intervals at p95. Vulkan has no display timestamp. | Measure sustained delivery, input latency and native Retina separately. Pilot acceptance remains open. |

## Documents

| Question | Authoritative source |
| --- | --- |
| Which package owns the change and what would fail it? | [Work packages 0–7](work-packages.md), including 1a. Use the product step and local packet together, e.g. `VQ-04b-S11 (native 1a)`. |
| What crosses a session, frame or device boundary? | [Implementation and ownership](implementation.md) · [Stik geometry and landing protocol](stik.md) |
| Which equations and checks apply? | [Visibility and numerical gates A–F](math.md#numerical-gates-af) · [Light and material contract](lighting.md) · [Independent reference programs](../../../research/native-shadows/README.md) |
| How is a claim accepted? | [Fixtures Q01–Q45, budgets and display limits](qualification.md) · [GPU routing and cost](gpu-routing.md) · [Optional RT design H01–H10](ray-tracing.md#implementation-subphases) |
| Where are the original results? | [Build and device receipts](../../../native/README.md) · [Producer protocol](../../../research/one-engine/stik/README.md) · [Dated source audit, derivations and reviews](../../research/native-shadows-2026-12-11/README.md) |

Update the owning row with the control, failure, tested scope and remaining exit. Keep measurements tied to their build and rerun affected comparisons when inputs change.
