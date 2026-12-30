# Grass appearance and qualification

Scope: ground grass, imported near clumps and runway meadow appearance, their resource boundaries and remaining acceptance. Landscape **L** owns this task with **VQ**, **SC/LU**, **M5** and **RCV**. The [roadmap](../../ROADMAP.md#graphics-landscape-and-readability) owns priority; [landscape integration](../LANDSCAPE-PLAN.md) owns shared field and RC-ground gates. Physical vegetation, tire friction and terrain are outside this task.

For the proposed rework of the runway, worn paths, soil, gravel and their joins with plants, see the [ground surface realism plan](ground-surface-realism.md).

**Current status:** maintained foreground composition and the runway meadow are implemented. The enhanced ground/near-clump combination remains opt-in. Its full-session, static-seam, moving-view, owner and target-hardware gates remain open. Use [grass tools](../../tools/grass/README.md) for commands, the [implementation record](../research/visual-quality-implementation/grass-quality/README.md) for dated results, and the [44 investigations](../research/grass-quality-2026-10-17.md) for external references and alternatives.

## Current layers and ownership

| Layer | Implemented behavior and source |
| --- | --- |
| Ground surface | The default Club field binds the retained 2K Grass001 albedo/normal/roughness in ordinary field setup. The enhanced profile also binds them in the shared grass material builder. Ground detail and footprint determine their contribution. RC activities bind soil and grass independently. [Club setup](../../app/render/field.gd) · [Ground construction](../../app/render/ground.gd) · [Grass binder](../../app/render/grass_ground_material.gd) · [RC binder](../../app/render/rc_ground_material.gd) |
| Imported near clumps | Default Club scenery selects three downloaded species from validated pilot-relative rows. High caps short/tall/wispy at **67/42/41**, totaling at most **150 clumps / 49,579 source triangles**. R4 short plants are 4.5–11 cm; taller plants are 10–22 cm, grouped in smooth patches with their centers at least 1.5 m from managed edges. Restrictive fields may underfill quotas. [Placement and caps](../../app/scenery/imported_near_grass.gd) |
| Enhanced near clumps | High quotas become **100/30/20**, totaling **37,720 source triangles**, with the earlier 12–25 cm height range. Bounded wind uses a validated grass-only material adapter. Low/Balanced retain nested subsets within each profile; changing the profile is a separate comparison. [Selector](../../app/render/grass_quality.gd) · [Adapter](../../app/scenery/imported_grass_material.gd) · [Shader](../../app/scenery/imported_grass.gdshader) |
| Runway meadow | A separate layer of retained grass/flower/clover colonies, default **On**, follows scene quality. It uses deterministic cells, nested colonies/members, shared tint and terrain height. R4 scales whole grass plants near managed edges and the pilot, preserving non-grass heights; uniform scaling also narrows footprints. Wind is enabled independently of the enhanced preview. [Builder](../../app/scenery/runway_meadow.gd) · [Saved-setting decision](../decisions/presentation.md#scene-detail-and-birds) |
| Procedural fallback | When default Club scenery is unavailable or disabled, the field builder uses opaque procedural blades with wind and a **22–30 m geometric fade**. Imported clumps do not have that fade. [Fallback](../../app/render/near_grass.gd) · [Integration](../../app/render/field.gd) |

### Meadow lighting

The [plant library](../../app/scenery/imported_vegetation.gd) softens the baked root shading on three opaque Quaternius meshes. Their imported materials currently multiply the texture by a grayscale vertex mask that reaches zero. A cached render copy maps that mask to 0.60–1.00. This affects all placements of those meshes, including static near grass, the wind preview and other habitats. The original assets, alpha, normals, UVs, indices, LODs and materials stay intact. A painted colour or missing mask leaves the mesh alone. The woodland atlases are separate.

In the [runway meadow](../../app/scenery/runway_meadow.gd), whole-plant heights in the rough are 8–14 cm for common short, 14–22 cm for common tall and 18–30 cm for wispy tall. The existing cut near the strip and pilot can reduce them to 45% of those sizes. Photographic stems keep their height ranges. The [meadow shader](../../app/scenery/imported_vegetation_wind.gdshader) keeps the opaque blades' upward normals on both faces and reduces saturation toward the turf. The photographic cards retain their upward lighting direction with normal depth 0.28. The [circuit](../../app/vehicles/ground/track_vegetation.gd) shares the card treatment. Rotor wash in this shader still moves only the meadow cards.

These are artistic estimates. [Matched daylight views](../research/dynamic-lighting/field-review-2026-12-29.md#meadow-lighting) support the change on Compatibility. Review it in motion under low sun and overcast on Forward+ and Mobile. Check where the stems meet the soil, colour in shadow and the boundary between the meadow and static clumps before spending more triangles.

### Ground detail

Change **Settings → Graphics → Details → Ground detail** during play. **Simple** suppresses photographic grass on the main ground and worn walking shoulders. **Full** includes [filtered turf variation and directional wear](ground-surface-realism.md#build-the-first-comparison) at Club. **Ultra** adds two filtered samples of the existing grass tile at different scales. Green and straw patches remain visible beyond the photographic layer. On the runway, mower passes overlap and curve near the ends. Hardware recommendations and saved choices retain their previous values.

**Rotor wash.** On Ultra, a low helicopter or quad bends the turf lighting and nearby animated grass. The same [footprint](../../app/render/rotor/surface_wash.gd) roughens lake reflections and refraction. Helicopters use signed induced velocity and shaft tilt. Quads approximate the combined jet from hub placement, rotor speeds and propeller health. The footprint drifts with relative airflow and fades out at five rotor radii of travel. These distances and response strengths are artistic estimates. No contact, water elevation or vehicle force changes.

**Propeller wash.** On Ultra, [single-prop aircraft](../../app/render/rotor/propeller_wash.gd) with slipstream data lay the grass aft in a widening band. The effect uses the accepted exhaust-wash speed even with smoke off. It follows the displayed shaft, fades by four propeller radii above the surface and clears on engine cut or crash. Width, reach and strength are visual estimates. [Checks](../../app/tests/test_propeller_wash.gd) cover held frames, ground clearance and ignition cut.

The Club meadow’s grass cards, procedural blades and enhanced imported clumps respond. Static imported clumps keep their original materials. [Footprint tests](../../app/tests/test_surface_wash.gd) cover inversion, height, stopped motors and damaged propellers. Run the [rendered hover comparison](../../app/tests/check_surface_wash.gd) with the checked runner and a real renderer. Pass `-- --out=<fresh-directory>` for matched off, on, motion, clock wrap and reset frames. It uses an isolated HX-700 with fixed rotor inputs. Full-session motion and GPU cost still need separate checks.

At Club, Ultra gives the strip a perimeter cut and keeps the mowing visible from the side. The verge follows the meadow’s dry patches. When the [countryside](../../app/render/landscape_upgrade/countryside_surface.gdshader) is present, Ultra also adds variation along crop rows, paired tyre turns at their ends and worn gravel yards. The colour treatment includes roads and markings. Compare both thresholds, the base leg and the harvested field at the same exposure.

With field trees visible, Ultra gives the ground a cooler tint under the canopy and warmer leaf litter near the trunks. Projected shadows add soft shade that follows the sun. The [canopy map](../../app/render/treeline_ground.gd) uses tree positions and crown widths, so it stays in place when models change with distance. The [shader](../../app/render/treeline_ground.gdshaderinc) samples three representative crown heights and skips texture reads in the clear centre.

At Club, **Ultra** extends the [northern relief](../../app/assets/landscape/mountains/LICENSES.md) into [four foothill sectors](../../app/render/landscape_upgrade/valley.gd) outside the flat 1.5 km flying area. The added range is an artistic use of the elevation data. Slope, elevation and broad colour variation suggest gravel shoulders and damp ground. All four sides of each crop parcel have grass and soil margins.

On **Ultra** ground, set **Tree detail** to **Full** with Club countryside scenery for [field hedges and woodland understory](../../tools/scenery/README.md). Eight batches share the tree atlas and use the accepted wind and clock. They add one channel of low cover to the mipmapped ground map (RG8 instead of R8, up to 2048 × 2048). Simple trees release these batches. Hiding the treeline releases the ground map. Leaving Ultra releases the hills, planting and map. The [opt-in Full trial](tree-forest-quality.md#outstanding-decisions-and-acceptance) builds its own smaller footprint with nearby shrubs. These features change no contact surfaces, obstacles or saved defaults.

Use the `wood`, `foothills`, `hedges` and `kyoto_grove` daylight views to check alignment. Compare the same low circuit and moving pilot view on Full and Ultra, including the cost of switching settings. Green paradise retains its own flat terrain.

The [shared turf shader](../../app/render/grass_surface.gdshaderinc) gives the Club strip, procedural blade roots and enabled walking shoulders a common cut pattern. Lake banks share the underlying rough turf. The [photo contrast correction](ground-surface-realism.md#build-the-first-comparison) follows Grass001 wherever it contributes, including lake turf and the grass side of the RC track. Low and Medium scene detail keep the simpler path material. Imported clumps, physical surfaces and plant counts stay unchanged. Freeze scene detail, meadow and daylight for comparisons. Use `--ground_detail=full` and `--ground_detail=ultra` with the [field captures](../../app/scenery/capture_views.gd) or [daylight review](../../app/tests/capture_daylight.gd). Check moving views and frame cost before changing recommendations.

The field builder combines scenery/path/lake, RC-circuit and field-light exclusions before building grass. Keep these authoritative predicates and full transformed/deformed bounds. Grass introduces no colliders. Render wind and `sim_clock` are observations; **M5** owns physical weather. Each scene owns its materials even when immutable textures are shared.

### Budget scopes

Do not interchange source geometry, submitted primitives and engine counters:

| Contract | Authority and scope |
| --- | --- |
| Imported layout | `ImportedNearGrass.MAX_SOURCE_TRIANGLES` rejects layouts above **50,000 source triangles**. Species quotas cap clumps; mesh parts/material surfaces determine draws. |
| Meadow layout | `RunwayMeadow.MAX_SOURCE_TRIANGLES` separately caps **160,000 source triangles**. Bulk photographic cards use 40 m culling cells; expensive accents retain bounded species batches. This is not part of the near-clump allowance. |
| Scene view classes | [LU-34 data](../../tools/scenery/scene_budget.json) owns per-view subsystem and whole-scene draw/primitive limits. Its historical High fixture is **1280×720**, not 1080p or hardware qualification. Meadow has an allocation, but the recorded scene already exceeded whole-class totals; a matching reduction or owner allocation remains required. [Method](../research/landscape-upgrade/LU-34/README.md) · [Meadow measurements](../research/grass-meadow-techniques-2026-11-03.md) |
| Legacy grass capture | The isolated hidden/visible harness allows **+5 draws / +100,000 reported primitives**. This is a regression-test ceiling, not permission to exceed LU-34. [Capture contract](../../tools/grass/README.md#render-evidence) |
| Complete workload | The [global measurement guide](global-performance-visual-quality.md) owns frame pacing, sim/wall and the shared **+0.5 ms p95 allowance for all added visual work together**. [L9d-06](../LANDSCAPE-PLAN.md#rc-ground-close-views) additionally governs affected RC sessions. |

## Decisions and evidence limits

- **Retain assets before adding detail.** The preview reuses Grass001 maps at the established 1.4 m scale. A separate binder avoids changing RC soil coverage. Improve scale, sampling and silhouettes before density or resolution. [Material decision](../research/visual-quality-implementation/grass-quality/README.md#decisions-and-implementation)
- **Reject the Laplacian candidate, L9e-R1.** Screening found no clear close-view benefit for eight source-level filtered fetches instead of two. Disabled-detail/aerial parity did not establish a speedup. The retained patch/comparison closes this experiment; it is not pending work.
- **VQ-02a depends on the import.** The [earlier audit](../research/visual-quality-implementation/grass-quality/README.md#decisions-and-implementation) observed disabled vertex colours. The local 4.8 beta 2 import enables them on all three opaque grasses. [Check raw meshes separately](../../app/tests/test_imported_vegetation.gd). Static and wind materials both receive the cached render mesh, so the adapter comparison alone cannot detect a change to that mesh. Unsupported inputs retain the static materials. Exact calm parity remains open on llvmpipe.
- **Cache identity, recheck acceptance.** Imported placement caches deterministic species ranks, then rechecks live fields/masks. The independent full-scan reducer retains parity coverage. Historical layout timings demonstrate a bounded CPU improvement, not scene-load or GPU performance. [Audit](../research/visual-quality-implementation/grass-quality/README.md#2026-10-18-audit-and-optimization) · [Benchmark procedure](../../tools/grass/README.md#audit-and-optimization-checks)
- **Keep the preview opt-in.** Material, sampling, replay and startup/lifecycle checks cover their named source and fixtures. A focus-paused session was ineligible, two campaigns stopped before launch, and a later flight ended without a pacing report. None supplies a qualifying five-pair flight comparison. Preserve failed runs and original causes. [Integration](../research/visual-quality-implementation/grass-quality/README.md#2026-10-18-integration-follow-up) · [Second audit](../research/visual-quality-implementation/grass-quality/README.md#2026-10-18-second-audit-measurement-integrity-and-material-fidelity)
- **Do not conceal the boundary failure.** Default and enhanced imported captures both fail the static FLIP seam limit; identical/bad-seam controls work. The six-profile moving-boundary diagnosis did not justify a fade or relaxed threshold. Hidden/visible silhouette differences and perspective motion need separate interpretation. [Boundary evidence](../research/visual-quality-implementation/grass-quality/README.md#2026-10-18-audit-and-optimization)
- **R4 composition is delivered, acceptance is narrower.** Its 1080p Windows Compatibility stills and sampled camera traverse support maintained-height changes. They do not qualify live pacing, wind, other renderers, packages or pilot recognition. Strict native pixel-repeat qualification was not claimed. [R4 receipt and limits](../research/visual-quality-implementation/grass-quality/README.md#l11a-r4-maintained-foreground-composition--2026-11-09)

## Remaining work and dependencies

<a id="3-reviewable-implementation-sequence"></a>

| IDs / status | Next action and closure evidence |
| --- | --- |
| VQ-01c/01d, L9e-R2, L11a-R1, L15c — implemented preview; qualification open | Renew comparisons on the pinned engine and intended renderer. Inspect effective texture slots, source materials, actual allocations and settings. Run eligible complete sessions, moving RC/flight review and owner comparison before default adoption. |
| L11a-R3/R4 — implemented meadow/composition; combined acceptance open | Attribute current meadow cost against its allocation and the already-exceeded view classes. Obtain a matching reduction or explicit allocation, then check moving foreground/readability and the saved On/Off lifecycle. Do not silently raise totals. |
| L11a-R2 — conditional transition/batch repair | Review retained failures and the moving matrix first. Reproduce a discontinuity or submission cost across range/FOV, then compare one bounded batch split or root-preserving transition. Retain seam controls and separate image quality from work saved. |
| L9d-05 — conditional RC-local coverage | Proceed only if playtest still lacks near-ground silhouettes. Prototype capped world cells on supported rough surfaces, with deterministic borders, hysteresis and bounded uploads. Banks require authoritative height/normal sampling and alignment proof. Fixed-pilot placement remains independent. |
| L9d-06, L6c, VQ-06c — open combined qualification | Exercise both trucks, shared Home/flight views, moving-aircraft recognition, target devices and packages. Follow landscape/global gates; component captures cannot close them. |

This does not reopen completed RC material intake or tree-specific experiments. Qualify ground detail, near clumps, meadow and wind separately before their combination. Keep the accepted baseline available and the preview reversible without a physics migration. Choose subsequent work from a reproduced defect or measured bottleneck; no delivery date is implied.

## Constraints for the next change

### Surface and material

Keep maintained runway/rotor-pad edges and irregular rough-margin growth. The original **0–8 m surface / 0–12 m silhouette / 12–30 m transition** bands are experiment ranges, not accepted LOD thresholds. Judge projected size at the real FOV/output; zoom must not request field-wide high detail.

Use the [grass sampling](../../app/render/grass_surface.gdshaderinc), [turf](../../app/render/turf_detail.gdshaderinc) and [RC detail](../../app/render/rc_ground_detail.gdshaderinc) owners. Preserve world-metre scale, color versus linear-data interpretation, paired map coordinates/weights and transformed normal vectors when decorrelating UVs. Compute derivatives before discontinuous hash offsets. Retain footprint/distance filtering; compare existing 8×/16× references before changing it. RNM stacks distinct relief; it does not replace interpolation between alternative stochastic samples. Require flat-detail/detail-disabled controls.

The RC path already uses two samples per map across albedo, normal and roughness. Another complete layer can double that work; zero blend weight does not prove skipped fetches. Begin with the retained 2K set and existing pass. Additional maps need measured residency and an explicit allocation. Keep packed data lossless unless a measured error study admits compression. Parallax/displacement and extra full-field passes are outside the initial scope.

Preserve a source → effective import → adapter feature manifest: UVs, albedo, vertex-color enablement, normals, roughness/metallic channels, alpha, culling, filtering and shadow reception. Compare zero-amplitude front/back/local light before motion. The ground shader sets `SPECULAR=0` and adds its custom specular term only for RC dirt; binding a grass roughness map does not add a grass specular lobe. A different grass-lighting model needs its own matte-first comparison. Retain tip normals, avoid emissive grass or universal upward normals, and consider root-normal blending only for a demonstrated discontinuity. Grass shadow casting stays disabled.

### Placement, visibility and wind

Retain deterministic source/world-cell IDs, stable ties and nested quality subsets. Batch splits need actual part/surface counts and LU-34 headroom. Automatic mesh LOD does not provide independent per-plant LOD within a batch. Shader shrink/discard still submits geometry; cull whole bounds only when every instance is outside the envelope. Separate apparent coverage from submission cost, including above/side/reverse views.

The current adapter grounds its weight in source bounds, uses squared root-to-tip bending and caps horizontal displacement at **12% of plant height**. It consumes render-space wind and wrapped `sim_clock`, without a per-frame CPU plant loop. Preserve calm-zero, fixed roots, repeat/wrap, pause/resume and translated/yawed/uniformly scaled fixtures. Reject unsupported nonuniform transforms. Bounds and exclusions must include maximum bend. Future phase/stiffness variation needs bounded custom data rather than per-plant materials; verify precision on supported fallbacks.

For RC-local experiments, movement must not drag plants with the camera. Test cell crossings, speed, teleports, reset, Home return and failed builds. Texture normals do not supply terrain height. Compare grass, trees and windsock under the same recorded gust, separating visual plausibility from calibrated physical response. Wheel flattening, fixed-wing propwash deformation and persistent tracks remain deferred presentation work; they must not alter grip, contact or handling.

### Asset intake and renderer policy

Regenerate derivatives through the [grass](../../tools/grass/README.md#placement-source), [ground](../../tools/ground/README.md) and [vegetation](../../tools/landscape/vegetation/README.md) pipelines. The [Grass001 intake](../../assets/landscape/rc-ground/README.md) owns its ambientCG source, hashes and CC0 rights. Retain source URL, author/license, exact archive/map hashes, units and importer/generator identity. Do not author replacements while suitable retained or free licensed sources meet the need.

If retained assets fail a named criterion, compare at most **two challengers**: one cutout and one low-poly clump from the research shortlist. Inspect topology, UVs and effective materials first. Optional clover is not a required new asset; the 224,000-triangle Bermuda reference exceeds the current scope.

New look/performance work follows [Forward+/Mobile policy](../decisions/graphics-policy.md#compatibility-is-a-frozen-legacy-renderer), preserving a correct supported Compatibility fallback. Opaque geometry is the current near-clump contract. Proposed cutouts need mip-coverage/RGB-border and motion checks; no-mip is a diagnostic with a shimmer trade-off. Do not assume MSAA proves alpha-to-coverage, or adopt negative bias, alpha blending or TAA-dependent fades without renderer-specific proof. Custom mip import remains a separate proposal.

## Acceptance and reproduction

The [tool guide](../../tools/grass/README.md) owns launch, capture, audit, replay, package and lifecycle commands. Use fresh output directories and one rendered process at a time. Historical engine/driver/source identities stay attached to their results.

| Check | Evidence required |
| --- | --- |
| Effective configuration | Freeze engine/build/dirty-source and asset hashes, field, camera/FOV, input, weather/clock, scene/meadow/ground settings, output/internal pixels, cap/VSync and GPU/driver/power state. The post-collection observer checks active bindings and allocations, not GPU visibility. |
| Appearance and motion | Paired pilot/zoom, runway, rough edge, chase, overhead and both-RC low views in sun, low sun, dusk and headlights. Include grazing pan, driving/turn, low pass, camera cut and every transition. Use [1080p-first/Retina policy](../../AGENTS.md#display-resolution-priorities), with 720p legacy regression where applicable. Stills cannot establish temporal stability. |
| Material and sampling | Zero-wind source parity under transformed instances and front/back/local/occluder lighting; repeat/wrap and bounded motion. Use detail-off and independent supersampling controls to attribute aliasing without deleting useful detail to pass. |
| Boundary | The [seam tool](../../tools/grass/README.md#render-evidence) applies **3% mean absolute channel change / FLIP p99 ≤0.1** in every usable 25–35 m cell. Preserve matched calm/clock state, local strips, identical-reference and deliberately bad-seam controls. The imported failure remains open; motion diagnosis is separate. |
| Complete-session cost | This combined study requires **five alternating baseline/candidate pairs, 10 s warmup + 60 s measured per arm**, for each claimed workload/profile. Apply global p95/p99/sim-time gates and the stricter applicable RC gate. Paused, incomplete or mismatched runs are ineligible. Keep failures; separate captures/profilers from timing. |
| Metrics | Record frame-duration p50/p95/p99, available CPU/GPU channels, draws/submitted primitives, texture payload/allocation/residency, cold/warm construction and uploads. Retain monitor names, units/cadence and observer cost. Unsupported GPU zero is unavailable; wall interval is not GPU time. |
| Physics and readability | Compare accepted tapes, ticks, state/checkpoints and terrain/contact identities using [existing replay contracts](../FLIGHT-LOGGING.md) and the RC harness. No new physics goldens. Independently obtain randomized A/B pilot recognition and owner flight review with contrasting aircraft. |
| Delivery | Check fresh import/generation, packaged resources/licenses, private materials, shader logs, Home/Fly/both-RC/reset and the wider Workshop/DT soak. Qualify named lower-end Windows/Linux/macOS devices separately. A resource-only PCK check does not launch the exported application. |

<a id="9-second-round-decisions-and-experiment-queue"></a>

## Conditional research queue

The [R21–R44 research decisions](../research/grass-quality-2026-10-17.md) retain source citations, controls and reopen conditions. They are not 24 mandatory implementation tasks:

- **Unknown material/submission cost:** R26–30/R40–43 require feature/counter provenance; use a versioned RenderDoc capture on a supported target outside timing only when attribution needs it. First-use work belongs to the loading owner; preloading/hidden nodes do not prove pipeline warmup.
- **Source silhouette/filtering deficit:** R23/R35/R38/R42 trigger the two-asset and mip/edge comparisons above. R22/R40/R41/R43 normal/shading experiments require an isolated defect.
- **Sparse placement holes:** R21 permits offline progressive ordering within radial/habitat strata, preserving approximately 1/r density outside the center cap. Check ring counts, nearest neighbors, mask edges and identities. No per-frame ranking or uniform-Poisson claim.
- **Changed wind integration:** renew R24/R27/R39 source-feature and transform/direction fixtures before adding motion.
- **Residual transition:** R25/R44 permit bounded root-preserving shrink or coverage compensation, with exclusion/footprint and submitted-work checks. The inspiring mesh-shader implementation is not adopted.
- **Faint low-sun shadows on grass (finding of [VQ-RT-S8](../research/ray-tracing/VQ-RT-S8/README.md#proposal-for-the-grass-plan-grazing-sun-canopy-response), 2026-12-13): adopted the same day at the owner's request.** The flightline barrier's traced shadow did not show on the lawn at golden hour. [`grass_canopy.gdshaderinc`](../../app/render/grass_canopy.gdshaderinc) gives the lawn's direct sun a floor of 0.45. The floor fades out at the horizon and leaves the sun above about 27° unchanged. It applies in `ground.gdshader` (not on track soil) and `near_grass.gdshader`. The matte-first comparison covered noon, golden hour from the pilot and looking into the sun, sunrise, dusk and night, in both renderers. Noon, sunrise and night are unchanged; the lawn gains 9–26 % at sunset and golden hour, and the low-sun shadows read ([evidence](../research/ray-tracing/VQ-RT-S8/README.md#canopy-response-adopted-2026-12-13)). Open: translucency against the sun, a measured lawn reflectance at low sun, and owner flight review.
- **Separate authoring bottleneck:** R31/R32 permit a disposable, version-pinned scatter-tool trial. Open-field occlusion, terrain migration, legacy scatter tooling, mandatory clover and full Bermuda remain deferred (R28/R33/R34/R36/R37).
