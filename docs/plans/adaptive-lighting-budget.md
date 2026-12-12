# Adaptive scene lighting budget — semantic importance, raster scalability and optional ray tracing

**Proposed for `feature/toy-parachute-drop` · December 12, 2026.** [Source audit and pressure tests](../research/lighting-budget-2026-12-12.md) cover [f192d36](https://github.com/bultodepapas/OpenRCsimulator/commit/f192d36810f270e2501c55b7e10ec90b5fe16c59), [main 27b62dd](https://github.com/bultodepapas/OpenRCsimulator/commit/27b62dd0dc9f4813fcf2a13852581ad9e619c2e2) and the pinned Godot 4.8-beta2 renderer. The initial proposal used main 21457b0 and branch 66edba1. Only synthetic checks have run for this revision. Implementation, rendered qualification and device budgets are open.

**Owners.** FW manages shared scene allocation. FW-RGB, vehicle and scenery owners supply fixtures. VQ owns rendering costs, UI owns preferences and VQ-RT owns traced visibility. LB-00…10 remain provisional in the [track registry](../TRACKS.md). [ROADMAP](../../ROADMAP.md) sets priority. Coordinate with [raster local lighting](raster-local-lighting.md), [aircraft lighting](../AIRCRAFT-LIGHTING.md), [automatic graphics](automatic-graphics.md), [optional ray tracing](optional-ray-tracing.md) and [toy lighting](toy-parachute-drop.md#127-native-first-performance-shared-world-grants-and-accessibility).

[Execution order](#execution-order) · [Resource accounting](#resource-accounting) · [Publication](#63-temporal-stability-grants-and-publication) · [Pilot and device tests](#acceptance-flights) · [Reproducer](../research/lighting-budget-2026-12-12.md#reproduce)

## 1. Executive decision

**First prove a night approach at the Club.** Keep both landing beams on the turf, distinguish red and green on opposite sides of a runway stake, then switch the field off and back on. Activate fitted navigation lights, add two shelters, pan across the threshold and repeat in reverse. Watch which receiver loses light, what the eye adapts to and whether anything flashes during the handoff. Keep the installed Legacy route available until this works.

Managed assigns a semantic class from 1 (essential) to 5 (extra detail) to each fixture and separately budgets its representations per world. The player’s level expands eligibility. It does not promise a count, grant, power increase or extra shadow. Compare the same pilot view at each level before exposing a higher default.

Separate five concerns: installed physical fixture, emissive optical representation, direct raster illumination, shadow/occlusion quality, and optional decorative VFX. A low-end system can retain a readable runway, aircraft LEDs and distant city silhouettes with inexpensive emissive or painted representations, without instantiating a real light for every bulb. A strong GPU can admit more actual local illumination and shadows where they visibly matter.

The semantic taxonomy is shared with optional ray tracing; actual raster admission and RT ray-query allocation are independent. Raster remains fully functional on Compatibility/OpenGL, Mobile/Metal and Forward+ without ray tracing. Do not turn on RT automatically, assume a second physical GPU, or rely on RT hardware to solve ordinary light budgets.

**First deliverable.** Reproduce the [nine-spot case](../research/lighting-budget-2026-12-12.md#the-club-at-night) and the revoke callback in §6.3. Run the candidate policy in observation mode with zero writes. Compare its decisions with the actual light nodes and receiver pixels. Migrate one tested group of interacting owners at a time. Never raise the engine limit to paper over a missing lamp.

## 2. Current source audit and constraints

These are the existing owners on the feature branch. Re-pin them at integration. In particular, [newer main](../research/lighting-budget-2026-12-12.md#integration-with-newer-main) divides one nominal landing output among accepted mounts and adds an approach test. Preserve those changes independently. Rerun Legacy images at the same commit before attributing a difference to Managed.

| Owner / source | Observed behavior | Design consequence |
| --- | --- | --- |
| [LightingSceneBudget](../../app/render/lighting/lighting_scene_budget.gd) | Per World3D. Separate 0/2/4 spill and VFX pools. A fitted Standard owner gets the third spill only when it won both basic slots and requested more. Separate Standard/High strobe. 128 owners, two ordinary requests per category per owner, up to four fitted spills requested. | Retain exact Legacy arithmetic. Verify revocation under reentry. Scalar grants cannot identify a changed light type or receiver. |
| [LightingVfx](../../app/render/lighting/lighting_vfx.gd) and [wash](../../app/render/lighting/lamp_wash.gd) | Tip and discrete strobe spots, fitted strip spot or alternative strip omni, wash omni. Some co-located dies share a source. | Count native outputs after merging eligible contributors. Retain separate VFX, flash accessibility and shadow policy. |
| [Aircraft rig](../../app/render/lighting/aircraft_lighting_rig_3d.gd) / [NightKit](../../app/render/world/aircraft_lights.gd) | Lens, strips, lamps, landing beams, mode gating, accepted time and per-material write limits. Not all direct lights are governed by decorative grants. | Register logical fixtures including protected landing/navigation transport and independent visual markers. Preserve ALL/NAV/OFF and hardware installation. |
| [FieldLights](../../app/render/world/field_lights.gd) | MAX_FLOODS=4, MAX_SPOTS=6; two Compatibility spot slots reserved for paired aircraft landing lamps. Native spots and pilot-station omni constructed separately. | Preserve protected receiver overlap; migrate via explicit grants only after test proof. No global raise of engine per-object limits as a shortcut. |
| [AirfieldLighting](../../app/render/landscape_upgrade/airfield_lighting.gd), [club](../../app/render/landscape_upgrade/club_fixtures.gd) and [campfire](../../app/render/world/campfire.gd) | One edge omni **or** two opposed threshold spots. Two veranda omnis per eligible pavilion, up to two pavilions. Club can add four work spots and a flag omni. Fire has an independent omni. | Include internal and late-created nodes. Preserve edge paint on denial. Keep threshold colors separate. Respect parent damage and field controls. |
| [RegionalLighting](../../app/render/landscape_upgrade/regional_lighting.gd) | Batched regional windows, beacons, pools, fixtures grouped in 600 m cells. | Keep cheap existing representation and spatial chunking. Do not convert every window, house or road marker into Light3D. |
| [World](../../app/render/world/world.gd) | Builds the field and caches center illumination. Exposure also samples target illumination and ground share. | Track field power and accepted transport revisions together. Refresh both eye terms. Keep inactive preview and live worlds isolated. |
| [ShadowSettings](../../app/render/shadow_settings.gd) | Directional shadow technique/quality/distance/cue policy; casting sun resolution. | Keep directional source and shadow ownership independent. Tag sun/moon essential, do not create a second directional light just for classification. |
| [Raster-local plan](raster-local-lighting.md) | Verified lens/direct receiver differences on Compatibility and software Forward+, Intel UHD 630 fixture evidence, incomplete field overlap/frame qualification. | Baseline actual fixture receipts; preserve physical receiver semantics and establish scene-wide performance evidence separately. |
| [AutoGraphicsPolicy](../../app/render/auto_graphics_policy.gd), [GpuCapability](../../app/render/gpu_capability.gd), [AutoGraphicsReport](../../app/render/auto_graphics_report.gd) | Offline adapter speed/VRAM estimates, renderer/platform/output rules; lightweight explicit low aircraft lighting, maximum profile high. | Extend existing pure policy and report; no duplicate GPU database or brand-only classification. |
| [AutoCalibration](../../app/render/auto_calibration.gd) | Format 4, 10 s warmup, 20 s sample, 300 GPU samples can complete a result with sparse CPU or interval input. | Preserve timing ownership. Require the additional promotion proof below, including representative night work. |
| [DisplayPreferences](../../app/app_state/display_preferences.gd) | persisted aircraft lighting quality low/standard/high, show VFX, reduced flashes; GPU_MANAGED_KEYS, Keep/Revert/Restore, RT keys. | Add validated scene-light policy with explicit ownership and versioned migration; retain aircraft artistic/effect preferences. |
| [RT light selection](../../app/render/ray_tracing/light_selection.gd) | MAX_LIGHTS=8, LANDING/SPILL/FIELD, field radius 60 m, reserve up to three spill after landing, inverse-square-like contribution, 25% hysteresis, stable IDs; packs position and stop distance. | Reuse proven ranking ideas and eventual common descriptors; preserve RT selection and current patch ABI. No automatic expansion to all raster lights. |
| [RT controller](../../app/render/ray_tracing/controller.gd), [RT settings](../../app/render/ray_tracing/settings.gd), [RT capabilities](../../app/render/ray_tracing/capabilities.gd) | controller calls openrc_rt_set_lights; current settings delivered modes empty, opt-in admission requires effective Forward+, device capability, applicable activity and self-test. | Do not claim player RT already delivered. Share metadata only through reviewed adapter; feature-off no RT work, no engine patch required for raster. |
| [RT N1 evidence](../research/ray-tracing/VQ-RT-N1/README.md) | One RTX 3060 Ti Vulkan night capture, landing lamp plus six field floods, patch 0002 eight positions, four samples; LED spill, cost and motion still open in record. Later source FW-95 adds contribution ranking. | Keep current tested hard bound until RT-N2 independently qualifies more. Existing capture is not proof of all lights or performance. |
| [RT plan](optional-ray-tracing.md) | Hybrid tier 1–7, conditional top tier; RTX 3060 Ti→3090→top NVIDIA, current path-tracer fork trial stopped; off default and ordinary fallback. Windows/Linux patched lane, separate NVIDIA combination. | Respect current hybrid plan and evidence, not a new path tracer or multi-GPU requirement. |
| [TPD-N](toy-parachute-drop.md#12-night-flight-autonomous-toy-lighting-and-optional-show-effects-tpd-n) | proposed autonomous markers, uplights and sparkles using current spare grants. | Future toy light adapter uses the shared registry when admitted; keep current bounded adapter until migration complete. |

Remaining source census: fixed-wing stock/configured/Creator and AI companions; helicopter, FPV, airship, road vehicles and race gates; field/legacy/imported scenery, club, campfire, lightning, runway, buildings and regional markers; Home, Workshop, magnifier and replay. Confirm every Light3D/RenderingServer light construction, shader-based emitter, shadow-only source and RT candidate before claiming full coverage. Search .gd, .tscn, .tres, native and generated scene sources; distinguish source descriptions from actual runtime instances. Do not count emissive meshes as native lights.

**Audit method.** Compare declarations, owner receipts, a diagnostic `get_children(true)` walk and native instance handles. Repeat after lazy births, damage, field reload and teardown. Deduplicate by live physical instance within the world generation. Record separately resident, submitted, actually enabled in tree, nonzero radiance, potential pairs and measured receiver deltas. A node at zero energy may still occupy native lists. Reclaim capacity only after an effective hide/unpair or proof from the relevant backend. Keep the census out of the production frame loop.

## 3. Importance taxonomy: five stable tags

Use enum LIGHT_CLASS_1…5 and semantic role; lower number is more important. Class is an authored policy, not computed merely from distance. The same type of fixture may have different classes depending on its role. A remote decorative aircraft RGB strip must not outrank a critical runway marker simply because it belongs to an aircraft. Every source, including emissive-only features, gets one canonical logical ID and class. A fixture may expose multiple representation candidates with distinct costs and requiredness; avoid double-counting a lamp and its halo as two logical fixtures.

| Tag | UI label | Examples / default classification | Minimum representation |
| --- | --- | --- | --- |
| 1 | Essential | Existing active sun/moon directional source and sky lighting; active pilot vehicle navigation/position/landing lights, essential brake/headlamp and critical race gate or approach/runway orientation markers; safety/readability cues including active lightning only when its existing weather event requires it | Preserve required optical cues; actual directional source follows world, paired primary local beams get protected direct-light reservation where supported. No mandatory shadow maps or VFX. |
| 2 | Nearby / functional | Nearby field floods, pilot station, windsock and club functional lights; nearby other vehicle navigation; active toy parachute locator, local functional ground lights, selected local runway spill | Emission/painted fallback when direct grant unavailable; useful direct receivers receive priority within class. |
| 3 | Scene detail | Club veranda/shelter ambient fixtures, relevant nearby houses/street lamps, parked vehicles, companion decorative sources, toy canopy uplight | Cheap local glow or painted pools where admitted; direct light only when contribution justifies cost. |
| 4 | Decorative | Aircraft nonessential RGB strips and their wash, canopy rim accents, signage, campsite atmosphere, secondary regional architecture, decorative projected spill | Emissive or batched detail; expensive transport/shadows optional. |
| 5 | Extra / showcase | Distant detailed facade/road lighting enhancements, festival decorative sparkle, extra ambient accent lamps, optional showcase lights or high-detail regional refinements | Optional visual layer; no mandatory direct light. |

Distant navigation and obstruction markers can remain class 1 or 2 according to role; a nearby decorative source remains class 4. Distance influences allocation within eligible classes, not authored class. Distant city silhouette may be class 3 cheap representation while extra direct light for the same logical fixture has min_detail_level 5. A visible aircraft navigation lens is class 1, decorative strip class 4, and the aircraft's optional firework VFX class 5. Preserve authored lamp power and existing ALL/NAV/OFF semantics. User OFF, daylight gating, uninstalled hardware and accessibility restrictions remain authoritative; class 1 never forces switched-off lights on. Sun and moon follow existing TOD/exposure/ShadowSettings and share the existing directional node where applicable. Do not conflate sky radiance, physical directional source and shadows.

**Representation thresholds.** Keep passive hardware, ground marks and collision geometry independent of quality. An active, installed approach marker can have a class-1 optical face and level-2 transport. Start the same way for navigation lenses and direct tip spill. Landing transport starts at 1. Decorative strips start at 4. Preserve the separately powered toy contract below. If capacity cannot serve a required cue, retain the minimum optical fallback, issue a specific diagnostic and block qualification for any missing required direct receiver.

**One set of ceilings.** Aircraft quality limits the requests an owner can make. Scene detail filters them further. The [raster-local proposal](raster-local-lighting.md) to try one Low spill or two tip slots plus two/four decorative slots is an alternative experiment. Compare it against Legacy and Managed on the same tape. Never add its slots to a world cap or borrow the fitted supplement twice. Gate the existing Standard ALL red, green and blue test unchanged on Legacy and on a Managed fixture with eligible strip, admitted hardware and sufficient capacity. Label intentionally excluded strip cases separately.

**Toys · LB-08c.** Preserve one small steady optical point on an installed, powered locator even at level 1 as the minimum orientation cue. Keep the normal class-2 pattern and halo, level-3 canopy glow and optional spot, level-4 rim and level-5 sparkle subject to their own gates. No invented lens on a dark toy. Respect [TPD-N’s family ceilings](toy-parachute-drop.md#127-native-first-performance-shared-world-grants-and-accessibility) inside shared budgets. New uplights use spare capacity after protected groups and never receive a fitted supplement. No allocation through both adapters.

## 4. Player settings, Automatic and optional budgeting

Add Settings > Graphics > Lighting detail: Automatic, 1 Essential, 2 Nearby, 3 Balanced, 4 Detailed, 5 Maximum. A separate advanced Budget policy: Managed (recommended), Legacy (migration/recovery), Unrestricted (experimental/manual, gated after qualification). Unrestricted disables discretionary scheduler caps only, respects selected class ceiling (set 5 for all classes), hard renderer/device constraints, safety limits, activity and quality switches, visibility/culling and accessibility. Never instantiate unlimited lights or override driver limits. Legacy reproduces the old policy, not the same as Unrestricted. During rollout default existing users to Legacy or equivalent behavior until managed parity evidence; after approval new installs default Managed + Automatic. Add localized explanatory text: "Controls which lights and how much dynamic illumination is used. Does not enable ray tracing."

Keep current Aircraft lighting quality, Show effects, Reduce flashes, shadow quality, field night activation and RT quality independent. Avoid conflicting knobs: existing aircraft lighting quality remains artistic/effect granularity and initially a compatibility input to the allocator; later remove redundant allocation-only semantics via explicit migration, not silently. Manual per-light profile brightness/pattern is still the aircraft/Workshop owner. Level 5 does not override a user-disabled lamp or effect. Level 1 does not turn off core world illumination.

**Settings transaction.** Store `lighting_detail_mode` (auto/manual), last valid manual `lighting_detail_level` (integer 1–5) and `lighting_budget_policy` (legacy/managed/unrestricted) with explicit ownership. Keep writes the choice even if it equals today’s recommendation. Bypass equality-based inference in [DisplayPreferences](../../app/app_state/display_preferences.gd) for this key. Revert and Close restore policy, live grants, manual memory and pending Auto work as one transaction. Restore selects Auto and the approved rollout policy. If an old experimental request cannot run, preserve intent and display the effective policy and reason. Keep future formats read-only, validate fields independently and roll back failed saves. Test Home, paused and live change, restart, adapter swap, unsupported route, crash recovery and same-value Keep. Never rewrite a Workshop build, enable RT or require a restart for detail alone.

Automatic initial policy uses existing actual renderer, normalized GPU identity, relative estimate, adapter type, VRAM confidence, output/internal resolution, refresh/frame target, current renderer settings, known calibrated evidence and platform. A GPU name or memory alone is insufficient. Proposed seed tiers for testing, not shipping thresholds:

| Class | Initial candidate | Notes |
| --- | --- | --- |
| Software / unknown / very weak Compatibility (e.g. UHD 630) | 1 | May try 2 only after qualified night headroom; preserve core cues. |
| Typical integrated, older discrete, low power Mobile | 2 | M1 at Retina measured separately; not automatically treated as low end by integrated flag. |
| Moderate discrete / capable measured integrated | 3 | Balanced near-field transport. |
| Strong Forward+ discrete | 4 | More local detail and optional shadow grants. |
| High-end measured Forward+ | 5 | Only after representative resolution and night workload headroom. |

These are proposals to fit into existing GPU capability decision, not claims that every GPU in a class achieves target FPS. Manual levels remain selectable subject to hard safety caps. On unsupported renderer or unknown facts, conservative effective transport and clear reason. Automatic selection never enables RT, and switching RT On does not silently change manual raster detail.

**Static recommendations first.** Keep one timing owner under [Automatic graphics](automatic-graphics.md). Finish A5-R2/R3 before allowing upward lighting changes. For each representative night workload require at least 300 fresh valid measurements **in each** of GPU, render CPU and frame interval. Keep the 50 ms separate-thread polling throttle. Unknown workload, insufficient samples, subviewport activity during any sampled frame, CPU pressure, stale cached values or a changed cap block promotion. Test 300 GPU readings with 299 CPU or 299 interval readings. Repeat with a single active inset frame, missing MSAA, stale night data or same-value manual Keep. These cases must not cause an automatic raise. Preserve a supported defensive downshift or veto without turning expiration into an upgrade.

Use the same workload identity for measurement, cache lookup, async completion and retry. Include build, renderer, adapter, output/drawable/internal sizes, MSAA, scale, target and sync, field/activity, day/dusk/night, camera and active views, shadows/effects, policy version, measured tier and a bounded pressure class. Keep raw counts as evidence. Extend the existing writer with a separately versioned lighting record. Never erase unrelated format-4 results. Drop a late completion after settings, generation or workload changes. Invalidating evidence retains the last safe applied state.

**Optional LB-06c trial.** After static qualification, test one step down after 5 s of sustained misses, one step up after 20 s of clean CPU/GPU headroom and a 10 s cooldown. Use one controller with dynamic resolution and scene quality. Freeze other actuators during a trial, discard mixed windows and log the owner. Manual detail stays fixed. Disable adaptation in deterministic captures unless specifically under test. These are test windows only.

## 5. Architecture and source contract

Proposed code names, not present APIs. Extend or replace existing coordinator under app/render/lighting/ after profiling; avoid a parallel permanent manager. Keep an adapter so legacy callers operate with current behavior while migrating.

- LightDescriptor uses a replay-stable logical key (owner, installation slot, fixture). Append a representation ID for an assignment. Multiple optical and direct outputs can refer to one fixture. One emitter shared by several eligible contributors has a single physical binding key and retains their individual logical IDs. Runtime world generation, registration nonce, request revision, view revision and binding epoch protect delivery only. Never sort by instance ID, pool index or path. Define role, class, level thresholds, source type (directional, spot, omni, area, optical, painted or effect), group, dependencies, range, cone, receiver and caster masks, conservative bounds, radiometric provenance, shadow capability, fallback and optional traced-stop metadata. Reject duplicate keys, nonfinite inputs and invalid ranges. Supply dynamic pose, power, colors, damage, readiness and active views in detached snapshots.
- LightRegistry: one per World3D, stable IDs and explicit registration/unregistration, world generation and weak owner validation, isolated preview registry. Candidate snapshot is detached. No repeated scene-tree census in hot path; initial migration census may run only for audit. World teardown, failed reload, stale IDs and context replacement are explicit.
- LightPolicy: pure renderer/profile/level resolver and deterministic selection over descriptors + admitted active views/receivers + resource caps. Existing allocator becomes compatibility facade/owner, not competing authority. Return grants by ID with representation and denial reason. No physics callbacks, IO, scene operations or GPU resource creation in policy.
- Raster backend uses Godot’s existing native light resources. Pool lazily within a measured resident cap. Disable emission, visibility and shadows and clear old binding metadata before reuse. Keep dormant resources separately accounted, bound cache retention and drain on teardown. A retained resource is never evidence of a grant.
- Optional RT adapter consumes only qualified physical assignments after publication. Preserve the current traced representation until the migration in §7 passes.
- Diagnostics: snapshot of logical candidates by class and representation, granted direct omni/spot counts, shadow grants, fallback counts, VFX grants, estimated/observed overlap, budgets, renderer caps, effective settings, RT candidates/accepted and denial reasons; expose through existing debug/report tools, no per-frame disk writes.

Do not create one Godot node per logical regional light, or allocate a dictionary per candidate per frame. Keep static regional descriptors in existing cell/batch data; enumerate only relevant chunks and separate cheap batch representations from real transport candidates. Dynamic aircraft and toys update transforms via their existing presenters; static source selection only dirtied by camera/receiver/activation change. Use cached arrays, stable keys, reusable buffers and bounded dirty queues. GDScript pure policy for testability and orchestration; prefer native Godot rendering operations. C++ hot-path migration only if profiling shows selection/culling cost and native implementation preserves correctness; never touch native aircraft physics ABI for a graphics setting. Thread only detached data and use main-thread resource publication.

## 6. Budget model: independent resource dimensions

A count alone is insufficient: one wide shadowed omni over many receivers can cost more than many tiny emissive points. Native renderers have different constraints. Track independently: active direct omni, active direct spot, conservative overlapping lights per receiver/cluster, screen coverage/estimated shading work, local shadow atlas slots/updates, native light resources/memory, emissive instance/draw budgets, VFX anchors/particles, and RT rays/acceleration memory separately. Directional light/shadow budgets stay in existing owner; no local slot for sun/moon. Preserve existing global visual quality allowance (see VQ plan) rather than granting each new feature a separate allowance.

### 6.1 Provisional starting caps for qualification, not performance claims

Research refinement: [section 12.3](#123-shadow-cost-refinement-supersedes-count-only-policy-in-section-61) adds independent shadow cost dimensions. The table's shadow counts are safety ceilings only.

These are trial ceilings for **simultaneously active positional lights per world**. Candidate requests may exceed them. Count protected and still-unconverted transport inside the ceiling. The lower applicable backend, receiver or workload bound always wins. Start new area-light grants at zero. Directional, optical and batched sources use separate accounting. Record effective limits on the actual package before changing defaults.

| Detail | Compatibility low-end (omni/spot) | Mobile (omni/spot) | Forward+ (omni/spot) | Local shadowed source cap C/M/F+ |
| --- | --- | --- | --- | --- |
| 1 | 2 / 2 | 2 / 2 | 4 / 4 | 0 / 0 / 0 |
| 2 | 4 / 4 | 6 / 6 | 8 / 8 | 0 / 0 / 1 |
| 3 | 6 / 6 | 10 / 10 | 16 / 16 | 0 / 1 / 2 |
| 4 | 8 / 8 | 16 / 16 | 32 / 32 | 0 / 2 / 4 |
| 5 | 12 / 12 | 24 / 24 | 64 / 64 | 1 / 3 / 8 |

Eight is a typical paired-path mesh limit **per light type**, not a cap on all light types combined. Twelve world spots can coexist only when every affected mesh and view remains within its limits. On one mesh, at the proposed Compatibility ceiling of 12, two landing spots plus two threshold spots leave at most four other spots if the effective mesh cap is eight. At level 1 the pair can consume the full two. Verify every other source before spending the remainder. A Compatibility shadow ceiling of one never overrides the [aircraft spill exclusion](../../app/render/lighting/lighting_vfx.gd).

### Resource accounting

Use [the pinned renderer audit](../research/lighting-budget-2026-12-12.md#what-the-engine-limits-mean) to seed the integration tests. Capture method, driver, package, overrides and any observed lower bound. Missing facts block discretionary increases. Keep the last qualified route or Legacy until protected headroom is established.

| Scope | What consumes capacity | When to reject |
| --- | --- | --- |
| World and native pool | One unit per live physical emitter of its own type, one charge per instance across shared views. Track residents separately. | A populated Legacy route already exceeds the envelope, duplicate owner, unknown type or insufficient pool. |
| Geometry on Compatibility and Mobile | Conservatively count overlapping, potentially paired instances by type against every affected geometry. Track the initial mask-qualified set separately from the dirty-loop recheck and final pairs. | Pairing or the earlier candidate list might overflow. A cone missing the pilot’s chosen pixel does not prove a free pair. |
| Each actual view | Charge a relevant light once per view. Record main, inset and other active passes. Preview has its own world where isolated. | Any participating view fails a type limit. Extra views add rendering cost even with the same grant. |
| Forward+ | Track the inspected per-type storage and cluster bounds plus shading work. Include probes and decals in cost and memory. | Any occupied type, frame or memory limit binds. Do not subtract decals one-for-one from spot slots. |
| Additional work | Separate optical batches, local shadow residence, updates, casters, VFX anchors, active particles and optional traced subset. | Drop optional work independently. Preserve a direct light when only its shadow fails. |

For each scope and resource compute `remaining = effective_cap − fixed_external_usage − committed_usage`. Count one emitter in exactly one of the latter two terms. A protected reservation becomes committed usage **once**. For a group, sum the members’ actual costs at every intersected scope, check all components before mutating any and record the limiting scope and resource on refusal. Use different masks per member when needed. A blocked candidate does not end the scan. If the Legacy subset alone cannot fit, keep that interacting set on its last valid route and prohibit new discretionary work there. Never publish negative capacity as a successful Managed frame.

### 6.2 Renderer-aware relevance and cost

Determine availability from installation, switches, damage, day/night state, accessibility and activity. Select the allowed optical faces first. Build direct candidates from powered contributors after optical filtering and authorized coalescing. A decorative die excluded by level cannot ride on a permitted die. Include visible receivers reached from outside the view. Use a conservative spatial query for pairing pressure even when the contribution score is low. Track emitter visibility, receiver influence and shadow casters separately.

**Protected groups.** Reserve the active vehicle’s eligible landing group first. One installed and eligible mount is a valid single. When two are eligible, admit both or neither. Keep each actual aperture’s calibrated energy through gear occlusion, power transitions and denial. Never redirect the other half’s power. For a capacity failure retain distinct eligible lens optics, report lost direct coverage and block promotion on that route. A runway threshold is a separate all-or-none opposed pair with class-1 optics and level-2 direct eligibility. Give it priority over discretionary field spots in the threshold approach trial. Preserve both optical faces on denial. Repeat for eligible vehicle roles in their own activities.

**Conserve shared views.** The [aircraft inset](../../app/render/camera/magnifier.gd) shows the tagged carrier over sky. Check before and after late internal lights appear. Record the camera layer, light visibility layer, receiver and caster masks independently. Verify lit receiver pixels, including potential shared-world spill on the carrier. Never tag detached toys or scenery just to match the main camera. No extra toy grant, light, halo, audio or RT candidate for this inset. A camera change cannot alter a physical command, lamp switch or phase.

Use existing RT contribution as precedent: luminance-weighted energy * range window * cone factor / max(distance, d_min)^2. For raster use a validated conservative receiver-distance proxy, projected influence area and receiver relevance, not arbitrary one-point score presented as photometry. Define bounded cost score from projected pixels × overlapping receiver estimate × representation/shadow work, calibrated per renderer. Separate directional, local shadow and VFX dimensions. Rank lexicographically by class for initial policy; reserve essential sources first and consider measured contribution/cost within class, allowing unused slots to fall through to lower classes. Do not use only distance to camera; close source behind terrain may be irrelevant and a source outside camera can light a visible wing. Do not mix physically unrelated brightness units; convert known linear energy or use bounded authored category score with provenance. Document deterministic tie-break by stable ID; no scene insertion order or frame randomness.

**Worked example.** Use [the published fixture](../research/lighting-budget-2026-12-12.md#reproduce) with one shared mesh. After landing, navigation and the threshold take two spots each, the mesh can accept two more spots at a cap of eight. A third field contribution could still fit on an independent receiver if the world and all relevant views allow it. Rank eligible groups by protected role, class, a documented quantized contribution/cost bucket and stable key. Limit history bonuses to feasible peers of equal class and protection. Never let a forced minimum bypass OFF.

### 6.3 Temporal stability, grants and publication

**Recheck hard constraints before presentation.** Update transforms and owner energy on the current presentation sample. A 5–10 Hz static ranking refresh is only an experiment for discretionary ordering. Motion across receiver bounds, grants, masks, views, releases, damage, switches, reduced flashes, disposal and quality changes invalidate affected feasibility immediately. Bound dirty queues. On overflow withhold uncertain grants, issue a diagnostic and rebuild from the bounded active set. A 0.5 s dwell and 15–25% replacement margin may stabilize legal peer swaps. Expire immediately on invalidation. Use accepted visual time or the isolated preview clock. Never use shader `TIME` or feed policy back to physics.

1. **Freeze.** Snapshot applied assignments plus world, policy, view, binding and request revisions. Use the stable logical source and actual native type, pose ownership and receiver footprint. Compare identity even when scalar counts match.
2. **Prepare.** Produce a detached target. Preflight owner liveness, capacity and inactive resources. No owner calls from a worker. If preflight fails, retain only still-valid previous assignments. Never delay an explicit OFF.
3. **Reduce.** On the main thread revoke obsolete bindings and dependent shadows first. Revalidate membership, nonce and revisions before every write and again after callbacks. Count any unconfirmed removal as occupied until the backend proves it disabled or destroyed. Treat an absent callback as a failure.
4. **Reconcile.** A callback mutation invalidates affected increases. Queue changes instead of publishing recursively. If the bounded retry budget runs out, retain safe optics, suppress discretionary additions, report the failed generation and retry from fresh state. Never reinsert a departed owner from an old ranked array.
5. **Increase and seal.** Apply verified groups together before render submission. Keep partial preparation invisible. Expose one immutable receipt of actual assignments, optical fallbacks and affected caches. Reject stale worker results. Do not publish a desired grant as applied. Prevent simultaneous outgoing and incoming direct costs during fades.

**First failure injection · LB-02d.** Extend [the owner tests](../../app/tests/test_lighting_scene_budget.gd). High → Low with two owners granted two each. From A’s revoke callback unregister B while B stays alive. Repeat with immediate re-registration under the same object. B’s original request must never return on High. Test mixed spill decrease and effect increase, same-count omni → spot, stale binding reuse, owner death, repeated churn past four passes and failed reload. Verify intermediate native visibility and final membership. [The source audit](../research/lighting-budget-2026-12-12.md#four-integration-failures-to-try-first) explains the stale write risk.

**Effects under contention.** Record requested births, accepted anchors, live residuals, capacity, submitted instances and actual draws separately. Keep residuals bounded as grants change. Drop denied one-shot cues permanently. In a mixed spill-down/effect-up transition, test a disabled effect, a previous particle still alive, a new toy cue and a single pending flash. No stale burst after re-enable or extra flash slot for a newly visible source.

**Fallback.** Drop optional shadows first. If direct transport fails, use an approved localized material or painted pool, then the allowed optical face. Drop optional detail last where affordable. Never add painted spill at full strength over its direct replacement. Keep powered-down hardware passive. Optical work still consumes batches, draws and fill rate.

### Field handoff and exposure

- Keep the edge/threshold selection as owner intent. Derive the effective native binding from that intent **and** the grant revision. Only an admitted edge suppresses its painted counterpart. On denial, departure or a change to threshold, reset `direct_index = -1` and `direct_mix = 0`. On regrant restore only that edge and fade. Invalidate [the marker cache](../../app/render/landscape_upgrade/airfield_lighting.gd) even if target, fade and energy are unchanged.
- In Managed, build one revisioned set of actual field contributions for [World](../../app/render/world/world.gd). Use authored pre-display flood inputs with activation applied once. Compute both target and runway-center terms from that set. Retain the center cache until membership or a relevant input changes. Refresh the target as it moves. A painted fallback contributes only with a validated equivalent. No hidden flood or duplicated contribution. Keep Legacy metering and fixed-SDR behavior intact. Never score a proposal using its own post-exposure output.
- During a change stage candidate transport and matching metering together. Feed the eye only from the accepted publication, then use the existing adaptation clock and display caps. If owner ordering requires the previous sealed revision, keep both terms on that revision and measure the transition. Test long stationary holds for pumping after one flood is denied, then pan from ground to horizon, pause and restore.
- Update [club shadow bindings](../../app/render/landscape_upgrade/club_fixtures.gd) on grant-only and parent-damage changes. Combine the union of required casters before calling the shared [fixture owner](../../app/render/shadow_field_policy.gd). Removing one light must preserve every caster still needed elsewhere. Restore original caster flags on the last release.

## 7. Integration with ray tracing

**Current path.** Keep RT off by default. The inspected [main loop](../../app/main.gd) can suppress raster navigation and marker updates and drive a stock aircraft wash on the traced lane. A non-Creator trial can also select wash. The [controller](../../app/render/ray_tracing/controller.gd) scans periodically and can classify carried spots as landing lights. Retain that baseline in Legacy. Block the Managed traced combination until LB-08a/b/d qualify it. Ordinary Managed raster and LB-08c can ship independently.

**Proposed contract.** Freeze each eligible route’s actual representations before selecting visibility work. Retain the eight positional entries (position and stop), the current landing/spill/field ordering, three reserved spills, 60 m field radius and incumbent policy as the comparison. Require the existing device, renderer, activity, self-test, crash latch and native-shadow gates. Keep delivered modes and patch ABI unchanged.

**Identity checks for the proposed adapter**
- Pass accepted IDs, contributor roles, binding revision, final rendered positions and valid stop metadata. Never infer an aperture from node type or scene path alone. Invalidate on reuse, switch, grant or view change within the 120-frame scan window. Test a pooled tip reused as another role without freeing the node.
- For the position-only patch, check each proposed entry against **all** relevant live native sources, including unselected neighbors. Use the patch’s actual match comparison and rendered coordinates. Sweep below, at and above the controller’s documented 2 cm tolerance. Reject ambiguous matches from tracing while leaving raster intact. Opposed threshold beams at one origin are the first negative control.
- RT rank considers class 1–5, protected landing/navigation and estimated actual receiver contribution, ray count, shadow benefit, stop-distance geometry and per-pixel/caster coverage. Reuse existing contribution/rank code through a shared helper only if the existing N1 behavior and tests remain unchanged at baseline. Start with old 8-entry ABI and current light_samples 1/2/4 per light; never increase because raster admits more.
- Directional sun/moon remains in dedicated existing RT shadow seam, not a positional light entry. Keep native raster shadows for unsupported casters/vegetation per RT plan. No double-shadowing, disappearance of ordinary fallback, or change to feature-off image.
- Separate per-source samples, rays, acceleration memory and rebuild time from raster detail. On loss of eligibility, failed publication or RT shutdown, clear this adapter’s previously submitted entries once, release RT resources, restore the qualified ordinary representation set and verify no double wash, missing marker or delayed grant. Off creates no RT candidate list, buffers or acceleration work.
- Dedicated graphics card means **a discrete GPU with supported RT capabilities** in current plan, not a separate second GPU reserved for RT. No multi-adapter split, cross-GPU copies or assumption that RT cost is free. A discrete GPU can run either normal raster or qualified hybrid RT; ordinary raster works on integrated and discrete GPUs. Existing RTX 3060 Ti/3090/top-tier lanes remain owned by RT plan. Do not enable RT automatically.

Future experiments: stable engine-side light identity rather than position matching, per-cluster RT importance, separate ray budgets, sample scheduling and reuse. Require independent N2 evidence and ABI/patch review. No new engine fork for raster. Keep existing RT off byte-identical baseline and qualification gates; don't change N1 patch or delivered modes in this work. Link the proposed common registry back into VQ-RT only after owner review.

## 8. Migration and implementation phases

The 36 base subphases below and 14 refinements in §12.6 form one backlog with 11 gates. Each row is independently reviewable. Use the dependency order below.

| ID | Deliverable | Exit gate |
| --- | --- | --- |
| LB-00a | Pin current main, inspect scoped AGENTS, reconcile active FW/VQ/RT work | source map and branch-safe scope |
| LB-00b | Census every logical emitter/direct light/shadow/VFX, owner, world and runtime instance | inventory, missing tags and duplicate candidates |
| LB-00c | Capture existing raster/RT-off settings, receiver and performance baseline | frozen fixture identities and current known regressions |
| LB-00d | Independent adversarial review of taxonomy, overlap, settings and RT boundaries | approved design or blockers |
| LB-01a | Define strict descriptor schema, role taxonomy and 1–5 classes | examples and validator fixtures |
| LB-01b | Define representation ladder and protected role rules, passive hardware semantics | no class-1 forced power or shadow |
| LB-01c | Annotate source census with owners/classes and receiver groups | no name/distance-only inference |
| LB-02a | Build pure registry and stable identity, generation and world lifecycle | duplicate/stale/refused reload tests |
| LB-02b | Compatibility facade for existing LightingSceneBudget and legacy owners | old 0/2/4, fitted and strobe behavior retained in Legacy |
| LB-02c | Pure policy resource dimensions, hard limits and deterministic ranking | synthetic pressure/overlap/reservation tests |
| LB-02d | Revision-checked revocation, publication and acknowledgment | Reentrant unregister, stale rebind, missing acknowledgment and same-count swap preserve bounds |
| LB-03a | Migrate active fixed-wing landing/nav, decorative RGB and VFX descriptors | existing receiver, mode and profile identity checks |
| LB-03b | Migrate aircraft companions/rotor/airship/FPV as admitted, preserving vehicle roles | scoped fixture receipts, explicit unsupported routes |
| LB-03c | Migrate ground vehicle headlights/brake/race fixtures | road receiver and playback checks |
| LB-04a | Migrate field spots, edge/threshold, pilot station and both metering terms together | Paired pressure, paint recovery, fixed-eye and adapting-eye checks |
| LB-04b | Migrate club, veranda, campfire, windsock and local scenery | replace build-order choices only with evidence |
| LB-04c | Regional/imported light descriptors, spatial cells and batched fallback | bounded candidate set, no node per house |
| LB-04d | World/preview/teardown, time of day and directional coordination | world isolation, no leaked grants |
| LB-05a | Add validated Lighting detail and Budget policy settings | translations, manual/auto intent |
| LB-05b | Keep/Revert/Restore/migration and GPU ownership | old config/unknown future/manual same-value tests |
| LB-05c | Runtime effective-level/report and safe paused/home/flight application | reasons and requested vs effective values |
| LB-06a | Integrate existing GPU capability/automatic policy with conservative static seeds | synthetic decision boundary witnesses |
| LB-06b | Extend A5 evidence and retry identity to night and actual devices | No unknown, stale, sparse, mixed-view or day-only promotion. One timing lease |
| LB-06c | Optional live adaptation trial with one controller and hysteresis | stable frame pacing and manual override; defer if no measured benefit |
| LB-07a | Renderer-specific overlap and influence/cost model, capture actual cap values | offscreen emitter and shared large mesh tests |
| LB-07b | Native Godot resource pooling, lazy grants, dirty updates | no disabled work and bounded allocations |
| LB-07c | Profile culling/ranking and native migration decision | C++ only if justified; compare same workload |
| LB-07d | Shadow/VFX independent budgets, accessibility and view/magnifier coverage | existing FW-RGB regressions pass |
| LB-08a | RT adapter from active raster grants, preserve current selector/8-slot ABI | synthetic subset and stop metadata tests |
| LB-08b | Opt-in patched-lane qualification, RT Off and failure fallback | existing RT gates and no new off overhead |
| LB-08c | Toy locator, canopy, rim and effect adapter independent of RT | Powered locator floor, no inset duplication or supplement. Four toys preserve protected groups |
| LB-09a | Raster renderer and actual hardware matrix, night/day/scene contention | performance and receiver receipts |
| LB-09b | Stress tests: thousands logical emitters, multi-view, churn, repeated loads | bounded memory, grants, no missing cues |
| LB-09c | Independent visual/pilot/accessibility review and existing full affected suites | correct night visibility, no regressions |
| LB-10a | Staged rollout, Legacy escape hatch, documentation, rollback and release notes | approval before default Managed |
| LB-10b | Review unrestricted admission and future RT expansion separately | no speculative defaults or unlimited allocation |

### Execution order

| Step | Work in dependency order | Evidence required to move on |
| --- | --- | --- |
| 1. Freeze the baseline | LB-00a–f. Pin engine, package and main. Capture Legacy, current field masks, actual internal nodes, linear receiver patches and pilot tape. Start 04e census and 07a backend checks here. | No unknown overlapping owner, unmeasured limit labeled as measured or missing protected baseline on the first route. |
| 2. Write the contract | LB-01a–e, 02a/b. Specify groups, identities, typed costs, fallback and unconverted reservations. | Reject duplicate and unsupported roles. Match existing Low, fitted Standard, High, strobe and VFX receipts. |
| 3. Try to break the selector | LB-02c/e/f then 02d. Finish feasibility rules from 07a before publication. Start 07h diagnostics. Replay a detached snapshot, then observe live decisions with all writes disabled. | Match [synthetic cases](../research/lighting-budget-2026-12-12.md#reproduce), prove stale callback handling, explain every difference from the Legacy trace. Observation mode produces the original image. |
| 4. Ship a developer-only slice | LB-03a + 04a with 04d/e, 07b/d/e/f. Use the Stik, a paired installation, Club and one camera. Add shelter and inset contention next. | The first switchable slice accounts for **every** overlapping owner, including unmigrated ones. Pass approach, exposure, rollback, off and threshold tests before enabling any broader route. |
| 5. Expand one owner at a time | LB-03b/c, 04b/c, final 04d/e and 07a–h. Add other vehicles, imports, previews and regional cells. Compare reference selection, native options and dirty work on the same traces. | Per-route admission with reasoned fallback. Unmigrated reservations are bounded or the route stays Legacy. No dirty-frame spikes hidden by idle frames. |
| 6. Expose tested choices | LB-05a–c then 06a/b. Keep 06c experimental. Run 08c after the toy owner and spare capacity tests. Run 08a → 08d → 08b only with the traced owner. | Settings round-trip, same-value manual choice and safe rollback. Unavailable optional routes stay explicitly disabled. |
| 7. Decide per platform | LB-09a–e then 10a. Review 10b separately. | Publish supported routes, first failure, evidence IDs, performance and known gaps. Preserve Legacy where evidence is missing. |

Implement adapters separately behind a switch. Enable overlapping sources together or charge the full conservative usage of those left on Legacy. During cutover the old and new allocators never own the same fixture. Rehearse returning to Legacy during a threshold pass with one revoked light and an open settings preview.

## 9. Qualification plan and performance evidence

The offline script tests policy examples only. Reuse existing Godot headless and real hardware test infrastructure with host admission, current engine and actual renderer. Start with existing [lighting profile](../../app/tests/test_lighting_profile.gd), [spill receivers](../../app/tests/test_lighting_spill_receivers.gd), [landscape lighting](../../app/tests/test_landscape_lighting.gd), [hidden lamps](../../app/tests/test_lighting_hidden_lamps.gd), [display preferences](../../app/tests/test_display_preferences.gd), [auto calibration](../../app/tests/test_auto_calibration.gd), [RT lights](../../app/tests/test_rt_lights.gd), [coordinator](../../app/tests/test_lighting_scene_budget.gd), [field definitions](../../app/tests/test_world_field_lights.gd) and [inset](../../app/tests/test_camera_magnifier.gd). Add engine fixtures for descriptor validation, registry lifecycle, grant pressure, settings, receiver fallbacks and the RT subset.

| Test group | Required evidence |
| --- | --- |
| Taxonomy | Every owner/source classified; level 1–5 is cumulative; hardware/power/physical identity independent; excluded detail does not remove passive object. |
| Protected cues | Sun/moon, runway orientation, active navigation and landing cues preserved at all levels; ALL/NAV/OFF, day/night, crash/reset and accessibility respected. |
| Renderer overlap | A large single terrain mesh, multiple clustered sources, overlapping aircraft and field; hard caps never exceeded; offscreen light affecting visible receiver retained; out-of-cone/occluded cases. |
| Optical correctness | Matched OFF/emissive/direct/fallback receiver tests with bloom off, fixed exposure and linear readback; intended color and no double contribution; reuse existing thresholds. |
| Deterministic allocation | Identical snapshot, prior grant state, bounded history, accepted time and policy give the same IDs under all registration orders. Verify urgent override, removal acknowledgment and stale-request rejection. |
| Lifecycle | Home/Workshop private world, pause, failed reload, replay, device loss, scene change, unregistration, repeated fields; no leaked resources or stale lights. |
| Settings | Legacy migration, auto/manual explicit intent, same-value Keep, Revert/Restore, unsupported tier cap/reason, future version read-only, crash recovery. |
| Automatic | GPU lookup unknown/mixed, integrated vs discrete, actual renderer, output scale/Retina, day-only vs night sample, stale or CPU-bound timing, multi-viewport exclusion, no RT enable. |
| Effects and shadows | reduced flashes/show VFX and user shadow off respected; no decorative competition for essential beams; light class and shadow quality independent. |
| RT | subset of active direct sources, 8-entry ABI, coincident position handling, directional seam independent, fallback to raster, RT Off baseline and no RT allocation when off; LED receiver occlusion separately qualified. |
| Physics and replay | identical fixed-tick accepted command/trajectory/checkpoint with lighting levels 1–5, Legacy/Managed and RT toggles; no render→physics dependency. |
| Stress | large regional logical census, dense club, field/vehicle motion, four toys, companions, multiple views, reset churn, day/night toggles; bounded CPU/GPU/memory and no grant oscillation. |

Hardware matrix: PRIMIS Intel UHD 630 Compatibility 1080p (real device, virtual display caveat); representative low discrete and AMD/Intel iGPU if available; physical M1/M-series Mobile/Metal Retina per repository policy; RTX 3060 Ti and 3090 Windows/Linux raster Forward+ including 1080p; high-end Forward+ at 1440p/4K only after 1080p; actual RT patched device tests separately. Software renderer is functional control, not physical GPU performance. Unknown/unavailable hosts remain open, not inferred. Test Club and Green, runway/parked and live flight, dawn/noon/overcast/moonlit night, wet scene where relevant, near/far camera/magnifier, four toy candidates, aircraft with two landing lamps/LED wash, crowd of static field and regional emitters. Use matched command and camera tapes, same time/exposure and settings, shader warmup, at least five matched runs when consistent with campaign rules. Report frame p50/p95/p99, CPU render and main-thread, GPU completed timings, actual resolution/scale, active native backend, draw calls, direct counts by type, overlap, shadow updates/atlas, shader writes, allocation, memory, grant changes/sec, renderer, device/driver and timing caveats. Use [global visual budget](global-performance-visual-quality.md) and [tool guide](../TOOLS.md).

**Proposed performance gates.** Measure capture, dirty queries, ranking, publication, material updates and bridge costs separately and together. Preserve the [shared visual allowance](global-performance-visual-quality.md) of +0.5 ms at frame p95 across all added visuals together, with the full profile passing. Trial a 0.10 ms p95 target for selection on frames that actually select, on the low-end reference. Report all-frame and dirty-frame p50/p95/p99, maximum, update frequency, CPU/GPU, allocations, draw calls, RAM/VRAM and live pool peaks. Keep the optimized steady path allocation-free. No full-world scan per frame. Legacy avoids ranking and disabled instrumentation. Require matched p95 to hold or improve for equivalent mandatory cues within measured noise. Extra-detail trade-offs need device-specific evidence and an explicit user choice. No measured hardware result is claimed.

### Acceptance flights

1. **Receiver bench.** Reuse [landscape lighting](../../app/tests/test_landscape_lighting.gd) at (−51, 0.12, −11) and [spill receivers](../../app/tests/test_lighting_spill_receivers.gd). Preserve their linear color and falloff checks. Force saturation on a single mesh, then prove independence on split test cards. Sweep field counts 4/5/6, tips, strip, flash, four work lamps, edge → threshold → edge and a denied edge at constant pose. Reverse creation order. Verify both faces survive together or both use their optical fallback. Exercise masked, zero-energy, parent-hidden and offscreen-but-contributing lights.
2. **Final approach.** Run the [integration-specific five-station test](../research/lighting-budget-2026-12-12.md#integration-with-newer-main) on a visible graphics device. Record a fixed-eye pair, then repeat with normal adaptation and field auto/off. Require all expected captures. A headless skip or missing rows leaves the gate open. Protect the existing field-off criterion and compare the separate field-on curve against matched Legacy. A previously resolved mandatory station disappearing outside repeat noise blocks that route pending review.
3. **Club circuit.** From the pilot view, identify runway orientation and aircraft direction at dusk. Sweep the threshold in both directions, switch NAV/ALL/OFF, damage a shelter, open the inset, enable four toy candidates and restore. Check stable colors, no flash on grants, zero extra inset requests and no stale lamp on teardown. Repeat at low detail, maximum eligible detail, reduced flashes and shadow off. Compare pilot readability separately from linear screenshots.
4. **Performance comparison.** Use the same commit, aircraft, scene seed, weather, clock, tape, preset, renderer and output. Within each device test six matched Legacy/Managed pairs, three in each order, plus unchanged A/A controls. Keep cold and warm runs separate. Capture inset-off and inset-on as distinct cases. Root timing alone cannot qualify an active subviewport. Report each timed view and whole-frame timing separately without adding overlapping GPU scopes. An order-sensitive result or a delta within A/A noise is inconclusive for a claimed improvement.
5. **Recovery.** Reject a settings save, lose the active owner during revoke, restore into another generation, reload the field repeatedly and force a missing backend fact. Record the first bad revision, native bindings, final visibility and original field eye terms. The last qualified route must remain usable, including explicit OFF and reduced flashes.

## 10. External research and design decisions

The [source ledger](#12-second-pass-research-production-engine-source-and-practical-budget-design) preserves the earlier cross-engine investigations. Use [the renderer audit](../research/lighting-budget-2026-12-12.md#what-the-engine-limits-mean) for implementation details tied to OpenRC’s pin.

Recheck earlier documentation against the actual package at LB-00. A newer manual can differ from the pinned beta. No third-party code is added.

| ID | Source | Implication |
| --- | --- | --- |
| LB-R01 | [Godot 4.8 OmniLight3D](https://docs.godotengine.org/en/4.8/classes/class_omnilight3d.html) | Compatibility default eight omni per mesh; Mobile/Compatibility receiver AABB intersection. Use conservative receiver overlap. |
| LB-R02 | [Godot 4.8 SpotLight3D](https://docs.godotengine.org/en/4.8/classes/class_spotlight3d.html) | Separate spot count, cone and AABB constraints; no global limit increase as default. |
| LB-R03 | [Godot 4.8 features](https://docs.godotengine.org/en/4.8/about/list_of_features.html) | Forward+ clustered lighting differs from per-mesh Mobile cap; shadow method costs differ. |
| LB-R04 | [Godot renderer comparison](https://docs.godotengine.org/en/latest/tutorials/rendering/renderers.html) | Per-mesh vs per-view vs per-cluster limits; docs latest is not proof of beta pin. |
| LB-R05 | [Godot internal renderer architecture source](https://github.com/godotengine/godot-docs/blob/master/engine_details/architecture/internal_rendering_architecture.rst) | Clustered forward and mobile single-pass have different costs. Native renderer already performs low-level culling; app should schedule semantic priorities and budgets, not duplicate cluster builder. |
| LB-R06 | [Godot lights and shadows](https://docs.godotengine.org/en/latest/tutorials/3d/lights_and_shadows.html) | Finite clustered elements, shadow and local light limits; separate shadow costs from light existence. |
| LB-R07 | [Unity URP light limits](https://docs.unity.com/en-us/engine/6000.6/manual/lighting-overview/lighting/light-limits-in-urp) | Per-object forward limits differ from Forward+ path; scalability is renderer-specific, not one universal fixed count. |
| LB-R08 | [Unity Forward and Forward+](https://docs.unity.com/en-us/engine/6000.7/manual/render-pipelines/universal-render-pipeline/introduction/urp-concepts/rendering-paths/forward-rendering-paths) | Different paths have different additional light configuration; separate artist semantics from renderer allocation. |
| LB-R09 | [Unity URP asset reference](https://docs.unity.com/en-us/engine/6000.0/manual/render-pipelines/universal-render-pipeline/urp-reference/universalrp-asset) | Per-object light setting is not applicable to Forward+; expose clear effective policy and limits. |
| LB-R10 | [OpenRC RT N1 evidence](../research/ray-tracing/VQ-RT-N1/README.md) and [current selector](../../app/render/ray_tracing/light_selection.gd) | Existing bounded RT light list, contribution and hysteresis provide local precedent; no claims of RT release or cost qualification. |

## 11. Risks, rollback and decisions to approve

- A global world cap alone cannot protect Compatibility/Mobile per-receiver overlap; use conservative AABB/group admission and prove actual receiver behavior.
- A score based on camera distance alone can cull useful offscreen sources; rank by affected receiver relevance and use distinct lens visibility.
- Important aircraft role is not synonymous with all aircraft lights. Keep required nav/landing separate from decorative RGB/sparks.
- Global options must not mutate saved build profile or physics identity, erase manual settings, or override existing light power. Keep accessibility independent.
- Extra per-frame policy overhead can erase gains; incremental dirty selection, region indexing, bounded native resources and measured evidence.
- Shadowed omni and wide lights may dominate cost; use separate shadow/cost budget, not light count only.
- Two controllers (resolution and lighting) can oscillate; static Auto first, one timing lease and explicit coordination before live adaptation.
- RT source identity currently positional, patch limited; preserve ABI/stop metadata and RT owner gates. No cross-GPU assumption or new raster fork.
- Migration across existing owner-specific rules can cause double grants/fallback; explicit transition receipts, Legacy adapter, old source pin preservation and rollback.
- Unrestricted must remain experimental until hard limit proof; if unsupported hide option, not silently ignore. Never unrestricted allocations.

**Rollback.** Gate each interacting group. Reject a failed change before any increase. Restore the last valid profile and bindings only after revalidating live owners, power and current hard limits. Otherwise retain safe optics and return to a qualified Legacy route. Release Managed resources and callbacks, invalidate presentation caches and restore the matching eye and caster state. Keep the saved request, original build identity and prior evidence. Verify RT-off parity before and after the switch.

Open decisions include class assignments for marginal roles, the proposed powered-locator floor, measured Auto seeds, duration of Legacy support, local shadow ceilings and whether to expose the experimental Unrestricted policy at all. None is a new shipping default.

## 12. Second-pass research: production engine source and practical budget design

This section keeps the original research trail. The [execution order](#execution-order), [resource accounting](#resource-accounting) and [publication rules](#63-temporal-stability-grants-and-publication) govern implementation. The [pinned source audit](../research/lighting-budget-2026-12-12.md) refines the earlier renderer assumptions. Research date December 12, 2026. The original review inspected source files except entries marked as documentation or discussion. A blob SHA identifies the contents of a file. Recheck links to moving branches at integration. No upstream code is bundled. Verify licenses and provenance before any later reuse.

### 12.1 Source investigation ledger

| ID | Source and inspected revision | Finding | Concrete adaptation |
| --- | --- | --- | --- |
| LB-X01 | [Godot renderer_scene_cull.cpp, repository-referenced engine commit](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_scene_cull.cpp), blob 1b887997a6b6b551646fddcb1a6a5cb214ab8dbc | Native scene cull has masks, native light culler, shadow preparation and bounded instance pairing for some resources. This is the relevant engine source reference from existing OpenRC docs, not proof of the actual packaged binary. | Keep native culling. Audit actual build's light storage/pairing, not just the constant MAX_INSTANCE_PAIRS, which also applies to other resources. Add engine-limit regression fixtures. |
| LB-X02 | [Godot Light3D C++](https://github.com/godotengine/godot/blob/master/scene/3d/light_3d.cpp), blob 2b1c321b7d932a056d0e90d8ad43fd9b033dbfdf, setters ~80–119 | Native light distance fade has independent begin, shadow and length inputs and forwards them to RenderingServer; native light cull mask exists. | Use native distance/shadow fade on qualified noncritical stationary sources before writing custom shaders. Keep protected receiver logic and logical registry above this API. Verify exact pin and multi-camera semantics. |
| LB-X03 | [Godot issue 107070](https://github.com/godotengine/godot/issues/107070), public issue report, and [renderer comparison](https://docs.godotengine.org/en/latest/tutorials/rendering/renderers.html) | Historical report of irrelevant light selection/per-mesh pairing on Mobile/Compatibility; engine limits alone do not guarantee the artist's most important lights are selected. Current pin may differ; do not claim bug still exists. | Reproduce with >8 same-type overlapping native lights and a protected colored receiver; reverse insertion order and test with distant/inactive sources, masks and a large terrain mesh. Qualify actual engine and package before deciding workaround. |
| LB-X04 | [Google Filament View.cpp](https://github.com/google/filament/blob/main/filament/src/details/View.cpp), blob 68a6277c82f9a0ac3cabf202e4af7570da53dd46, ~1422–1520 | First influence-sphere/frustum and spotlight cone cull; remove non-casters/zero intensity; partition visible; calculate distances; sort and truncate to GPU buffer capacity. Comments explicitly identify distance-only weakness for searchlights. | Cull by influence, not luminous lens; use semantic reservations then receiver-aware rank and finite resource bounds. No second cluster builder in app. |
| LB-X05 | [Filament View.cpp shadow allocation](https://github.com/google/filament/blob/main/filament/src/details/View.cpp), same blob ~480–525 | Directional shadow reservation separate; spotlight consumes one shadow map, point light six in this engine. Reject additional requests when map budget exhausted. | Replace local-shadow count-only experiments with shadow map-equivalent cost and atlas/update dimensions. Do not assume Godot omni uses six maps; inspect cube vs dual-paraboloid and renderer. |
| LB-X06 | [Filament Froxelizer.cpp](https://github.com/google/filament/blob/main/filament/src/Froxelizer.cpp), blob 061835a80a8cdbcaf495f0f8fd9f80f394e5183d | Finite froxel and index buffers; sizes depend on driver limits; aligned reusable bounded storage. | Derive renderer profile from actual effective capabilities. Keep compact candidate arrays, capacity checks and overflow receipts. Do not import a froxelizer. |
| LB-X07 | [Bevy assign.rs](https://github.com/bevyengine/bevy/blob/main/crates/bevy_light/src/cluster/assign.rs), blob 876067ad656d9dcc4f955f9813a30a05fc84ffbc, ~105–155, 292–331 | Clusterable types ordered explicitly; constrained uniform-buffer path sorts and truncates with one-time warning, per-view configuration and layers. | Hard cap per backend and a stable tie-break; expose overflow reasons, aggregate warnings. Do not copy Bevy's shadow-first type ordering as gameplay importance; OpenRC class 1 stays protected. |
| LB-X08 | [Unity URP AdditionalLightsShadowAtlasLayout.cs](https://github.com/Unity-Technologies/Graphics/blob/master/Packages/com.unity.render-pipelines.universal/Runtime/Passes/AdditionalLightsShadowAtlasLayout.cs), blob c90f65b929875b192d78e25598ead4481e470426 | Tracks per-light distance, per-slice resolution requests, sorted requests, finite atlas, scale and capacity. | Separate shadow quality/admission from direct light; resolution downgrades may precede disabling shadows, where existing Godot APIs support it. |
| LB-X09 | [Unity URP AdditionalLightsShadowCasterPass.cs](https://github.com/Unity-Technologies/Graphics/blob/master/Packages/com.unity.render-pipelines.universal/Runtime/Passes/AdditionalLightsShadowCasterPass.cs), blob fe09ca0653fb4d1a7a994c9abb34fe462f5fdde0, ~618–922 | Maps visible lights to shadow indices, checks atlas space, warns when requests exceed limits, distinguishes spot and point slices. | Explicit shadow-request/actual-grant receipt, with denial reason and no disappearance of direct light. Reuse native atlas, don't build Unity's renderer in GDScript. |
| LB-X10 | [Wicked Engine wiRenderer.cpp](https://github.com/turanszkij/WickedEngine/blob/master/WickedEngine/wiRenderer.cpp), blob b9c1139567bf5d3b65db8cebe7902ea9c2dc92d7, ~4080–4179 | Shadow allocation sizes depend on range/distance, shadow type and scaling; point lights reserve six faces; rectangles packed into bounded atlas; small requests excluded. | Estimate projected shadow benefit and cost, not equal weight per light. Budget texel area and update work independently, expose shadowed-light density in diagnostics. |
| LB-X11 | [Ogre-Next CompositorShadowNode.cpp](https://github.com/OGRECave/ogre-next/blob/master/OgreMain/src/Compositor/OgreCompositorShadowNode.cpp), blob bbd38849c64a7f6ceeea8c4d002c48c8810686e6, ~328–414 | Shadow node maintains a bounded casting-light list and temporary sorted selection. | Use small top-K candidate buffers when profiling warrants; shadow selection separate from broad logical registry. Validate deterministic ties and partial admission. |
| LB-X12 | [Godot LOD addon](https://github.com/godot-extended-libraries/godot-lod/blob/master/README.md), blob 491fdfcb5210e7fc4b5c3bbc6f63c97ba6b799c7, README inspected | Godot 3.x addon documents shadow fade before light fade and configurable distances. This is legacy, not a recommended dependency. | Use current Godot native Light3D functionality; verify fades instead of importing addon. |
| LB-X13 | [Epic Significance Manager](https://dev.epicgames.com/documentation/en-us/unreal-engine/significance-manager-in-unreal-engine) and [API index](https://dev.epicgames.com/documentation/unreal-engine/API/Plugins/SignificanceManager), official docs | Registers tagged objects, computes significance, supports category budgets and ordered level allocation; gameplay-specific rules supplied by caller. | Strong conceptual precedent for user's five semantic tags plus runtime relevance. Do not claim Unreal uses these five light levels or this particular manager for light rendering. |
| LB-X14 | [Epic scalability developer guide](https://dev.epicgames.com/documentation/unreal-engine/scalability-and-the-developer-for-unreal-engine?lang=en-US) and [visibility/culling reference](https://dev.epicgames.com/documentation/unreal-engine/visibility-and-occlusion-culling-reference-in-unreal-engine), docs | Explicit performance budgets and lowest-quality verification; screen-radius light cull knob. | Test pilot readability at lowest quality, log screen coverage, use projected influence not distance only. |
| LB-X15 | [NVIDIA RTXDI README](https://github.com/NVIDIA-RTX/RTXDI/blob/main/README.md), blob ec8d56b5526d4a9c81bb2411369caf8a0691e7e6 | ReSTIR-based efficient direct-light sampling, and later path-tracing extensions. | Research-only future many-light RT option; not necessary for raster or current 8-entry traced-visibility seam. Do not add RTXDI, temporal reservoirs or new GPU dependencies to LB. |
| LB-X16 | [Godot native renderer architecture](https://github.com/godotengine/godot-docs/blob/master/engine_details/architecture/internal_rendering_architecture.rst) and [native lights/shadows](https://docs.godotengine.org/en/latest/tutorials/3d/lights_and_shadows.html), docs | Native clustering and renderer-specific light/shadow limits; native light distance fade is LOD. | Keep semantics in OpenRC; rendering low-level work in Godot. Use the [pinned per-type checks](../research/lighting-budget-2026-12-12.md#what-the-engine-limits-mean) for occupancy. Other clustered work shares memory and frame cost. |

Source limitations: raw.githubusercontent.com requests failed in web reader; relevant code was retrieved through GitHub file API instead. One initially guessed Unity atlas path was 404; the correct Runtime/Passes/AdditionalLightsShadowAtlasLayout.cs was retrieved. Upstream docs are not proof of the exact shipped OpenRC engine. Unreal public documentation was used rather than claiming access to private engine source. No external engine compiled or benchmarked.

### 12.2 Refined architecture: authored importance plus representation and cost

The industry precedents validate a two-stage model, not a single hard cap or automatic promotion of every light. Adopt three separate concepts:

1. Authored semantic class 1–5: fixed, versioned, stable across views and graphics hardware.
2. Runtime relevance: receiver intersection, projected influence, role/pilot importance, active power, near-field significance and stable history. Do not change the stored class when the camera moves.
3. Representation cost vector: direct omni/spot, overlap groups, shading screen coverage, shadow atlas/updates, optical batches, effect anchors, RT rays. A light can remain optically visible while direct transport and shadow are denied.

Validate `class ≤ minimum optical ≤ minimum direct ≤ optional shadow level` for ordinary representations that exist. Record mandatory orientation optics as a separate minimum representation, keyed to the same logical fixture. Keep the explicit toy-locator exception in §3. A powered pair is atomic when both members are eligible. Never turn capacity into a partial pair, hide a required lens or average opposing colors. Never allocate direct resources to an optical-only request.

Use a pure reference policy with bounded arrays and reason codes. Pseudocode (architecture only, not runtime implementation):

    snapshot = freeze_inputs_and_revisions(world, views, previous, accepted_clock)
    active = validate_power_and_representation_gates(snapshot)
    optical = reserve_required_then_optional_optics(active)
    groups = coalesce_and_bind_physical_groups(active, optical)
    room = charge_unconverted_owners_once(snapshot, effective_limits)
    if not room.valid:
        if owns_traced_state: withdraw_previous_traced_state()
        return retain_safe_route(snapshot)
    direct = []
    for group in stable_protected_then_ranked(groups, previous):
        cost = all_affected_scopes(group, snapshot)
        if room.fits_all(cost):
            room.charge_once(cost)
            direct.append(group)
        else:
            record_denial_and_fallback(group, room.blockers(cost))
    shadows = admit_eligible_shadows(direct, atlas_and_update_limits)
    effects = admit_allowed_effects(active, anchors_and_residual_limits)
    result = publish_checked(snapshot, optical, direct, shadows, effects)
    if result.applied and rt_effective and adapter_qualified:
        submit_only_unambiguous_applied_sources_or_clear(result)
    elif owns_traced_state:
        withdraw_previous_traced_state()

Any early failure must pass through the same cleanup. Clear only the adapter’s own prior state on transition, including a stale or superseded delivery. A stale callback must never clear a newer generation’s bindings. Leave an already-off route idle.

Use a full stable sort of a bounded active set as the correctness reference. A fixed top-K cut before feasibility can drop a usable lower-ranked lamp. Require any faster method to return identical admitted IDs, denials, costs and next history for the same ordered trace. Compare dirty-cell queries and a bounded heap with continued extraction on identical inputs before moving selection to C++. Native implementations should use compact typed buffers, disjoint worker scratch and a single main-thread handoff. Keep owners, signals, scene resources and rendering calls on their existing threads. Do not touch the aircraft physics ABI.

Do not solve an exact multi-dimensional knapsack per frame. Greedy constrained admission is transparent, cheap and testable; keep denial reasons for unused capacity caused by overlap or expensive shadows. If starvation of functionally important lights appears, revise role groups or explicit reservations, not arbitrary class promotion. Revisit fairness only after real evidence.

### 12.3 Shadow cost refinement (supersedes count-only policy in section 6.1)

Local shadow source counts in the earlier matrix are **secondary safety ceilings**, not the actual shadow budget. Add a cost vector:

    resident_cost = sum(backend_slot_coverage_for_each_active_shadow)
    update_work = sum(rendered_faces * face_pixels * caster_cost * measured_refresh_rate)
    shading_work = sum(projected_receiver_pixels * measured_filter_cost)

These are separate profiling proxies. Record atlas occupancy and fragmentation, transient targets, update passes, caster draws and actual elapsed time individually. The [engine audit](../research/lighting-budget-2026-12-12.md#what-the-engine-limits-mean) distinguishes two adjacent RD entries from a six-face update and the different GLES allocation. Do not charge six full-size atlas entries by default. If the backend cannot expose a reliable figure, label the estimate and require measured headroom or deny optional shadows. Do not expose per-light resolution or update scheduling the engine cannot enforce. Directional cascades remain with ShadowSettings.

Native distance fade is a useful optimization, not an independent semantic governor. For decorative locals qualify shadow fade before direct light fade, then optical fallback. Set no unqualified fade on protected moving beams, or any source that illuminates an important receiver outside the camera-distance threshold. Multi-camera main/magnifier and large receiver bounds require explicit tests. Keep crossfade cost accounted; if no safe overlap capacity, switch native grant after revocation and fade cheap optical layer. Native shadow off should not turn fixture emission off.

### 12.4 Per-receiver pressure, renderer headroom and overflow

Follow [resource accounting](#resource-accounting). Use the engine’s masks and native culling, with conservative application-side bounds to protect receivers. When a mesh is under pressure, first verify real influence volumes, culling bounds, masks and existing groups. Test smaller authored ranges only if the original light still reaches its required target. Split rendered geometry only after a matched experiment proves better visibility or cost with stable collision geometry. A renderer change needs its own review.

Extend the pressure bench beyond eight same-type sources and deliberately overflow the initial eligible list in an isolated unmanaged control. Keep the Managed comparison within bounds. Distinguish a red/green stake from a separate aircraft navigation pair. Change energy without motion, vary candidate order and then force re-pairing. Save actual grants, native visibility and linear receiver deltas. If the native choice disagrees with the intended protected set, block rollout for that route until explained. Repeat on official and applicable patched packages.

### 12.5 Authoring and diagnostics: make budget scalable for contributors

Add a machine-readable source census and role catalogue (proposed docs/data format) with owner, ID pattern, class, representation ladder, fallback, receiver masks, direct/shadow/effect cost hints, provenance and qualification status. Every newly added light fixture must declare a class or use a reviewed role default. Unknown role must not silently become class 1; during migration retain legacy behavior and report unclassified source, after adoption refuse unsupported direct allocation while preserving safe passive/optical fallback. Lint source-generated declarations and resource paths in CI; never mutate imported aircraft profile merely to change global budget.

Debug-only light-budget overlay/report: requested/effective level and reason; counts by class and representation, protected reserved groups, direct omni/spot, overlap pressure, shadow map-equivalent/estimated atlas texels, VFX, RT candidates/traced, grants changed/sec, CPU selector cost and actual available GPU timing. Include top denied reason categories (class excluded, receiver irrelevant, hard cap, overlap, shadow cost, no capability, policy off, unclassified). Optional developer mode to isolate class and show influence/receiver bounds in a private fixture; no shipping per-frame text/IO, no default overlays in flight. Snapshot evidence JSON is compact, versioned, bounded and includes effective settings, actual engine/device/backend and capture identity. Keep current auto report as presentation entry point.

Minimum failure record per sampled revision, with a bounded reason histogram and a few failing IDs per owner. Keep full traces confined to the failing fixture.

| Record | Required fields |
| --- | --- |
| Run and inputs | Commit, package, renderer/driver, scene, route, views, output/drawable/internal sizes, accepted tick, world and policy generation, workload hash, requested and effective mode |
| Binding | Owner and stable key, registration nonce, old/new native type and binding, contributor IDs, pair group, masks, power, grant revision, applied acknowledgment and fallback |
| Limiting factor | Scope, resource, hard limit, policy cap, fixed usage, prior commitments, request, resulting usage and reason. Distinguish disabled, tier, unknown, stale, mesh, view, memory, shadow and timing. |
| Outcome | Eye revision at target and center, painted replacement, shadow leases, actual native visibility, receiver patch delta, noise, time per active view, whole-frame timing and missing channels |

### 12.6 Additional implementation subphases and tests

Add these 14 independently reviewable refinements to existing 36 LB subphases (50 total); existing 11 parent gates remain. IDs extend existing letters; order by dependencies, not alphabetical alone.

| ID | Deliverable | Acceptance gate |
| --- | --- | --- |
| LB-00e | Pin actual shipped engine and upstream renderer light-pairing, atlas and fade implementation | recorded effective limits, official vs patched packages, no assumption from docs |
| LB-00f | Historical per-mesh pressure reproduction and baseline | insertion-order, >8 overlaps, masks and protected receiver receipts; defect confirmed or not reproduced |
| LB-01d | Versioned role/default catalogue and representation thresholds | every declared class validated, missing role diagnostic, no unsupported class-1 promotion |
| LB-01e | Atomic functional groups and intentionally single installations | Distinct opposing colors, one slot short, no redistribution of denied energy |
| LB-02e | Cost-vector and reason-code reference admission policy | synthetic saturation independently for each resource, unused-cap reason |
| LB-02f | Stable rank/tie and input-order permutation, dwell and urgent override | property tests for cumulative eligibility and no cosmetic incumbent blocking essentials |
| LB-04e | Source census/lint and migrated vs unconverted reservations | no duplicate owner grants or unknown role hidden in CI |
| LB-07e | Native distance/shadow fade and per-view influence comparison | offscreen receiver, magnifier, threshold motion and no double lighting |
| LB-07f | Shadow cost proxy, native atlas constraints and shadowless fallback | spot vs omni costs at actual renderer, no direct loss when shadow denied |
| LB-07g | Benchmark full sort, top-K and dirty/cell selection on same workloads | retain simplest winner; no native rewrite without evidence |
| LB-07h | Bounded developer report/overlay and pressure/overflow receipts | effective limits/reasons and disabled diagnostics overhead qualified |
| LB-08d | RT traced subset and cost receipt aligned to stable logical IDs | existing 8-entry ABI, coincident sources/stop metadata, no extra RT work Off |
| LB-09d | Renderer pressure stress campaign, atlas/update and scaling ablations | actual receiver and frame-time evidence, CPU/GPU attribution separate |
| LB-09e | Lowest-quality readability and contributor conformance audit | class-1 cues readable, new fixture declaration rule and rollback evidence |

Use the [execution order](#execution-order) for both tables. Start the census and backend checks before activating the first owner. Keep settings, accessibility, physics/replay and RT-off checks mandatory on the paths they cover.

### 12.7 Senior decision record: adopt, defer, reject

Retain semantic tags, separate costs, conservative limits, tested native fades and bounded diagnostics. Check the installed package against the source pin. Defer live adaptation, experimental Unrestricted release and a C++ selector until the corresponding gates pass. Leave ABI extensions and many-light tracing to VQ-RT. Avoid per-window native lights, a second cluster builder, unconditional shadow maps, new renderer dependencies or a second GPU requirement.

**Next engineering change · LB-00.** Capture the current Club source ledger and write the owner-removal negative test before changing any limit. The first review should include the expected failure or a convincing explanation of why the sequence cannot occur, plus the untouched Legacy reference.
