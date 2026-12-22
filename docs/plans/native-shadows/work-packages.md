# Work packages for the shadow lab

**VQ-04b-S00–S12.** This register owns the status of the [standalone C++ lab](README.md). It does not describe the [game's shadows](../shadows.md).

**Lab**: a control works within its stated limits. **Partial**: code covers part of the deliverable. **Open**: the integration or check is missing. **Conditional**: needs evidence of a problem first. Status covers 31 packages: 6 lab, 10 partial, 13 open, 2 conditional. Sub-checks such as 1a.1–1a.3, 3.3a, 5.1a and 6.2a–d belong to their parent row and are not counted.

[0–1a](#reference-and-device-controls) · [2–3](#world-and-actor-depth) · [4](#field-lighting-and-activity-extensions) · [5–7](#product-integration-measurement-and-rollout) · [Evidence](#timing-and-regression-evidence) · [Mesh admission](#geometry-admission)

Apply the [numerical gates A–F](math.md#numerical-gates-af) inside these rows. A1–A3 and B1–B4 test correctness. C1–C4 compare allocation and filter cost. D and E are optional. F1–F3 govern promotion. [Q41–Q45](qualification.md#optional-quality-experiments-q41q45) stay conditional: Q41 with 2.2, Q42 in B3 then C1, Q43 for receiver cost, Q44 for field or lamp cost, Q45 in 6.3.

## Reference and device controls

| Step · owner | In place | Remaining acceptance and stop rule |
| --- | --- | --- |
| 0.1 · QA | **Lab.** [Frozen tape](../../../native/README.md#frozen-tape-profile), two views, [independent rays](../../../native/tests/shadows/oracle.hpp), [M01–M17](math.md#a--build-the-independent-references), [reference programs](../../../research/native-shadows/README.md). | Keep the [analytic answers](#analytic-scene-for-01), asymmetric corners, winding, beam, no beam and Off. Run Q01–Q04 on each changed domain. A changed reference invalidates both arms. |
| 0.2 · Performance | **Partial.** [Shelter pairs](../../../tools/shadows/README.md#capture-a-shelter-pair) for Off, Hard and PCF with [pair statistics](../../../tools/shadows/README.md#native-pair-admission) and I11. [Short flight response](#short-flight-response-for-02). [Circuit study](../../research/native-shadows-2026-12-16/README.md) on four hosts. | Extend the [matched incident](../../../native/README.md#matched-live-incident) to timed flights. Verify power and display state. No timing claim for an unavailable channel. |
| 0.3 · QA, platform | **Lab.** [Linux and Windows CPU workflow](../../../.github/workflows/native-shadows.yml), strict arithmetic, required cases, Vulkan validation. | Require the [hosted checks](#regression-coverage-for-03) on relevant changes. Run device and display trials separately. |
| 1.1 · Core, cook | **Lab.** [Scene reader](../../../native/presentation/scene_v1.cpp), [writer](../../../native/tests/shadows/fixture.hpp), canonical round trip, [malformed tapes](../../../native/tests/shadows/admission.py), [rigid intake](#geometry-admission). | Keep the [tape checks](implementation.md#in-memory-contract). Extend I12 to the full installation and material recipes. Test truncation, bad digest, duplicate ID, cycle, stale handle and bad index. Rejection keeps the last scene and does no GPU work. |
| 1.2 · Platform | **Lab.** [Vulkan and Metal](../../../native/README.md#build-and-run), one slot, Off and hard depth, missing-pipeline and allocation faults. | Q01, orientation in Q02, startup in Q18. Check asymmetric IDs, opposite winding, loaded modules and display paths per target. Require clean dependencies before claiming support. |
| 1.3 · Rendering, lighting | **Partial.** [Shelter probes and 2×2 PCF](../../../native/README.md#what-to-inspect), stale-stamp and inversion faults, [geometric horizon](../../../native/README.md#geometric-horizon). | Extend Q02/Q23/Q38 beyond blocking readback. Hold the root and move one hinge or wheel, change a fence mask, and cut the camera, in separate trials. Compare part ID, depth and linear direct light at the same samples. Emission stays unchanged and Off submits no shadow work. Isolate orientation, depth, coverage, then bias, before filtering. |
| 1a · Session, platform | **Partial.** [Ground launch, circuit and recorded recovery](../../../native/README.md#club-from-the-ground). [Scripted Metal display](../../../native/README.md#pilot-timeline). | Complete [1a.1–1a.3](implementation.md#admission-of-a-live-producer) in one live Q17/Q29 trace, starting with the [first Stik session](implementation.md#first-stik-session). [Wreck paths](stik.md#motion-control-for-1a2) still differ. Missing command history, final ownership or display evidence blocks 5.1 and the fleet. |

Freeze checkout, host, driver, build and shader hashes, display chain, sampling, exposure, clock and view per run. Compile the CPU oracle without fast math or contraction, and keep its expected hits independent of the writer, reader, fit and shaders.

Use the [device test list](../../../native/render/device/device_tests.cmake) and [result checker](../../../native/render/device/check_run.cmake) to tell a detected fault from a failed start. The [trace contract](qualification.md#trace-and-release-contract) needs a row for each missing, skipped or failed view. Reject duplicate, stale and nonfinite samples. Keep acquisition, queueing, completion and observed display separate.

<a id="pair-admission"></a>

For 0.2 and 6, apply the [pair admission rules](qualification.md#pair-admission) before comparing timings.

## World and actor depth

World owns 2.1–2.3. Aircraft and rendering own 3.1–3.4. Both follow the [frame publication rules](implementation.md#how-to-publish-a-consistent-frame). Keep the full-detail 2.2 control for 3 and 4. Until 1a closes, use synthetic or independently useful Stik comparisons only.

| Step | State | Acceptance test and action on failure |
| --- | --- | --- |
| 2.1 | **Lab.** [Procedural cuts](../../../native/README.md#receiver-cuts) compare wing, roof and runway against one hard map. After 1a, verify Club (4.1) and Green (4.3). | I05/I06, Q04 cut. Compare nearest rendered surfaces and heights. Forcing all receivers to y=0 must fail. |
| 2.2 | **Partial.** [CPU fitting](../../../native/README.md#cascade-fitting) for up to four layers with delayed shrink. Two hard layers in orthographic and [perspective](../../../native/README.md#perspective-zoom) shelter views, a [moving Stik](../../../native/README.md#moving-stik-perspective), [lens cuts](../../../native/README.md#pilot-lens-cuts) and the [Club station](../../../native/README.md#club-pilot-station) over a plane. | Q02/Q05/Q15. Test arbitrary receivers, camera offsets and cuts before PCF. Compare with [math controls](math.md) through pan, roll, zoom, mirror entry and azimuth change. Disable filtering on invalid support. Refit or reject poor coverage. |
| 2.3 | **Lab.** [CPU culler and paired draws](../../../native/README.md#sector-culling) with hard fetches, a behind-camera blocker and empty sectors. | I04/I05. Extend to changing field geometry and filter reach. Keep the [counterexample](math.md#caster-admission-and-the-aircraft-inset). Dropping a candidate cell or a rear sector must expose a missed blocker. Use inclusive lists when bounds are uncertain. |
| 3.1 | **Partial.** [Neutral Stik and flex](stik.md#publish-final-geometry), [bounds](../../../native/README.md#per-surface-bounds) and [self-shadow](../../../native/README.md#stik-self-shadow) work alone. [Partial reversal](stik.md#tail-and-strut-checks) misses strict witnesses. | Q03 and Q06 on the Stik. Bind the final roster and materials to the full 2.2 draw. Compare parked and turning blades, steering and stance. Reject missing or duplicate parts before any reduction. |
| 3.2 | **Partial.** [Independent grids](../../../native/README.md#independent-apron-grids), [approaches through the fade](../../../native/README.md#reciprocal-approaches-through-the-fade), [field edge](../../../native/README.md#crossing-the-field-map-edge), [100 m resolve](../../../native/README.md#distant-runway-coverage). | Q04/Q05 and a two-view Stik. Check [silhouettes](../../../native/README.md#club-pilot-station) as lights and receivers change. Force fit failure through the [fade band](math.md#preserve-the-actor-through-world-fade). Verify player → field, field → player and player → player separately. |
| 3.2a | **Partial.** [Moving gear checks](stik.md#tail-and-strut-checks) and [matched rays](../../../native/README.md#matching-ground-rays-before-resolve) show lost and extra nose shadow. The [D16 cue](../../../native/README.md#projected-approach) covers a short approach each way. | Q03 and early Q19 with [joint phases](math.md#joint-phase-and-local-refinement). Extend to both touchdowns. Take [weak devices](gpu-routing.md#raster-first-on-weak-devices) through taxi, lift and denied resources. Freeze visibility, gap and streak limits first. A missed critical feature, unbudgeted backup or unqualified transition fails the tier. Repeat after 4.1 and 5.1. |
| 3.3 | **Open.** P-51, sampled gear, Extra shell, Porter paint, catalog imports and Creator instances, one family per review. | I01–I03. Test real material changes and no-op changes. Compare full geometry after each replacement. Unsupported classes stay unqualified. |
| 3.4 | **Conditional.** Cooked opaque carriers, only after 3.3 has a baseline per carrier. | Reorder two triangles, alter a cutoff with the same XYZ, delay an old cook. Only a matching carrier may reuse a cook. A miss uses current full geometry. Report hits, misses, triangle counts and fallback bytes. |

## Field, lighting and activity extensions

All of these are **Open**. The lab's [Club ground](../../../native/README.md#club-ground-registration) is a flat diagnostic surface and its [weather receipts](../../../native/README.md#club-weather-receipts) sample only the aircraft and mast. Start rows after 1a and their world and actor controls. The [lighting contract](lighting.md) owns the radiance equation. Establish instantaneous geometry before exposure integration.

| Step and owner | Implement | Acceptance test and failure to inject |
| --- | --- | --- |
| 4.1 · Field | Split fixed cell indices from placement ownership. Publish surviving spans, exposed ends and new bounds together. One draw range per logical surface before batching. | I04, Q09/Q17/Q19. Deliver intact data while broken, and broken data after reset. Remove the damage guard. Reject stale draws and duplicate people. |
| 4.2 · Environment | Club water and basin as receivers. Keep post-cut triangles, bank discard, shore fade and displaced position. Share the vertex function with the main pass. | I05, Q04/Q11. Freeze the wave clock. Compare vertex, edge midpoint and shoreline. Force an analytic crest, mean plane, doubled displacement and pre-cut LOD. Check mirror and main views. |
| 4.3 · Landscapes | Import Green, Phoenix and Kyoto as separate manifests, one at a time. Tag background, physical, receiver-only and diagnostic geometry. | I06. Rotate the panorama, corrupt a panel, cancel a switch, move the eye under a Kyoto bridge. A failed edit keeps the prior world. |
| 4.4 · Lighting | Foliage masks and wind, then sun/moon, clouds and local grants, in separate changes. A lit control patch for each source. | Q09–Q12/Q21/Q22. Force a solid fence, stale cloud time and a skipped cube face. Verify direct energy, emission and clouds separately. A partial cube grants no shadow. |
| 4.5 · Rotorcraft | Two helicopter axes and final orientations. On impact transfer blades, hub and delayed fragments by active owner. | I07, Q07/Q17. Run a delayed activation across a hitch and a paused reset. Using effects age instead of activation must fail. |
| 4.6 · Race and airship | Final per-motor samples and blade survival. Course swaps replace panel meshes. Separate airship axis signs and motor units. | I08. Reuse a gate ordinal across a swap, cast the glow, freeze phases on body hold, apply inspection scale twice. Verify aperture, surviving bell and reversed motor. |
| 4.7 · Ground | Corrected CG root, articulated parts, deformed body and visibility after damage. Receive on the rendered track mesh. | I09, Q08/Q17. Restore the mesh without a revision, freeze a spring, sample before root correction. Compare wheel gap parked and over a jump. |
| 4.8 · Fleet | Off and 1–3 eligible companions in admitted Club flights, with full world coverage and the player inset. Keep labels and observers separate from casters. | I10. Reuse a slot at tick zero, reject a replacement at both lifecycle boundaries, stop one actor while others move, remove one at once. No companion cue in Projected. |

### New presentation and scenery dependencies

These sub-checks inherit their parent's prerequisites. [Engine evidence](../../research/native-shadows-2026-12-11/upstream.md) is separate from proposed native work.

- **3.3a / 4.6a · Paint and identity.** Test P-51 and Twin Porter [paint bindings](../../../app/render/vehicle_paint.gd) and the [airship skin](../../../app/vehicles/airship/airship_visual.gd), including `open_horizon`, a Workshop override, a failed replacement and two instances. Keep the last valid installation on failure. Resolve material, rest transform, hinge parent and replaced mesh after preparation. Reuse depth for a pure RGB edit only when geometry and alpha are equal. A shared GLB or triangle count is not a key.
- **4.1a · Field policy.** Projected groups keep all members, people and receiver-layer policy. Switch a whole group or keep its last qualified form. Use [H08a](gpu-routing.md#prove-coverage-before-transferring-ownership) for a later RT handoff. Test geometry behind a hidden member, a removed owner, damage and same-tick reset. Update at once, even inside the game's periodic transform check.
- **4.1b · Club shelters and people.** Pin the [pit layout and tier](../../../app/tests/test_club_pits.gd), visit seed, parked model and paint. Capture lightweight, standard and detailed inventories separately. Verify batch keys and placement IDs before and after compaction. Change one parked carrier, hide a worker, change tier, restore the visit, and compare full and incremental results on the first frame, including the magnifier. Reject a caster duplicated between people and field, a parked Stik in the player inset, or old-tier tail geometry. Count active placements, not capacity.
- **4.2a / 4.7a · Water and ground.** After a water impact use the final visible transform. The game's [water effects](../../../app/render/lake/water_effects.gd) lower and tilt the wreck over time. An expired splash cannot restore a dry cast. The truck's [road sampler](../../../app/physics/ground_vehicle/airfield_course.gd) is for contact. Project onto the rendered triangles, even where the two disagree.
- **4.4a · Vegetation and sky.** Keep [FPV trees](../../../app/render/fpv_field_trees.gd), [meadow](../../../app/scenery/runway_meadow.gd), [ground sampling](../../../app/render/grass_sampling_tables.gdshaderinc) and [birds](../../../app/scenery/birds.gd) separate. Treat zero-scale cards as disabled before inverse transforms. Keep noncasting visuals out of collection. Freeze wind, subsets and both grass offset tables before comparing filters, and do not mix in the [rejected normal change](../../research/god-test/2026-12-11-grass-sampling.md).
- **4.4b · Emission, grants and optional RT.** Run Q21 on one spill light, Q33 on competing tips, wash and field lamps, then Q40 on fixture replacement, [runway lamps](lighting.md#club-runway-lights) and several views. Keep the visible light when the shadow budget runs out. [Local light rules](lighting.md#local-lights-contact-and-ao)

## Product integration, measurement and rollout

| Step and owner | State and change | Gate |
| --- | --- | --- |
| 5.1 · Session | **Open.** The [relocated lab](../../../native/README.md#relocatable-diagnostic) has one diagnostic view. Connect one complete Stik flight after 1a. Partition live and preview worlds. The magnifier shares the flight world with its own view, mask and receivers. One owner submits frames. | Q01, Stik parts of Q13/Q16 and the magnifier control. No engine assets or launch dependency. Matching flight states on a tape plus input-to-present evidence on the live host. |
| 5.2 · Settings | **Open.** The viewer fixes Off or Hard [at launch](../../../native/README.md#flight-with-shadows-off) and imports no preferences. (The game's own [ShadowCore setting](../shadows.md#current-player-controls) is separate.) Import once into a staged profile, keep the source and overrides, and distinguish requested, resolved and executed modes. | The [routing and failure table](implementation.md#effective-routing), malformed save, repeated apply, rollback, cloud Off and a denied allocation. Global Off gives zero direct-shadow work while lamps stay lit. Keep the [separate RT preference](gpu-routing.md#persistence-and-evidence). |
| 5.3 · Device | **Partial.** [Metal overlap](../../../native/README.md#overlapping-metal-feedback) and [discard recovery](../../../native/README.md#restoring-the-metal-window) for specific windows. Exercise two frame slots against three images. Separate presentation retirement, device epoch, timestamps and upload ranges. | Q14/Q18/Q23. Ten readback ring wraps with layer IDs and memory checks. Suspend, resize, lose the device, recover, seek. Reject a stale stamp and early reuse. |
| 6.1 · CPU | **Partial.** [Buffered steps](../../../native/README.md#held-command-backlog) coalesce on POSIX and Windows pipes. Profile publication, bounds, culling, binning, submission and retirement separately. Compare serial bins with job partitions only if CPU cost warrants it. | Report counts, p95, allocations and dropped snapshots. Reject frame-dependent order or any physics change. One change per pair. |
| 6.2 · GPU | **Partial.** [Direct redraw](../../../native/README.md#direct-presentation) reuses completed depth under fixed inputs. [Whole-view timings](../../research/native-shadows-2026-12-16/README.md#gpu-time-on-uranio) exist. Establish pass costs on the verified flight: depth, overdraw, [taps per owner](gpu-routing.md#count-work-before-tuning), copies, synchronization and memory peak. Use [6.2a–d](gpu-routing.md#skip-only-proven-constant-comparisons) only for a measured filter bottleneck. | Compare full geometry, then simplification, layer reuse, depth format and paired PCF, one at a time. Keep the simpler correct variant when savings are inside noise or a critical part disappears. |
| 6.3 · Quality | **Conditional.** Soft-shadow search, rotor integration, transmission or hybrid RT only for a recorded defect after the baseline qualifies. | Q07/Q15/Q24, the applicable Q25–Q40, convergence and joint visibility per ray. RT follows [H01–H10](gpu-routing.md#implementation-subphases) with a complete raster fallback and measured benefit. No default RT, virtual pages or history. |
| 7.1 · QA | **Open.** A platform × device × activity × landscape × mode report with package hash, capability, evidence, failure reason and last good profile. | Unknown and unavailable stay distinct. [Hardware schedules](qualification.md#comparison-design), worst-case visuals, pilot evaluation, full-frame and thermal evidence. |
| 7.2 · Release | **Open.** Clean installation, upgrade, rollback, removal inventory, cold cache and interrupted settings migration. | Switch only verified combinations. A missing required consumer blocks cutover. Keep the prior build. Remove old producers in a separate review after the last consumer migrates. |

### Loading and preview ownership

- **5.1a · Home to Fly.** Mirror the [current loading journey](../home-to-flight-loading.md) with one bounded preparation owner, including an acknowledged draw, a settled preview and 350 ms of stable selection. Key neutral assets by installation, content and cook revision. Do not transfer Home shadow maps, view validity or Workshop clocks. A stale callback may free its resources but never install them. Count abandoned and overlapping allocations in the peak. Extend Q34 with [Home browsing](../instant-home-vehicle-switching.md) and [preview streams](../../../app/tests/test_home_preview_stream.gd): browse A→B→A during a paint miss, then Fly on the last selection. Compare requested, displayed and adopted IDs, geometry, material and coverage. Measure cold miss, repeat and interrupted handoff separately.
- **5.1b · View lifetime.** A [Workshop](../../../app/ui/workshop_preview.gd) still needs one fresh draw when invalidated. Its key and fill lights cast no shadows. Keep the local 240 Hz playhead. A [magnifier](../../../app/render/camera/magnifier.gd) uses the flight actor with its own eye. A paused flight may change source, exposure, actor or lens at the same tick: recompute affected receivers and keep depth only where proven. Run Q34–Q35.
- **5.2a · Display controls.** Keep the Graphics summary and capability polling across tabs. Hidden details must not force readback or synchronization. Test apply, cancel, timeout, reset, lost focus, a lower existing cap and a policy change during preview. A display rebuild changes output identity even at the same size. Use the [settings fixture](../../../app/tests/test_settings_ui.gd) and Q13/Q30.

## Production constraints

- No fleet-wide asset conversion before the live provider is proven. No dormant engine fallback, import plugin or second physics loop.
- No per-frame scene walk, material hashing, blocking readback or shader compilation. Build stable records at admission and update only pose and revisions.
- Extend depth reuse only after full redraw is correct with hold, breakage and scene replacement. No universal geometry reduction or single rotor policy.
- No automatic quality change from a device name or one map timing. Never label a missing field route Projected.

## Timing and regression evidence

The dated per-build logs, image hashes and archive digests are in the [full log at `19a6452b2`](https://github.com/bultodepapas/OpenRCsimulator/blob/19a6452b2/docs/plans/native-shadows/work-packages.md#timing-and-regression-evidence). Current recipes and receipts are in [native/README.md](../../../native/README.md).

### Analytic scene for 0.1

Use [render coordinates](math.md#coordinates-and-stable-bounds) in metres. Two-sided opaque quads, upward normals, no fog, cloud, bounce, jitter, AA or history, and fixed linear exposure. Use a unit white direct term on an unobstructed horizontal patch, and add a constant 0.125 grey ambient term independently. Fix the ray toward the light to `L=(1,1,0)/√2`. A point at height h projects to receiver height r at `x' = x − (h−r)`, with z unchanged.

| ID | Geometry | Role |
| --- | --- | --- |
| 1 | Runway at y=0, x and z each in [−12,12] | Receiver |
| 2 | Roof at y=2, x in [1,3], z in [−2,2] | Receiver and blocker |
| 3 | Horizontal wing at y=4, x in [3.5,4.5], z in [s−1,s+1] | Moving blocker |
| 4 | Emissive patch at y=0.01, x in [−5,−4], z in [4,5] | Constant red (1,0,0), excluded from blocking |

Cast a ray from receiver point P toward L, excluding P's own primitive at the origin. Report the closest positive blocker and all blocking IDs. A depth map stores the **light-side** surface, which can differ from the first blocker seen from P. Do not compare those IDs as equals. Offset all four probes by +0.125 m in z to avoid diagonal ties. The table gives nominal centers.

| Receiver probe (x,y,z) | Wing center s=0 | Wing center s=4 | What a failure isolates |
| --- | --- | --- | --- |
| R (2,2,0) | 3, blocked | Clear | Flattened roof or stale wing |
| G (0,0,0) | 2 then 3, blocked | 2, blocked | Lost roof or double attenuation |
| T (0,0,4) | Clear | 3, blocked | Stale region or clipped caster |
| C (−2,0,4) | Clear | Clear | Wrong direction or unrelated dimming |

At half strength, G's direct term is 0.5 in both poses and its linear value with ambient is 0.625. At full strength the blocked value is 0.125. Off with the beam present gives 1.125 everywhere on these receivers and zero shadow passes. With no beam the value is 0.125 everywhere. Emission stays in every arm. For a second pair change only the wing's shadow eligibility and keep the same camera hits. Never read hidden ground through the roof.

**Views.** Orthographic from (0,16,0), up −Z, width 32 m, 16:9, near 0.1 m, far 40 m. Repeat with up +Z at 1920×1080. For an off-screen control narrow the width to 5 m centered on T: the wing leaves the eye frustum and must still block T. Begin with a fixed light volume around all vertices, 1024² D32F and no culling. Derive an error bound for transforms and format before testing edges. Interior binary checks need exact IDs and bits. On a linear FP32 target require absolute error ≤0.00001 per channel.

Move through s=0, 1.5, 2, 2.5, 4 and back. Classify exact ties separately. Test a hold, same-tick eligibility change, removal, and restore with a fresh epoch. Then add hinge, fence, wheel and mask one at a time. Repeat at 5° with a recomputed fit. The answers above hold only for the original 45° scene.

### Direct shelter timing for 0.2

Offscreen, 15 December 2026, build `1c1fd3074`, [long-window recipe](../../../tools/shadows/README.md#long-offscreen-windows). Median change per view in milliseconds, five alternating pairs unless noted:

| Target | Change | Median | A/A | Reading |
| --- | --- | ---: | ---: | --- |
| RTX 3060 Ti, 1920×1080 | Hard − Off (3 pairs) | +0.025 | +0.0005 | Resolved. |
| RTX 3060 Ti, 1920×1080 | PCF − Hard | +0.013 | −0.0001 | Resolved. All five pairs positive. |
| M1, 2560×1600 | PCF − Hard | +0.111 | −0.058 | **Unresolved.** The sign changed with run order in two attempts. Check host load and clocks first. |

An RTX trial under Xvfb spent 99.94% of a view inside `presentKHR`, so keep windowed and offscreen results apart. None of this estimates simulator FPS.

### Short flight response for 0.2

16 December 2026. [Recipe and scope](../../../native/README.md#short-flight-response). One serialized east approach per process, warm on ticks 0–94, measured on 95–414, four pairs. Milliseconds from request to receipt, Hard minus Off:

| Target | A/A | p50 | p95 | p99 |
| --- | ---: | ---: | ---: | ---: |
| RTX 3060 Ti, 1920×1080 | +0.003 | +0.773 | +0.785 | +0.798 |
| M1, 1920×1080 | +0.031 | +2.246 | +2.286 | +2.269 |
| M1, 2560×1600 | −0.187 | +1.715 | +3.480 | +3.553 |

These intervals include CPU work and scheduling. Sustained cost, GPU-only time, display latency and simulator comparison are open. Compare within one machine: across systems 84 quaternion components differed by up to 1.39 × 10⁻¹⁷.

### Regression coverage for 0.3

- **Hosted.** The [workflow](../../../.github/workflows/native-shadows.yml) runs on Ubuntu (GCC 13) and Windows (MinGW-w64 GCC 15.2) with `SHADOW_DEVICE=none` and `SHADOW_BUILD_STIK_STREAM=ON`. It checks strict flags, builds everything and runs CTest. The last recorded run, at `d5c38392b`, passed 62/62 on [Ubuntu](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/49806262321/job/153451079347) and [Windows](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/49806262321/job/153451078830). Require the named CPU cases, not a nonzero count.
- **Arithmetic.** The [project](../../../native/CMakeLists.txt) applies strict floating point everywhere. The [GCC audit](../../../native/tests/shadows/strict_fp.py) checks each command for `-fno-fast-math -ffp-contract=off`. MSVC uses `/fp:strict`. The Windows producer needs MinGW-w64 GCC.
- **Device.** By hand, with the [requested backend](../../../native/README.md#device-test-coverage). The [checker](../../../native/render/device/check_run.cmake) rejects missing validation, validation errors and the wrong fault. Vulkan ran on lavapipe and an RTX 3060 Ti, Metal on an M1.
- **Replay.** Exact replay belongs to its own producer binary. Two systems running the same commands differed from tick 1 in solver state.

**Open limits.** The Windows Vulkan viewer ran once on an RTX 3090 without API or synchronization validation (`ErrorLayerNotPresent` over SSH). Repeat it with a discoverable [Khronos layer](https://github.com/KhronosGroup/Vulkan-ValidationLayers/commit/f3fca7ed350b40d19040cda008d9f46e5e0eb079). Windows package launch and window output, physical keyboard flight, a complete display trace, sustained performance and pilot response are unqualified.

**Traps worth keeping.** Feed several records at once: only the live direct viewer may merge successive steps, audits must keep every image ([backlog test](../../../native/tests/shadows/backlog.py)). The step that stops a flight commits before the guard refuses input, so check the propeller phase at impact ([phase check](../../../native/tests/shadows/crossing.py)). Drain a producer to EOF, because it can publish before it sees closed input. A first Metal image can report zero presentation time and need a retry.

## Geometry admission

The [opaque C++ cook](../../../native/README.md#opaque-mesh-admission) implements `validate_primitive`, `append_checked` and `finalize_installation` for rigid surfaces. Add the effective material and deformation recipe before qualifying production geometry. Recheck untrusted file spans at runtime before allocating, once per installation. Per-frame submission uses typed handles and contiguous ranges.

1. **Removal, exclusion or required.** A removal has a valid ID and revision and **no payload**. A malformed replacement is never a deletion. Keep the previous draft on a failed user edit. A missing required source on first load means unsupported.
2. **Strided data.** For nonempty data check `offset ≤ bytes`, `elementBytes ≤ bytes − offset` and a positive stride at least the storage width. Check `count − 1 ≤ (bytes − offset − elementBytes) / stride` before any multiply. Validate component type, alignment, finite transformed positions, bounds and counts. Explicitly indexed empty data is invalid for a required draw.
3. **Draw kind.** Decide it before decoding. Reject an indexed replacement with zero indices and a plain draw with indices. A plain list needs a positive vertex count divisible by three. An indexed list needs a positive index count divisible by three with every index in `[0, localVertexCount)` **before** adding the base. Check signed values before unsigned conversion. Reject overflow, budget overrun and nonfinite bounds. Keep surface and material spans across merges. In mixed lists synthesize indices for plain surfaces only after checking them.
4. **Limits.** Check object, installation, decoded-byte and upload limits before reserving or narrowing, by subtracting from the remaining budget. Validate every decoded index again after the final remap. Test at the I12 limits of 4,000,000 vertices and 2,000,000 triangles per caster and ±1,000,000 coordinates, and one over each. Set shipping caps from real assets and device budget. A local cap alone cannot bound a scene.
5. **Material.** Resolve the visual recipe before classification: UV set, texture, sampler, transform, alpha source, cutoff, sidedness, parity and deformation. Include vertex-color alpha when used. Give a reason for each excluded effect. Unknown coverage blocks qualification. A full mesh replaces a failed proxy only if its material is valid too.

The [intake probe](../../../research/native-shadows/intake.cpp) covers list topology and the wheel calculation on bounded buffers. It does not replace these byte, budget and malformed-file tests.
