# Qualifying the shadow lab

**VQ-04b-S00/S02/S10/S11/S12.** Acceptance rules for the [standalone lab](README.md). The game's own rules are in [game shadows](../shadows.md#qualification-protocol). **No complete Q case has passed.** The [register](work-packages.md) lists the working subsets. Freeze inputs, limits and hypotheses before testing.

[Budgets](#budgets-to-test) · [Comparison](#comparison-design) · [Contact and display limits](#contact-and-display-acceptance) · [Q01–Q28](#fixture-register) · [Q29–Q40](#integration-cases-for-the-current-source) · [Q41–Q45](#optional-quality-experiments-q41q45) · [Metrics](#reference-metrics-and-pilot-tests) · [Release](#trace-and-release-contract)

## Budgets to test

These tiers are experiments, not recommendations. Sizes are exact logical depth payloads in MiB for one live set, guards included, with no mips, copies or MSAA. Use separate square slices and full-detail geometry first.

| Trial | World depth | Actor depth | MiB | Filter and range |
| --- | --- | --- | ---: | --- |
| Disabled | none | none | 0 | Direct geometry off. Measure clouds separately. |
| Actor-only diagnostic | none | 256² D16 | 0.125 | No field or self-shadow claim. Never a substitute for Projected. |
| Projected trial | 1 × 1024² D16 | 256² D16 | 2.125 | Bounded field plus aircraft cue. Field alone is 2 MiB. |
| Low | 2 × 1024² D16 | 256² D16 | 4.125 | Hard vs 2×2, 100 m |
| Medium | 3 × 1024² D16 | 512² D16 | 6.5 | 2×2, 300 m. Reject poor depth precision. |
| High | 3 × 2048² D32F | 512² D32F | 49 | Narrow PCF, 300 m. Six local faces are a separate option. |
| Ultra experiment | 4 × 2048² D32F | 1024² D32F | 68 | 600 m. Paired PCF and near PCSS as separate trials. |

**Medium challenger.** After the fixed control passes, test two 1024² world slices, one 512² far slice and a 1024² actor at D16. It is also 6.5 MiB. Rerank with [M14](../../research/native-shadows-2026-12-11/math-review.md#m14--discrete-allocation) for real views.

Multiply by the live set count, then add static copies, local maps, color fallback, clouds, alignment, pipelines, upload ring and pending retirement. Two overlapping High sets plus six 256² D16 faces cost 98.75 MiB. Four 2048² RG16F cloud tiles add 64 MiB. Check actual backing. A nominal allocation avoided is not a measured saving.

**Screens.** For a first 60 Hz trial, investigate shadow CPU p95 above 0.25 ms or an isolated GPU increment above 2 ms over native Off. These are not entitlements. All added visual work together has +0.5 ms frame p95. Never subtract a Godot fixture from an unrelated native benchmark.

## Comparison design

1. **A/A first.** Repeat each baseline under [pair admission](#pair-admission). Freeze lens, materials, weather, seed, clock, exposure, cap and pipelines. Judge a changed image against independent geometry and energy.
2. **Decompose.** A = host with shadows Off. B1 = world-only fixed hard. B2 = stabilized hard. C = stabilized PCF. D = C plus the aircraft inset. E = D plus one change, such as cooked geometry, cache or PCSS. Compare neighbors with the same light and camera. Then compare the final profile with the current package on a matched live flight.
3. **Steady and cold.** One idle host. At least three alternating pairs, 10 s warmup and 60 s measured per arm. Report per-run p50/p95/p99, 1% low, longest stall, counts above 33.333/50/100 ms and sim/wall. Loading needs five process-cold and five warm loads per variant. Separate uncapped from capped or VSync runs, and captures from timing. If noise spans the gain, report it unresolved.
4. **Devices.** 1920×1080 first, then larger, then 720p. Separate receipts for the Windows RTX 3090, a Windows integrated GPU, Linux UHD 630, a discrete Linux GPU, Intel Mac and Apple Silicon. Test real display output. Unknown adapters have no inferred result.
5. **Apple.** M1 Air at 2560×1600 with native-size output. Record logical points, drawable, internal, reconstructed and physical pixels. At least five alternating pairs, 30 s warmup and 120 s measured. A sustained claim needs three independent 30-minute flights per role. Separate battery and AC. Follow the [Apple protocol](../apple-silicon-performance.md#campaign-protocol-and-acceptance-budgets).
6. **Promotion.** At 60 Hz: process-loop p95 ≤18 ms, p99 ≤25 ms, active sim/wall 0.99–1.01. Explain recurring stalls above 50 ms. No new blocking shader compile, first-use allocation or unbounded queue in flight. Rerun the combined profile, replay, package and pilot gates. Beating Off on one timer is not enough.

Also follow the [project baseline protocol](../global-performance-visual-quality.md#baseline-protocol).

### Pair admission

Tools: [pair statistics](../../../native/tests/shadows/pair_stats.cpp), [fixed-tape reader](../../../tools/shadows/README.md#native-pair-admission), [shelter collector](../../../tools/shadows/README.md#capture-a-shelter-pair), [long offscreen windows](../../../tools/shadows/README.md#long-offscreen-windows). The [I11 controls](../../research/native-shadows-2026-12-11/internal.md#i11--a-correct-historical-summary-can-give-the-wrong-answer-to-a-paired-question) must give their two distinct statistics. Keep raw observations and the exclusion log even on failure.

1. **Declare before launch.** Pair ID and order, the one permitted change, build and shader hash per arm, tape and window, expected passes, device, driver, resolution chain, AA, power, clocks, monitors and timing method.
2. **Validate the join.** Exactly one successful A and B per pair. Reject missing, duplicate, substituted, fallback, wrong-device or wrong-workload arms, stale IDs and missing channels. Report the exclusion and rerun the pair. Never drop only the slow arm or replace a missing time with zero.
3. **Match at the right level.** In the lab match presentation index, pose and camera hash, and completion token. Live, match scenario, accepted events and interval, and treat dropped frames and sim/wall as outcomes. Old package against new package compares end-to-end results only, never a GPU pass.
4. **Compute.** For each metric q use `dᵢ(q)=q(Bᵢ)−q(Aᵢ)`. Negative time favors B. Report the median of d, spread, worst tail, order effect and A/A. Use nearest-rank p95 and p99. A median paired p95 change is not a pooled percentile. If the sign depends on order or variation spans the benefit, leave it unresolved. A confirmation sample has a fixed stopping rule.
5. **Decide** with the [acceptance rules](#reference-metrics-and-pilot-tests) and [M15–M16](../../research/native-shadows-2026-12-11/math-review.md#m15--percentile-traps). A lower GPU timer cannot pay for a missed wheel, longer stalls or a changed simulation.

### Match the campaign to the claim

- **Portable speed:** the [1080p study](../graphics-performance-1080p.md) and its proposed 120 FPS goal. Reserve a fresh [M16 holdout](../../research/native-shadows-2026-12-11/math-review.md#m16--confirmation-after-exploration). Never extend a fixed sample until it passes.
- **Engine ray tracing:** [VQ-RT S6](../optional-ray-tracing.md#7-verification) Off/On pairs.
- **Startup and return:** the [loading journey](../home-to-flight-loading.md), [probe](../../../research/performance/loading_probe.gd) and [VQ-01c targets](../global-performance-visual-quality.md#gates-to-freeze-in-vq-01c). A command-line bypass alone fails Q34. Run the probe with `--prefetch=scene_trim --prefetch-delay-ms=350` and `--dwell-ms=0` or `5000`; its default prefetch is Off. Freeze [Home scale](../../../app/render/home_render_budget.gd) at the same step in both arms, then test the 1/0.85/0.70 steps separately. Keep the 30 FPS idle cap out of the prefetch run.

### Startup and return clocks

Bind each claim to one route: process-cold launch, warm relaunch or same-process return.

- **Launch.** Timestamp process start, first branded frame, resources ready, intro end or skip, Home commit, first Home frame and first working input. The [intro](../../../app/ui/brand_intro.gd) lasts 4.8 s by design, so a full intro alone misses the 3 s warm target. Record that miss and do not subtract the intro.
- **Separate arms.** Unskipped, skipped at a fixed instant, reduced motion, argument-driven probe and return from flight. A return starts at the accepted Home request.
- **Fly.** Record request, validated readiness, first frame, first accepted input and first visible response.

### Compare with the current simulator

<a id="what-main-already-provides"></a>

A lab milestone never blocks a repair in the game. Use the [Uranio circuit](../../research/native-shadows-2026-12-16/README.md) as an exploratory control. On a working flight run Off → default and Off → hard within each renderer in both orders, with matched images, parts, field, light, filter, camera and display.

1. Record the actual [Auto, Native, Projected and Off](../../../app/render/shadow_settings.gd) routes over Club with engine RT off: full Stik approaches both ways, a hold, 5° sun, shelter crossing, wheel contact, zoom, magnifier, unsupported Native and reset. At 20 m height the game's 12° bounded cue can land 134.51 m from the 5° ray footprint.
2. Separate engine depth from the projected Sun cue. Compare [cooked casters](../../../tools/shadows/README.md#offline-vehicle-caster-cook) with `OPENRC_AIRCRAFT_SHADOW_PROXY` at `full`, `cooked` and unset. Verify that [NK-8a](../../../app/tests/test_native_shadow_parts.gd) and [NK-8b](../../../app/tests/test_native_render_terrain.gd) really ran.
3. Trace the first bad frame from source and final vertices through eligibility, map, receiver and linear light. Pin [identities](work-packages.md#new-presentation-and-scenery-dependencies) and [lamp roles](lighting.md#club-runway-lights). Repeat shared defects on a second vehicle. Compare [engine RT](gpu-routing.md#match-the-current-realism-experiment) separately under Q30.
4. Change one attributed cost or defect at its owner. Keep engine device ownership, [one writer per source and view](../../../app/tests/test_shadow_ownership.gd), [Compatibility recovery](../../decisions/graphics-policy.md#compatibility-is-a-frozen-legacy-renderer) and [Apple boundaries](../../decisions/graphics-policy.md#apple-features-follow-verified-engine-boundaries). An engine patch needs matched templates and an upgrade owner.

### Contact and display acceptance

**Proposed rejection limits.** Freeze them, or record a justified replacement, before the first candidate run. Stricter product gates win.

- **3.2a · Contact.** Hash the installation, wheel and strut IDs, cameras, 1080p crops and lift tape in Q03. Run the [two-dimensional coverage test](math.md#joint-phase-and-local-refinement). Keep the 252 axial samples as a GPU screen, and add the worst joint phases found on the CPU and points on both sides of discontinuities. Score wire, hub, sleeve and tire separately: an intact sleeve does not excuse a missing wire. Include 0° and 45° grids, the Q03 elevations and the first and last field fade. Change only that part's blocker eligibility under the [same-sample comparison](#receiver-identity). Require a visible positive control per part. An empty crop does not pass.
- **Per part.** The reference mask is where that part alone cuts normalized direct visibility by at least 0.5. A pixel is recovered when the candidate contribution is at least 0.25 at the same sample. For reference areas ≥4 pixels start with ≥90% recovery per frame, no completely missing frame and ≤2 px excess contact gap at every lift. Record false-positive area. Reject new widening, duplicates or stale blockers. Inspect smaller features at higher magnification and leave unresolved parts open. Measure the longest miss in ordered flight frames, not in phase sweeps. A full claim allows no unqualified fallback frame. Repeat on the integrated field and each fallback.
- **Subpixel.** Compare [resolved pilot color with visible ground loss](../../../native/README.md#pilot-silhouette-resolve), [fine ground rays](../../../native/README.md#matching-ground-rays-before-resolve) and [each low-sun tire](../../../native/README.md#sun-elevation-at-touchdown). Enlarged pixels do not count toward the four-pixel mask.
- **Live delivery.** For a moving 60 Hz claim on a confirmed 60 Hz display: ≥59 distinct new frames shown per measured second averaged over each run, at most one repeated refresh in a row, p95 pose age ≤2 refresh intervals and p95 input to first visible response ≤3 intervals. Report maxima and counts. Test pause, suspension, loading and idle separately. A stalled flight is not idle.
- **Clock join.** Map input, pose, operation, render ID and first display time to one calibrated monotonic clock. Pose age uses the time the source pose was acquired, not redraw time. Submit or present alone does not prove visibility. Count only new, advancing render IDs in display order: A→B→A→B earns two fresh frames and fails ordering. Sixty callbacks showing each render twice count as 30. Missing feedback, unbounded clock error or unmatched responses leave the claim open.

### Receiver identity

1. Freeze view, pixel and subpixel pattern, coverage, primary instance and primitive, barycentrics, displayed position and depth. Use the same color geometry for both draws. Change only the blocker's membership in light traversal. Reject any change of primary surface. Keep self-occlusion eligible where the profile promises it.
2. Compare geometric visibility per covered sample before resolve. For the area gate sum sample weights to four full pixel equivalents. Never discard a mismatched sample to meet it. Save raw direct diffuse and specular, resolved linear output and reconstructed output separately.
3. In the [CPU example](../../../research/native-shadows/receivers.cpp) one lit tire sample and three blocked road samples give visibility ¼. Removing the occluder gives 1. Picking a single sample is wrong. Replacing the tire with a road hit invalidates the comparison.
4. **Q08/Q37.** Freeze the [track build](../../../app/vehicles/ground/airfield_track_view.gd), its triangles and materials (grid 10 cm driving, 20 cm in flight). Dirt sits 2 mm, start paint 4 mm and arrows 16 mm above the sampler. At 5° the 14 mm difference moves an intercept by 160.02 mm. Test kept and [scissor-discarded](../../../app/vehicles/ground/track_mark_paint.gdshader) samples. A hole exposes the surface below. Never replace all surfaces with one height query.

## Fixture register

Find the executable subset in the [CPU tests](../../../native/tests/shadows/CMakeLists.txt) and [device cases](../../../native/render/device/device_tests.cmake). Record `Q ID, subset, device, activity, profile, evidence, open dependencies`. Missing evidence blocks the affected mode.

| Cases | Available in the lab | Earliest full evidence |
| --- | --- | --- |
| Q01/Q02/Q18/Q23 | Relocation, asymmetric shelter, startup faults, one-slot readback, selected Metal window recovery | Clean dependencies and packed precision per target. Q18/Q23 need 5.3. |
| Q03/Q19 | [Q03](stik.md#tail-and-strut-checks): six moving parts and matched rays at three west ticks. [Q19 on Vulkan](../../../native/README.md#projected-approach): two short projected approaches, no self-shadow. | 3.2a through contact both ways with denied resources. Repeat with 4.1 and 5.1. |
| Q04/Q05/Q15 | Receiver cuts, [apron and off-camera caster](../../../native/README.md#independent-apron-grids), sector culling, [perspective splits](../../../native/README.md#perspective-zoom), [Club autozoom](../../../native/README.md#club-pilot-station) | Other lenses, installed receivers and motion across refresh rates. |
| Q06/Q20 | Stik binding and geometry only | Q06 after 3.3 and Workshop. Q20 needs the Extra shell, 4.5 and the 5.1 magnifier. |
| Q07–Q12/Q21/Q22 | Weather samples and horizon tests as inputs | Packet 4. |
| Q13/Q16/Q17/Q29 | [Scripted Metal recovery](../../../native/README.md#pilot-timeline), [ground-start circuit](../../../native/README.md#club-from-the-ground), [Off and Hard](../../../native/README.md#matched-live-incident), [interrupted recording](implementation.md#sealed-events-and-droppable-snapshots) | One trace through physical input, wreck transfer and display, then 5.1 and 5.2. |
| Q14/Q30/Q34/Q35 | Selected Metal recovery, relocatable viewer | Packet 5. |
| Q32/Q33/Q36/Q37/Q40 | Simulator fixtures as comparison inputs | Packets 4–5. |
| Q24–Q28/Q31/Q38/Q39 | [Analytic programs](../../../research/native-shadows/README.md), [M vectors](math.md#numerical-gates-af), synthetic horizon | The real device path in the owning row. RT and filter substitutions stay conditional. |

Each row needs a deterministic native fixture, an unmodified tape, an expected result and one deliberate failure. The game's [shadow tools](../../../tools/shadows/README.md) are comparators only.

| ID | Freeze or vary | Oracle and negative control |
| --- | --- | --- |
| Q01 | Native builds with no engine installed. Clean boot, missing asset, corrupt header, renderer failure. | Inspect link inputs, loaded modules and opened files. A dependency on engine headers, binary, scene or fallback fails. |
| Q02 | An asymmetric arrow, empty texel, depth ramp, two layers, reversed winding, shifted origin | CPU world→UV→depth points and a known mask. Swap layers, invert sampling Y, flip the comparison, use an old transform. Check each intermediate coordinate, since two flips can cancel. |
| Q03 | Stik taxi → roll → takeoff → flare → contact, 0/2/10/50 cm lifts. Noon, then 2/5/12/30° | Wheel and shadow edges against supersampled rays. At a fixed 1080p close view start with ≤2 px of **excess** gap. Inject bias, a missing tire and wire-only loss. Run [the reciprocal approach](stik.md#keep-three-evidence-streams-separate) with one early and one late frame. |
| Q04 | Roof crossing, sloped bank, ramp, overhang, shoreline, actor offscreen with visible footprint | Primary-hit IDs and upstream brute draw. No cue through a roof. Remove an off-camera caster or force y=0. |
| Q05 | Autozoom on/off, 20/50/100 m, overhead, chase, inverted FPV, cut, every overlap | Integer snap at fixed lens. Edge error in motion. Disable snapping or omit one guard. |
| Q06 | Extra, P-51, Corsair, retracts, folds, replacements, imported alpha, Workshop scaling | Silhouette, hinge and depth per part. Hide a wheel at bind then reveal it, delete a carrier, pass a wrong proxy digest. |
| Q07 | ION R5 gate lap, helicopter hover and autorotation, blimp, rotor transitions, broken blade | Instantaneous and time-integrated reference. M12 pair and M13 waveform. Freeze a phase, double-count the hub, insert an opaque disc. |
| Q08 | Truck ramp and jumps, collision, breakup, rest, reset, visibility toggle | One owner per fragment, no stale silhouette or false contact. Skip the destruction frame. |
| Q09 | Tree gusts, person, fence, mixed cell, grass, windsock, LOD, pause and resume | Coverage against 8× linear supersampling. Disable shared motion, force solid alpha, shrink bounds, change seed on pause. |
| Q10 | Fixed and flowing sky, twilight, moon, eclipse, no beam, cloud switch, above-deck climb | Direct-only and indirect-only values. Inject doubled opacity, missed sky invalidation or a stale tile. |
| Q11 | Lake glint, mirror-only receiver, static probe, fog, lit cockpit | Light components and receiver coverage. Double-attenuate a reflection, keep a moving aircraft in a static cube, reuse main-eye contact. |
| Q12 | Two owners, several omni spills, gate, blink, breakage, one failed cube face | Complete grants and the face cap. Other lamps stay lit. Recycle an invalid face or exceed the cap. |
| Q13 | Home, preview, inspector, Workshop, flight. Apply, revert, invalid saved choices, relaunch | Keep the prior profile on failure. Force Ultra out-of-memory and a late worker. Repeated equal settings do no work. Keep overrides and controller focus. |
| Q14 | 100 cycles of Off → Ultra → resize → Off, plus suspend, field swap, seek, device loss, replay | Count pending and retired resources. Return to baseline with no growing high water. Inject a leaked descriptor. |
| Q15 | Fast flyby, slow FPV orbit, sun motion, 30/60/120/144 Hz | One-frame dropout, ±1 px jitter, stale edge lifetime. A quiet but trailing shadow fails. |
| Q16 | Same inputs and physics backend across graphics tiers | Same accepted state, ticks and backend. A changed solver invalidates the pair. Record the actual backend per family and package. |
| Q17 | Commit crash and scenery damage, drop a snapshot, animate, hold, restore the same tick paused, deliver an old callback | One coherent sequence per frame with final camera, prop phase and casters. Run the [overrun cases](implementation.md#sealed-events-and-droppable-snapshots). The next frame contains the full aftermath. No incident from a rejected tick. A restored epoch voids old work without a new step. |
| Q18 | Two slots, three images, delayed present, out-of-date acquire, failed resize, nil drawable, dropped present, device loss | Separate output, upload and layer generations. Reproduce A displayed → B submitted without display → A requested. No early fence reset, semaphore reuse, stale callback or unbounded wait. |
| Q19 | Projected Basic with cloud shade off and all four local cues: shelter, pilot, parked plane, worktop, windsock | The field stays when the aircraft cue is Off. Skip one owner, double one proxy, destroy one instance. Global Off removes both. |
| Q20 | Extra's 300 meshes vs its shell. Magnifier at 3.9, 4, 4.5, 5, 5.1% and back. Repaint, chase, replace. | Span as percent of main view height. One caster per part, kept hysteresis and near detail. Hide or duplicate the shell. |
| Q21 | Low/Standard/High aircraft lighting with Low/High shadow quality, each technique and a lost face budget | The [spill experiment](#targeted-controls). Keeping grants while bypassing shadow sampling must fail. |
| Q22 | Dusk, dawn, moon size, acceleration, 1,024 s wrap, same-time weather change, rewind, cloud switch | The [sky controls](#targeted-controls). Use wrapped cloud time, double the shadow radius on Large Moon, or rebake the probe per frame. |
| Q23 | Depth readback over 10 ring wraps with several layer IDs, noncoherent Vulkan staging, managed Intel Metal | GPU sequence stamps, asymmetric corners and poisoned padding. Skip an invalidate. Report unsupported paths as unmeasured. |
| Q24 | Optional hybrid. Aircraft plus field blocker, equal marginals, complementary and nested masks, 4/8/16 directions | Match direction IDs and samples. At half visibility each: 0 for complementary masks, 0.5 for identical ones. A minimum of filtered results must fail. Repeat across the raster/RT edge and forced RT failure. |
| Q25 | Disc energy: opposite halves, concentric masks, eclipse, open beam | M09–M10 per channel and the M11 luminance reference. Inject a scalar soft factor, double cosine and double eclipse. |
| Q26 | Spatial sampling and numeric range: ties, off-axis slices, inclined strip, ribbons, depth extremes | M01–M08 with Q02–Q05 and Q23. Equal pitch before equal bytes. Force clamp-to-edge, low precision and a missed silhouette. |
| Q27 | Layout choice, low-end fallback, multiview, presentation, matched timings | M14–M16, real per-heap peak and complete intervals. Test skipped timers, pooled percentiles and early promotion. |
| Q28 | Exact solid-angle strip and thin parts moved, rotated and resized | M17, and Q24 hits apart from resolved error. An impossible raw threshold stays failed. Report missing features even when the mean passes. |

### Integration cases for the current source

| ID | Failure to induce | Required evidence |
| --- | --- | --- |
| Q29 | Operation rejected mid-way, same-tick intervention, rewind with an old completion, crash then held camera | Matching operation, scene, actor and view revisions. No new pose on rejection. Damage transfers once. Replay bytes survive redraw and resume. [C++ observation](../../research/native-shadows-2026-12-11/upstream.md#native-checks-on-this-revision) |
| Q30 | [Missing, explicit or malformed RT preference](gpu-routing.md#persistence-and-evidence), denied marker write, forced exit, pending retirement, late callback | Off and unavailable do no RT setup. Keep sibling keys and the saved request. A marker failure blocks risky work. A failed run restarts on raster. An override is not player admission. |
| Q31 | Stale flex, wrong mask, TLAS missing the aircraft or a hinge, duplicate with the same count, late activation, changed view | [handoff.cpp](../../../research/native-shadows/handoff.cpp) and H05a–b, then real GPU consumption per view. Try 4,095/4,096/4,097 items, a fresh header on a stale range, swapped bindings and A→B→A slot reuse. Cancel RT during [world fade](math.md#preserve-the-actor-through-world-fade). Compare Hard with one central direction. |
| Q32 | Shared pilot or rail cue, exclusive shelter, mixed people, a refused member, technique switch during ownership | Hold the whole group until the replacement is ready. No stale or doubled cue. Repeat the [E3 20 m crop](../../research/native-shadows-2026-12-11/upstream.md#recomputed-engine-measurements) with both arm-only masks. |
| Q33 | Two tape spills plus wash, stock kit, blink, three pavilions, night-only lamps, a barrier, two near-coincident emitters | Navigation tip → tape → tail → wash order, separate strobe grant, shadowless wash, one full cube in the Q21 control and no unintended cubes. Reconcile live, granted, shadowed, visible and dropped lamps by ID. Include a lamps-only frame. |
| Q34 | Unskipped, skipped and reduced-motion starts, delayed Home draw, A→B→A, double Fly, Back or Quit with work pending, wrong prepared generation, cold shader cache at exit | No duplicate installation or early release. First loading feedback ≤100 ms, loading p95 ≤33 ms, every slice >100 ms explained. 20 launch/return cycles without growth, apart from DT-12's 50 cycles / 30 minutes. |
| Q35 | Workshop return at the same size, hidden settings, paused light and camera edit, idle-cap loss, independent magnifier | A correct refresh on reveal and no steady shadow redraw in a still. Camera, light and pose match before resume. |
| Q36 | FPV tree promotion, middle-slot eviction, separate grove, high overflight, absent model, meadow change, birds only | Stable IDs and wind phase. Entry radii of 18/24/32/40 m with +8 m exit. Never invert a collapsed card. Cards, meadow and sky birds stay out of opaque depth. |
| Q37 | Splash expiry, restore after crash, repeated dry reset, changed road sampler, shared airship mesh with another skin | The active visual at 2.8 s and beyond 3.2 s, and an expired restore. No opaque plume. Track receiver matches rendered geometry. RGB edits rebuild nothing. |
| Q38 | [Geometric horizon](lighting.md#geometric-horizon) on deformed and mirrored straps, 0.53° source. Repeat with w=0, full fade, no blocker, opposite edge, shader-normal tilt and Off. | [grazing.cpp](../../../research/native-shadows/grazing.cpp) at 1.3, then hard sidedness and D1 terms on the device. Inject a shading-only gate and a center-only disc gate. Match each lobe before exposure. |
| Q39 | [Fixed PCF substitution](gpu-routing.md#skip-only-proven-constant-comparisons): partial blocks, signed slopes, quarter phases, stale summary, one clear texel, wire, leaves, checkerboard | [tiles.cpp](../../../research/native-shadows/tiles.cpp), then each backend with unequal pitches, border and shifted views. At the virtual border require 0.5 for two certified misses and two blocked taps. Exact owner bits and no false skips. Force a stale revision and omit a boundary block. |
| Q40 | [Night source churn](lighting.md#local-lights-contact-and-ao): scene levels 0/1/4/5, inherited vs explicit quality, release order, damage, lost source ID, near-coincident lamps | Fill the budget, ask for the two-spot group with one spot free, then free another. Rebind one of four flash slots. No excess allocation, inherited priority, orphan face or double direct term. An unshadowed light survives a denied shadow. |

[Activity](work-packages.md#field-lighting-and-activity-extensions) and [actor](work-packages.md#world-and-actor-depth) rows add failure cases. A CPU probe alone never closes a Q case.

### Targeted controls

- **Q24.** Reproduce the [registry controls](../../research/native-shadows-2026-12-11/internal.md#registry-and-composite-follow-up) at 2, 10 and 100 m against a full trace. Add a fifth model outside the first four bounds, shear, a 20 mm blocker and an emissive patch. Reject probe consensus, truncated bounds and distance-only origin offsets. Before a hybrid trial port the [ten known-answer cases](../../../app/render/ray_tracing/self_test.gd) as neutral fixtures and add a negative determinant. Then use the [hybrid controls](gpu-routing.md#two-cases-that-break-shortcuts) and [hardware gates](gpu-routing.md#promotion-gates). Check spans against the [intake reference](https://github.com/bultodepapas/OpenRCsimulator/blob/f30afb01e1d8b9ca6489c72a24f3ecba19cfa4ee/app/render/ray_tracing/scene_geometry.gd#L19).
- **Q03/Q10 · Grid basis.** Test 0° and 45° grids at subtexel phases 0.01, 0.49 and 0.99. Compare a fixed overhead source with a 900-step approach from 60° off zenith along `(0.4 sin a, −cos a, √0.84 sin a)`, with dropped steps and a seek. A transported axis puts the point (0.05, 0.7) pitch in XZ at x=−0.392586 pitch, the static basis at +0.5, so an edge at +0.40 changes side. The basis must depend on direction only. [Analytic cases](../../../research/native-shadows/adversarial.cpp)
- **Q08 · Handoff.** Casting sun, 100 m range, camera far 150 m, fade start 0.8, fragments at view depths 79 and 101 m: projected shares 0 and 1 by object ID, in either slot order. Move the paused camera so the near one reaches 90 m: its share becomes 0.5. Both patches stay visible at 90 and 112 m. The [wreck cache tests](../../../app/tests/test_wreck_shadow_cache.gd) do not cover this pair.
- **Q13 · Settings.** Run all 16 [route combinations](implementation.md#effective-routing) with and without a beam, then direct and interactive launches, command line, V cycling, malformed fields, failed saves and manual vs GPU-owned defaults. Compare the source file hash before and after import. Change settings while a local override is active.
- **Q33 · Lamps.** The [wash fixture](../../../app/tests/test_lighting_lamp_wash.gd) checks fades of 1/0.5/0 at 20/30/40 m and flash against gap at ticks 1922 and 2040. The [veranda](../../../app/render/landscape_upgrade/airfield_lighting.gd) allows two 8 m omnis on each of the first two pavilions. The third keeps painted pools. Add the [pilot lamp](../../../app/render/world/field_lights.gd) and [campfire](../../../app/render/world/campfire.gd). At 10 m from the eye and 30 m from the aircraft both point scores for the fire vanish, even with a visible patch 1 m from it. Measure lost light and rail noise before promoting a receiver-aware ranking.
- **Q21 · Spill.** Legacy level 0, explicit lighting quality, no competing tips or strobe. Repeat at managed level 5 with a verified grant. Use the [spill receiver test](../../../app/tests/test_lighting_spill_receivers.gd): its blue strip, orthographic 1080p view and material. Subtract lamp-off linear blue from 9×9 patches at x=−0.30 and +0.30 m, with an 8 mm thick, 180 mm tall barrier at x=0.15 m. Low increment norm <0.001. Standard and High exposed >0.01. In High with six free faces in Auto and Native, one complete cube runs and blocked ≤5% of exposed. Standard, High+Projected, High+Off or a lost face budget give zero faces and both increments positive within 10% of each other. High exposed stays within 10% of High+Off. No grant or a skipped readback cannot satisfy this.
- **Q22 · Sky.** Replay the three [moon handover](../../../app/tests/test_world_moon_light.gd) cases, three sky hours each at 30 s steps: one identity change, strength ≤0.1 on both sides, step ≤0.15, and weighted light vector change ≤0.25 per step. [Moon choices](../../../app/tests/test_world_moon_config.gd): Large doubles apparent radius only, Bright triples moonlight, Off removes it. Around 1,024 s compare full-clock offsets modulo the period with nonzero velocity and anchor. Freeze sky and exposure to isolate cloud shade.

## Optional quality experiments Q41–Q45

<a id="optional-quality-experiments"></a>

Run one only when its problem is measured, after [3.2a](work-packages.md#world-and-actor-depth). A rejected experiment stays off. All shipped routes keep the original cases.

### What to test at each scale

Reach, contact sampling, softness and local lights are separate axes. Compare at the same resolution, pose, light, geometry and camera tape. MiB values are the [budget table's](#budgets-to-test).

| Trial | Question | First change to test | Keep or decline |
| --- | --- | --- | --- |
| Off / Basic | Can a weak device show a useful field plus the cue (2.125 MiB)? | Switch only the aid off. | Intact field, honest label, clean Off. No assumed self-shadow. |
| Short / Low | Can the pilot read the gear at 5° with L2 hard at 100 m, first on an Intel integrated GPU? | One pinned outer fit at equal bytes, then four-tap PCF in a separate run. | Reject a moving edge, lost receiver or longer tail. Keep hard if filtering hides the gap. |
| Short, fine contact | What does a short detailed field look like (Medium allocation at 100 m)? | 256² vs 512² actor with three fixed world layers (6.125 vs 6.5 MiB), then 100 vs 300 m at 512². | L2 vs Medium alone isolates neither effect. |
| Balanced / Medium | Does 300 m hold on a warm 8 GB M1 Air at its native panel? | The [same-byte challenger](#budgets-to-test), apart from Q42. | Compare worst gear gaps **and** distant losses. An invalid D16 interval disqualifies the layout. |
| High | Narrow PCF in motion at 300 m? | Separate grid resolution from D32F. Night faces in their own tape. Q43 only where shading dominates. | Smooth yaw, bias, lamp turnover, memory and GPU p99. |
| Ultra | Is 600 m visible on an RTX 3090? | 300 vs 600 m with equal slices, then narrow vs 5×5, then [paired](math.md#filtering-ladder) vs that same 5×5, then near PCSS or admitted RT. | A visible gain on the same flight. Keep the cheaper mode when softness destroys contact or p99. |
| Super · lab only | What can extra work show on a still crop? | Q45 against a converged reference, same camera samples. | A still cannot qualify live flight. |

Range is a receiver policy. **100 m is never a cutoff for upstream casters.** A 20 m high point at 5° casts about 228.60 m. Keep the [independent aircraft term through world fade](math.md#preserve-the-actor-through-world-fade).

**First range comparison.** With the same 512² actor and three 1024² D16 field maps, fly the same 5° approach with hard filtering at 100 m and 300 m in both orders, with a pan, the shelter crossing, touchdown and a magnifier close-up. Start at 1080p. Then try four taps on the better range. If D16 cannot hold the separation, rerun both with a qualified format. Do not reuse the winning tape as the acceptance flight.

Store a frozen experiment descriptor in `native/apps/shadow_lab/` with fit basis, grid, range, light revision, coverage mask, filter, generations, backend and executed path. Reject a pair when an unplanned field differs.

#### Q41 · Stable pans and long shadows

**Control.** A fixed pan in 2.2, repeated after 3.2a. Exclude a caster, tighten z, move the fit and shrink coverage in separate takes.

1. **2.2.** For a fixed pilot station and light, bound the outer split's receivers over the declared yaw, pitch, zoom and eye box, starting from a sphere around the largest corner radius. Project, guard and snap once. Keep the inner split unchanged. Compare with the per-view fit at equal bytes. The new fit may lose too much resolution.
2. **2.3.** In a fast pan log four causes of a moving edge separately: range coverage, upstream inclusion, depth clipping and snapped transforms. A displaced mirror, moved pilot, chase view or cut outside the envelope gets a fresh fit first.
3. **6.2, only after a measured redraw cost.** Compare redraw with reuse of complete layers at the same exact key. A spare 1024² D16 slot costs 2 MiB. Publish only after completion and revalidation, discard partial work and keep the aircraft current. Force a material edit, deletion, wind, pan and light motion during refill. Log wasted jobs, bytes and the worst refill frame.
4. **Fault.** Freeze a cached 20 m caster and move the sun from 5° to 5.01°. Compare stale, crossfaded and fresh edges, then azimuth alone and at 45°. [Displacement control](../../research/native-shadows-2026-12-11/production-techniques.md#sampling-and-motion). A time limit alone cannot prove validity.

#### Q42 · Change the shape of the actor map

**Control.** Aircraft map shape at B3, then C1. Mirror the 45° patch, and rotate the basis before changing shape. Match the [finite patch control](../../../research/native-shadows/footprint.cpp). Keep the square on any critical regression.

1. In the fixed-light hard test keep the world basis. For direction L and up Y choose U perpendicular to both and V along `Y−L(Y·L)` normalized, with `U×V=−L`. Compare the canonical square with an equal square in this basis, then change only the grid shape. Use the canonical control near zenith. No per-frame aspect change.
2. For light-plane spans Bx, By, flat-ground pitches at elevation a are `Bx/Nx` and `By/(Ny sin a)`. Equating them suggests `Ny/Nx=By/(Bx sin a)`, which ignores the aircraft's shape. Test 512² against 256×1024 and 256² against 128×512. Do not select by solar angle: the synthetic **diagonal** regresses at 5°.
3. For an inclined plane with normal n the displacement per metre along light axis e is `e−L(n·e)/(n·L)`, if the intersection is valid. Evaluate both signs of both half pitches. Grazing light, steps, overhangs and broken surfaces need real triangle hits. Apply the [fit inequality](math.md#coordinates-and-stable-bounds) per axis. A smaller span needs its own proof.
4. Use [all 4,096 phases](math.md#joint-phase-and-local-refinement), real compression, gear wires, flex, attitude changes, slopes and the roof crossing. Rotate physical tap offsets into each grid before picking integer centers. Reject more critical misses or an unbounded footprint. Try B3a if the square also fails.

#### Q43 · Spend fewer comparisons

**Control.** Filter order in 6.2. Inject an illegal early return in a fading field and swap gather corners. Compare with scalar taps on both APIs. Report uniform and mixed lanes separately. Run [order.py](../../../research/native-shadows/order.py) before trying block summaries.

Let `A,N,R` be the actor, near and far lit bits at the same tap j, b the far weight and f the fade to an unshadowed field:

`Vj = Aj [ f + (1−f) ((1−b) Nj + b Rj) ]`

1. Validate every required layer, support, generation and descriptor first. Compute gradients before any branch. Never hide a missing layer behind an early exit.
2. **Actor first.** If the actor blocks every positive-weight tap, visibility is zero for all f. **Field first.** A fully blocked field permits skipping the actor only at f=0, with every participating layer blocking every positive tap. With f=½, an open actor and a dark field the result is ½. Check strength w=0, ½, 1. At V=0 the multiplier `1−w+wV` is still `1−w`. Never discard the fragment.
3. Use fixed filters and opaque binary comparisons only. Measure mixed execution groups, edges, register pressure and frame tails. Prefer the straight path on a tie.
4. **Loads.** Deduplicate identical raw depth loads per owner. If all four fit a legal 2×2 block on one layer and mip, try one raw gather at `(base+1)/size`, swizzle by address and compare each tap with its own reference. Fall back to scalar loads at borders, larger spread, unsupported gathers or uncertain precision. Hardware comparison filtering with one reference cannot replace this.

#### Q44 · Reduce field work

**Control.** Field work in 6.1–6.3. Alternate near-only, far-only and shared draws. Remove one distant ridge and one cube face separately. Pick only the row that matches a measured bottleneck and keep the unculled path. Resolve visibility for every affected view in the same frame.

| Bottleneck | Experiment | Refusal and fallback |
| --- | --- | --- |
| Submission, 6.1 | For two **dirty**, equal layers emit near-only, far-only and shared lists. Compare two passes with a shared-only multiview or vertex amplification pass. | With counts X,Y,Z two passes issue X+Y+2Z draws. Amplifying the union issues X+Y+Z but invites X+Y extra view instances. Never clear a clean layer or include the actor. |
| Geometry, 6.1–6.2 | A conservative light-space receiver mask after swept broadphase, with both overlaps, snap, error and filter reach. Reject only casters wholly outside it. | Include magnifier, water, reflections and transparent consumers, or bypass. A partial result never becomes a cache entry. |
| Terrain, 4.3 then 6.2 | [Directional slope rejection](../../research/native-shadows-2026-12-11/production-techniques.md#terrain-entry-test) on one continuous sheet, first as a hard-ray test. | Missing tile, cut bank, bridge, seam, under-surface receiver or uncertain bound keeps full geometry. |
| Missing distant detail, 6.3 | Confirm a real missing ridge or building. Compare a height hierarchy for terrain **or** a small BVH for static buildings, traced from the receiver. | No roof reduced to a height sheet. A step limit or overflow returns unknown. Test against extending the last split at like bytes. |
| Night lights, 4.4b then 6.2 | Suppress granted faces only for receivers proven empty by complete current visibility. | Skip only a whole grant, never a partial cube. Restore all faces before a receiver returns. Keep the lamp lit. No CPU wait. |

#### Q45 · Improve contact and softness separately

**Control.** Contact and soft source in 6.3. Force bin overflow, turn a strip 90°, omit an edge, cross the geometric horizon and reproduce [M17 line misses](../../../research/native-shadows/chords.cpp). Keep a complete raster baseline and the [RT ownership test](gpu-routing.md#prove-coverage-before-transferring-ownership). Three independent challengers:

1. **Hard gear contact.** Compare the larger square inset with B3a triangle lists and with their inverse: lists of actual receiver samples in light space, tested against conservatively projected triangles. Reduce with deterministic ties. Record occupancy, retries and transient bytes. Keep B3a's exclusive gear partition. An overflow voids the affected work and takes the complete same-frame fallback. This fixes geometric aliasing. It cannot soften a light.
2. **Moving penumbra.** In a small crop compare bounded PCSS with 32, 64 and 128 matched sun directions, then refine the reference. Union blocked directions separately for field and actor, and use the same direction for both. Two bitsets take 8/16/32 bytes per sample, or 15.82/31.64/63.28 MiB at 1080p. H07 traces the actor only where the field is certified clear over the whole cap or fully faded. Joint tracing needs H08. A population count suffices only for uniform binary weights. Tinted transmission needs throughput per direction.
3. **Offline reference.** Start with the [solar strip](../../research/native-shadows-2026-12-11/production-techniques.md#solar-chords), then opaque upstream triangles in a receiver-centered slope disc. Clip against the forward cone before perspective division, or send triangles crossing the receiver plane to independent rays. Sweep interval boundaries with separate active counts for actor and field. Integrate with `du dv/(1+u²+v²)^(3/2)` and the [per-lobe integrand](lighting.md#one-direct-light-evaluation). Actor coverage gives zero, field-only gives f, neither gives one, before strength w. Subdivide at silhouette extrema, crossings, horizon and disc edges. Use a second line orientation and adaptive rays to find missed slivers. Reject unresolved topology or an unconverged reference.

**Exit for Q41–Q45.** Use the [paired campaign and pilot criteria](#comparison-design) on held-out approach, taxi, 20 m overflight, fast yaw and terrain crest. Freeze changes one by one. Publish a rejection with its tape. Reopen a technique only for a new device, field or recorded failure.

## Reference, metrics and pilot tests

- **Brute geometry.** Same draw order and projection with all eligible casters. No missed blockers outside declared edge tolerance. Track IDs, invalidation, extent and layers, because an image can hide a generation error.
- **Independent lighting.** Rebuild the primary hit in float64 on full triangles, including the receiving actor. Offset by a geometric normal bounded by transform and intersection error. For a uniform disc of half-angle α use `cosθ=1−u(1−cos α)`, `φ=2πv` with stratified u,v. Sweep 64/256/1024 rays and show convergence before judging. Nested rules that agree are not enough. Use crops: 1080p × 256 is 530,841,600 primary visibility rays.
- **Geometry.** False lit and blocked rates, silhouette IoU per part, missing thin parts, p95 boundary distance, signed gap error and 10–90% edge width. Measure the gap along the light projection at the actual lift. Report the worst frame beside medians.
- **Radiance.** Save unclipped linear direct diffuse, direct specular, sky, emission, geometric visibility, cloud and final color. A lit patch keeps its direct energy when shadows toggle without a blocker. At V=0, w=1 only the covered direct term goes. Set tolerances from numeric format and A/A noise first.
- **Time.** With `e_t=V_test−V_ref` keep signed mean, mean absolute and maximum error per track. Reproject by receiver ID, pose and depth. Report p95 `abs(e_t−warp(e_prev))`, ghost energy, longest error streak, and disoccluded and invalid fractions. Reset on cuts. Watch aligned full-speed video. FLIP is a supplement.
- **Decision.** Freeze tolerances per region before running B. Every registered negative control must fail. No new floating, missing, doubled, leaking or stale shadow, and no worse thin-feature or temporal score beyond repeat noise. An optimization needs ≥5% on the affected complete workload beyond paired variation, or removal of a named reproducible hitch or memory defect. A typical-speed claim follows [F1–F3](math.md#f--confirm-or-roll-back). Blind the order for pilot landings, flare timing, orientation and gate passes. No proxy metric proves pilot preference.

## Trace and release contract

**Trace.** Keep build and shader hashes, asset IDs, device, driver, backend, settings, dependency scan, interval, thermal and power state, monitors and exclusions. Join events by accepted key, ordinal and epoch. Key render samples by frame and view, and link them to input, submission and display IDs. Record executed mode, light source, splits, pitches, z ranges, clamps, face grants, culled and submitted counts, generations, dirty reason, bytes and CPU stage times. Debug views show map IDs, footprint, depth, bias, caster ID and age.

**Timers.** Use delayed, availability-checked timestamps. On Vulkan record queue, valid bits and period, and use a modular difference for intervals shorter than one wrap. Zero valid bits means unavailable. On Metal resolve counters after completion and calibrate clocks. Do not add overlapping stages. Report requested bytes, physical high water, slack and pending retirement separately.

**Release.** A clean package, a launch with no engine present, settings migration, staged rollback, teardown, and a list of platforms and omitted features. Keep the original build for rollback until parity is shown. Remove old engine shadow code only in a separate reviewed change. Nothing here authorizes a production rollout.
