# Aircraft fidelity: current costs, native LOD and the next quality tiers

**AS-VF-00 · 29 November 2026 · research complete; production and target-device qualification open.**

The recommendation is to support richer aircraft through reproducible authoring tiers, independent texture sets, native screen-space LOD and explicit resource budgets. Reuse Godot's existing C++ renderer and simplifier. Introduce additional C++ batches only after profiling a remaining CPU bottleneck. A triangle count alone cannot describe the cost or the visible quality of an aircraft.

The [implementation plan](../../plans/aircraft-visual-fidelity.md) defines AS-VF-01…09, the proposed representation contract, player controls and acceptance gates. The [hardware campaign](hardware-campaign.md) defines the RTX 3090, M1 and lower-tier experiments. This record contains the evidence behind that plan. [Primary engine sources](sources.md) and [reproduction instructions](../../../research/aircraft-fidelity-2026-11-29/README.md) are retained alongside it.

**C++ follow-up, AS-VF-00-R1:** [Twenty investigations in two sequential batches](cpp-geometry/README.md) now compare primary GitHub implementations and official guidance against the existing native engine paths. They cover triangulation, constrained LOD, buffers/codecs, merging, meshlets/streaming, subdivision, UV/tangents/baking, BVHs, moving geometry, jobs, indirect culling, independent error and prepared caches. A separate [C++17 Corsair probe](../../../research/aircraft-fidelity-2026-11-29/cpp-geometry/README.md) retains exact raw-input preservation checks and constrained-simplification/analyzer results; those CPU models are not incremental Godot gains or GPU/device qualification.

**Creative follow-up, AS-VF-00-R2, 30 November:** [Twelve further investigations](creative-geometry/README.md) combine alternative representations, sampling, task-aware detail and constrained resource allocation into six concrete experiments. A [standalone synthetic C++ probe](../../../research/aircraft-fidelity-2026-11-29/creative-geometry/README.md) checks perspective-error bounds, circular tessellation, periodic shutter integration and a discrete-allocation counterexample. Source review identifies the pinned engine's experimental texture-streaming path and the existing propeller profile as conditional starting points. These findings do not add a production renderer or establish target-device performance.

## 1. Scope and evidence identity

Repository: `bultodepapas/OpenRCsimulator`. Audited source: **`259165077f0dce8a392601b1240e541b93119d9d`**. Engine: **Godot `4.8.beta2.official.cafc17a19`**, downloaded through the pinned [engine helper](../../../app/get-godot.sh) and verified by that helper's checksum. The fresh probe also records the executable's SHA-256.

| Evidence class | What was actually done | What it establishes |
| --- | --- | --- |
| Current source audit | Registry, model/Workshop/Creator contracts, graphics settings, paint, articulation, effects, shadows and cache consumers | Integration constraints and candidate work; no measured speedup |
| Fresh raw asset census | Read all **22 tracked runtime-aircraft GLBs**, 344,764,736 bytes (**328.79 MiB**) | Source topology, active scene instances, embedded images, hashes and content duplication |
| Fresh pinned-engine experiment | **12 headless cases**, including four controlled editor-import settings for the Corsair and two runtime conversion routes | Imported mesh/LOD/shadow structure and packed byte counts, with negative controls |
| Historical device evidence | Reviewed retained RTX 3090 and M1 records from October and November | Scoped leads and known measurement problems; no current hardware limit |
| New RTX 3090/M1/low-tier measurements | **Not performed** | No new FPS, GPU-residency, rendered-quality or sustained-device claim |

This session exposes a Linux x86_64 CPU environment, no GPU device nodes, no NVIDIA utility, no retained host SSH configuration and no configured test pool. `testctl pool hosts` reported the absent pool configuration. The [environment receipt](../../../research/aircraft-fidelity-2026-11-29/evidence/environment.json) records that limitation. No host settings, keys, source deliveries, production assets, renderer defaults or simulation code were changed.

Four delegated reviews covered native engine behavior, historical hardware evidence, current runtime integration, and an independent adversarial review. The inventory helper was then delegated separately while the pinned-engine experiment and plan were assembled. Corrections resulting from that review are recorded in §7.

## 2. Fresh asset and native-import observations

### 2.1 What the current aircraft sources contain

The seven representative source scenes below were imported into an isolated project with their checked-in `[params]` settings. Raw GLB active-scene counts agree with the imported scene in every case. “Surfaces” means mesh surfaces/material partitions, **not measured frame draw calls**. “Stored minimum” sums the smallest available LOD index set for each surface, retaining its base indices where no LOD exists; it is **not a camera-selected frame count**.

| Source asset | Base triangles | Mesh instances | Surfaces | Surfaces with generated LOD | Sum of stored minimum triangles |
| --- | ---: | ---: | ---: | ---: | ---: |
| F4U Corsair g2.2, default paint | 337,664 | 46 | 57 | 57 | 15,312 |
| Avanti S A200 | 146,652 | 38 | 105 | 92 | 17,624 |
| Turbo Lumber Evolution / Timber | 42,519 | 21 | 49 | 44 | 10,140 |
| MoonRunner X99 | 38,504 | 11 | 24 | 16 | 6,396 |
| Skywalker X8 | 38,504 | 11 | 24 | 16 | 6,396 |
| HX-700 current GLB | 103,348 | 22 | 62 | 53 | 3,294 |
| HX-700 articulated source | 345,236 | 78 | 208 | 180 | 27,074 |

Sources: [raw inventory](../../../research/aircraft-fidelity-2026-11-29/evidence/asset-inventory.json), [full import census](../../../research/aircraft-fidelity-2026-11-29/evidence/import-census.json), [compact derived summary](../../../research/aircraft-fidelity-2026-11-29/evidence/summary.json). Exact file, engine and script hashes are in the [import manifest](../../../research/aircraft-fidelity-2026-11-29/evidence/import-manifest.json).

The articulated HX-700 is a [neutral articulated source delivery](../../../assets/aircraft/hx-700/articulated/README.md), not evidence that this complete rig is qualified for flight. Timber receives additional [procedural visual details](../../../app/aircraft/timber_visual_details.gd). The table therefore describes imported source scenes, not the fully prepared flight tree. All seven samples have zero glTF skins and zero morph targets; later deformation, blur, lighting films, scuff/wreck structures and procedural additions are outside these buffer counts.

The 22-file inventory includes every Corsair livery, MoonRunner/X8 variants and the Stik's `os61_engine.glb`. That engine alone has 149,346 triangles; it is **not** a count for the full procedural Stik. The complete procedural families require their own prepared-runtime census. Surfaces that have no generated LOD must be examined individually; a fleet-wide “LOD enabled” setting does not prove effective simplification on every surface.

**Implication:** the current Corsair is already substantially richer than its old approximately 100k-triangle g1 delivery. The Avanti has fewer source triangles but more surfaces. The articulated helicopter is close to the Corsair's triangle count with considerably more surfaces and parts. Each needs its own cost analysis; a shared triangle ceiling would hide these differences.

### 2.2 Corsair negative controls: what LOD does and does not save

All controls use the same default g2.2 GLB, SHA-256 `9fa3b86a9b33cdc16eefde328b347bb8af2c4191684f4c7db922acf7ba2c0851`. The editor controls alter one import setting at a time. The runtime routes are a separate comparison.

| Case | LOD surfaces | Stored minimum triangles | Main packed geometry, bytes | Extra LOD indices, bytes | Separate shadow-mesh packed bytes |
| --- | ---: | ---: | ---: | ---: | ---: |
| Editor, checked-in settings | 57 | 15,312 | 11,542,522 | 1,914,330 | 5,976,222 |
| Editor, LOD generation disabled | 0 | 337,664 | 9,628,192 | 0 | 4,061,892 |
| Editor, vertex compression permitted | 57 | 15,312 | 11,504,002 | 1,914,330 | 5,969,534 |
| Editor, shadow-mesh generation disabled | 57 | 15,312 | 11,542,522 | 1,914,330 | 0 |
| Direct runtime GLTF conversion, defaults | 0 | 337,664 | 9,457,916 | 0 | 0 |
| Runtime conversion, explicit native LOD generation | 57 | 15,282 | 11,373,110 | 1,915,194 | 0 |

The checked-in editor import produces LODs for **all 57 surfaces**. The stored minimum total is about **4.53% of the base triangles**. This demonstrates useful simplification capacity, not a 95.47% frame-time reduction. Screen coverage, thresholds, part scale, pose and shadow selection decide actual work.

The LOD and no-LOD controls both retain **7,602,208 bytes of vertex/attribute/skin data** and the same 267,368 stored vertices. Automatic LOD adds about **1.83 MiB of alternate main index buffers** rather than freeing the base geometry. It also preserves the surface/material organization. Consequently, low-memory mode needs a genuinely smaller representation and texture set chosen **before loading**; increasing the LOD threshold alone is insufficient. The [pinned engine sources](sources.md) explain the allocation model.

Allowing vertex compression saved only **38,520 bytes, or 0.334%**, of the main packed geometry in this sample. It is a measured negative result against expecting a large memory win from one import checkbox. Its visual precision was not rendered or accepted, and the production setting remains unchanged.

Disabling generated shadow meshes removed the separate resources while leaving the main mesh unchanged. This is a structural control, **not a recommendation to disable shadows**: generated shadow meshes can reduce rendering work, and the renderer's alternatives must be profiled. They are also different from OpenRC's projected aircraft-mask proxy.

These values are packed surface bytes exposed by the headless rendering server, summed once per distinct main/shadow resource and deduplicating those resource identities independently. They exclude allocator alignment, driver copies, textures, scene objects and later runtime additions. They are **not measured VRAM, process RAM or GPU timing**. The imported baseline `.scn` is 50.27 MiB versus a 19.10 MiB source GLB, another reminder that source size, import-cache size, export-package size and residency are different quantities. [Imported file receipt](../../../research/aircraft-fidelity-2026-11-29/evidence/imported-files.json).

### 2.3 Explicit native generation is available, but import routes differ

The direct `GLTFDocument` path did not run editor LOD or shadow processing automatically. Calling native `ImporterMesh.generate_lods(20.0, 0.0, [])` before scene/ArrayMesh conversion produced LODs on all 57 surfaces. It retained a different vertex layout from the editor route, and it did not create shadow meshes. It is not byte-for-byte editor parity.

The retained run observed 504.305 ms in synchronous LOD generation for that single sample. This is a **single CPU observation**, not a loading benchmark, target-machine timing or background-job qualification. It supports doing expensive preparation outside the flight loop and measuring cancellation, memory and publication separately. Do not compare the probe's mixed cached load timings as a speedup.

Crucially, OpenRC Creator uses its own bounded [visual builder](../../../app/workshop/creator/visual_builder.gd), not this direct conversion route. The experiment proves an engine capability. It does not prove that Creator has acquired LOD, that arbitrary skin/morph inputs work, or that its admission ceilings can be raised safely. Procedural `SurfaceTool` models likewise need an explicit preparation path.

## 3. Textures, colors and repeated livery data

The default Corsair has 14 source materials: 13 opaque and one blended. Its six embedded images comprise five 2048×2048 maps and one 1024×256 propeller image. Roles include base color, normal and packed ORM. This is already a textured PBR source; further quality should address UV density, shading accuracy and visible coverage, not only larger files.

The inventory computes full mip-chain costs for two hypothetical encodings, deduplicating identical encoded images within a file. They are analytical comparisons, not actual imported platform formats:

| Source texture set | Original dimensions, RGBA8 | Original dimensions, 4×4/16-byte blocks | Capped at 1024, RGBA8 | Capped at 1024, same block model |
| --- | ---: | ---: | ---: | ---: |
| Default Corsair | 108.00 MiB | 27.00 MiB | 28.00 MiB | 7.00 MiB |
| Avanti | 262.92 MiB | 65.73 MiB | 70.92 MiB | 17.73 MiB |

The cap preserves aspect ratio and only downsizes; it does not upscale current 2k content to pretend to be 4k. A real high-resolution tier needs authoring/baking at the intended quality. Actual color/normal formats, compression, mip selection, duplicated resources and renderer behavior must be measured on each platform. A 1k option can substantially reduce a texture set's theoretical footprint, whereas geometry LOD alone cannot provide that saving.

There is also a packaging opportunity:

- The **13 Corsair GLBs occupy 275,507,084 bytes, or 262.74 MiB**, as separate tracked files.
- They share **269 content-identical geometry accessor groups**, totaling 11,888,162 logical payload bytes for one copy of that common set.
- Across all 22 files, embedded image payloads total 118,115,733 encoded bytes; unique encoded content totals 66,642,074 bytes. The repeated-content difference is **51,473,659 bytes, or 49.09 MiB**.

These hashes demonstrate duplication but do not establish byte-identical primitive layouts: complete primitive fingerprints differ, and liveries have 57–58 surfaces and 14–15 materials. The existing [F4U-20 integration](../f4u-corsair/F4U-20/README.md) already records per-triangle position/normal/UV0 and hierarchy/rest-transform equivalence through the model compiler; surface splitting explains some representation differences. Reuse that established proof rather than treating a fingerprint difference as a shape defect. The new census does not measure a release-package or live-memory saving. A future shared-geometry livery system still needs canonical material/UV mappings, preserved skin and paint contracts, and a measured package/loading comparison. Keep exact existing bindings until that migration has its own proof.

The art recommendation is therefore selective: spend geometry on silhouette, canopy and visible gear/cockpit mechanisms; spend texture resolution on readable markings and surfaces that occupy enough pixels; bake suitable seams, rivets and fine relief; inspect normals, tangent parity and colors in the actual renderer. The old Corsair winding failure showed why a higher triangle budget cannot compensate for incorrect shading geometry.

## 4. What the existing hardware evidence actually supports

### 4.1 RTX 3090: useful evidence for organization, not a shipping ceiling

The [24 October F4U-18 study](../f4u-corsair/F4U-18/README.md) used an RTX 3090/Ryzen 9 5900X, Godot **4.7.2 Compatibility/OpenGL**, 1920×1080, VSync off, eight fixed cameras, 90 warmup frames and 300 measured frames per view. It rendered one aircraft, ground, sky and sun rather than the complete game.

| Historical model | Source triangles | Surfaces | Close-view frame interval |
| --- | ---: | ---: | ---: |
| Derived ×1 | 82,925 | 53 | 0.80–0.85 ms |
| Derived ×3 | 236,241 | 53 | 0.81–0.85 ms |
| Derived ×6 | 449,809 | 53 | 0.81–0.85 ms |
| R59 merged per material | 5,658,772 | 97 | 0.98–1.31 ms |
| R59 original organization | 5,658,772 | 5,723 | 15.0–20.0 ms |

The useful result is that organization and effective LOD can dominate source triangle count. Automatic LOD was enabled: the merged R59 had about 0.50 million reported visible primitives at 4 m and 0.11 million at 120 m, despite its 5.66-million source count. This is **not** a controlled equal-drawn-triangle experiment or a pure per-draw-call CPU measurement. The original and merged variants also had different load and memory costs.

The report's prose says 2× MSAA while the [fixture](../../../research/f4u-corsair/F4U-18/bench/project.godot) uses enum `msaa_3d=2`, meaning 4×. Without a retained effective-setting override, that conflict remains unresolved. The second run with Blender open is not a clean performance comparison. Current Forward+/Vulkan and Mobile/Metal need new measurements.

R59 also contained hidden mechanisms, extremely dense internals, an incorrect active four-blade reference and 137–200 MB GLBs that exceeded the repository's artifact budget. Its external authoring master is not present here. Restoring meaningful detail requires the correct source and reviewed derivation; subdividing the existing reduced model is only a synthetic throughput test.

The [F4U-19](../f4u-corsair/F4U-19/README.md) and [F4U-20](../f4u-corsair/F4U-20/README.md) records explain the later 337,664-triangle g2.1/g2.2 delivery and thirteen paints. A capped 60 FPS comparison cannot prove spare frame budget. The old inverted-fuselage defect belongs to the historical g1 delivery, not an asserted current g2.2 defect.

### 4.2 RTX 3090 and M1 full-scene tours

The [21 November stutter map](../god-test/2026-11-21-stutter-map.md) retained one rendered pass per aircraft, native physics, muted audio and 1080p output. Windows used Forward+/Vulkan; the M1 used Mobile/Metal on a mirrored external display.

| Historical circuit | RTX 3090 mean FPS / 1% low | M1 mean FPS / 1% low |
| --- | ---: | ---: |
| Stik | 174 / 76 | 97 / 34 |
| Jet | 185 / 71 | 79 / 28 |
| Corsair | 182 / 65 | 74 / 24 |

These are different aircraft, circuit lengths and content, not a controlled triangle sweep. Source identities differ between hosts. M1 thermal state was not independently recorded in the fourth consecutive run. The numbers justify examining whole-scene pacing and transitions; they cannot set a new Corsair triangle limit. The [24 November reanalysis](../god-test/2026-11-24-frame-attribution.md) also shows that most of the apparent 2.8-second Windows selection stall preceded the selection marker. Do not attribute it all to model loading. The [6 November render-attribution correction](../debug-tooling-render-rewind-2026-11-06.md) is another reason to verify timer freshness and owning viewports before reporting savings.

The [28 November native M1 tour](../god-test/2026-11-28-m1-native-tour.md), source `c84c2f8b9` with the current beta engine, is the more relevant recent lead. On an 8 GB fanless M1 Air using Mobile/Metal and native physics, it reported circuit median callback intervals of **18.2 ms Stik, 22.2 ms jet and 24.7 ms Corsair** at a reported 2880×1800 full-screen render size. Those are median intervals, not measured mean FPS. The physical panel was 2560×1600: the reported render dimensions contain **26.56% more pixels**, and the effective backing drawable still needs independent verification.

The same record's frozen Corsair view reported GPU values of 15.0/19.9/28.5 ms at 0.5/0.667/1.0 internal scale. That makes a controlled pixel/shading experiment a high priority. It does not establish a general pixel bottleneck or sustained 60 FPS on the current source: the capture was short, settings differed between phases, background Photos analysis occupied CPU, and M1 timer freshness/overlap needs care. The newer M1 did not reproduce the earlier host's periodic half-second hitch. Avoid turning a host-specific old symptom into a permanent M1 limitation.

The attempted 28 November Windows 4K case did not achieve its requested dimensions and shared a desktop with other work. It is explicitly unqualified for a 4K claim. None of these historical sessions replaces the matched target-device campaign.

## 5. Current runtime integration constraints

| Current seam | Finding and consequence |
| --- | --- |
| [Model construction](../../../app/render/airplane.gd), [manifest](../../../app/aircraft/model_manifest.gd), [imported model](../../../app/aircraft/imported_model.gd) | Validated visual families, rest transforms, semantic controls and generated identities govern construction. New quality representations need a versioned contract; they cannot be arbitrary alternate livery files. |
| [Wing-fold integration](../../../app/main.gd) | `_advance_wing_fold()` depends on the visual model's fold capability and applies `session.set_throttle_hold`. Every Corsair representation must retain its timing and safety interlock; it cannot become a distant cosmetic update. |
| [Scene detail](../../../app/render/scene_detail.gd) | Existing Low/Medium/High uses viewport LOD thresholds of 4/2/1 pixels and also participates in world/scenery construction. Add an independent aircraft setting without changing the accepted physical world. |
| [Preferences](../../../app/app_state/display_preferences.gd), [settings](../../../app/ui/settings_screen.gd), [automatic graphics](../../../app/render/auto_graphics_policy.gd) | Reuse the established requested/effective settings and persistence seams. Keep saved user overrides and renderer support explicit. |
| [Paint](../../../app/render/vehicle_paint.gd), skins and Workshop snapshots | Paint may target surface indices and writes/restores `lod_bias`; skins and trials pin geometry/UV/dependency identities. One composed LOD policy and explicit compatibility mappings are required. |
| [Propeller blur](../../../app/render/propeller_blur.gd), [Timber motion](../../../app/aircraft/timber_visual_motion.gd) | Per-surface blur work and changing procedural spring/cable geometry are costs beyond the base GLB. More nodes/parts need a CPU/preparation budget as well as triangle counts. |
| [Scuffs](../../../app/render/crash/airframe_scuffs.gd), wreck and cached previews | BVH preparation can scan hidden meshes; crash copies and retained Home/Workshop models can multiply residency. Bound bytes and lifetime, not only cache entry counts. |
| [Projected shadows](../../../app/render/aircraft_shadow_proxy.gd) | The optimized proxy is narrowly qualified to exact inputs and a renderer path. A new representation cannot inherit that proof. Engine shadow meshes and OpenRC's projected mask are separate features. |
| [Creator limits](../../../app/workshop/creator/limits.gd) and [builder](../../../app/workshop/creator/visual_builder.gd) | Current GLB admission includes 32 MiB source bytes, 200k triangles, 600k expanded vertices, 512 nodes, 128 meshes, 256 primitives, 64 materials, 16 images, 4096 maximum image side and 16,777,216 aggregate image pixels. These bound untrusted preparation; they are not measured GPU limits or a cap on trusted catalog assets. |

The first production slice should resolve the chosen geometry and texture representation before construction and retain it for that aircraft instance. A live mid-flight replacement would need atomic rebinding of controls, gear, paint, blur, lights, scuffs, wreck and shadow references. It is unnecessary for an initial useful release.

Physics remains the accepted float64/240 Hz implementation with the same datum, aircraft data, contacts and replay identity. Render geometry must not become collision or aerodynamic geometry merely because it is more detailed. The plan keeps functional mechanisms at every offered quality while allowing explicitly cosmetic subpixel detail to be simplified.

## 6. Proposed quality frontier and native work

The plan explores **Corsair-specific**, provisional close-view ranges: Low 60k–120k, Medium 150k–250k, High current 338k followed by 450k–750k, and Showcase initially 1.0M–1.5M triangles. These are authoring experiments, not hardware promises, minimums for other aircraft or new Creator admission limits. A well-authored 38k-triangle wing need not become denser to be classified as high quality.

Use separate controls for aircraft detail, textures and effects, with 3D resolution/reconstruction independent. Automatic mesh LOD operates within the selected representation according to screen coverage. Authored lower representations also reduce part/material count and resident resources. The settings should select an effective, compatible asset without preloading all tiers.

Native C++ priorities follow evidence: reuse existing simplification and rendering first; measure bounded import/preparation, bulk visual-transform calculations and scuff/BVH builds; eliminate repeated lookup, unnecessary hidden resources and allocations before adding an extension. A native API that receives a coarse batch can be useful. Repeated script/native calls per vertex or bolt, a second renderer, or translating already-native mesh calls offer no demonstrated benefit here. Pixel/overdraw/texture problems require changes to the GPU workload.

There is no defensible universal maximum triangle count from this evidence. Stop adding complexity when the improvement is not visible in the intended camera envelope, when required frame pacing or simulation pace fails, or when loading, memory pressure, thermal behavior, control readability or content compatibility regresses. Retain the highest candidate that improves the accepted product within those limits. The [hardware campaign](hardware-campaign.md) separates geometry, surfaces, parts, textures, shaders, shadows, pixels and lifecycle, then tests the important interactions.

## 7. Verification, review changes and remaining gates

The retained R2 engine run completed **12/12 cases with zero failures**, and the checked importer and census receipts report zero engine warnings/errors: [import receipt](../../../research/aircraft-fidelity-2026-11-29/evidence/import-report.json), [census receipt](../../../research/aircraft-fidelity-2026-11-29/evidence/census-report.json). Their engine logs are retained beside them. The [summary](../../../research/aircraft-fidelity-2026-11-29/evidence/summary.json) passes **110/110 checks** of raw/import topology agreement, recorded input-hash correspondence, source identity, scope, negative controls and byte accounting. They establish consistency among retained records; the census does not independently attest the exact bytes consumed by the engine. These are evidence-integrity checks, not game unit tests or physical/visual qualification.

Independent review led to these concrete changes:

1. Deduplicate shadow resources by their own identities, and refuse non-triangle or malformed LOD index data in the census.
2. Explicitly preserve the Corsair fold/throttle interlock and test it through the real main/session boundary.
3. Require paint → quality and quality → paint ordering tests so the existing saved LOD bias cannot overwrite or accumulate the new policy.
4. Keep source-GLB counts distinct from prepared flight geometry, articulated source rigs distinct from accepted flight integration, and candidate budgets specific to the Corsair.
5. Compare imported input hashes with the independent raw inventory rather than relying on equal Git HEAD/counts alone.
6. Retain the owning loading/lifecycle gates, three independent 30-minute runs **per baseline and finalist**, physical-clock acceptance and separate owner/pilot moving-readability/control acceptance.

The report deliberately preserves negative results and uncertainty: compression's tiny saving; no automatic LOD on the tested direct runtime path; source duplication without a proven migration saving; historical AA and resolution conflicts; no new hardware or rendered visual result. Proposed budgets are not silently promoted to passed gates.

**Next concrete work:** AS-VF-01 matched device baselines and AS-VF-02 a correctly authored richer Corsair plus genuinely smaller geometry/texture candidates, followed by AS-VF-03's representation contract. No production implementation or merge is claimed by this branch.
