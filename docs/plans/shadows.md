# Shadows: current behavior and qualification

**VQ-04b-S00–S12**, with UI, FW/TOD/SUN, L/LU/SC, CAM, GDU and vehicle owners. This guide owns shadow settings, caster/receiver boundaries and remaining qualification. The [roadmap](../../ROADMAP.md#graphics-landscape-and-readability) sets project priority; [graphics decisions](../decisions/graphics-policy.md#one-owner-and-one-strength-for-direct-shadows) retain the consequential choices. Shadows consume presentation state and never change physical contacts, weather, the 240 Hz solver or flight-log identity.

**Native in Graphics means Godot directional shadows. [ShadowCore](#shadowcore-in-club) is the experimental Home and flight option.** The [NK-8 helpers](#native-helpers-and-conditional-geometry-work) assist the simulator with geometry and terrain. [Engine ray tracing](optional-ray-tracing.md) has separate admission and preferences. For the standalone C++20 viewer, use the [native shadow plan](native-shadows/README.md), [work packages](native-shadows/work-packages.md) and [lab instructions](../../native/README.md). No player setting launches it.

<a id="6-more-useful-settings"></a>
<a id="7-candidate-quality-tiers-and-budgets"></a>

## Current player controls

Home/Pause → Settings → Graphics → Details exposes six saved fields and **Restore shadow defaults**. The restore action resets only the shadow group to its resolver defaults; it is distinct from the GPU recommendation in Restore graphics defaults. Live draft application and Keep/Revert use the existing Settings owner. [Settings](../../app/ui/settings_screen.gd) · [Persistence](../../app/app_state/display_preferences.gd) · [Automatic recommendations](automatic-graphics.md)

| Control | Implemented choices and boundary |
| --- | --- |
| Quality | Current, Low, Medium, High, Ultra. Current follows the active renderer profile. [ShadowCore budgets](#shadowcore-in-club) are separate from the directional atlas. The other allocations are comparison choices, not universal hardware recommendations. Shadow quality High is separate from graphics mode High. |
| Technique | Auto, Native, Projected, Off, ShadowCore. Auto enables native maps and selected projected coverage with the aircraft handoff below. Effective Native suppresses managed field projections and aircraft cues; an unsupported renderer falls back from requested Native to Projected with an explicit reason. Projected disables native directional maps and retains ground cues; it cannot self-shadow aircraft or receive on roofs. ShadowCore uses depth maps for the Home model and bench, the fixed-wing Sun cue and nearby Club scenery. Off disables the managed directional and projected routes. AO, lighting and spatial cloud shade are separate. |
| Aircraft cue | Auto, Sun, Vertical, Off. Vertical is an explicit pilot aid; it does not claim natural light direction. The global technique can suppress it. Fixed-wing flight also has a local cue choice. |
| Distance | Auto or Near/Field/Far: 100/300/600 m. Auto preserves the native light range or uses the ShadowCore tier. Activities may cap it. A configured range is not a per-light readback. |
| Softness | Auto, Hard, Soft. The resolver reports Hard, PCF or High's solar PCSS. Hard also zeros the source angle; the filter enum alone cannot disable PCSS. Automatic softness preserves the registered native light's original angle. ShadowCore uses its own filter. This control does not alter projected blur. |
| Cloud shadows | On/Off, independent of technique. Off removes spatial shade from registered ground, near-grass and lake-water materials and releases their tile requests; visible clouds and physical weather remain. |

[ShadowSettings](../../app/render/shadow_settings.gd) owns normalization, capability reasons and global directional allocation. Low/Medium use 2048²/4096², 16-bit, two cascades; High/Ultra use 4096²/8192², 32-bit, four cascades. Current High retains 8192²/four cascades and the profile's 0.53° solar softness. Native-disabled routes park the global atlas at 256²/16-bit and restore the requested allocation before lights cast again. Four cascades share one atlas. Depth alone is `size² × bytes-per-depth`: 8192² is nominally 128/256 MiB for 16/32-bit, before other buffers. This arithmetic and `applied_global()` describe requested/submitted allocation, not measured VRAM.

`light_receipts()` records registered lights' state, source veto and activity distance cap. Headless configuration is not a rendered receipt. Only the process-wide owner commits atlas/filter changes; worlds register their light and consume policy revisions. Keep retained previews and detached/re-entered worlds from overwriting flight's allocation. [High profile](../../app/render/high_graphics_profile.gd)

## ShadowCore in Club

In Home or Pause, open **Settings → Graphics → Details → Shadow technique → ShadowCore**. Leave Aircraft shadow cue on Automatic or Sun. **Keep changes** saves the choice for the next launch. Revert cancels the preview. Select Automatic to restore the previous mix. No restart or separate viewer is involved.

**Current** uses High on the active Forward+ High graphics profile and Medium otherwise. The following are [quality budgets](../../app/render/shadow_settings.gd), in pixels per side. They describe work enabled, without a frame-rate guarantee.

| Quality | Player | Club | Each wind cue | Per airborne companion | Near grass | Auto distance | Auto filter |
| --- | ---: | ---: | ---: | ---: | --- | ---: | --- |
| Low | 512 | 1024 | 192 | Off | Off | 100 m | Hard |
| Medium | 768 | 1536 | 256 | 256 | Off | 300 m | Soft |
| High | 1024 | 2048 | 384 | 384 | 1024 within 10 m | 300 m | Soft |
| Ultra | 1536 | 3072 | 512 | 512 | 1536 within 15 m | 600 m | Soft |

- **Distance and visibility.** Shade fades over the last 15% of the selected camera range. The [visibility test](../../app/render/shadow_core.gd) sweeps each articulated box along the light ray. It keeps the travel interval shared by the camera range and all six view planes. An offscreen wing can still shade the runway, a roof or a lower surface. The flight player gets a second check after a late camera cut. With a [planar lake reflector](../../app/render/lake/lake_planar_reflection.gd) installed, the main view alone cannot rule out a shadow.
- **Reuse.** Changing intensity, range or filtering preserves valid depth maps. A change in pose, visible parts, light direction or map resolution can require a new draw. The shared screen pass stops when neither the aircraft, the field nor any detail layer can contribute. Moving between the aircraft and field receivers reuses the current grass map.
- **Home.** The [selected model](../../app/ui/home_scene.gd) and [workbench](../../app/ui/home_workbench.gd) each use the Player resolution and share one screen pass. The table map borrows the complete opaque mesh, including the hand tools, shelf and field kit. Its 1.5 mm depth bias preserves small details. The wide Club map retains 65 mm. In Club, Home also binds the flight field policy to the scenery behind the model. The three maps share a receiver and use the strongest shadow at a pixel. The camera orbit reuses valid maps. Changing models can resize or release the bench while the Club remains. Vertical keeps its planar silhouette on the deck. Disabling the aircraft cue leaves the other layers active. Other landscapes keep their existing background shadows.
- **Club.** The [field pass](../../app/render/shadow_core_field.gd) covers the pilot stations, flightline barrier, shelters, buildings, parked aircraft, pit equipment, people, cars, trees and shrubs in a 124 × 88 m area around the pilot line and car park. Meshes and instance buffers are shared. Changes to the light fit, visibility and damage invalidate the cache. The light poles, floodlight housings, runway marker posts and solid campfire base share that cache. The combined crossarm and marker mesh can extend the light fit to the runway edge. On a dirty draw, each fixture group waits for a potentially visible shadow. A camera cut can add a missing group without evicting the others. Incompatible shared population layouts retain the previous field projections.
- **Wind.** [Independent depth maps](../../app/render/shadow_core_wind.gd) follow the Club flag and windsock. The flag uses the visible cloth grid and folds. The windsock uses the same sleeve deformation, basket rotation and mast as the visible model. Its previous planar projector yields while ShadowCore owns it. Each map reuses a held pose and releases its target outside the possible shadow view. The cloth can be offscreen while its shadow is visible.
- **Details.** [Companions and grass](../../app/render/shadow_core_detail.gd) have separate targets. Up to three admitted airborne Stiks use their visible models. Imported near-grass batches use a camera-local map snapped to 2 m increments within reach of the pilot area. Turning toward the sky or flying out of reach releases the large grass target. The runway meadow, distant terrain props, wrecks and Workshop previews have no new depth pass. Vegetation and people use static poses, including with experimental grass wind.
- **Composition.** The [projector](../../app/render/projected_shadow.gd) follows the articulated player model. Vertical retains the planar aid and Off hides the aircraft cue. Set the global technique to Off to stop all ShadowCore maps. The [screen pass](../../app/render/shadow_core_receiver.gdshader) takes the strongest occlusion on opaque receivers. Soft blends four depth comparisons. Hard uses one. Both darken composite colour including indirect light. Godot directional maps are disabled.
- **Fitter.** The menu shows **C++** for [one shared cascade fit](../../native/apps/shadow_core/extension.cpp) per map or **GDScript** for the conservative sphere when the optional library is absent. The GPU passes are shared. Check moving contact, low sun, wind deformation and frame times before changing defaults.

For a source checkout with the [pinned kernel bindings](../../research/native-kernel/README.md) already built, run `python3 native/tools/build_shadow_core.py` from the root. Supply `--bindings <godot-cpp>` for a custom build location. The [installer](../../native/tools/build_shadow_core.py) writes a host-specific extension under `app/native/shadow_core/`. Release packages do not yet include it.

For the [Home showcase check](../../app/tests/test_home_showcase.gd), use the [checked runner](../tools/shared.md#one-godot-script) on a real renderer with `--resolution 1920x1080 --script res://tests/test_home_showcase.gd -- --out=<existing-directory> --require-native`. Compare `automatic` to `menu` for the complete technique change. Each `_without` control holds the camera and removes one layer. The opening menu, orbit, pits, clubhouse and parking views isolate the static Club map. The deck isolates the aircraft. Tools, shelf and ground isolate the bench. Omit `--require-native` to allow the portable fit.

Run [the rendered Club check](../../app/tests/check_shadow_core_club.gd) with the [checked runner](../tools/shared.md#one-godot-script), a real renderer, `--resolution 1920x1080 --script res://tests/check_shadow_core_club.gd -- --require-native` and optionally `--out=<existing-directory>`. Add `--companions=1` after `--` on a [qualified checkout](../AI-FLIGHT-COMPANIONS.md#current-admission) to check an offscreen aircraft casting into view. The check saves High, compares six Club views, isolates fourteen static caster groups (including the shed and pavilion roofs and the cells containing their walls), breaks and repairs a shelter, exercises live settings and resumes flight. After flight it holds the simulation and applies two seconds of crosswind to the visual cues. Compare `flag` and `sock` with their `_without` controls. The `_overview` views include both object and shadow. Held Stik poses test the first rendered frame after a cut from distant FPV to nearby FPV and chase. The companion case also checks a traffic-only view and an empty view. Compare each view against `_automatic` for the default technique or `_without` to isolate the Club receiver. Omit `--require-native` in a checkout without the extension to exercise the portable fit.

<a id="3-ownership-and-architecture"></a>
<a id="4-coverage-every-relevant-shadow-family"></a>

## Rendering ownership and limits

**Fixed-wing cue.** [Shadow](../../app/render/shadow.gd) combines an isolated mesh mask with a planar receiver. In Auto, a casting world light owns the aircraft shadow nearby; the Sun cue enters across the native fade band at its footprint, using the complement `smoothstep(fade_start × range, range, view_depth)`. Beyond it, the cue owns the ground shadow. [Flight](../../app/main.gd) resolves the current camera and magnifier ownership before applying the cue. It can skip terrain sampling under native coverage only when the entire possible footprint depth range stays inside the near region. Vertical is exempt as an aid, but Native and Off still suppress the projected route. The cue's light direction is bounded to at least 12° elevation, so it can separate from the native shadow within the low-sun handoff band. It cannot supply self-occlusion.

**Other vehicles.** The [vehicle cue](../../app/render/vehicle_shadow_cue.gd) covers helicopter, truck, quad and blimp only when projection is enabled and native maps are disabled, including under ShadowCore. After the camera moves, the [projector](../../app/render/projected_shadow.gd) checks the entire terrain-relative receiver including the blur border. A dirty mask outside the view waits until the next visible pose. Static field projectors and the fixed-wing planar aid keep their existing update rules. [Vehicle checks](../../app/tests/test_vehicle_shadow_cue.gd) cover a moving truck and quad, camera cuts and a secondary view.

**[Wreck planes](../../app/render/crash/wreck.gd)** are direct-shadow stand-ins, scaled by celestial strength and each fragment's current handoff at its flat receiver. Sleeping fragments follow the camera during pause. Zero celestial strength suppresses them; flowing moonlit time can have nonzero strength. Fixed and flowing sunlight use the [sky table's disc-beam rule](../../app/render/world/sky_state.gd), not sun energy multiplied a second time. Ambient contact darkening belongs to AO.

**Geometry and coverage.** [ProjectedShadow](../../app/render/projected_shadow.gd) collects bind-time geometry and follows `*_hinge` or explicitly tagged articulated parts. Known folds, mechanisms and gear retraction are tagged before binding. Untagged procedural motion and geometry hidden at bind can remain absent; wheel spin is not a new silhouette simulation. Tagged rotor blades follow their actual angle and blur visibility: stopped/slow blades can cast, hidden blurred blades do not. Hubs, blur copies and untagged rotor geometry stay excluded. The [blimp test](../../app/tests/test_airship_presentation.gd) checks the four rotating shafts with each skin.

Aircraft masks respect native caster eligibility per surface, including cast-shadow Off and blended canopies. Uniform scissor/hash coverage is approximated; textured alpha is still solid in this mask. Native field casters retain their actual material coverage and vertex deformation. The [Corsair imported-LOD proxy](../../app/render/aircraft_shadow_proxy.gd) is narrowly admitted by stock context, asset/manifest, livery, engine and Compatibility identity. Full collection remains its fallback; it is not fleet-wide shadow simplification.

**Automatic stock vehicle casters.** The C++ cooker produces position-only indexed meshes for the stock Jensen Ugly Stik and ION R5. At bind time the renderer matches the filtered triangle stream of each rigid part, including its local placement, before uploading it. A match supplies the smaller mesh and its original bounds. An unmatched part uses its full geometry. Live hinge poses, rotor visibility and redraw decisions use the same inputs in both paths. Set `OPENRC_AIRCRAFT_SHADOW_PROXY=cooked` or `full` at launch to compare them. Automatic selection uses the cooked casters for both eligible stock models. [Runtime selector](../../app/render/cooked_shadow_caster.gd) · [Cook and reproduction](../../tools/shadows/README.md#offline-vehicle-caster-cook)

**Receivers.** `Shadow.receiving_ground()` reads the session terrain along the light, refines height and fades a planar cue as sampled height deviation grows from 0.15 to 0.6 m. It does not fit a tilted receiving plane or query a nearer roof/object. Missing terrain queries keep the historical flat fallback. This approximation is not a general terrain/obstacle shadow solution. [Flight integration](../../app/main.gd)

**Field and cloud paths.** [Field projection](../../app/render/field_projected_shadows.gd) keeps at most 16 maps and 8,388,608 target pixels, with a 100 m scenery selection radius and bounded target sizes. It stops collecting when the minimum remaining target cannot fit. The [field policy](../../app/render/shadow_field_policy.gd) enables its additional native caster set only in explicit Native: eligible in-range population batches, selected scenery and at most two admitted shelters. Auto preserves projected field coverage for sources without native casters. Exclusions report material/range/budget reasons. Trees and grass keep their own visible/caster owners; a global technique does not make every plant cast.

[Atmosphere](../../app/render/atmosphere.gd) shares cloud state with ground, near grass and [water](../../app/render/lake/water.gdshader). Aircraft, buildings, trees, lake banks and countryside surfaces do not thereby become cloud receivers. The [four-tile cache](../../app/render/cloud_shadow_map.gd) reclaims unreferenced entries and retries refused consumers; failed or pending tiles keep the analytic path. Weather and cloud transport retain their accepted clock and identity.

**Bounded work.** The mask cache bounds projected corner displacement by half the blur, capped at 4 cm, or one coarser mask texel. Pose/visibility/scale changes still participate. Hidden field projectors release the full target to the engine's 2×2 minimum and rebuild it on reveal; aircraft cues retain their small target. Disabling the aircraft cue defers renderer nodes, but still captures bind-time geometry: collecting later could observe mutated Timber geometry. Keep this CPU/memory cost distinct from disabled GPU work.

<a id="2-pre-implementation-inventory"></a>
<a id="5-techniques-and-decisions"></a>
<a id="8-reuse-free-tools-and-existing-work"></a>

## Evidence and retained decisions

The [October 31 source/research ledger](../research/shadows-2026-10-31.md) records the 4.8-beta1 planning snapshot, including uncommitted inputs. It supplies research leads, not the current pin. The [original expanded design](https://github.com/bultodepapas/OpenRCsimulator/blob/4780b560261364f28ac81c7f3c172f4eb4693bde/docs/plans/shadows.md#5-techniques-and-decisions) retains detailed experiments and alternative controls. Recheck engine applicability before adopting one.

| Evidence | Scope and consequence |
| --- | --- |
| [S01–S03 settings](../research/visual-quality-implementation/VQ-04b/S01-S03-2026-10-31/README.md) and [S06 shelters](../research/visual-quality-implementation/VQ-04b/S06-shelters-2026-10-31/README.md) | Initial controls, ownership and bounded caster slices. Later audit repairs supersede their earlier combined-coverage and opaque-only descriptions. |
| [November 18 closure](../research/visual-quality-implementation/VQ-04b/shadow-audit-closure-2026-11-18/README.md) | RTX 3090 Windows, Compatibility and Forward+, 1080p/1440p/4K cost fixtures. The aircraft rotates in place; the pavilion is static. Three repeats at 1080p, two at larger sizes, short windows after warmup. These are not takeoff/landing or whole-flight tail measurements. |
| [ANGEL M1 screen](../research/visual-quality-implementation/VQ-04b/shadow-audit-closure-2026-11-18/README.md#apple-m1-angel-19201080) | Separate 1080p Mobile/Metal and Forward+/Metal fixtures. Overlapping per-viewport GPU timers cannot be added; the verdict uses per-run median wall time. It does not qualify native Retina output, physical presentation or pilot readability. |
| [NK-8a part walk](../research/native-kernel/NK-8a/README.md) and [NK-8b terrain samples](../research/native-kernel/NK-8b/README.md) | Implemented native presentation helpers with Windows equality/component evidence. These differ from the proposed geometry-preparation port below. The [November 28 M1 tour](../research/god-test/2026-11-28-m1-native-tour.md#native-kernel-on-macos-arm64) explicitly leaves additional batch parity open where direct probes skip. |
| [Cooked Stik and ION R5 casters](../research/visual-quality-implementation/VQ-04b/cooked-vehicle-casters.md) | Per-carrier geometry, cooked resource identities, rendered comparison procedure and packaging checks. |

The [SA-01–26 audit](https://github.com/bultodepapas/OpenRCsimulator/blob/f5d3c92059a1de0d5741619e9964449c1cb5f037/docs/research/shadow-audit-2026-11-17/findings.md) is not one blanket completed gate. Current dispositions are:

| Findings | Implemented response or retained limitation |
| --- | --- |
| SA-01/24 | Truthful Projected self-shadow/receiver limitation and resolved filter labels; structural limitations remain. |
| SA-02/06/09/20/21 | Aircraft handoff, bounded cue direction, shared strength and wreck-light policy; retain Vertical as an aid and moonlight behavior. |
| SA-03/05/19 | Articulation and material/rotor eligibility; untagged/hidden geometry and textured-alpha mask limitations remain. |
| SA-04/08 | Terrain-relative aircraft/vehicle cues; nearer receivers and planar fit remain limited. |
| SA-07 | Geometric mask reuse bound replaces the old angle-only threshold. Motion quality still needs qualification. |
| SA-10/15/16 | Tile recovery, independent cloud switch and water receiver; remaining receiver families are open. |
| SA-11/12/22/23 | Hidden target release, collection budgets, atlas parking and bind-time geometry retention. Disabled collection was measured, not removed. |
| SA-13/14 | Submitted globals and actual per-light state are reported separately. |
| SA-17 | Landing-light and field-flood shadow experiments rejected; a useful localized night-light case remains conditional. |
| SA-18 | Alpha-tested people and admitted non-blending native field materials are implemented; wider animated/LOD coverage remains open. |
| SA-25/26 | Cost producer and device-scoped fixtures exist. Moving-flight, integrated Windows GPU and native Retina gates remain open. |

**Rejected options and reopening conditions.** Landing-light shadows broadly darkened their own airframe-occluded beam; changing bias did not repair it. Field-flood shadows added draws without a useful localized result. Reopen S08 only for a demonstrated hangar/pit/night case. Mask simplification and MSAA changes did not justify their cost on the tested Compatibility/M1 paths; the initial vertex-bound interpretation was not confirmed by the later experiments. A cadence limit remains a motion-quality experiment. [Closure and negative controls](../research/visual-quality-implementation/VQ-04b/shadow-audit-closure-2026-11-18/README.md#follow-up-experiments-same-day)

High's screen-space contact configuration remains default-off after [GDU-11g wall banding](../research/engine-upgrade/GDU-11/implementation.md#gdu-11g--high-contact-shadow-experiment). TAA was not an established repair. Keep AO, contact rays, exposure, native maps and cue opacity independently reviewable. A light recipient mask is not an arbitrary caster/receiver matrix; the [ownership decision](../decisions/graphics-policy.md#one-owner-and-one-strength-for-direct-shadows) rejects doubled full-strength routes.

<a id="next-shadow-and-light-work-evaluated-2026-11-18"></a>
<a id="9-implementation-sequence"></a>

## Remaining work and dependencies

The next shadow-specific evidence is a matched moving-flight comparison, then the affected device/readability gates. The [roadmap](../../ROADMAP.md) ranks it against other work. Keep improvements conditional on a demonstrated defect or cost; an implemented setting is not a qualified preset.

| Step | Current status and next acceptance |
| --- | --- |
| S00 | Source inventory and fixture baselines exist. Renew caster/receiver/light, requested/effective settings and cold/active-flight baselines on current source. |
| S01 | Resolver, process-global owner and aircraft handoff implemented. Verify per-world ownership, retained previews, source veto/fallback and field coverage without duplicate darkness. |
| S02 | Six controls, group reset, persistence and live draft/revert implemented. Qualify malformed files, repeated/no-op Keep/Revert, relaunch/export, controller focus, translations and large text. Preserve unrelated settings and direct-launch isolation. |
| S03 | Allocation/range/filter candidates exist; no universal cheapest acceptable preset. Compare one atlas, cascade, distance, bias or filter change at fixed AA/exposure. Test FOV/autozoom, split blends, low sun and true orthographic views separately. |
| S04 | Known articulation, stopped blades and narrow Corsair proxy are implemented. Resolve remaining untagged/hidden-at-bind coverage; qualify installed gear/folds, full deflections, rotor blur transitions, scaled Workshop models and fast rolls without per-frame geometry rebuild. |
| S05 | Celestial strength, handoff and aid separation implemented. Qualify contact/penumbra readability. Any Standard AO/contact candidate needs its own budget and visual gate; preserve High's separate ambient-light treatment and rejected contact baseline. |
| S06 | Native shelters and alpha-tested people implemented. Qualify actual vegetation/actors, alpha/mip coverage, wind, shadow LOD and bounds with their owners. Near-grass casting is optional; screen-space contact cannot replace an offscreen caster. |
| S07 | Terrain-height/fade approximation exists. Test banks, ramps, shoreline, landscape switches and closer roofs/objects. Prefer valid native receivers; extend projection only with a stated approximation and visible fallback. |
| S08 | Local-light shadow defaults remain off after failed candidates. Before another trial, identify one useful lamp, rank stable selection and measure atlas/rebuild cost; only then compare 1/2/4-light proposals. A unified field/vehicle/race-gate shadow budget is not supplied by the existing decorative aircraft allocator. [Night-light ownership](night-flight-lighting.md) |
| S09 | Shared fixed/flowing sun strength and ground/grass/water cloud shade exist. Qualify twilight/moon handover, time acceleration, pause/reset and additional material receivers without a second clock or a physical-wind change. |
| S10 | Bounded caches and allocation controls exist. Finish presets only after evidence. New separate field/vegetation, AO/contact, local-light or restrained strength controls need implemented effects, truthful capability labels and safe rebuild boundaries. Custom preset classification remains proposed. |
| S11 | Windows/M1 fixture screens exist. Complete active-flight motion, cold-bake/reflection costs, frame tails, intended displays and affected packages. Three-aircraft GOD TEST is a useful workload, but add actual low approach/landing and low-sun/night cases it does not cover. |
| S12 | Keep current player/tool guidance aligned with accepted scope. Retain negative evidence and source identity; optional effects can be rejected instead of shipped. |

<a id="10-acceptance-matrix"></a>
<a id="11-verification-tools-and-first-implementation-packet"></a>

## Qualification protocol

Use the [shared measurement and visual gates](global-performance-visual-quality.md#baseline-protocol) and [shadow commands](../../tools/shadows/README.md). On ordinary displays start at 1920×1080, then higher resolutions and 720p. Apple Silicon Retina uses full-screen native panel pixels and a native-size 3D result after MetalFX where available; record output, drawable and internal extents separately. Use the qualified native flight backend for its supported route. Software tests, source-build fixtures, actual packages and pilot acceptance remain distinct.

Freeze source/assets/engine, physics backend, settings/AA/reconstruction, camera/input tape, field/time/weather, driver, thermal/power state and observers. Use at least three alternating A/B pairs with the shared warmup/active-window minimum; apply the stricter Apple protocol for Apple claims. Exclude competing rendered workloads and record exclusions. Separate cold allocation/loading/bakes from steady motion; report frame p50/p95/p99, worst bursts, simulation pace, shadow draws/primitives, update counts and peak/residual memory. Attribute root and offscreen work independently without adding overlapping timers. Recheck the combined preset.

| Dimension | Required cases for the claimed scope |
| --- | --- |
| Vehicle and view | Stik, Extra and P-51 initially; every affected fixed-wing, helicopter and ground family before shared promotion. Pilot autozoom on/off, approach, chase, orbit/inspection, actual overhead/orthographic views and Workshop scales. |
| Light and geometry | Noon, low sun, twilight, moonlit/moonless night, moving cloud shade and affected lamps. Wheels/skids, thin struts/fences, wing roots, leaf cutouts, grass edges, shelters, slopes and shorelines. |
| Motion | Taxi, takeoff, landing, bank/roll, controls/rotors, wind/actors, pan/zoom and light motion. Check 30/60/120/144 Hz presentation where supported. |
| Lifecycle | Home/Fly/pause/Workshop return, reset, crash/source destruction, field change, retained-world reattachment, Apply/Revert/defaults and renderer restart. Verify target release/recreation and long-session resource stability. |

Freeze close-view wheel/skid fixtures before testing the proposed ≤2-output-pixel contact gap at 1080p. Reject new acne, floating or doubled edges, cascade bands, stale motion, foliage rectangles and shadows through nearer receivers. Preserve the [lit-patch energy oracle](../../tools/graphics/README.md), underwing markings and moving-aircraft orientation against sky/field/trees. Review full images and normal-speed video; ROI diagnostics do not replace them.

Temporal comparisons need baseline A–A noise, candidate B and a deliberate flicker/jitter control. Moving-camera comparisons need alignment and disocclusion handling; per-frame FLIP is not a temporal-perception score. Freeze the incremental allowance against a named baseline. The original ≤2 ms GPU-p95 screen is a hypothesis, not permission to relax whole-frame, loading or combined visual budgets. [Temporal method](../research/shadows-2026-10-31.md#i15--image-differences-versus-temporal-shadow-stability)

Use the relevant projected/field/windsock/collection/blur/wreck, settings/ownership, landscape and native helper tests. Renew matching rendered evidence when behavior changes. The legacy `vq04a_verify.py` needs its documented pre-feature baseline. [Graphics tools](../tools/graphics.md) · [Shadow tools](../../tools/shadows/README.md) · [Debug bridge](../../tools/debug/README.md)

<a id="13-targeted-c-efficiency-work"></a>

## Native helpers and conditional geometry work

**Implemented:** NK-8a batches part pose/visibility walks through the existing native kernel, retaining `_part_pose`/`_part_visible` as the GDScript reference and fallback. It rebinds on part revision and retains rest/gone-node semantics. NK-8b serves matching prepared terrain to the fixed-wing render sampler, with reference fallback for unsupported inputs. Neither changes simulation ownership. The evidence above owns their measured component gains and platform limits.

**Still proposed:** the [C01–C06 investigations](../research/shadows-2026-10-31.md#third-round-six-c-efficiency-investigations) concern geometry preparation, scheduling, import and packaging. `Projected.collect()` already uses native packed transforms/appends and ordered accepted-triangle runs. The separate fallback `Shadow.silhouette()` caches its blurred image bytes. Attribute current traversal, packing, cutoff/bounds, allocations, mesh upload and GPU work before selecting another port; a first-load saving is not an FPS gain.

A geometry helper would take immutable transformed faces and cutoff parameters in one coarse call and return independently owned faces/counts/bounds. Preserve triangle order, float64 scalar cutoff (triangles at equality are rejected), nonfinite behavior, rendering-vector precision and ordered bounds expansion, including appended population vertices. Existing owners select sources and install results. Compare exact outputs and full binding/loading cost, including boundary overhead. Any blur port must preserve accumulation order, float32 stores and image/mip bytes. Use at least three alternating release-build process pairs; hold shaders and quality fixed for a CPU-only comparison.

Retain a working reference path and missing/incompatible-library refusal. C06's proposed geometry helper has its own API/precision/compiler/hash/package evidence and stays outside the physical evaluator ABI. Existing kernel helpers do not qualify a new RenderingServer ABI or every OS. A custom engine or renderer needs matching editor/export builds and an upgrade owner; a loader fallback cannot recover an arbitrary native crash.

Only an attributed construction hitch justifies C03 workers: snapshot on the owner thread, bound jobs/bytes, compute on CPU data, install only for the matching world/source generation, and reap tasks on reset/teardown. Never borrow scene nodes or immediately block the frame waiting for the job. C04 MultiMesh work needs current instance-preparation cost plus draw-count evidence. C05 first inspects imported shadow meshes; `ArrayMesh.shadow_mesh` needs matching positions/LODs, so a silhouette simplification requires a separate qualified caster. Alpha, deformation and asset provenance must survive regeneration.

<a id="12-deferred-research-and-completion-rule"></a>

The [research ledger](../research/shadows-2026-10-31.md#external-sources-and-applicability) retains RenderDoc/FLIP, XeGTAO/CACAO, meshoptimizer, vendor profilers and official/far-shadow examples with applicability and licenses. Reuse current engine/import/tool paths first. New AO ports, custom shadow algorithms, private renderers, ray tracing, colored transmission and volumetric self-shadowing require a demonstrated gap, maintained source/license evidence and their own renderer/package gates. Completion means a useful, readable, measured scope with truthful settings and a usable fallback.
