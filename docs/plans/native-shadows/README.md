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
| [2 · S03/S06/S07](work-packages.md#world-and-actor-depth) | Procedural receiver cuts, up to four fitted layers on CPU, sector culling and two device layers with [oblique perspective and zoom](../../../native/README.md#perspective-zoom) | Verify pilot cameras, filter reach and installed terrain. |
| [3 · S04/S05/S07](stik.md) | Stik flex and self-shadow, moving fade with separate grids and an off-camera caster, static gear screens | Resolve missing contact detail through moving fade on a weak device. No second aircraft yet. |
| [4 · S06/S08/S09](work-packages.md#field-lighting-and-activity-extensions) | Flat Club turf, weather at two sites and an isolated lighting test | All eight integrations remain open, including populated fields, water, foliage, other activities and companions. |
| [5 · S01/S02/S10](work-packages.md#product-integration-measurement-and-rollout) | Relocatable diagnostic, launch-time Off and limited Metal recovery | After 1a, prove one integrated flight with independent presentation. Settings migration, previews and supported packages remain open. |
| [6 · S03/S10/S11](work-packages.md#product-integration-measurement-and-rollout) | Buffered input, held redraw and long offscreen shelter trials | Attribute CPU and GPU cost, peak memory and sustained delivery on matched workloads. |
| [7 · S11/S12](work-packages.md#product-integration-measurement-and-rollout) | Release criteria only | Qualify each platform, device, activity and fallback. Prove upgrade and rollback before removing any producer. |

## Next work

**Prioritize moving shadows and flight cost.** Run independent checks from the same frozen revision on separate [hosts](../../tools/test-hosts.md). Use focused local tests during edits. Submit a stable candidate to [0.3](work-packages.md#regression-coverage-for-03) and advance other work while CI runs. Reserve each benchmark machine exclusively for the full comparison.

| Work | Next check | Suggested host |
| --- | --- | --- |
| 2.1–3.2 · Q03–Q06 | Bring the [perspective shelter](../../../native/README.md#perspective-zoom) and moving splits to the [Stik apron](../../../native/README.md#independent-apron-grids). Test light and receiver eligibility separately. Preserve both headings and all forced fallbacks. | Uranio for Vulkan, Ángela for Metal |
| 0.2 · Flight cost | Extend the [short response trial](work-packages.md#short-flight-response-for-02) to sustained [matched flights](../../../native/README.md#matched-live-incident). Check A/A variation, power, clocks and display under the [pair rules](qualification.md#pair-admission). | DEVIL or Uranio, then Ángela |
| 3.2a · Q03/Q19 | Freeze [part IDs and limits](qualification.md#contact-and-display-acceptance). Run the raster subsets of [L0–L2](gpu-routing.md#raster-first-on-weak-devices) in both directions. Measure missing and extra pixels, longest loss and signed gap at each lift. Change one variable per pair. Repeat after 4.1 and 5.1. | Primis for Intel. Prepare CPU references on a free build host. |
| 1a.1–1a.3 · Q17/Q29 | Keep the [seven-frame recovery](work-packages.md#regression-coverage-for-03) as a regression test. Extend the virtual keyboard test to physical input, final flight camera and lighting. Join observed display and [interrupted replay](../../../research/one-engine/stik/README.md#recover-an-interrupted-recording) in one flight. Compare [mesh support](stik.md#posed-mesh-clearance) with the rendered ground and observed tire patch. Profile the remaining restore cost and peak memory. Compare [trajectories](stik.md#motion-control-for-1a2) and test [late completions](../../../native/README.md#live-moving-recovery) with outstanding device work. | Ángela for display, DEVIL for Windows Vulkan validation and window output, Ángel for authorized background CPU checks |

While 1a is open, continue independent Stik and procedural tests. Defer fleet conversion and further production design. A live 5.1 proof requires one presenter to own scene and material input, receiver lighting, depth, color and final output. Keep one solver and one product window. A texture returned to Godot cannot close that gate. [Simulator comparisons](qualification.md#compare-with-the-current-simulator) can proceed independently.

## What the measurements show

| Evidence | Engineering consequence |
| --- | --- |
| [Offscreen shelter timing](work-packages.md#direct-shelter-timing-for-02) on the RTX 3060 Ti added 0.025 ms per view for hard shadows and a further 0.013 ms for 2×2 PCF. On the M1 the PCF result changed sign with launch order. | Keep the M1 shelter cost unresolved. Measure display waits separately. |
| [Short flight response](work-packages.md#short-flight-response-for-02) on a fixed approach. Hard added 0.77 ms on RTX and 2.25 ms on M1 at 1080p in the paired median. | The interval includes host work. M1 results varied between collections. Live frame delivery and comparison with Godot remain open. |
| [CPU suite](../../../native/README.md#cpu-test-coverage) and [producer comparison](../../../research/one-engine/stik/README.md#clocked-terminal-input) | Require both history footers and match command keys to endpoints and submissions. A strike can change the roster at the same tick. |
| [Independent grids](../../../native/README.md#independent-apron-grids) preserve shadows through 22 forced fallbacks per sweep, including a hidden roof and an aircraft outside the camera. | The camera, roof visibility and field origin now change together. Test perspective, multiple lights and variable coverage. |
| [Nose tire](../../../native/README.md#nose-tire-edge-check) and [runway projection](../../../native/README.md#runway-projection) | The hard-map test passes by reproducing a known gap. CPU refinement still leaves ambiguous samples. The GPU projection handles one flat receiver at pixel centres. Q03 stays open. |
| [Low-sun depth correction](../../../native/README.md#low-sun-in-flight) reduced disagreements from 40 to one in a 1080p RTX 3060 Ti view. | The depth correction improved covered samples. Missing texels remained missing. Measure the added fragment cost separately. |
| [Metal window checks](../../../native/README.md#restoring-the-metal-window) covered withdrawal and idle recovery. A separate [moving wreck test](work-packages.md#regression-coverage-for-03) recovered two discarded attempts. The earlier keyboard trial stopped at 274. [Four short M1 runs](../../../native/README.md#flight-timing) exceeded two 60 Hz intervals at p95. Vulkan has no display timestamp. | Measure sustained delivery, input latency and native Retina separately. Pilot acceptance remains open. |

## Documents

| Question | Authoritative source |
| --- | --- |
| Which package owns the change and what would fail it? | [Work packages 0–7](work-packages.md), including 1a. Use the product step and local packet together, e.g. `VQ-04b-S11 (native 1a)`. |
| What crosses a session, frame or device boundary? | [Implementation and ownership](implementation.md) · [Stik geometry and landing protocol](stik.md) |
| Which equations and checks apply? | [Visibility and numerical gates A–F](math.md#numerical-gates-af) · [Light and material contract](lighting.md) · [Independent reference programs](../../../research/native-shadows/README.md) |
| How is a claim accepted? | [Fixtures Q01–Q45, budgets and display limits](qualification.md) · [GPU routing and cost](gpu-routing.md) · [Optional RT design H01–H10](ray-tracing.md#implementation-subphases) |
| Where are the original results? | [Build and device receipts](../../../native/README.md) · [Producer protocol](../../../research/one-engine/stik/README.md) · [Dated source audit, derivations and reviews](../../research/native-shadows-2026-12-11/README.md) |

Update the owning row with the control, failure, tested scope and remaining exit. Keep measurements tied to their build and rerun affected comparisons when inputs change.
