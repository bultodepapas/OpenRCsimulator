# Lab implementation: ownership, frames and devices

**VQ-04b-S00/S01/S02/S03/S10.** Contracts for the [standalone C++ lab](README.md). [Math](math.md) · [Lighting](lighting.md) · [Qualification](qualification.md) · [Register](work-packages.md)

**Status.** The lab builds outside the simulator, runs one viewer with one frame in flight and takes poses from a separate producer. The general frame interface, several views, settings import and device recovery are proposals. Each section says which part exists.

**Next.** [Complete the first Stik session](#first-stik-session) under 1a.

## Standalone build and input

| Target and source | In place | Proposed |
| --- | --- | --- |
| [`scene_v1`](../../../native/presentation/) | Flat scene tape, handoff, Stik fixture, asset and flight stream | General immutable frame, full installation, retained leases |
| [`shadow_cook`](../../../native/tools/cook_scene/mesh.cpp) | Bounded rigid primitive and installation checks | Production importer, material and deformation recipes, streamed chunks |
| [`shadow_core`](../../../native/render/shadows/core/) | Cascade fitting and sector selection | Shared source policy, invalidation, draw bins |
| `shadow_lab` on [Vulkan](../../../native/render/device/vk/) or [Metal](../../../native/render/device/metal/) | Device host, passes, embedded shaders, diagnostics, [pilot adapter](../../../native/apps/shadow_lab/pilot.hpp) | Several views, recovery, complete timing |
| Optional [`stik_stream`](../../../research/one-engine/stik/stream.cpp) | Independent flight process with its own session | General live provider and final aftermath |
| [CPU tests](../../../native/tests/shadows/CMakeLists.txt), [device cases](../../../native/render/device/device_tests.cmake) | Oracles, malformed input, injected failures | Platform qualification |

The simulator uses the lab's fitting code only through [`native/apps/shadow_core/`](../../../native/apps/shadow_core/extension.cpp), described under [ShadowCore](../shadows.md#shadowcore-in-club).

**Boundaries.** Keep engine objects, solver internals and device headers out of the frame schema. The cook runs without editor caches. Core code reads no files and calls no render API. UI state, scene queries and physics stay out of pass recording. Keep the physics kernel, 240 Hz clock, floating-point flags and replay identity unchanged. Vulkan and Metal are direct, with a narrow Objective-C++ bridge on Apple. Revisit bgfx only if keeping two backends dominates and it passes the same depth, synchronization and diagnostic tests.

**Input ladder**

1. A procedural fixture and standalone trajectory generator. Serialize the tape first. All variants read the same bytes.
2. A native cook of source geometry or an approved neutral export with installation metadata. List production visuals that exist only as runtime nodes. A dump from the running game can document a mismatch but cannot become a cook step. Reject missing materials, unbound mechanisms and unsupported formats with a reason.
3. A live producer of accepted state, manifests, time of day, weather, camera, lighting, destruction and UI choices, without a scene walk. A separate host owns window, input routing, UI composition and resize. One present per successful frame, zero when output is unavailable, no CPU pixel round trip, no second solver. If the host stays engine-only, stop at the lab gate and name what is missing.

### Admission of a live producer

**1a is partial.** The Stik has a live producer and presenter. A general `NativePresentationProvider` still needs an owner, dependency closure and qualification per host. The game's [extension loader](../../../app/sim/native_stage.gd) and [export](../../../app/export.sh) depend on Godot. Never launch a second solver to drive a running flight.

| Step and owner | In place | Required exit |
| --- | --- | --- |
| 1a.1 · Session, simulation | [stik_stream](../../../research/one-engine/stik/stream.cpp) on the existing kernel headers, with [crosswind finals](../../../research/one-engine/stik/README.md#club-crosswind-finals), [keyboard input](../../../research/one-engine/stik/README.md#keyboard-input), reset, checkpoint and a [bounded journal](#sealed-events-and-droppable-snapshots). | Bind evaluator, backend, inputs, incidents and replay dependencies per installation. Join commits and refusals under load. A rejection publishes no pose. Required history survives interruption. |
| 1a.2 · Presentation, content | [Asset](../../../native/presentation/stik_asset.cpp) and [stream](../../../native/presentation/stik_stream.cpp) readers for flex, wheel travel, blades and withdrawal. [Classified](../../../native/README.md#classified-wreck-transfer) and [articulated](../../../native/README.md#articulated-transfer) wreck transfer, [launch velocities](../../../native/README.md#launch-state), [box-contact motion](../../../native/README.md#motion-after-impact), optional [mesh floor](../../../native/README.md#posed-mesh-floor), [pilot station](../../../native/README.md#club-pilot-station). [Authoring](../../../tools/shadows/README.md#neutral-stik-authoring) uses Godot. | A production cook and manifest without an engine step. Seal final camera, lights, visible surfaces, rotor phases and wreck owners. Compare crash, held redraw, same-tick change, restore, refused restore and stale completion with the passive reference at the four boundaries below. |
| 1a.3 · Platform, QA | [Relocated builds](../../../native/README.md#relocatable-diagnostic), [direct presentation](../../../native/README.md#direct-presentation), [keyboard window](../../../native/README.md#keyboard-flight-window), Metal drawable feedback. | Launch without engine binaries, project or caches on each target. Join a real input ID to the first visible response. Verify recovery and [display timing](qualification.md#contact-and-display-acceptance). Queue success alone leaves this open. |

| Boundary | Must become visible together | Reject |
| --- | --- | --- |
| Physical commit | Accepted current and previous state, layout and backend. In the game [Simulation](../../../app/sim/simulation.gd) commits in `_commit_step`, then the [flight session](../../../app/sim/flight_session.gd) finishes damage and crash bookkeeping. | Publishing from an intermediate event, a refused contact or incomplete damage |
| Presentation | Displayed root, scale, final part transforms, tailhook, folds, wheel angles, prop and blur, damage owners and views, after all observers and the last camera, magnifier and ambient update in [flight](../../../app/main.gd). [Deformation and ownership](stik.md#publish-final-geometry) share the sequence. | Sampling before final crash focus. Rebuilding a phase from RPM and tick |
| Paused restore | A successful [`restore_checkpoint`](../../../app/sim/simulation.gd) publishes a new epoch even at the same tick. A rejected one keeps all keys. | Reusing the old map after rewind. Accepting late callbacks. Claiming fleet parity from a player-only checkpoint |
| Aftermath | The [director's](../../../app/render/crash/director.gd) `update` runs wreck and water on their own timeline and respects user holds. One tick may have several render sequences. | Freezing debris on a physics pause. Moving the world clock for wrecks. Advancing while held |

Stage one immutable transaction after the **last** view and pose updates. Carry the final displayed phase, blade visibility and mode, authored spin sign, pose IDs, aftermath age, hold flags, restored-phase validity, camera cuts and Workshop epoch. For the optional shutter trial include the [full phase path](lighting.md#rotor-experiment) per rotor: absolute time, unwrapped radians and explicit piecewise interpolation. One signed sweep needs a certified linear segment. A discontinuity splits or voids the exposure. Never rebuild phase from the final RPM. The game's [physical checkpoints](../../../app/main.gd) exclude a companion fleet and reset prop phase, so mark missing history invalid for one frame and draw instantaneous geometry.

### Match the ONE session boundary

Follow [ONE-4d](../one-engine-observations.md#one-4d--publish-once-at-the-session-boundary) and [shared presentation](../one-engine.md#shared-presentation-and-world). A kernel result, an accepted operation and a displayed frame have separate identities. A redraw uses no tick. Renderer availability never decides damage. The [passive Stik and MT8 fixture](../../../tools/shadows/README.md#passive-session-comparison) checks order, acceptance and rollback without geometry.

1. Accept only a sealed result, after all rejection, rollback, damage and adjudication. Carry installation generation, run, branch, tick, operation sequence and kind, with an ordinal per event. A refused candidate never becomes a pose.
2. Keep tick-time inputs apart from the endpoint pose. Never join loads, lights and geometry by approximate time. A same-tick edit advances the sequence. A rewind changes branch and render epoch. Apply the [event protocol](#sealed-events-and-droppable-snapshots) before dropping snapshots.
3. Finish damage transfer, water transform, lamps, crash focus, magnifier and lens first, then publish. Capture restored cast eligibility before moving the source into fragments. A dropped snapshot must not replay the transfer.
4. A light or camera edit in Pause may need a new presentation sequence with the same pose. Keep earlier actor-local ticks for held or stopped peers. A finished shadow job changes no history, log or physics.

### Sealed events and droppable snapshots

[C++ publication tests](../../../native/README.md#bounded-publication) cover two leases, overrun, incident replay and paused restore on synthetic input. The live Stik covers less:

| Boundary | In place | Remaining |
| --- | --- | --- |
| 1a.1 · Commands | [Ordered history](../../../research/one-engine/stik/README.md#ordered-incident-history), [replay](../../../research/one-engine/stik/README.md#replay-a-clocked-trace) bound to the recorded executable, and [recovery](../../../research/one-engine/stik/README.md#recover-an-interrupted-recording) through the last synchronized batch. | Independent build and runtime-library identities. One flight that joins them to final wreck ownership and display. Every installation and host. |
| 1a.1–1a.2 · Incidents, geometry | [Clocked](../../../native/README.md#replay-and-metal-evidence) and [impact](../../../native/README.md#matched-live-incident) comparisons on both backends, [articulated runway recovery](../../../native/README.md#articulated-runway-recovery), [paused edits](../../../native/README.md#paused-camera-and-sun). Seven contacts match Godot's group choices, triangle counts and bounds. | Poses, contact timing and partners still [differ](stik.md#motion-control-for-1a2). Keep the [five root comparisons](stik.md#first-contact-pose). Verify [wreck groups](stik.md#from-impact-to-moving-wreck-groups), aftermath and late callbacks with leases outstanding. |
| 1a.3 · Window, display | [Event pumping](../../../native/render/device/flight_pipe.hpp), [injected commands](../../../native/tests/shadows/pilot.py) on virtual screens, Metal confirmation of [11 articulated](../../../native/README.md#articulated-runway-recovery) and [60 station](../../../native/README.md#pilot-timeline) draws. | The [physical run](../../../native/README.md#restoring-the-metal-window) ended early. Repeat Windows [offscreen](work-packages.md#regression-coverage-for-03) with API validation. Open a window on each clean target. Join a real input to [observed presentation](qualification.md#contact-and-display-acceptance). |

A bounded queue cannot keep lossless history for a stalled consumer. Rules before adding workers:

1. **Commit once.** The session owner orders events by installation, run, branch, operation and ordinal, with a contiguous cursor per epoch. Damage and removals apply exactly once before the snapshot. A refusal changes nothing. Ignore a verified duplicate. A conflicting or unverifiable repeat, or a gap, stops publication until a sealed checkpoint. Drawing and callbacks never apply incidents.
2. **Publish full current state.** Epoch, key, event high water, live ranges, roster, ownership, aftermath age and render sequence travel together. Drop superseded snapshots freely. On a gap rebuild from the full census and acknowledge only what was installed. If all slots are leased, count the skip, keep state and retry on release, even while held. Never overwrite a lease or wait in physics.
3. **Keep ordered consumers apart.** A consumer that needs every event keeps its own contiguous acknowledgement and a bounded replay window. On a gap request the interval, then recover from a validated log. Otherwise mark the consumer incomplete. A snapshot cannot recover history. A required recording failure blocks its gate.
4. **Reset atomically.** An accepted reset or restore advances the namespace and installs checkpoint and cursor together, even when both slots are leased. Retire each lease once by its real epoch and sequence, then publish the latest state without a tick. Reject old events, acknowledgements and callbacks at the same tick. Q17/Q29 cover capacity − 1, capacity, capacity + 1, two breaks, a long suspension, held redraw and reset.

### First Stik session

One installed Stik on Ángela, inside the three 1a rows. Their full exits, the [5.1 prerequisites](work-packages.md#product-integration-measurement-and-rollout) and the product decision remain.

1. **1a.1 · Record the flight.** Start from the [calm ground start](../../../research/one-engine/stik/README.md#calm-club-launch) in the [keyboard launcher](../../../native/README.md#club-from-the-ground). Check a throttle press against confirmed presentation first. The automated pilot uses full rates and the keyboard sport, so compare conditioned commands. Record taxi, takeoff, circuit, landing, pause, restore and resume, then damage and recovery after reset. Trace one physical command from sampling to epoch, tick and cursor.
2. **1a.2 · Verify what was drawn.** Join pose, parts, ownership, camera, sun and shadow inputs to each submission, including held redraw, restored motion and a late callback across reset. Fail on stale state, lost incidents or double transfer.
3. **1a.3 · Verify what was displayed.** Join the same command to the first confirmed visible response. Replay on the matching build, then repeat with Off at launch and require the same history. Run readbacks separately. Interrupt a copy and verify only its synchronized prefix.

Keep the first mismatch and the checkpoint before it.

## In-memory contract

**Proposed full-scene interface.** The [v1 tape](../../../native/README.md#frozen-tape-profile), [handoff](../../../native/presentation/include/handoff.hpp) and [Stik stream](../../../native/presentation/include/stik_stream.hpp) use narrower contracts. Apply [per-primitive admission](work-packages.md#geometry-admission) first. Fix sizes and value types before adopting it. Never serialize C++ spans, padding or pointers.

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

- **Positions.** Every caster resolves by checked index to its [current stream](stik.md#publish-final-geometry). Rigid has neither weights nor positions. A relative morph has one finite signed weight per basis channel and no positions. A final stream has exactly the installed vertex count and no weights. Reject unknown modes, partial payloads, bad bounds and stale bindings.
- **Leases and IDs.** A lease owns the arrays until CPU readers release them. The GPU uses copied ranges kept by completion value. IDs are stable within an epoch and a reused slot gets a new generation. Reject zero or duplicate IDs, cycles, bad indices, nonfinite transforms, bad extents and overflow. Reparenting increments a revision.
- **Units.** Metres, seconds, radians, linear RGB and angular **diameter**. Light direction is unit, toward the source. Include clocks, epoch, interpolated pose, camera, projection, unjittered matrix, near/far, light identity, weight, field origin, viewport and output pixels. Never infer a pose from wall time.
- **Frozen v1 tape.** Little-endian fixed-width integers, IEEE binary64 geometry, magic, version, coordinate convention, length and a descriptor digest. Exactly one frame chunk then one triangle chunk. Check kind, stride, offset, length, count, caps, digest and references before allocation. Spans are disjoint and contiguous with no unclaimed bytes. [Malformed records](../../../native/tests/shadows/admission.py) must fail even with recomputed lengths and digests.
- **Next format.** Version header and manifest. Reference immutable chunks per frame. Hash source recipe, cooked stream and material coverage separately.
- **Queue.** Bounded, with owned slots. Take the newest complete frame at render start. Drop only superseded **render snapshots**, log age and IDs, never block physics. An offline test consumes every frame. Accept worker results only against the full outstanding key. Invalidate from the last enqueued write of each image subresource.

### How to publish a consistent frame

Side tables are immutable. Generation zero is invalid, and an epoch advances before a counter can wrap. The frame tick belongs to the session. Keep actor-local ticks, including stopped companions, in the roster.

| Producer | Identity or changing data | What it invalidates |
| --- | --- | --- |
| Asset cook | Source and recipe digest, installation generation, part and primitive, geometry and coverage digest, parent, bounds | Changed ranges and their layers. A pure RGB edit keeps depth only after coverage equivalence. |
| Session | Installation, run, branch, tick, sequence, kind, incident ordinal | A camera redraw keeps the key. A same-tick edit gets a new sequence. A new branch rejects old completions. |
| Presentation | Actor, actor-local tick, displayed affine, visibility and reason, motion interval, mesh and pose revisions | Old and new occupied regions, deformation included. |
| Field | Layout, course and damage revisions, placement, component, live ranges, receiver class | Restored, removed and newly exposed pieces. |
| Fleet | Roster generation, slot, active visual, stopped or held state, phase | Removed actors, even at the same tick. Never evict a stopped but displayed aircraft. |
| Light and view | Source basis, view mask, depth range, receiver extent, raster state, split, filter support | Refit on coverage change. Brightness alone keeps depth. |

After the last presentation update list eligible surfaces per light and layer. In debug builds compare expected, submitted and sampled IDs. A surface may span cascades but appears once per layer. Cache a cook by validated digest and install it only for the matching revision. On damage use current full ranges at once, or a qualified simpler route, or fail the trial. A stale job releases only its own resources.

## One frame

**Proposed production frame.** The lab today uses one slot, one queue and a blocking wait.

| Stage | Work | Fast path and failure |
| --- | --- | --- |
| Acquire | Collect finished slots, latch one snapshot and settings revision, resolve capabilities, primary light, clouds and grants. | Off skips shadow lists, grants, allocations, passes and lookups. Direct light and lamps stay. No dummy atlas. |
| Fit | Snapped cascades and eligible inset. Classify casters once. Collect view masks including mirrors. | No light or receivers skips the pass. A failed inset uses the [fade-safe fallback](math.md#preserve-the-actor-through-world-fade) before recording. |
| Cull | [Full fetch support](math.md#caster-admission-and-the-aircraft-inset) on static cells, then dynamic bounds. Bin by layer, sidedness, alpha or deformation, mesh and LOD. | Brute submission is the control. Unknown visibility is inclusive. Overflow uses reserved full lists or rejects, never truncates. |
| Prepare | Upload transforms through a ring. Prepare cloud density only for live consumers. | Complete pipelines and descriptors. No first-use compile or allocation after reveal. |
| Depth | Clear and draw each map. Opaque, then masked or deforming. Local faces publish atomically. | Reuse only complete matching layers. |
| Light | Transition for sampling. World and actor tests share the light function. Add indirect, emissive and fog in declared order. | Disabled means unit visibility. A clear texel differs from invalid coverage. |
| End | Present once, or zero when output is unavailable. Stamp frame, counters and generations. | Delayed readback only. Device loss voids handles and history. |

Start serial on one queue. Keep bounds and flags in contiguous arrays. Fit with double centers relative to a common origin, and use floats only after inflating for conversion error. Presize arenas. Parallelize cells only after profiling, with bounded outputs merged in stable order.

**GPU culling trial.** Fixed indirect slots with instance count 0/1 first, against CPU batches and identical maps. Then consider compaction. Reserve worst-case output, check feature bits and limits, and synchronize compute writes to indirect and index reads. Drop it if it moves cost onto a weak GPU.

## Resource correctness

**Vulkan.** Probe sampled depth, format, comparison filtering and limits separately. Start with single-sample array layers and manual compare. Support D16_UNORM and D32_SFLOAT when qualified. With synchronization2 use EARLY and LATE fragment tests / depth-stencil write → FRAGMENT_SHADER (and COMPUTE_SHADER if used) / sampled read, and the reverse before rewriting. Track state per subresource and use aspect-correct views. A fully cleared layer may discard old contents after its readers finish. Never discard a reused region. Run synchronization validation on alternating updates, resize and cancellation. No device idle in the hot loop.

**Metal.** Private, shader-readable targets in a supported depth format. Store depth for a later encoder. Clear/store on rebuild, load/store only with valid contents. No memoryless shadow depth. Start with tracked hazards. Fence untracked or cross-queue dependencies. The lab's Metal path uses Depth32Float. Test Apple Silicon and Intel Macs separately.

**Both.** One persistent map set per world on an ordered queue is the starting point. Serialize reuse after the last reader, or rotate full sets if measured overlap wins. A per-frame upload ring does not protect shared images. Reject wrong layouts, stale generations, out-of-range layers and sample-before-produce. Without safe sampled depth, qualify a color-depth path with manual comparison or report Off.

### Acquisition, submission and presentation are separate

| Boundary | Commit rule | Injected failure |
| --- | --- | --- |
| Prepare | Keep drafts, layouts and keys private. Acquire output only when needed. | Zero extent or no drawable means zero presents. Keep the live profile. |
| Acquire | Track slot, image and output generation independently. Reset the fence only when a real submit is ready. | Out-of-date acquire: skip and recreate. Never wait on a fence for work that never entered the queue. |
| Record | On failure discard speculative state. Settle the acquisition by a valid release or a minimal submit and present. | Do not abandon a signaled semaphore. If recovery fails, quarantine and recreate. |
| Submit | After acceptance bind the last enqueued key, layout, bounds and token **per physical image, layer, mip and device epoch**. | A failed submit after a fence reset leaves the ordinary wait path. Uncertain writes invalidate dependent keys. |
| Present | Track separately, with a present semaphore per acquired image or a supported present fence. | A frame fence can signal before presentation consumes its semaphore. A failed present does not undo shadow writes. |
| Retire | Separate graphics and presentation proofs. On loss stop, quarantine callbacks, destroy through the loss path and advance the device epoch. | No endless wait on a lost timeline. An old completion cannot validate a new image. |

**Counterexample.** Frame A shows an aircraft on the left. B writes the same layer on the right but is never presented. C asks for A's pose. A last-displayed or last-completed key wrongly accepts B's texels, so redraw the layer. An unsubmitted B leaves A intact. Q18 tests both.

On Vulkan, passing `oldSwapchain` retires it even when creating the replacement fails. Suspend output, rebuild, and track outstanding presents on the old chain. On Metal acquire the drawable late in an autorelease pool, handle nil without spinning and bound outstanding buffers. Sources: [present semaphores](https://docs.vulkan.org/guide/latest/swapchain_semaphore_reuse.html), [recreation](https://docs.vulkan.org/tutorial/latest/03_Drawing_a_triangle/04_Swap_chain_recreation.html), [retirement](https://docs.vulkan.org/refpages/latest/refpages/source/VkSwapchainCreateInfoKHR.html), [device loss](https://docs.vulkan.org/spec/latest/chapters/devsandqueues.html#devsandqueues-lost-device), [Metal drawables](https://developer.apple.com/documentation/quartzcore/cametallayer/nextdrawable%28%29).

### Prove diagnostic bytes belong to this frame

- **Vulkan.** Copy-source support or a conversion pass. Order producing writes → transfer reads, transfer writes → HOST_READ, and wait off the render path. [Invalidate noncoherent ranges](https://docs.vulkan.org/refpages/latest/refpages/source/vkInvalidateMappedMemoryRanges.html) before reading and flush uploads. Align slices to nonCoherentAtomSize. Coherence does not replace ordering.
- **Metal.** Blit private targets to readable staging and wait for completion. On Intel managed resources notify CPU ranges and [synchronize GPU writes](https://developer.apple.com/documentation/metal/synchronizing-a-managed-resource-in-macos). [Automatic tracking](https://developer.apple.com/documentation/metal/resource-synchronization) covers only directly bound tracked resources on the classic queue.
- **Stamps.** Write asymmetric canaries with device, epoch, view, layer and sequence. Poison each reused slot. Missing evidence is never a pass. Compare diagnostics on and off.

## Offline shaders and startup

**Today** the [Vulkan build](../../../native/render/device/vk/CMakeLists.txt) compiles GLSL with glslangValidator, validates SPIR-V and embeds it. The [Metal host](../../../native/render/device/metal/lab.mm) compiles embedded source at run time.

**Proposed.** Evaluate shared HLSL with explicit bindings: DXC → SPIR-V → SPIRV-Tools, SPIRV-Cross → MSL → Apple library. Pin tools and licenses. Ship a reflection manifest and compare C++ `sizeof` and `offsetof` with it. A non-symmetric matrix, lane colors, two marked slices, a UV arrow, a reversed face and known depths must agree on both devices.

List only reachable variants and prewarm them during loading with live formats and sample count. On cache load check bounds, digest, shader, driver, device, formats and ABI, with the Vulkan vendor, device and cache UUID. Discard corrupt data and publish by atomic rename. Write the full cache only in pause, loading or shutdown: the game's [cache policy](../../../app/render/pipeline_cache_gate.gd) records Windows stalls from that. Compare warm restart, corrupt cache, upgraded driver, and the first new aircraft, foliage and impact.

## Reuse and invalidation

The [direct viewer](../../../native/README.md#direct-presentation) keeps completed depth only for a validated redraw with fixed inputs. For wider reuse start with **whole layers** against a full redraw. The exact key has device, world, epoch, light and basis, snapped center, depth range, pitch, guard, format, bias, cull, LOD and coverage revisions, contributing transforms and deformation. Tone mapping does not dirty depth.

| Event | Action |
| --- | --- |
| Actor, fold, morph, positions, wind, rotor or wreck changes | Current dynamic depth. Invalidate the previous **and** new swept footprints. |
| Light turns, sun/moon, split or format changes | Rebuild affected maps. Drop incompatible history. |
| Caster added, removed, hidden, moved, recooked | Invalidate old and new places with guard, LOD and deformation. New generation before ID reuse. |
| Camera cut, mirror reveal, Workshop return | Refit and prove coverage. Reset temporal state. Keep preview and live epochs apart. |
| Off or field unload | Revoke bindings at once. Release after completion. |
| Device loss | The loss path above. |

A rejected draft releases only its own work. Test a forced allocation failure in flight, and rendered A → unsubmitted B → rendered C with a separate footprint and a late A completion: no A-only texel may remain.

For mixed slices compare a full redraw with a persistent static layer copied into a fresh working layer, at identical XY, z and encoding, or with nearest-depth composition before filtering. Count copies and both allocations. A turning sun can erase the gain. Dirty tiles need old and new bounds plus filter gutters. Never skip frames on a dirty landing cue.

## Settings and fallback

**Packet 5.2, open.** The lab fixes its mode at launch and reads no preferences. Resolve the base first, then [optional RT](gpu-routing.md#activation-order). Read the six [game choices](../shadows.md#current-player-controls) without changing their file. Version the lab profile separately. Store requested, resolved, submitted and executed values with reasons. One owner commits a whole revision per frame.

| Request | Proposed behavior |
| --- | --- |
| Auto / Native | Auto picks a qualified tier. Native asks for full geometric coverage. Show actual world, inset, filter and grants. |
| Projected | Field coverage plus the eligible aircraft cue, with an explicit receiver mask. No self-shadow claim. Cue-only is a diagnostic. |
| ShadowCore | The game can save this value. Its meaning in the lab is **undecided**. |
| Off | No geometric shadows, spills or cue. Clouds and indirect light stay. No shadow traversal, resource or pass after retirement. |
| Aircraft Auto / Sun / Vertical / Off | Assistance, separate from casting. Auto adds no duplicate. Vertical is a marked aid independent of daylight. Suppress under global Native or Off. |
| Current / Low / Medium / High / Ultra | Current picks a qualified platform profile. Fixed tiers are caps. No promotion from a device label. |
| Auto / Near / Field / Far | A named default or 100/300/600 m, capped by activity and lens. |
| Auto / Hard / Soft | Hard uses zero radius and no blocker search. Soft starts with PCF. Name PCSS only if it ran. |
| Clouds | Independent switch for beam modulation. |

### Effective routing

The game's Basic path ([`BASIC_SETTINGS`](../../../app/render/auto_graphics_policy.gd)) selects Low, Projected and cloud shade off, and Projected also owns **field** coverage through [`FieldProjectedShadows`](../../../app/render/field.gd). An aircraft-only cost test is not equivalent.

Fixed-wing with a live beam, valid coverage and an effective cue. G is physical actor plus world, F bounded field coverage, S an aircraft sun cue, V a marked vertical overlay outside the light equation. With zero beam remove G, F and S.

| Technique / cue | Auto | Sun | Vertical | Off |
| --- | --- | --- | --- | --- |
| Auto | G | G | G + V | G |
| Native | G | G | G | G |
| Projected | F + S | F + S | F + V | F |
| Off | none | none | none | none |

Inside G the inset supplies the far aircraft shadow, so never draw S on top. If G cannot cover the actor beyond range, Auto may use S for **uncovered** receivers with cue Sun or Auto only. Native never enables an aid silently. A local Off stops assistance, not casting. The game's [other-vehicle cue](../../../app/render/vehicle_shadow_cue.gd) works only without native maps, so qualify wider behavior separately.

**Precedence.** Keep the [RT keys](gpu-routing.md#persistence-and-evidence) apart from the shadow fields. Import [schema 1](../../../app/app_state/display_preferences.gd) read-only: `[shadows]` quality, technique, aircraft_cue, distance, softness and clouds. Replace bad values one by one. Missing clouds means on. Never overwrite a corrupt or newer file. Keep `[meta] gpu_defaults` only for matching managed values (quality, technique, distance, clouds). A manual edit gives up GPU ownership for good until an explicit restore.

1. [Fixed-wing launch](../../../app/main.gd) uses `--shadow` first. A direct launch otherwise starts at Sun. An interactive launch uses the saved cue, with Auto as Sun.
2. V cycles Sun → Vertical → Off for the flight. Only a **changed cue** in an interactive flight without `--shadow` resyncs it. A quality or cloud change keeps the local choice.
3. Then apply the table. Suppress without erasing. Test Native → Off → Projected and failed Apply/Keep/Revert against the [existing controls](../../../app/tests/test_shadow_cue_controls.gd).

**Local work.** Per light keep a mask and `(world, emitter, bindingRevision, sourceGeneration, technique, domain)`. A shelter can cast toward a work light while its sun map is replaced, which one global cast bit cannot express. Seal grants with the [displayed emitters](lighting.md#local-lights-contact-and-ao) after camera changes.

**Fallback.** For time, reduce local faces, filter cost and range. For memory, remove images or shrink maps: a shorter range alone frees nothing. Prefer a qualified replacement under the same stress. Otherwise report unavailable, apply the startup policy at a safe boundary and mark the full-profile run failed. At startup Auto may choose qualified Projected with its full F route. If explicit Native cannot run, choose direct-light-only Off, never a pilot cue. If F cannot run, use Off instead of calling actor-only Projected. Without a presenter, fail startup with a capability report. Never launch an engine fallback.
