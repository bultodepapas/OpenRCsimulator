# NVIDIA and ray tracing: branch reconciliation and implementation handoff

**6 December 2026, America/Bogota.** Follow-up to the [NVIDIA audit](../README.md) and [24-investigation Automatic/low-end review](../round-2/README.md). The task was to find the ray-tracing branch, inspect its implementation status, compare NVIDIA and official API contracts, and make its plan useful against current OpenRC code.

## Branch found and actual readiness

The branch is **[`ray-tracing`](https://github.com/bultodepapas/OpenRCsimulator/tree/ray-tracing)**, pinned for this review at [`47468d9cca1ea22b49569f99aea8a2fb66e00bd6`](https://github.com/bultodepapas/OpenRCsimulator/commit/47468d9cca1ea22b49569f99aea8a2fb66e00bd6). Its four unique commits change **five documentation paths only**. They provide a 20-phase/80-subphase implementation plan, twenty investigations, a sixteen-finding adversarial audit and decision/index entries. The audit remedies were closed at the specification level; runtime implementation, native tests and product qualification were not completed by those commits.

| Identity / comparison | Recorded result |
| --- | --- |
| Current application main | `1c7bcdd9189acf895a98c269478e1ab80282eddd`, app 0.5.0 |
| Existing NVIDIA audit parent | `5f4a5f75151bec978a8a4327145373b3464576eb`; application unchanged from that main |
| Ray-tracing head | `47468d9cca1ea22b49569f99aea8a2fb66e00bd6` |
| Merge base with main | `e0a733937e255bacfe95ff09db0fb3838697239f` |
| Main versus ray-tracing | Main has 620 unique commits; ray-tracing has four |
| Plan's last recorded main intake | `48580b75a796fc6048fb77cdd69875c94ebb69e0`, app 0.3.0 |
| That intake to current main | 597 commits, 2,538 changed paths; only the named affected owners received this focused review |

The [branch evidence](evidence/branch-evidence.json) records the exact comparisons and original document hashes. Other branches and main contain RT prerequisites and Metal diagnostic experiments; this is **not** a claim that the repository contains no ray-tracing code anywhere. Those artifacts do not establish a qualified normal-flight selected-sun implementation or a player-installable RT package.

## Deliverables and authority

- [Reconciled canonical plan](../../../plans/optional-ray-tracing.md#14-current-intake-and-nvidia-reconciliation--6-december-2026): the existing RT specification, with a dated current-intake amendment and the original phase/test IDs retained.
- [Current-code review](current-code-review.md): eight integration findings, with source locations, counterevidence and existing owner/test-family mappings.
- [Official NVIDIA, Godot, Vulkan and AMD contracts](official-contracts.md): twelve primary sources, including immutable Streamline 2.11.1 headers and the pinned shadow-denoiser contract.
- [Original twenty investigations](../../ray-tracing/2026-11-19-twenty-investigations.md) and [original adversarial audit](../../ray-tracing/2026-11-19-adversarial-plan-audit.md): preserved research, including the specification-level resolution notices.
- [Current-source inventory](evidence/source-inventory.json) and [nominal memory arithmetic](evidence/memory-arithmetic.json): source identities and reproducible calculations, without a GPU allocation claim.
- [Documentation verification receipt](evidence/documentation-verification.json): staged-file hashes, resolved local links and headings, preserved plan structure and the scope of the independent review.

The three original RT documents were selectively carried onto `audit/nvidia-dlss-reflex-2026-12-06`. The plan is canonical **within this branch**; its current intake governs the historical starting revision. `ray-tracing` and `main` remain unchanged and were not merged. Their copies may diverge. The source branch's [historical owner decision](https://github.com/bultodepapas/OpenRCsimulator/blob/47468d9cca1ea22b49569f99aea8a2fb66e00bd6/docs/DECISIONS.md#optional-sun-shadow-ray-tracing-fixed-implementation-contract) is linked from the current decision owner; the modern documentation/track indexes are used instead of restoring an old registry layout.

## The effect to build first

Retain the existing **optional hybrid selected-sun shadow** design. Rasterization continues to render the primary scene, materials, sky, transparency and UI. RT replaces only the selected sun's geometric visibility on admitted receivers. Existing shadow-map policy, opacity/range/fade, clouds, projected fallback and the separate Vertical pilot aid keep their owners.

| Mode | Planned implementation | Qualification boundary |
| --- | --- | --- |
| Hard | One deterministic visibility ray per covered internal-render pixel; no shadow denoiser. | Common geometry/current-key/device/lifetime correctness plus Hard's own image, benefit, performance and export gates. |
| Soft | One finite-solar-disk sample per covered internal-render pixel, with the pinned FidelityFX shadow denoiser. | Common gates plus current/prior guides, correspondence, reference uncertainty, denoiser formats and Soft's own benefit/budget gates. |
| Unsupported, disabled or failed | Retain the previously effective raster shadow policy, including Projected or Off, and the saved RT request. Native-map fallback applies when native shadows were effective. | No stale output or silent Soft-to-Hard substitution. After safe retirement, no recurring RT scans, submissions, builds or RT-owned resource retention. |

RT remains **Off** on fresh installations, in Automatic graphics and after Restore defaults. The first candidate remains Windows Forward+/Vulkan with Native reconstruction, actual 1920×1080 output/internal/RT dimensions, MSAA Off/1×, DRS Off and frame generation Off. The initial fixed-wing scope and the separately qualified later Linux/vendor/Metal rows are unchanged. Preserve 240 Hz float64 physics, accepted displayed transforms, `sim_clock`, simulation RNG, collisions and replay semantics.

Here, *Native reconstruction* means the no-upscaler provider; current OpenRC may still apply a saved render scale to it. *Native shadow fallback* means the engine's original shadow result. These two uses of Native must not be conflated when matching an RT qualification row.

## NVIDIA technologies: what they do and do not establish

| Technology | Role in this handoff |
| --- | --- |
| Vulkan ray query / acceleration structures | The proposed geometry-query mechanism. Query support, full pipeline support and the inspected engine's SBT constraint are separate checks. It can be vendor-independent when the exact device/backend/product row qualifies. |
| DLSS Super Resolution / DLAA | Existing NVIDIA reconstruction choices in a separate custom-engine lane. They do not implement the selected-sun tracer or prove RT readiness. |
| DLSS Ray Reconstruction | A separate noisy HDR radiance reconstruction path with its own guide inputs and evaluation. It is not the initial binary shadow-mask denoiser, and it remains outside phase 17. |
| NVIDIA Reflex / PCL | Independent latency and statistics capabilities. Preserve their existing supported behavior and failure boundaries; neither grants RT support. |
| FidelityFX shadow denoiser | The existing plan's pinned MIT first Soft candidate. It is a shadow-mask filter, distinct from FSR upscaling and AMD's newer ML effects. |
| NRD SIGMA | A conditional alternative with a different occluder-distance/penumbra contract and license. An arbitrary first-hit visibility result is not that distance. |
| RTXDI, GI/reflections, full path tracing and frame generation | Separately scoped future work. They do not become part of this sun-shadow implementation merely because an RTX GPU or Streamline is present. |

The [immutable 2.11.1 comparison](official-contracts.md#dlss-super-resolution-is-not-ray-reconstruction) adds a useful NVIDIA-specific correction: `DLSSPreset::ePresetK` belongs to Super Resolution. RR uses `DLSSDPreset`; its K value reverts to its default, while D/E have their own documented meanings. The pinned RR guide also says DRS is unsupported and changing input resolution reinitializes its denoiser. These are constraints for a future explicitly commissioned RR integration, not reasons to change the first shadow adapter or upgrade the project's SDK pin.

On AMD or Intel, do not use absence of NVIDIA features to infer absence of hardware ray queries. Conversely, an RTX name does not prove that the chosen engine, actual adapter, content, formats and package satisfy this plan. Keep RT, DLSS, Reflex, PCL and FSR as independent capabilities, with native fallback and honest requested/effective/observed status.

## Current code that changes the implementation handoff

| Current finding | Consequence for the existing plan |
| --- | --- |
| Extra 300 electric flight-shell batches create server-only RIDs and shadow-only geometry, with a late priority-1000 update. | Observe actual renderer instances after shell selection, not only visible nodes or an early aircraft pose. Bind shell/LOD/magnifier/retirement transitions to scene and primitive generations. |
| Auto and Native have different effective field caster/projector ownership. | Census each effective configuration. Preserve the field manager's legacy fallback and the separate aircraft/Vertical cue behavior; do not add or suppress shadows to simplify RT. |
| Some wind-deformed grass/trees are noncasters; noncasting grass can remain a custom-light receiver. | Separate caster admission from receiver/guide admission. Preserve deformed positions, alpha semantics and cloud multiplication, or use the specified fallback. |
| Native bilinear can apply a saved lower scale, and qualified native DRS can own that viewport scale. | Verify actual extents and active owners. Keep the first fixed-resolution row exact without rewriting player preferences. |
| Presented pose, shell state and current/prior raster identity have distinct timing. | Capture the actual rendered frame and correspondence. A previous physical tick or ordinary late motion-vector buffer is not the required early Soft producer. |
| Current custom-engine exports must satisfy mandatory native-kernel and overlay-proof contracts. | Add RT manifest/admission proof to those contracts. Observe the real native/reference backend and counters; do not reuse incompatible stock receipts or bypass fallback. |
| Existing R2-22 leaves normal simulation-hold Pause distinct from tree pause in the cache gate. | Exercise the actual route and measure persistence/first-enable/cancel/resume costs; do not assume a Pause flush or warm RT while Off. |
| Historical Vulkan patches are prerequisites and partial software evidence. | Finish exact-pin API repairs, full editor/template linking and native known-answer tests before claiming GPU or product readiness. |

These findings prioritize integration risk. They are not eight newly reproduced user-visible defects. The [detailed review](current-code-review.md) distinguishes new producers, existing behavior, known audit gaps and unchanged historical prerequisites.

## Performance, memory and low-end policy

The plan's original thresholds remain unchanged: its complete-effect GPU and CPU-work limits, both wall and process-loop pacing gates, 128 MiB incremental peak memory limit, coverage/activity tests, image benefit and exact eleven-pair protocol all still apply. A shadow pass timing alone excludes guide production, AS work, synchronization and retained raster costs.

The fixed 1080p Soft layout has **110.7421875 MiB** of nominal images plus **0.494384765625 MiB** of masks: **111.236572265625 MiB** before the remaining charged allocations. That leaves only **16.763427734375 MiB** below 128 MiB for scene attributes, BLAS/TLAS, scratch, descriptors, alignment and any additional in-flight overlap. The [arithmetic receipt](evidence/memory-arithmetic.json) verifies the calculation; no real allocation or fit was measured. This makes the already-planned early feasibility ledger important. It does not justify silently relaxing the ceiling, switching denoisers or assuming that Hard passes.

For low-end devices, retain the existing raster/lightweight path and zero recurring RT-only work after safe retirement. Do not pay for hidden AS builds, geometry scans or guides merely to show an unsupported settings row. RT remains a qualified visual-quality option with a cost; this report promises no FPS improvement. The exact affected NVIDIA, AMD and Intel rows require their own evidence, while the Retina rule remains part of the later Apple qualification.

## Execution order for the team

1. **VQ-RT-00:** freeze current application, engine, patches, content, actual backend and displayed workload. Use the current-intake amendment instead of starting from the old 0.3.0 revision.
2. **01–02:** complete a matched editor/template and the real known-answer Vulkan fixture, including failure, feature, address, SBT/query-only and synchronization cases. Historical stand-ins and translation-unit builds do not close this gate.
3. **05.4 after 03/04 and 05.1–05.3:** use the 02 microfixture to measure the smallest real current-content feasibility case, including shell casters, alpha/deformation and the full live-allocation ledger. Stop or narrow an unqualified row before full 06–11 integration.
4. **Common geometry plus 09, and 10–11 where Soft is pursued:** establish selected-sun Hard correctness; produce current/prior guides and the pinned Soft adapter only within their separate gates. A Soft-only failure need not block qualified Hard; shared failures block both.
5. **12–15:** complete saved/effective settings, lifetime/recovery, inert Off, real-flight benefit/performance and exact Windows export proof, including native-kernel and overlay prerequisites.
6. **16–18:** add only the separately qualified platform/provider rows. Phase 17 reviews the NVIDIA fork and DLSS/Reflex combination; it does not automatically add RR or merge the engine products.

The CLI paths in plan section 6 remain explicitly **proposed implementation work**. There is no completed ray-tracing installer or player package established by this branch, and running the existing NVIDIA builder does not implement this effect. Developer builds, imports and bulk captures follow the owner's F: storage rule and existing host-admission tools.

## Verification and remaining evidence

This follow-up used Git comparisons, exact source/patch review, official documentation, independent review and CPU arithmetic. It preserves the original 20 phases, 80 subphases, 15 test families and historical audit bodies. Source hashes, imported-blob identities, scope and arithmetic are retained in the evidence files. Local links/anchors, Markdown structure and whitespace are checked before publication.

No production code, shader, graphics preference, physics, engine pin or runtime default was changed. No RT engine was built, no GPU dispatch or image was captured, and no current Windows package, AMD/Intel/NVIDIA support row, physical latency or performance gain was qualified. The prior audit's software results remain attached to their original inputs; they were not rerun or counted as new RT tests.
