# Final main revalidation at 966793df

During publication of the d220-based investigation, main advanced seven commits and 102 paths to **`966793df6077df97f228bcbe0820676eb6773c37`**. This changes the Extra EP allocation. It does not change or relabel the original experiment. The [single plan](../../plans/native-concurrency.md) incorporates this refresh; the [original results](README.md) retain their measured source and engine identities.

## Current identities and unchanged component inputs

| Item | Current identity / result |
| --- | --- |
| Main | `966793df6077df97f228bcbe0820676eb6773c37` |
| App tree | `9e069d163735e5d3d8e126bc71155fc883634663` |
| Assets tree | `3d31616071d4c8f6d86660a8d1aa8e4479f204ba` |
| Original Extra delivery | Unchanged tree `1a364070c591c31bf4331e177cb1b3ada261646e` |
| Original experiment | `07dd54ff30661c23be2143609eeb2b51409053ee`, measuring d220 inputs; run `46465818450` |
| Scenery fixture | All 25 original Git blob IDs match current main |
| Coordinate fixture | All 54 original Git blob IDs match current main; the two manifests cover 62 distinct paths |
| Prior Windows mirrored-source receipt | Two of 138 old sources changed: `aircraft_catalog.gd`, `wheel_profiles.gd`; current builder retains all old names and adds four data sources, totaling 142 |

[Main comparison](https://github.com/bultodepapas/OpenRCsimulator/compare/d2203ae6201db9bfaed8649d77181bb6d54869f0...966793df6077df97f228bcbe0820676eb6773c37) · [independent runtime source review](current-runtime-review.md).

The measured coordinate defect therefore remains present in the same source/dependency bytes. The source-order tree candidate still has its stock win and shuffled rejection on its original Linux run. Neither fact requires relabelling the run as current-head execution. Windows/Linux release admission still bypasses loose-source validation. The earlier approximately 80 ms is a historical scan of 138 sources; the current 142-source list has no new timing here. The old qualified native binary/whole-app receipt cannot be transferred through two changed and four newly mirrored inputs.

The shared aircraft presenter now binds and animates EP linkage and uses its electric propeller diameter. Timber-specific repair, Home lighting, MPFB generation, the scenery/collision implementation and native guard code are unchanged. Fresh Timber/Home experiments must nevertheless pin the **current shared presenter and catalogue**, not assume the entire enclosing path is identical.

## Extra EP integration already implements the admission work

The new `extra-300-electric` is an experimental selectable aircraft with its own configuration, pack, wheels, cost/workshop data and geometry. The GP .60 glow aircraft remains separate. The new generator reads the **complete** owner GLB for geometry and the animated source for sampled linkage; it does not use the exterior-only GLB as its production geometry. The generator requires Python/Pillow, not a running Blender instance. Its generated runtime data feed native Godot rendering and achieved-angle linkage. [Current integration guide](https://github.com/bultodepapas/OpenRCsimulator/blob/966793df6077df97f228bcbe0820676eb6773c37/research/extra-300-electric/README.md).

The actual generator explicitly sets `alphaMode=BLEND`, canopy alpha **0.12** and instrument alpha **0.06**. The d220 raw-source probe's alpha-0.25 positive control was a diagnostic, not a production material prescription. Current binding supplies signed controls, rest transforms, thrust/spin frame, wheel axes and crash-section tags. **Retire the first-admission and glass-fallback implementation tickets.** The old raw-source hazard explains why the adapter is needed; it is not a newly demonstrated defect in the generated player. [Fallback code](https://github.com/bultodepapas/OpenRCsimulator/blob/966793df6077df97f228bcbe0820676eb6773c37/research/extra-300-electric/build_visual.py#L544-L557) · [binding](https://github.com/bultodepapas/OpenRCsimulator/blob/966793df6077df97f228bcbe0820676eb6773c37/assets/aircraft/extra-300-electric/model-bindings.json).

An independent HTTP-prefix census of the current generated GLB confirms:

| Generated metadata | Value |
| --- | ---: |
| Declared file bytes | 47,850,976 |
| Reachable nodes | 326 |
| Mesh instances | 293 |
| Primitives | 313 |
| Full-detail indexed triangles | 1,189,741 |
| Materials / PNG images | 81 / 20 |
| Embedded animation clips | 0; runtime linkage consumes separate sampled data |
| Film morph meshes | Four, both source morphs/default weights retained |

The build already consolidates compatible rigid primitives by assembly and crash section: 479 source primitives become 313 while preserving every full-detail triangle. It converts all 20 textures to lossless PNG because the pinned Windows import rejected the embedded JPEGs; tests compare decoded pixels and allow only the documented material fallback difference. The full generated-file SHA-256 in its provenance is `037fb66280142a9b8effe70ba99b28d58f8c50393a27deb632c3a5592021baa0`. This refresh independently hashed only the 309,160-byte first JSON chunk, not the full binary or texture payloads. [Current metadata/source review](current-asset-review.md) · [retained metadata evidence](../../../research/native-concurrency-2026-11-30/current-main/).

The integration guide reports 272 surfaces with imported native LODs and 28,181 triangles when summing each smallest available surface level. That sum is not a measured displayed triangle count. It also records a 1920×1080 RTX 3090 Compatibility studio view and an exported-Windows close-up on a Ryzen 9 5900X/RTX 3090: **1,799 frames in 30.02 s, 60 FPS cap, p50 16.66 ms, p95 22.29 ms, p99 29.65 ms**. These are published owner measurements, not a new run or geometry A/B by this investigation; the raw frame stream was not independently reduced here. They supply a specific EP baseline, not a macOS/Linux or uncapped-flight claim.

**X14 changes accordingly:** park blanket fixed-mesh reduction. Reopen only for an attributed bottleneck in the actual generated asset/import/selection/frame path. Preserve the lossless full-detail baseline and its equality tests; any lower-detail experiment is a separate optional LOD. The two source fixed meshes contain 307,759 triangles, **25.87% of the current full-detail geometry**; the earlier 31.35% denominator was the unused exterior delivery. Do not offer rigid consolidation, glass fallback or default LOD enablement as new work.

## Qualification evidence must retain its exact scope

The new Extra native test describes six 96-tick ideal/pack cases across runway, touchdown and airborne starts, with per-tick physical/events comparisons and 97-sample replays. The current workflow requires native availability and its success marker. Source containing a test is not proof that the latest head passed it. The exact-head [integrated CI run 46472007555](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46472007555) was in progress at this review; its distinct publication-source-rebind job was skipped.

The committed PT1-CI receipt binds `9b6f00d0a3f425a933d96b8423a724c33ec2311f` to **`b302b701b5b0597b746f3da15b473978402135be`**, not to latest `966793df`. It accepts hosted Linux plus a separate local Windows capture. Hosted Windows baseline and candidate match each other but differ from the historical turbulent fixture by **52 typed floating-point leaves at ticks 9–24**. Other cases and all event frames match. The [independent verifier](current-independent-review.md) reproduced those exact differences from the archived bytes; the result also matches the prior rejected hosted Windows cohort. This is unresolved host/cohort reproducibility, not evidence that the new candidate introduced the differences. Keep the strict gate and expose the rejected cohort.

The local Windows full archive is recorded under the owner's F: evidence directory and is not a GitHub artifact. Its declared capture/log hashes agree with prior publicly retained accepted Windows bytes; current local host/check-report provenance remains external. The normalized fixture and qualification receipt hashes were independently recomputed, without claiming access to that private drive or universal cross-host equivalence. The AFC-02 source rebind covers nine Stik CSV tapes of 2,881 rows each; it does not qualify EP, native flight or the complete latest head. [Committed PT1-CI account](https://github.com/bultodepapas/OpenRCsimulator/blob/966793df6077df97f228bcbe0820676eb6773c37/docs/research/release-readiness/PT1-CI-00/publication-rebind-2026-11-30-extra300.md).

Collection [run 46462131120, attempt 1](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46462131120/attempts/1) completed both hosted collection jobs successfully; the later semantic pack comparison rejected Windows. Attempt 2 was cancelled, so the generic run URL's newest status must not overwrite attempt-1 provenance. A green collection job does not establish semantic admission. These qualification findings are a follow-up for the owning native/release track, not a reason to loosen float comparisons or rerun timing until a desired result appears.

## Revised next allocation

1. Fix the confirmed custom-field coordinate contract through the scenery owner, independently of search performance.
2. Trace actual packaged collision acquisition/installation and establish a separate fresh-process Timber model baseline. The current source comparison preserves these opportunities without establishing a product saving.
3. Test persisted current Timber templates/no-op entries and, if its parent warrants it, an order-independent bounded tree search. Keep exact identity, materials, ownership, numeric envelope and adverse-input controls.
4. Run the pinned MPFB optional-review-output discriminator when its authoring inputs are available; investigate cold Home layout only after its current parent is attributed.
5. Retain the M1 pixel/GPU hardware ticket. Keep EP optional LOD work parked until its current integrated baseline shows a relevant bottleneck. Let current native CI/fixture owners resolve their precisely scoped gates before accepting a new optimization on that identity.

All old timing samples, raw glass materials and source GLB census remain preserved. No new engine, Blender, flight or GPU benchmark was run for this final source refresh.


## Documentation-head closeout

Main subsequently advanced to `0a5085f1a55850a93a45b7739cc045f0f73aaca3` during a documentation reorganization. The comparison endpoint returned its 300-file ceiling, so this investigation did not infer complete scope from that listing. Exact Git trees prove `app`, `assets`, `.github` and the original delivery identical to the reviewed 966793df. Extra generation and aircraft-standardization trees also match; the native-kernel subtree differs only in `README.md`, with source/build implementation unchanged. [Tree identities](../../../research/native-concurrency-2026-11-30/current-main/documentation-head.json).

The updated repository/documentation guidance and roadmap were read. ROADMAP now owns cross-project priority; this focused plan retains its requested concurrency work order and links to that owner. The original 259/d220/966 measurements and qualification identities stay frozen. No engine run was repeated for these documentation changes, and no CI result was relabelled as qualification of the documentation head.
