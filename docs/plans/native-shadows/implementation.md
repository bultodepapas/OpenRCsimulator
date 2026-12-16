# C++ ownership, frame graph and platform contracts

[VQ-04b-S00/S01/S02/S03/S10 · Packet sequence](README.md) · [Visibility](math.md) · [Lighting](lighting.md) · [Qualification](qualification.md)

The [lab](../../../native/README.md) builds outside the simulator. The [current build](../../../native/CMakeLists.txt) and [tests](../../../native/tests/shadows/CMakeLists.txt) define the implemented subset. Preserve the physical kernel, 240 Hz clock, floating-point flags and replay identity.

## Standalone build and input

| C++ target and current source | Implemented responsibility | Scope still proposed |
| --- | --- | --- |
| [`scene_v1`](../../../native/presentation/) | Flat scene tape, handoff, Stik fixture, asset and flight stream | General immutable frame, complete installation and retained scene leases |
| [`shadow_cook`](../../../native/tools/cook_scene/mesh.cpp) | Bounded rigid primitive and installation checks | Production importer, material and deformation recipes, streamed chunks |
| [`shadow_core`](../../../native/render/shadows/core/) | Cascade fitting and sector selection | Shared source policy, invalidation and draw bins |
| `shadow_lab` on [Vulkan](../../../native/render/device/vk/) or [Metal](../../../native/render/device/metal/) | Device host, passes, embedded shaders, diagnostics and [pilot adapter](../../../native/apps/shadow_lab/pilot.hpp) | Multi-view resource scheduling, recovery and complete timing |
| Optional [`stik_stream`](../../../research/one-engine/stik/stream.cpp) | Independent ONE process with its own session and handoff | General live provider and final aftermath |
| [CPU tests](../../../native/tests/shadows/CMakeLists.txt) and [device cases](../../../native/render/device/device_tests.cmake) | Oracles, malformed input, injected failures and comparisons | [Continuous checks](work-packages.md#regression-coverage-for-03) and platform qualification |

Keep engine objects, solver internals and device headers out of the frame schema. The cook must run without editor caches. Keep file reads and render APIs out of the core hot path. GPU work stays under [device](../../../native/render/device/) until shared code warrants separate shader and pass targets. Keep UI state, scene queries and physics stepping out of pass recording.

Pin compiler, target minimums and dependencies for reproducible builds. Direct Vulkan and Metal expose transitions and timing. Keep platform objects behind a C++ interface with a narrow Objective-C++ bridge on Apple. Revisit bgfx only if maintaining both backends dominates and it passes the same depth, synchronization and diagnostics suite. Retain one production abstraction.

**Input ladder**

1. Procedural analytic fixture and standalone C++ trajectory generator. No external asset. Serialize an input tape before making rendering changes. The same byte stream must feed all test variants.
2. Native cook of source geometry or an approved neutral export plus explicit installation metadata. Inventory which production visuals exist only as runtime-generated nodes. Recreate those generators or author verified neutral sources. A comparison-only dump from a running legacy build can document a mismatch. It cannot become a required cook step. Reject missing materials, unbound mechanisms or unsupported formats with precise reasons.
3. A live presentation producer must publish accepted state, actual scene manifests, time-of-day, weather parameters, camera, lighting, destruction and UI choices without a scene walk in the shadow module. A separate renderer host owns presentation. For application integration establish who owns the native window, input routing, UI composition and resize. Prove one present per successful display frame, zero when output is suspended or unavailable, and no CPU pixel round trip. Do not alter the 240 Hz simulation or start a second solver to feed the view. If the host remains engine-only, stop the release at the lab gate and identify the missing producer, presenter or content.

### Admission of a live producer

**1a remains partial.** The Stik has an independent live producer and presenter. The proposed general `NativePresentationProvider` still needs a named delivery owner, dependency closure and qualification for each supported host. The [extension loader](../../../app/sim/native_stage.gd) and [application export](../../../app/export.sh) retain their Godot dependencies. Never launch a second solver to drive a running flight.

| Subphase and owner | Working boundary | Required exit |
| --- | --- | --- |
| 1a.1 · Session and simulation | [stik_stream](../../../research/one-engine/stik/stream.cpp) uses the existing kernel headers. [Reciprocal finals](../../../research/one-engine/stik/README.md#club-crosswind-finals), [keyboard input](../../../research/one-engine/stik/README.md#keyboard-input), reset, checkpoint and a [bounded journal](#sealed-events-and-droppable-snapshots) exercise one installation. | For every supported installation bind evaluator, backend, inputs, final incidents and replay dependencies. Join commits and refusals under load. Prove rejection publishes no pose and required history survives interrupted delivery. |
| 1a.2 · Vehicle presentation and content | [Asset reader](../../../native/presentation/stik_asset.cpp) and [flight consumer](../../../native/presentation/stik_stream.cpp) resolve flex, wheel travel, blade replacement, withdrawal and an optional [stationary wreck](../../../native/README.md#first-impact-transfer). [Classified transfer](../../../native/README.md#classified-wreck-transfer) advances group ownership on a separate visual clock from the detected endpoint or [first contact pose](stik.md#first-contact-pose). The [articulated option](../../../native/README.md#articulated-transfer) preserves moving parts across releases and checkpoint restores. The reader derives [launch velocities](../../../native/README.md#launch-state) from inventory, incident mass and normal energy. [Moving wrecks](../../../native/README.md#motion-after-impact) use approximate box contacts. [Mesh floor](../../../native/README.md#posed-mesh-floor) optionally tests the visible geometry against flat ground. The [Club pilot station](../../../native/README.md#club-pilot-station) follows accepted poses and the displayed wreck centre. [Authoring](../../../tools/shadows/README.md#neutral-stik-authoring) uses Godot. | Establish the production cook and manifest without a required engine step. Seal final camera, lights, visible surfaces, rotor phases and wreck ownership. Compare crash, held redraw, same-tick change, successful and refused restore and stale completion against the passive reference at all four boundaries below. |
| 1a.3 · Platform and QA | [Relocated builds](../../../native/README.md#relocatable-diagnostic) and [direct presentation](../../../native/README.md#direct-presentation) run without the app. [Keyboard flight](../../../native/README.md#keyboard-flight-window) uses a platform-specific process launcher. Metal supplies drawable feedback. | Build and launch without engine binaries, extension, project or caches on each target. Join a real input ID through the 1a.2 sequence to first visible response. Verify recovery and [display timing](qualification.md#contact-and-display-acceptance). Recorded poses or queue success alone leave this open. |

| Publication boundary | Required atomically visible input | Reject |
| --- | --- | --- |
| Physical commit | Accepted current and previous state, installed layout and backend identity. [Simulation](../../../app/sim/simulation.gd) 718–734 commits and signals. [Flight session](../../../app/sim/flight_session.gd) finishes damage, failure and crash bookkeeping. | Publishing from an intermediate event, rejected contact candidate or incomplete damage transaction |
| Presentation | After all session observers, assemble displayed root, scale, final parent-relative transforms, constrained tailhook, folds, wheel angles, prop and blur state, damage ownership and final view family. See [flight order](../../../app/main.gd) from `_process` through the last camera, magnifier and ambient light updates. Record world time, displayed propeller phase, lighting interpolation and held states separately. Wait for [deformation and ownership](stik.md#publish-final-geometry) on the same presentation sequence. | Sampling before final crash focus or rebuilding a missing phase from RPM and tick |
| Paused restore | [Restore](../../../app/sim/simulation.gd) 1091–1119 can publish without another step. A successful restore publishes a new epoch, even at identical tick. A rejected restore preserves all current keys. | Reusing the old map after rewind, accepting late old callbacks, claiming fleet parity from a player-only checkpoint |
| Aftermath | [Director](../../../app/render/crash/director.gd) 180–202 hides the source, advances the wreck or water aftermath on its own visual timeline and respects user holds. Same physical tick may have distinct render sequences. | Freezing debris on a physics pause, changing the world clock to move wrecks, or advancing while user-held |

Stage one immutable transaction on the presentation owner after its **last** view and pose updates. At the producer boundary carry the final displayed phase, blade visibility and mode. For the optional shutter trial include [the full accepted phase path](lighting.md#rotor-experiment) per rotor. Store absolute time in accepted presentation seconds, unwrapped radians and explicit piecewise interpolation, including holds and reversal boundaries. A single signed sweep requires a certified linear segment. A discontinuity splits or invalidates the exposure. No final-RPM reconstruction. Include authored spin sign, previous and current pose IDs, aftermath age, hold flags, restored phase validity, camera cuts and independent Workshop epoch. New render samples can advance after a crash while the flight tick remains fixed. [Physical checkpoint restrictions](../../../app/main.gd) in `checkpoint` and `restore_checkpoint` explicitly exclude a companion fleet and reset prop phase. Mark unavailable history invalid for one frame and draw the instantaneous geometry. A native presentation tape can preserve phase separately without changing the physical replay format.

### Match the ONE session boundary

Follow [ONE-4d](../one-engine-observations.md#one-4d--publish-once-at-the-session-boundary) and [shared presentation](../one-engine.md#shared-presentation-and-world). The [passive Stik and MT8 fixture](../../../tools/shadows/README.md#passive-session-comparison) compares callback order, acceptance and rollback. It carries no renderable geometry. A kernel result, accepted session operation and displayed frame require separate identities. A redraw consumes no simulation tick. Renderer availability cannot decide damage.

1. Accept only a sealed result after all rejection, rollback, damage and adjudication decisions. Carry installation generation, run, branch revision, tick, operation sequence and operation kind. Identify ordered events with their ordinal. A refused candidate must never become a display pose. Preserve the last committed frame while the session reports a failure. A rejected operation with no successful recovery has no new renderable state.
2. Keep tick-time inputs and endpoint pose separate. Preserve the producer's observation times. Never join loads, lights and geometry by approximate timestamp. A successful same-tick edit advances the operation sequence. Rewind also changes branch and render epoch. Apply the [event protocol](#sealed-events-and-droppable-snapshots) before collapsing render snapshots.
3. On the detached presentation path finish damage transfer, unsunk-to-sunk transform, displayed lamps, crash focus, magnifier and lens first. Publish an immutable frame with final visible surfaces and separate view keys. The [current flight code](../../../app/main.gd) releases RT ownership before wreck duplication. Capture the restored physical cast eligibility before moving the source into fragments. A dropped render snapshot must not replay that transfer.
4. A light or camera edit during Pause can require a new presentation sequence with the same accepted pose. Use the current endpoint in the paused comparison. Keep earlier actor-local ticks for held or stopped peers. No change in history, logging, accepted physics or controller consumption solely because a shadow job completed.

### Sealed events and droppable snapshots

The [C++ publication tests](../../../native/README.md#bounded-publication) cover two leases, overrun, incident replay and paused restoration on synthetic inputs. The live Stik tests cover a narrower path. Keep all three boundaries distinct.

| Boundary | Implemented control | Remaining acceptance |
| --- | --- | --- |
| 1a.1 · Commands | [Ordered history](../../../research/one-engine/stik/README.md#ordered-incident-history) joins commands, held samples, refusals and same-tick interventions to the accepted key, epoch, cursor and mask. [Replay](../../../research/one-engine/stik/README.md#replay-a-clocked-trace) checks the recorded executable and profile against the producer, every committed state and every received pose after a blocked pipe. [Recovery](../../../research/one-engine/stik/README.md#recover-an-interrupted-recording) checks the same identity through the last synchronized batch after termination, pilot expiry or an interrupted Xvfb window. | Retain independent build and runtime library identities. Join these to final incident ownership and physical display evidence in one flight. Exercise each supported installation and host. |
| 1a.1–1a.2 · Incidents and geometry | The [clocked comparison](../../../native/README.md#replay-and-metal-evidence) joins timed commands, strike, terminal withdrawal, restore and reset to seven Vulkan and Metal submissions per run. It omits damaged poses before the terminal notice. The [impact pair](../../../native/README.md#matched-live-incident) checks eight submissions and the same terminal roster through lost poses with shadows Off and hard. Interrupted recordings cover both intact and broken impacts. The [articulated runway session](../../../native/README.md#articulated-runway-recovery) joins a missed impact, motion, reset and paused restore to camera and light changes. Direct and checked views match separately with projection, map-only shadows and Off. [Paused view edits](../../../native/README.md#paused-camera-and-sun) bind a final orthographic camera and sun to the accepted pose or restored wreck. CPU replay injects out-of-order completions at the single-slot viewer boundary. Seven classified contacts match Godot group selections, triangle counts and bounds at the initial release. Three schedules cover centre velocities, collision boxes, scatter shares and cumulative energy over 350 ms without solver steps. With motion enabled, the [three ground contact masks](stik.md#motion-control-for-1a2) match at 350 ms. Poses, contact timing and partners still differ. | Keep the [five root comparisons](stik.md#first-contact-pose). Compare the final camera, light, phase and [independent wreck groups](stik.md#from-impact-to-moving-wreck-groups). Verify the aftermath and late device callbacks with outstanding leases through the same recovery sequence. |
| 1a.3 · Window and display | [Event pumping](../../../native/render/device/flight_pipe.hpp) and the [launcher](../../../native/apps/shadow_lab/pilot.hpp) handle expiry, pause and resume. [Injected commands](../../../native/tests/shadows/pilot.py) cover virtual screens. Metal confirmed [11 articulated draws](../../../native/README.md#articulated-runway-recovery) and [60 station draws](../../../native/README.md#pilot-timeline) in separate sequences. The [physical run](../../../native/README.md#restoring-the-metal-window) ended early. | Repeat the Windows [offscreen control](work-packages.md#regression-coverage-for-03) with API validation. Launch a window on each clean target. Join a real input through [observed presentation](qualification.md#contact-and-display-acceptance). GPU completion or a queued present cannot close 1a.3. |

A bounded render queue cannot guarantee lossless history for an indefinitely stalled consumer. Apply the following rules before adding workers.

1. **Commit once.** The session owner orders accepted events by installation, run, branch, operation and ordinal. Assign a contiguous, epoch-local event cursor. Apply damage, replacements and removals to authoritative ownership exactly once before releasing the new snapshot. Refusal changes neither cursor nor visible ownership. Ignore a verified duplicate with the same payload. Treat an unverifiable repeat outside retention as a gap. Conflicting duplicates or a gap invalidate publication until the owner restores a sealed checkpoint. Neither drawing nor a completion callback may apply incidents.
2. **Publish full current state.** Carry epoch, accepted key, event high-water mark, current live ranges and roster, ownership, aftermath age and render sequence together. Drop superseded snapshots freely. On a sequence gap discard temporal history, rebuild from the current full census and acknowledge only the state actually installed. Compare dirty ranges to the last queued write. If all snapshot slots are leased, count the skipped publication, retain authoritative state and retry the latest snapshot on release, even while held. Never overwrite leased buffers or wait in physics.
3. **Keep ordered consumers separate.** A consumer needing individual events retains its own contiguous acknowledgement and a bounded replay window in the event owner's journal. Reject acknowledgements ahead of the producer or from another epoch. On a gap request the missing interval. If the interval fell out of retention, recover from a validated durable event log if present. Otherwise mark that consumer incomplete, stop its claim and resynchronize state at a checkpoint. A snapshot alone cannot recover the event history. A required recording failure blocks the relevant acceptance gate. Do not silently truncate or claim indefinite delivery.
4. **Reset atomically.** On an accepted reset or restore advance the relevant namespace and install the new checkpoint and cursor together. Reset the authoritative state and journal even when both presentation slots are leased. Preserve their bytes. On release, check the slot's actual outstanding epoch and sequence. Retire that lease once and publish the latest pending state without consuming a solver tick. A late duplicate must not release a new occupant. Reject old events, acknowledgements and callbacks even at the same tick or sequence. Q17/Q29 exercise capacity − 1, capacity and capacity + 1, two breaks, a long suspension, held redraw and reset. Require both broken parts in the resumed pre-reset state, neither in the clean reset and no repeated transfer.

### First Stik session

Review one installed Stik on Ángela under 1a before expanding coverage. This is a demonstration within the three rows above. Keep their full exits, the [5.1 prerequisites](work-packages.md#product-integration-measurement-and-rollout) and the separate product decision.

1. **1a.1 · Establish the start and record the flight.** Select the [calm ground start](../../../research/one-engine/stik/README.md#calm-club-launch) in the [keyboard launcher](../../../native/README.md#club-from-the-ground). Check a throttle press and release against confirmed presentation before committing to a circuit. The automated pilot uses full rates and the keyboard uses sport. Compare recorded commands after conditioning. With one 240 Hz solver and one presenter, record taxi, takeoff, circuit, landing, pause, restore and resume. After reset exercise damage and recovery. Retain build, runtime, installation and input identities. Trace a physical command through sampling, acceptance or refusal, epoch, tick and incident cursor.
2. **1a.2 · Verify what was drawn.** Join the accepted pose, visible parts and ownership, camera, sun and shadow inputs to each submission. Include held redraw, restored motion and a late callback across reset. Fail on stale state, lost incidents or duplicate transfer. Record skipped poses separately from missing history. Compare [trajectory errors](stik.md#motion-control-for-1a2) independently.
3. **1a.3 · Verify what was displayed.** Join the same command to the first confirmed visible response. Keep [display and latency evidence](qualification.md#contact-and-display-acceptance) separate. Replay the journal on the matching build and repeat the recorded inputs with Off selected at launch. Require the same accepted history. Run diagnostic readbacks separately. Interrupt a copy and verify only its synchronized prefix.

Keep the first mismatch and its preceding checkpoint. Report a successful approach separately until the live session covers the entire flight.

## In-memory contract

Apply [per-primitive admission](work-packages.md#geometry-admission) before aggregation. The following view refers to the [publication and revision tables](#how-to-publish-a-consistent-frame). The frame tick belongs to the session. Retain actor-local ticks, including stopped companions, in the roster.

Proposed full-scene interface. The [flat v1 tape](../../../native/README.md#frozen-tape-profile), [handoff](../../../native/presentation/include/handoff.hpp) and [Stik stream](../../../native/presentation/include/stik_stream.hpp) use narrower contracts. Define fixed sizes and value types before adopting this interface. Never serialize C++ spans, padding or pointers.

```cpp
struct Handle { std::uint32_t index, generation; };
struct AcceptedKey {
    std::uint64_t installationGeneration, run, branchRevision, tick, operationSequence;
    OperationKind kind; // initialization, step, intervention, restore or reset
};
struct FrameKey {
    AcceptedKey accepted;
    std::uint64_t world, epoch, renderSequence;
    std::uint64_t sceneRevision, policyRevision, lightRevision;
    std::uint64_t layoutRevision, damageRevision, rosterGeneration;
};
enum class PositionSource : std::uint8_t { Rigid, RelativeMorph, FinalPositions };
struct PositionStream {
    Handle instance, mesh;
    std::uint64_t topologyRevision, basisRevision, positionRevision;
    PositionSource source;
    std::span<const float> weights;      // signed, ordered by the admitted basis
    std::span<const Position3f> local;   // final positions in original vertex order
    Bounds3d currentLocal;
};
struct Caster {
    Handle actorOrPlacement, part, mesh, material;
    std::uint32_t primitiveIndex, positionStreamIndex;
    Affine3d worldFromLocal;
    Bounds3d sweptBounds;
    std::uint64_t poseRevision, coverageRevision;
    std::uint32_t flags, visibilityMask;
};
// For the optional exposure path. The same lease owns every knot.
struct PhaseKnot { double seconds, radians; };
struct RotorInterval {
    Handle rotor;
    std::uint64_t presentationEpoch, profileRevision;
    double shutterOpen, shutterClose;
    std::span<const PhaseKnot> knots; // strictly increasing, covers shutter
    PhaseLaw interpolation;           // affine segments or explicitly unsupported
};
struct FrameView {
    FrameKey key;
    std::uint64_t appliedThroughEvent; // contiguous cursor scoped by key.epoch
    double acceptedSeconds, interpolation;
    PresentationClocks clocks;
    CelestialLight primary;
    SkySample steppedSky, displayedSky;
    std::span<const ActorSample> actors;
    std::span<const PrimitiveRecord> primitives;
    std::span<const PositionStream> positions;
    std::span<const RotorInterval> rotors;
    WeatherView weather;
    std::span<const Camera> views;
    std::span<const Caster> instances;
    std::span<const LocalLight> locals;
    std::span<const JointPose> joints;
};
PlanResult build_plan(const FrameLease&, const Capabilities&,
                      const ResolvedPolicy&, FrameArena&);
RecordResult record(const Plan&, Device&, SubmissionSlot&);
```

- Resolve every caster to its [current position stream](stik.md#publish-final-geometry) by checked index. Validate installation, instance, mesh and topology before recording. Rigid records have neither weights nor final positions. A relative morph has exactly one finite signed weight per basis channel and no final positions. A final stream has exactly the installed vertex count and no weights. Reject unknown modes, partial payloads, invalid bounds and stale bindings. Keep the previous accepted content immutable until retirement. Never use an old pose as current coverage.
- A lease owns the arrays until CPU consumers release them. The GPU uses copied upload ranges retained by completion value. IDs are stable within a world epoch. A reused slot always gets a new generation. Reject zero or duplicate identities, cycles, invalid indices, nonfinite transforms, bad extents, out-of-range flags and count/size overflow. Reparenting or invalidated installation increments revision.
- Authoritative units are metres, seconds, radians, linear RGB and explicitly named angular **diameter**. Light direction is unit toward source. Include accepted clocks, paused/seek epoch, interpolated pose, camera ID, projection type, unjittered matrix, actual view transform, near/far, light identity, intensity, weight, field origin, viewport and output pixels. Include prior transforms for test reprojection. Do not infer an aircraft pose from elapsed wall time.
- The [frozen v1 format](../../../native/README.md#frozen-tape-profile) uses little-endian fixed-width integers, IEEE binary64 geometry, magic, version, coordinate convention, total length and a digest of the chunk descriptors. Require exactly one frame chunk followed by one triangle chunk. Check kind, stride, file-relative offset, length, count, caps, digest and references before allocation. Require disjoint, contiguous spans within the file with no unclaimed bytes. [Malformed records](../../../native/tests/shadows/admission.py) must still fail after recomputing lengths and digests.
- For the proposed scene format, version the header and asset manifest explicitly. Retain the same structural checks for the declared chunk kinds, winding and installation graph. Reference immutable chunks from each frame. Report camera, input and light hashes. Hash the source recipe, cooked stream and material coverage separately.
- Use a bounded queue with owned slots. Consumer takes the newest complete frame at render start. In an interactive backlog drop superseded **render snapshots** only, log age and dropped IDs, never block physics. A stale snapshot invalidates the motion comparison. A deterministic offline test consumes every requested frame. A history reset fences older work. Accept worker results only against the outstanding full frame key, view, source, layer and resource generation. Invalidate from the last enqueued write of each actual image subresource to the newest pose, including removals. Distinguish a dropped input snapshot from submitted work whose presentation failed.

### How to publish a consistent frame

Keep the side tables immutable. Reserve generation zero for invalid handles and advance the owning epoch before a counter can wrap. Preserve logical IDs across representation switches.

| Producer | Minimum identity or changing data | Work this should invalidate |
| --- | --- | --- |
| Asset cook | Source and recipe digest, installation generation, stable part and primitive, ordered geometry digest, effective coverage digest, parent relationship, bounds | Changed draw ranges and affected map layers. Pure RGB edits leave depth reusable only after coverage equivalence. |
| Session | Installation, run, rewind branch, accepted tick, operation sequence and kind. Preserve ordinal for each incident. | A held camera redraw keeps the accepted key. A same-tick intervention gets a new sequence. A new branch rejects old completions. |
| Presentation | Actor handle, actor-local accepted tick, displayed root and part affine, effective visibility and reason, motion interval, mesh and pose revisions | Old and new occupied regions including deformation. A fixed root, extension or tick alone is insufficient. |
| Field | Layout, course and monotonic damage revisions, placement, component, surface and live ranges, receiver classification | Restored, removed and newly exposed pieces. A camera-only change needs refit checks. Keep the installed assets. |
| Fleet | Roster generation, slot, active visual, stopped or held state, current phase and endpoints | Retirement of removed actors even on the same tick. Do not evict a stopped but still displayed aircraft. |
| Light and view | Source basis and identity, view mask, depth range, receiver extent, raster state, split and filter support | Refit on coverage changes. Brightness or exposure alone leaves depth intact when geometry, source projection and bias are unchanged. |

After the [last presentation update](#admission-of-a-live-producer), enumerate eligible surfaces per light and layer. Compare expected, submitted and sampled IDs in debug builds. A surface may span cascades but may appear only once in each layer.

Cache a completed cook by validated digest. Install it only for the matching active revision. On damage or removal use current full ranges immediately. If those cannot provide accurate coverage, choose a qualified simpler route or fail the trial. A stale job can release only its own resources.

## One frame

| Stage | Work and dependencies | Fast path and failure |
| --- | --- | --- |
| Acquire | Collect completed slots, release old resources, latch one snapshot and settings revision. Compute capabilities, primary light, independent cloud and local grants. | Off skips only shadow caster lists, shadow grants, shadow allocations, shadow passes and shadow lookups. Direct light and granted visible lamps remain. Do not create a dummy per-world atlas. Clouds and other consumers have separate ownership. |
| Fit | Build snapped cascades and eligible inset. Classify caster membership once. Accumulate view masks including mirror requirements. | Empty light or no receivers skips that pass. Failed inset fit invokes the [fade-safe fallback](math.md#preserve-the-actor-through-world-fade) before recording. Reject stale standby data. |
| Cull | Apply the [full fetch support](math.md#caster-admission-and-the-aircraft-inset) to static cells then dynamic bounds. Bin by layer, two-sidedness, alpha/deformation class, mesh and LOD. Build stable draw ranges. | Brute submission is the correctness control. Unknown visibility is inclusive. Overflow uses reserved full-list chunks or rejects the candidate, never truncates. |
| Prepare | Upload packed transforms and uniforms via frame ring. Allocate layer views, compare state and sampling descriptors. Prepare cloud density only for live consumers. | Require complete PSO and descriptor generation. No first-use synchronous compilation or allocation after reveal. |
| Depth | Clear and draw each required map. Opaque depth first, then masked or deforming casters. Optional local faces publish atomically. | Reuse only complete matching layers. A skipped dirty pass cannot expose stale texels. |
| Light | Transition for sampling. Evaluate world and actor tests in the same light function for every eligible pixel. Add indirect, emissive, fog and final color in declared order. | Use direct lighting with unit geometric visibility when disabled. Distinguish a valid clear texel from invalid coverage. |
| End | Present once for a successful display frame, zero on suspension or unavailable output. Stamp frame, counters, timings and actual resource generation. Retire after completion. | Delayed readback only. Device loss invalidates all handles and temporal state. |

Start serial on one graphics queue. On CPU keep bounds and flags in contiguous arrays separate from mesh/material data. Use double centers relative to a common origin for fitting, SIMD-friendly conservative floats only after inflating for conversion error. Cache immutable draw templates. Pre-size arenas at installation. Parallelize per-cell work only after profiling. Each job owns a bounded output range, merged in stable order. No borrowed pointers into mutable scene data. Never block the render thread on speculative cook work.

**GPU culling experiment.** First use fixed indirect slots with instance count 0/1. Compare against CPU batches at controlled population sizes and identical shadow maps. Only then consider prefix-sum compaction. Reserve worst-case outputs, check indirect feature bits and draw-count limits, synchronize compute writes to indirect-command reads and visible-index reads in each consuming stage. Keep state bins separate. Log empty commands, execution time and CPU submission. Remove the variant if it shifts cost onto a constrained GPU.

## Resource correctness

**Vulkan.** Probe sampled depth attachment, requested format, comparison filtering and framebuffer limits separately. Start with single-sample array layers and manual compare. Support D16_UNORM and D32_SFLOAT if qualified. Track per-subresource state. With synchronization2 use EARLY and LATE fragment tests / depth-stencil attachment write to FRAGMENT_SHADER / sampled read, plus COMPUTE_SHADER if used. Transition from depth attachment to depth read-only. Before rewriting, order all prior readers against early/late depth reads and writes and restore the attachment layout. Use aspect-correct views and equivalent barriers if the baseline lacks synchronization2. A new fully cleared layer may discard contents after previous users finish. Never discard a reused region. Enable synchronization validation on alternating updates, resize and cancellation. No frame-wide device idle in the hot loop.

**Metal.** Private, shader-readable render targets with a supported depth format. A later encoder needs stored depth. Use clear/store on rebuild, load/store only with valid preserved contents on partial updates. No memoryless shadow depth. Skip a clean encoder. Start with tracked hazards, order encoders and fence explicit untracked or cross-queue dependencies if introduced. Verify unchanged sentinel texels and bandwidth in a capture. Test on physical Apple Silicon and Intel Mac separately.

**Both.** One persistent map set per world on an ordered graphics queue is the starting experiment. Serialize reuse after the last reader or rotate complete sets if measured overlap wins. A per-frame upload ring alone cannot protect shared images. Count retained versions and resize peaks. Use a retire queue keyed by completion value. Reject incompatible image layouts, stale generation, out-of-range layers and sample-before-produce. If a device lacks safe sampled depth, try a separately qualified color-depth plus depth-attachment path with manual comparisons or report Off. Never claim the extra attachment is free.

### Acquisition, submission and presentation are separate

| Boundary | Commit rule | Injected failure |
| --- | --- | --- |
| Prepare | Keep draft resources, planned layouts and prospective keys private. Acquire output only when needed. | Zero extent or no drawable means zero presentations. Preserve the live shadow profile. |
| Acquire | Track slot, output image and output generation independently. Delay fence reset until a real submit is ready. | On an out-of-date acquire, skip recording for that image and recreate. Never wait on an unsignaled fence for work that never entered the queue. |
| Record | On record failure discard speculative state. Settle any successful acquisition by a valid release or a minimal submit and present path that consumes the acquire signal. | Do not abandon a signaled semaphore or assume the acquired image returned to the pool. If recovery fails, quarantine the affected resources and recreate safely. |
| Submit | After successful queue acceptance bind the last enqueued content key, layout, written bounds and dependency token **per physical image, layer, mip and device epoch**. Reuse on an ordered queue still requires a memory dependency. | Submit failure after fence reset removes that slot from the ordinary wait path. Failed or uncertain GPU writes invalidate dependent keys and diagnostics. |
| Present | Track presentation separately. Use a present-wait semaphore per acquired Vulkan image, with the prior acquisition wait ordered before reuse, or a supported present-fence path. | A frame fence may signal before presentation has consumed its semaphore. A failed present does not roll back earlier shadow writes. |
| Retire | Keep independent graphics and presentation proofs for their respective resources. On loss stop submissions, quarantine callbacks, abandon the normal success timeline and destroy remaining device children through the loss path. Increment device epoch before reusing slots. | No indefinite wait for a lost timeline. An old completion can retire its own allocation but cannot set a new image valid. |

**Counterexample.** Frame A displays an aircraft on the left. B writes the same depth layer on the right but is never presented. C requests A's pose. A last-displayed or last-completed key can incorrectly accept B's texels. Redraw the overwritten layer. A separate untouched A layer can be reused if all dependencies match. An unsubmitted B instead leaves A intact. Track both cases in Q18.

On Vulkan, supplying `oldSwapchain` retires it even if creation of the replacement fails. Preserve the quality profile separately, suspend output and rebuild with a valid surface state. Track outstanding present operations on the retired chain until safe destruction. On Metal acquire the drawable late inside an autorelease pool, handle nil without spinning, submit before releasing the client reference and bound outstanding buffers. See [present semaphores](https://docs.vulkan.org/guide/latest/swapchain_semaphore_reuse.html), [recreation and fences](https://docs.vulkan.org/tutorial/latest/03_Drawing_a_triangle/04_Swap_chain_recreation.html), [swapchain retirement](https://docs.vulkan.org/refpages/latest/refpages/source/VkSwapchainCreateInfoKHR.html), [device loss](https://docs.vulkan.org/spec/latest/chapters/devsandqueues.html#devsandqueues-lost-device) and [Metal drawables](https://developer.apple.com/documentation/quartzcore/cametallayer/nextdrawable%28%29).

### Prove diagnostic bytes belong to this frame

- Vulkan diagnostic targets need copy-source support or an explicit conversion pass. Synchronize the producing writes with transfer reads, copy the correct aspect to staging, order transfer writes before HOST_READ, then wait for completion off the render path. [Invalidate noncoherent readback ranges](https://docs.vulkan.org/refpages/latest/refpages/source/vkInvalidateMappedMemoryRanges.html) before reading. Flush noncoherent uploads before device consumption. Align and isolate ring slices to nonCoherentAtomSize. Respect row pitch, offsets, layer and format. Coherence does not replace execution ordering.
- Metal private targets need a blit or conversion to CPU-readable staging and a successful completion. Use shared storage where available. On Intel managed resources, notify modified CPU ranges and synchronize GPU writes back before CPU reads. [Automatic tracking](https://developer.apple.com/documentation/metal/resource-synchronization) is limited to eligible directly bound tracked resources on the classic queue. Specify hazards explicitly for indirect access, untracked heaps or a Metal 4 queue. See [managed resource synchronization](https://developer.apple.com/documentation/metal/synchronizing-a-managed-resource-in-macos).
- Stamp asymmetric canaries with device, epoch, view, layer and sequence in the GPU-produced test output. Poison each reused staging slot. Reject mismatched, repeated, failed, timed-out or incomplete results. Never turn absent evidence into a pass. Compare diagnostics enabled and disabled separately.

## Offline shaders and startup

The [Vulkan build](../../../native/render/device/vk/CMakeLists.txt) compiles GLSL with glslangValidator, validates SPIR-V and embeds it. The [Metal host](../../../native/render/device/metal/lab.mm) compiles embedded Metal source at runtime. The path below is a proposed production comparison.

Evaluate shared HLSL, explicit bindings, 16-byte lanes, integer flags and documented major order. Offline DXC to SPIR-V for the declared minimum Vulkan target, validate with SPIRV-Tools, then generate MSL via SPIRV-Cross and compile the Apple library on macOS. Pin and verify tool and license manifests before adopting them. Ship compiled libraries and a reflection manifest with source hashes, stages, entry points, member offsets, strides, major order, descriptor set and backend IDs. Compare C++ `sizeof` and `offsetof` with actual reflection. Metal resource arrays can occupy multiple IDs. A non-symmetric matrix, unique lane colors, two differently marked slices, a UV arrow, one reversed face and known depth values must agree on both devices.

Enumerate only reachable opaque/masked, deformed/rigid, one/two-sided, hard/manual/hardware, receiver and output format combinations. Prewarm required variants during loading with live target formats and sample count. On cache load verify bounds, digest, shader identity, driver, device, formats and ABI. Include Vulkan vendor, device and pipeline cache UUID. Require a Metal archive miss test in diagnostics. Discard corrupt data, rebuild outside active flight and publish by atomic rename. Keep the old complete profile until the replacement is validated. Defer serialization and writes of the full cache until pause, loading or shutdown. [Existing cache policy](../../../app/render/pipeline_cache_gate.gd) records prior Windows stalls even when compilation itself was not the only cost. Compare warm restart, corrupt cache, upgraded driver and first encounter with a new aircraft, foliage and impact.

## Reuse and invalidation

The [direct viewer](../../../native/README.md#direct-presentation) retains completed depth only on a validated redraw under fixed inputs. Keep full redraw as the control for wider **whole-layer** reuse before tiles. Exact key includes device/world/epoch, light ID and basis, snapped center, depth range, pitch, guard, format, raster bias, cull/LOD and coverage revisions, contributing transform/visibility revisions and deformation phase. Only the affected owners invalidate. Tone mapping alone does not dirty depth.

| Event | Required action |
| --- | --- |
| Actor moves, gear folds, morph weights, position stream, wind, rotor or wreck changes | Current dynamic depth. Invalidate previous **and** new swept footprints. Refresh dependent receiver tests. |
| Light turns, sun/moon changes, split or format changes | Rebuild affected maps. Reevaluate light-dependent allocations, discard incompatible histories. |
| Caster added, removed, hidden, teleported, recooked | Invalidate old and new locations with guard, LOD and deformation. Bump generation before ID reuse. |
| Camera cut, mirror reveal, Workshop return | Refit and prove new receiver coverage. Reset temporal state. Keep preview and live world epochs distinct. |
| Off or field unload | Revoke bindings immediately. Cancel stale jobs and release after completion. Invalidate descriptors. |
| Device loss | Use the independent loss path above. Do not wait for a normal success value. |

A rejected draft releases only its own resources and jobs. The active generation remains bound until a complete replacement succeeds. Test a forced allocation failure during flight and rendered A → unsubmitted B → rendered C with a distinct nonoverlapping footprint and a late A completion. Reject any residual A-only texels. This differs from Q18 where B was submitted and C returns to A.

For mixed slices compare redrawing everything with a persistent static layer copied into a fresh matching working layer before drawing dynamics. Same XY, z and encoding are mandatory. Another option is per-sample nearest-depth composition before filtering. Include copy traffic, barriers and both allocations. A rotating sun can erase the benefit. Dirty tiles require old/new bounds plus filter gutters and explicit cleared redraw of every intersecting caster. Never apply a frame-skipping quota to a dirty landing cue.

## Settings and fallback

The lab selects a fixed mode at launch. The following settings contract belongs to packet 5.2. Resolve the base technique before [optional RT admission](gpu-routing.md#activation-order). RT Off leaves the complete base intact. Keep RT-only descriptor layouts, pipelines, buffers and queries outside the base path.

Read the six [existing choices](../shadows.md) without mutating their legacy file. Version the native profile separately. Store requested, resolved, submitted and executed values plus reason codes. Keep the original preference on capability downgrade. One owner commits a complete revision per frame. Preview, revert, cancel and restore-group operations must not touch unrelated preferences.

| Request | Proposed native behavior |
| --- | --- |
| Auto / Native | Auto selects a qualified tier. Native requests full geometric coverage. Both resolve among native capabilities only. Show actual world, inset, filter and local grants. |
| Projected | Require field coverage plus the eligible aircraft cue. Use a bounded native field map and an independent actor tile with an explicit receiver mask. No aircraft self-shadow claim. Cue-only is a separate diagnostic mode. |
| Off | Disable geometric shadows including spills and cue. Keep independent cloud and indirect-light choices. With every related feature off there must be no shadow-specific CPU traversal, resources or passes after retirement. |
| Aircraft Auto / Sun / Vertical / Off | Control assistance separately from physical casting. Auto uses no duplicate overlay. Sun uses the physical direction for eligible projected coverage. Vertical is an explicit marked aid independent of daylight when admitted. Suppress assistance under global Native/Off. Record any changed semantics. |
| Current / Low / Medium / High / Ultra | Current selects a qualified platform profile. Fixed tiers are caps, subject to device and budget. No automatic promotion from a device label alone. |
| Auto / Near / Field / Far | Resolve a named default, or 100/300/600 m, then cap by activity and lens. Return per-view applied values. |
| Auto / Hard / Soft | Hard skips blocker search and sets filter radius to zero. Soft starts with PCF. Advertise PCSS only if it executed. |
| Clouds | Independent switch for spatial beam modulation. Sky, weather and visual cloud resources can remain active. Attribute shared bytes separately. |

### Effective routing

[Weak-GPU defaults](../../../app/render/auto_graphics_policy.gd) 41–54 select Low, Projected and spatial cloud shade off on the Basic path. In [field assembly](../../../app/render/field.gd) at `FieldProjectedShadows.attach` the projected route also owns **field** coverage. An aircraft-only cost fixture is not equivalent.

The table is for a fixed-wing request with a live primary beam, valid coverage and effective local cue after precedence. G means physical actor plus world, F means bounded field coverage, S is an aircraft-on-receiver sun cue, V is a marked vertical pilot overlay outside the direct-light equation. At zero beam remove G, F and S. V remains only in permitted modes. Independent sky/cloud, AO and visible lamps follow their own controls.

| Technique / cue | Auto | Sun | Vertical | Off |
| --- | --- | --- | --- | --- |
| Auto | G | G | G + V | G |
| Native | G | G | G | G |
| Projected | F + S | F + S | F + V | F |
| Off | none | none | none | none |

Within G, the inset supplies the actor's far coverage. Never draw S on top. If G cannot cover the actor beyond range, Auto may admit S for **uncovered** eligible receivers with effective Sun or Auto only. Native may never silently enable an aid. A local Off suppresses assistance, not actual geometric casting. V must read as a pilot marker and must not modulate direct radiance. Keep the [other vehicle cue](../../../app/render/vehicle_shadow_cue.gd) projected-only for legacy equivalence and qualify each expanded behavior separately.

**Preference precedence.** Preserve both [existing RT keys](gpu-routing.md) separately from the six shadow fields. Import [schema 1](../../../app/app_state/display_preferences.gd) read-only. Parse `[shadows]` quality, technique, aircraft_cue, distance, softness and clouds. Replace malformed values independently with resolver defaults and diagnostics. Missing clouds defaults to on. Do not overwrite corrupt or newer files. Retain `[meta] gpu_defaults` only for matching managed values. Of the shadow keys only quality, technique, distance and clouds are managed. A kept manual edit relinquishes ownership even after later recommendations coincide. Only explicit restore of GPU defaults opts back in. Never infer consent to upgrade from a value match alone.

1. [Fixed-wing launch](../../../app/main.gd) in `_initialize_shadow_mode` uses explicit `--shadow` first. Direct launch otherwise starts at Sun. Interactive launch uses the saved cue, resolving Auto to Sun.
2. V cycles Sun → Vertical → Off → Sun for the flight, including explicit launches. Only a **changed cue** in an interactive flight without a CLI override may resync it. An unrelated quality or cloud revision must preserve the local choice.
3. Apply the table after resolving that choice. Suppress without erasing it. Test Native → Off → Projected and failed Apply/Keep/Revert against the [existing controls](../../../app/tests/test_shadow_cue_controls.gd). Embedded menus, previews and other vehicle families need independent owners.

**Local work.** For each light retain a per-effect mask and `(world, emitter, bindingRevision, sourceGeneration, technique, domain)`. A shared shelter can cast toward a work light while its sun map is being replaced. Release a claim only for its own source. A single global cast bit cannot encode this. Seal the final granted authorities along with [the displayed emitters](lighting.md#local-lights-contact-and-ao), after camera-dependent changes and before preparing any lists.

**Fallback.** Distinguish time pressure from allocation failure. Reduce optional local faces, filter complexity and range for time. To reclaim bytes remove optional images or shrink the affected map set. A change of range alone does not shrink a fixed-size image. Retain only qualified combinations with truthful reasons. For loss of an active route first look for a qualified current replacement under the same stress. If none exists, report unavailability and apply the startup policy at a safe boundary. Mark the interrupted full-profile run failed. Reject an unaffordable draft without unbinding the active generation. At startup Auto may choose qualified Projected with its complete F route. If explicit Native cannot run, report unavailable and choose direct-light-only Off, never a pilot cue. If F cannot run, do not market actor-only mode as Projected or qualify that profile. Report unsupported and use Off. If no presenter is operable, fail startup with a capability report. Never launch an engine fallback.
