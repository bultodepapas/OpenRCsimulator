# Aircraft visual fidelity and scalable detail

**Status:** research and implementation plan, 2026-11-29; creative research follow-up added 2026-11-30. **Owner:** aircraft/model and AS owners, with VQ/PT for rendering and measurement, AE/AC for Workshop/Creator, and DT for platform packages. **Steps:** `AS-VF-00`–`AS-VF-09`. No production graphics or simulation behavior changes in this research branch.

Source baseline: `259165077f0dce8a392601b1240e541b93119d9d`, Godot `4.8.beta2.official.cafc17a19`. The [dated investigation](../research/aircraft-fidelity-2026-11-29/README.md) owns measurements, limitations and sources; the [device campaign](../research/aircraft-fidelity-2026-11-29/hardware-campaign.md) owns the next experiments. Existing [aircraft contracts](../AIRCRAFT_CONTRACT.md), [Blender delivery guide](../BLENDER-AIRCRAFT-DELIVERY.md), [imported-aircraft quality plan](imported-aircraft-quality.md) and model-specific generators retain their authority.

## 1. Recommendation

Make the aircraft a high-quality foreground asset, with optional detail selected according to the player's hardware and preferences. Improve silhouette, shading, materials and visible mechanisms together. Keep an efficient flight representation for distant views and an independently bounded resource set for smaller machines.

Use Godot's existing native renderer and meshoptimizer implementation first. Add C++ where a measured CPU task benefits from bulk processing; do not build another renderer or move cheap orchestration into an extension merely to raise a triangle limit. Geometry, draw submissions, transparent pixels, material passes, texture residency, load latency and animation work are distinct costs.

The historical Corsair experiment is the main reason to explore a richer model: 5.66 million source triangles arranged into 97 surfaces were much faster in its isolated RTX 3090 fixture than the same source triangle count arranged into 5,723 surfaces. Automatic LOD was enabled, so this compares organization and LOD behavior together, not equal drawn-triangle workloads. That fixture does not qualify a five-million-triangle aircraft for the complete game, current renderer, or M1. The current g2.2 Corsair is already a 337,664-triangle asset, rather than the old approximately 100,000-triangle g1 model. See the investigation for the original data and AA-setting conflict.

## 2. Preserve the aircraft's identity and behavior

The **physical aircraft** keeps its v2 data, datum, float64 state, 240 Hz clock, controls, powerplant, gear, contact points, replay and accepted backend. A visual setting must not modify those values, change the scene's installed collision world, or claim additional aerodynamic mechanisms from additional meshes.

The **visual family** keeps semantic controls, pivots, rest transforms, propeller frame, gear carriers, section ownership and effect anchors. Every applicable, accepted control or mechanism must work at every offered detail level: for the Corsair this includes ailerons, elevator, rudder, flaps, retracts and wing folds. Other families keep their own capabilities. Additional cosmetic parts can have lower visual update frequency or be omitted when invisible; their accepted physical state must remain unchanged. Never lower flight simulation frequency to finance graphics.

There is an existing gameplay coupling to preserve: `main.gd::_advance_wing_fold()` checks the rendered model's fold capability and holds session throttle at idle until the wings are spread and locked. Every Corsair representation must retain that capability, timing and interlock. Do not classify it as optional cosmetic work or throttle its gameplay update at distance. Verify fold/unfold, throttle input, pause, reset and reload through the real main/session boundary; a pose-only check or standard replay is insufficient by itself.

The existing whole-GLB livery list is an appearance contract for the same airframe. A different triangle budget cannot be smuggled into that list. The model manifest is closed, Workshop snapshots pin exact hashes, skins bind to asset/UV identities, and paint targets can include exact surface indices. Follow the existing refusal and fallback contracts; an old frozen trial must never silently acquire different geometry.

### Proposed representation contract

Add a separately versioned, generated representation record through AS, with explicit readers and migration tests. The names below are design fields, not fields accepted by today's loader:

| Field group | Required meaning |
| --- | --- |
| Identity | Canonical visual-family ID; representation ID/revision; source/generator/toolchain hashes; exact GLB, import configuration and package-proof hashes |
| Quality and cost | Measured base/LOD triangles, surfaces, material variants, texture dimensions/formats, packed buffers, import/load observations, supported renderers; estimates labelled separately |
| Semantics | Stable datum, complete required control/gear/rotor node bindings, rest transforms, section mapping, optional detail groups, mechanism driver and accepted state source |
| Appearance compatibility | Per-representation livery/material/UV mappings; explicit skin, paint, lighting-film, marking and Workshop compatibility proofs |
| Proxies | Independently verified projected-shadow and damage/scuff representations; no inference of physical collision from render triangles |
| Resolution and fallback | Supported texture sets, intended camera envelope, available lower representations and deterministic selection policy; missing/corrupt proofs retain existing rejection behavior |

Resolve a representation before construction. Record the requested and effective choice in captures and new cache keys. Keep legacy manifest readers and saved trials intact; add a new descriptor binding only where a deliberate migration is necessary. Refresh affected shared-model dependency hashes and downstream descriptors through their generators, including exported-package proof tables.

## 3. Three layers of scalability

### 3.1 Resource selection at load time

Choose one geometry representation and one compatible texture/material set before loading. A small-memory preset must not load the showcase model and then hide most of it. Do not preload every quality level or every paint. Bound caches by estimated and measured bytes as well as entry count; review Home's three-model cache, thumbnails, shadow captures, Workshop, parked aircraft, companions and crash copies.

The first implementation applies representation/texture changes on the next aircraft construction. It can offer an explicit reload in a safe preview or between flights. A live tree swap is a later project: controls, gear, blur, lighting, paint, scuff BVHs, wreck sections, shadows and cached references would all need atomic replacement. Avoid that complexity in the first release.

### 3.2 Native screen-space mesh LOD within a representation

Retain automatic index LOD for suitable imported surfaces and measure what it actually produces. It reduces geometry submitted for small objects. It retains the original vertex buffers and normally retains the surface and material layout; it is not a memory or draw-call budget.

Add per-aircraft `lod_bias` policy that composes with existing per-node paint/stripe bias. Do not multiply a value repeatedly across settings changes. Store the authored baseline, calculate the effective bias once, and verify preview and flight use the same intended policy. The existing Scene detail viewport thresholds affect scenery too; keep an independent aircraft control and document how both combine.

Exercise both action orders, quality → paint and paint → quality, as well as repeated toggles, fallback paint and preview/flight reconstruction. `vehicle_paint.gd` currently stores and restores an original bias on repaint; a second independent writer can overwrite the chosen quality or progressively multiply it.

Procedural aircraft and Creator imports need explicit treatment. Editor import options do not generate LOD for a `SurfaceTool` mesh built in code. Prefer offline generation from trusted authorship where feasible; otherwise evaluate bounded native `ImporterMesh` processing during preparation. Never simplify geometry in the flight loop. Creator's untrusted-input admission ceilings remain in force; raising them requires a new bounded import policy, cancellation/memory/error handling and its own qualification.

### 3.3 Authored simplification of parts and materials

For distant or lower-quality representations, remove subpixel bolts, hidden engine internals and small hoses; collapse compatible static geometry within the same rigid transform, material, visibility and damage section. Keep functional control pivots and visible silhouette boundaries. Normal/AO/roughness maps can retain appropriate surface detail. Do not weld a flap into its wing, detach another section's descendants, or erase required skin/paint boundaries to meet a draw target.

Authored representations can reduce surfaces and shading work in ways index LOD cannot. Avoid two complete visible aircraft trees whose hidden copies still incur scuff, shadow, material or update preparation. Use hysteresis and inspect transitions from ground, chase, pilot and close-up views. Transparency-based visibility-range fading is Forward+-specific in this engine; Mobile/Compatibility need a verified alternative. A far aircraft's orientation, markings and silhouette must remain readable.

## 4. Proposed controls and experimental budgets

Player-facing controls: **Aircraft detail**, **Aircraft textures**, and **Aircraft effects**, with Auto/Low/Medium/High/Showcase where supported; keep **3D resolution** and reconstruction independent. Auto recommends a starting point from measured host characteristics; saved overrides win. Display requested versus effective quality when an asset or renderer does not support a choice. Preserve the existing renderer, scenery, shadow and reconstruction controls.

These are **Corsair-specific candidate authoring ranges to test**, not fleet-wide minimums, measured hardware limits, defaults, acceptance ceilings, or permission to raise Creator limits. The existing approximately 38k–43k-triangle X8/Timber source GLBs need not acquire extra geometry to qualify as High:

| Candidate | Close-view geometry to explore | Typical texture candidates | Intended question |
| --- | ---: | --- | --- |
| Low | 60k–120k triangles | 1k main atlas, selected 512 maps | Can smooth silhouette, readable colors and all required moving surfaces survive with a smaller resident asset? |
| Medium | 150k–250k | 2k base color, 1k–2k auxiliary maps | What improves visibly over Low in ordinary flight and Workshop? |
| High | Current Corsair 338k, then 450k–750k | 2k–4k where pixel coverage supports it | Which silhouette/gear/cockpit improvements justify their complete-scene cost? |
| Showcase | 1.0M–1.5M initially; higher only as an experiment | Selected 4k; 8k only with close-view evidence and a memory budget | What is the useful quality frontier for a fast GPU and inspection camera? |

Do not globally up-subdivide the reduced g2.2 mesh to claim a higher-quality aircraft. Recover genuinely missing shape from the correct author master and retain the accepted three-blade F4U-1D configuration. The external R59 master is not available in this checkout; archived measurements and the frozen game deliveries are available. Keep each new candidate reproducible from its owning source pipeline.

Treat surfaces and material passes as separate experimental axes. Start from the current Corsair's approximately 57 surfaces; test consolidation and selected new parts without assuming a universal 50- or 100-draw limit. A surface count is not an observed frame draw count: shadows, depth, blur, emission and additional viewports can multiply submissions. Likewise, do not assign an RTX 3090 class from GPU name alone or treat all M1 systems as identical.

For a 60 Hz target, the complete frame has about 16.67 ms; for 120 Hz, 8.33 ms. Allocate a marginal aircraft allowance only after measuring the matching baseline and leaving operational headroom. Track CPU and GPU overlap instead of adding their asynchronous durations. A scene already missing its target cannot accept a richer preset solely because the aircraft-only bench is fast.

## 5. Art and texture pipeline

Prioritize the outline and curvature of the fuselage, gull wings, cowl, canopy, leading edges and wheel shapes. Then add visible cockpit framing, engine-front detail, retract links, gear-door interiors, intake vanes and recognizable mechanisms. Bake panel seams, rivets, subtle dents and fine fasteners where they do not affect the silhouette. Spend geometry according to the actual camera coverage and pose envelope.

The previous Corsair study found many hidden master triangles and severe variation in visible coverage. Its old inverted fuselage was a winding error, not a low-poly limit; current authoring checks must retain outward orientation, normals, tangent parity and back-face behavior in Godot. Inspect both textured and neutral clay views so a normal map does not conceal damaged topology.

Keep approved coordinate and naming conventions, metres, datum, semantic hinge axes and `openrc_section` tags. Preserve open/closed canopy, gear, flap, fold, tailhook and propeller poses. The current cowl flaps wait for separated authored geometry; adding their triangles does not automatically supply a working driver. Never blanket-remove nonmanifold/open surfaces merely because a generic asset checklist suggests it: the aircraft's accepted shell and rendering requirements decide.

Textures need deliberate UV density, mirrored-lettering checks and consistent color management. Use correctly interpreted base color, normal and roughness/metallic/AO data; pack channels only when the current material/import pipeline supports their semantics. Bake from the same tangent basis used in the exported GLB. Use mipmaps and suitable anisotropic filtering, and inspect shimmering, minified markings and grazing surfaces in motion. Higher resolution cannot fix incorrect normals, UVs or material response.

Test 1k/2k/4k versions of the same content separately from geometry. One full-mip square RGBA8 map costs approximately 5.33/21.33/85.33 MiB at 1k/2k/4k before a supported block format; four maps multiply that cost. File PNG/JPEG size is not GPU residency. Record the actual imported platform formats and shared allocations. On M1, unified memory is shared with the OS and game; do not add overlapping process and GPU counters as independent budgets.

Split paint from geometry only after proving equivalence. The current Corsair's whole-scene livery packaging is a concrete candidate for shared geometry plus material/texture overrides, but it includes material/surface-layout differences. Content hashing measures duplication, not a free transformation or a guaranteed release-size saving. Keep exact source provenance and retain old skin readers; introduce reviewed per-representation mappings rather than weakening hash checks.

## 6. Native C++ strategy

| Candidate | Native approach and decision rule |
| --- | --- |
| LOD generation | Reuse Godot's native meshoptimizer/ImporterMesh pipeline. Test preprocessing during build/import and cache by exact inputs. A second extension around the same call adds little by itself. |
| Runtime import/preparation | Profile decoding, deduplication, tangent generation and bounded simplification separately. A native batch compiler may help Creator, but admission, expansion limits, job ownership and main-thread resource publication remain required. |
| Many moving visual parts | First cache node/section bindings and skip unchanged cosmetic updates. If CPU cost remains material, evaluate a native bulk transform calculation returning detached results; preserve the main-thread scene-tree boundary and accepted clocks. |
| Scuff/BVH and damage preparation | Audit high-poly scans, hidden representations and duplicated geometry. Prefer shared immutable structures and bounded proxies where semantics permit; consider native bulk builds after identifying the bottleneck. |
| Shadows/geometry buffers | Reuse the existing native shadow-pose seam and engine buffers when qualified. A new mesh cannot inherit the current narrowly hash-qualified Corsair mask proxy. |
| GPU-bound materials/pixels | Change shading, transparency, passes, LOD or resolution as evidence dictates. Translating orchestration into C++ does not reduce the work the GPU receives. |

Require a comparison against the best simple implementation, actual whole-scene p95/p99 benefit beyond run variation, no new hitches, bounded allocation and target-platform package validation. Use small, coarse native calls rather than a script/native boundary for each vertex or bolt. Qualify Windows x86_64, Linux x86_64 and macOS arm64 independently against the exact engine ABI; keep supported fallbacks and actual-backend reporting. No physics backend rewrite is part of this visual project.

### 6.1 Findings from the twenty C++ investigations

The [AS-VF-00-R1 follow-up](../research/aircraft-fidelity-2026-11-29/cpp-geometry/README.md) completed two sequential batches of ten source investigations and a separate raw-Corsair C++17 probe. The pinned editor importer already performs attribute-aware simplification and cache/fetch ordering; Godot also supplies xatlas-based UV2 unwrapping, native BVHs and partial mesh-buffer updates. Compare proposals against those existing paths.

Prioritize an authored constrained-LOD/semantic-consolidation prototype with independent shape, UV/tangent, pose and skin checks. Generic pruning can remove locked small components; automatic surface-name matching does not prove material compatibility; nonuniform/mirrored transforms need validated normal/tangent handling. Preserve authored paint UV0, and make the baking and runtime tangent bases agree rather than assuming generated tangents match MikkTSpace.

For AS-VF-07, the most concrete update candidate is Timber's fixed-topology cable/coil surface rebuild. Compare a format-correct region update before moving calculations into a new extension. Scuff placement already caches native `TriangleMesh` BVHs; a new library must beat that baseline, including preparation and ownership. Keep jobs bounded through existing owner/generation/cancellation rules and bind prepared caches to trusted derivation, not only a declared source hash.

The standalone probe's constrained 10% target produced 45,520 geometry-only or 66,390 normal/UV-weighted triangles from the same 337,664-triangle source. Its estimates and compact counts do not qualify appearance, native Godot LOD parity, residency or device performance. [Probe settings and evidence](../../research/aircraft-fidelity-2026-11-29/cpp-geometry/README.md) own those numbers.

Defer mesh-shader/virtualized-geometry/Hi-Z renderer integration until the simpler representations and targeted updates fail a measured requirement. Metal capability, M1 versus M3 hardware and Godot exposure are separate questions; preserve an ordinary indexed path and qualify every proposed backend. Codec/quantized GLB routes also need explicit loader and complete-package verification.

### 6.2 Creative combinations to test

The [AS-VF-00-R2 follow-up](../research/aircraft-fidelity-2026-11-29/creative-geometry/README.md) adds twelve source studies, mathematical derivations and six proposed experiments. Its executed C++ probe uses synthetic geometry/masks/costs; it supplies no aircraft GPU result. Prioritize semantic part allocation and error-controlled curves alongside constrained authored LOD (E01), and a finite-shutter extension of the existing measured propeller profile (E02). Both need rendered comparisons and existing lifecycle/identity gates.

Coordinate geometry, texture and specular detail (E03) through independently prepared resource sets first. Compare existing Godot roughness controls before adding moment textures or a new shader. The pinned engine includes experimental streamed textures, but the Corsair's embedded Basis path creates `PortableCompressedTexture2D`; a streaming flag alone does not migrate those resources. A disposable import/rebinding pilot must demonstrate paint/UV/material equivalence, actual renderer support, residency and upload behavior, with a normal Compatibility fallback.

Use an offline 18-candidate geometry/texture/allocation experiment before a larger optimizer (E04). Any later runtime index-LOD controller needs asynchronous timing, delayed-sample attribution, damping and one owner composing user settings with paint's existing `lod_bias` behavior. Index selection alone is not geometry-memory reduction; do not replace the constructed aircraft mid-flight or change the physics clock to fund visual detail.

Keep rigid full-sphere impostors (E05) conditional on a real distant/parked workload. Bound analytic/SDF fittings and Gaussian-splat references to separate experiments (E06); depth, shadows, paint, moving nodes and platform support must be demonstrated. The [mathematics and experiment designs](../research/aircraft-fidelity-2026-11-29/creative-geometry/math-and-experiments.md) define per-combination baselines, ablations and stop conditions. A corresponding-point projection bound, sampled mask integral or Pareto score is not a complete visual or hardware acceptance result.

## 7. Execution plan and acceptance

| Step | Work | Evidence/status |
| --- | --- | --- |
| AS-VF-00 | Audit current sources, asset costs, native LOD behavior and historical device measurements | This research branch: raw asset inventory, isolated pinned-engine import probes and source review. GPU, visual and device acceptance remain open. |
| AS-VF-01 | Close the target-device baseline and instrument effective dimensions/renderer/backend/asset/quality | Matched RTX 3090 and M1 runs with complete receipts and stable retained scenes; resolve historical AA and resolution ambiguities. |
| AS-VF-02 | Prototype Corsair authoring tiers and independent low-memory texture sets | Correct source/rig, clay and textured comparisons, per-part visibility rationale, winding/UV/normal checks, valid full-travel poses; no fake quality from subdivision. |
| AS-VF-03 | Specify representation and appearance compatibility contract | Closed versioned schema/readers; bad identity/missing asset refusals; old trial and skin behavior preserved; default/fallback rules explicit. |
| AS-VF-04 | Integrate construction-time selection, preferences and bounded caches | Home, flight, Workshop, previews, companions/parked and package paths agree; only selected resources loaded; caches isolate revisions and instances. |
| AS-VF-05 | Tune automatic LOD and authored far/detail proxies | Measured LOD coverage for imported and procedural paths; smooth pose/transition/readability on all renderers; shadows/blur/wreck/scuffs preserve meaning. |
| AS-VF-06 | Share compatible geometry across liveries and reduce preparation duplication | Exact geometry/UV/hierarchy checks, material mappings, no cross-instance paint mutation; measured package/RAM/load reduction and migration proof. |
| AS-VF-07 | Profile and implement only justified C++ batches | Actual CPU profile, controlled comparison, whole-scene effect and three-platform/package verification; retain simpler path when benefit is absent. |
| AS-VF-08 | Qualify presets and sustained operation | Target display cases, cold/warm loading, daylight/night, moving mechanisms, five short matched pairs and sustained finalists; complete hardware campaign. |
| AS-VF-09 | Generalize and document authoring/player behavior | Repeat on a simple trainer, jet, flying wing and articulated rotorcraft as applicable; generated contracts and player controls stay consistent; release gates remain owned by CI/DT. |

Order: 00 → 01/02 → 03 → 04/05 → 06 → optional 07 → 08 → 09. Source artists and device access determine elapsed time. A planning allowance is roughly 1–2 weeks for baseline and Corsair candidates, 2–3 weeks for contract/selection integration, and 1–2 weeks for cross-platform qualification; this is an estimate, excludes unknown art repairs and is not a delivery commitment. Native work is scheduled only after its profile exists.

Verification reuses the relevant manifest/imported-model/render-contract/livery/custom-skin/customization/Workshop/Creator/scene-detail/projected-shadow/scuff/wreck/gear/propeller suites at the existing owning seams. Add tests for the new contract's actual risks, not tests that mirror a settings dictionary. Representation changes need full pose and independent-instance checks, imported/package proofs and exact replay or unchanged physical-output comparisons on the same backend where appropriate. A headless pass does not qualify pixels, a screenshot does not qualify physics, and an isolated render does not qualify the complete game.

## 8. When additional complexity stops being worthwhile

Find a useful frontier, not the largest number the GPU can draw. Stop increasing a candidate when visual improvement is absent at its intended camera, normals/LOD transitions worsen, control orientation becomes less readable, load/switch latency or memory grows disproportionately, or the complete scene exceeds its declared pacing/thermal budget. Repeat a marginal result to separate it from variance.

Preserve the cheaper candidate as a valid preset and document the failing scene, dimensions and settings. High/Showcase remains optional; Low must still look like the same aircraft, with correct moving surfaces and readable color separation. The device campaign supplies the measurement protocol and gates. No current evidence establishes a universal maximum triangle count for either the RTX 3090 or the M1.
