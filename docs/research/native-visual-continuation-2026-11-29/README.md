# VQ-07 — native visual audit continued on current main

The requested branch remains `audit/native-visual-cohesion-2026-11-28`, tracked in [PR #25](https://github.com/bultodepapas/OpenRCsimulator/pull/25) and [issue #23](https://github.com/bultodepapas/OpenRCsimulator/issues/23). This continuation reconciles the original audit, its independently reviewed component follow-up, and the substantially newer production source. All production changes are existing native shader edits. Test orchestration uses the project's existing engine and tools.

**Qualification status at this checkpoint:** source review and focused numeric/compiled-shader probes pass; the new matched 1080p campaign is prepared. Current-main images and timing results are pending. Historical captures are evidence for their recorded source only. Physical-GPU FPS, VRAM, motion stability and flight readability are not qualified by hosted software rendering.

## Source identities and main integration

| Role | Immutable commit |
| --- | --- |
| Original audit baseline | `71306784a250d634854f0c8bab3a927cc46a61b8` |
| Original audit and evidence | `a46dc92c99e9ac8d7780548cb2d06139e6e3ce92` |
| Independently reviewed component follow-up | `db992f9da589117969b0057ef7092146c887f2d3` |
| Current production runtime baseline | `d57e8b44cd7a8179788e84397de333a93c9ceab6` |
| Combined source before the new cohesion treatment | `1d93f907547cc25ddaa114412895e1876ebe77bd` |
| Latest integrated main documentation | `9b6f436d6d725513e27f94d2494082436d16ed0a` |

The last main commit changes two documentation files and no `app/` or `assets/` bytes. The source comparison therefore remains pinned to `d57e8b44`. The branch includes current aircraft/native propwash, camera, world, atmosphere and scenery work; none of those changes is discarded. The rendering delta against that runtime baseline is exactly 15 reviewed shader files. The additional treatment after `1d93f9075` touches three of those files.

## Accepted implementation candidates

| Change | Evidence and boundary |
| --- | --- |
| Scale-correct lily motion | World-space wave height is converted into local Y displacement for the supported upright positive-scaled meshes; calm water is the unchanged control. |
| Projection-correct rain width | The projection scale's absolute value supports both native renderer conventions; the near and disabled controls are retained. |
| Zero-fade rain work avoidance | Exactly zero per-instance fade clips every corner before later vertex work. Positive fades remain unchanged. No epsilon threshold. |
| Projected rotor arc coverage | Perspective quotient-rule angular velocity replaces the radial estimate; face-on control and shallow/front/back/spin-sign cases are checked. |
| Highway median pigment | Adapt the selected green pigment to each material color domain, using the accepted LU-28 Compatibility image as the art reference. |
| Lake-bank pigment | Convert constant dry/wet endpoints before blending, preserving modulation, masks and material controls. The accepted LU-22-R2 image anchors the treatment. |
| Three exact-zero fog-lobe guards | Countryside, lake bank and ridge skip angular work only when all lobe channels are exactly zero. Even extremely faint nonzero twilight is retained. |

The color changes are calibrated art treatments. Raw literal authoring provenance is not proven. The original ten shader corrections are documented in the [original audit](../native-visual-audit-2026-11-28/README.md); the three component candidates and historical raw-evidence qualifications are in the [follow-up](../native-visual-followup-2026-11-28/README.md). No production textures, draw passes, render targets, geometry or bindings are added.

## Independent disposition and research

The [machine-readable ledger](verification-ledger.json) governs all 27 continuation findings: 12 accepted within their stated scope, seven deferred, six conditional, and two rejected extrapolations. Acceptance of a source witness does not imply a visible defect or a measured speedup. The [independent review](independent-review.md) includes the historical raw-archive replay, controls, source identities and limits.

All ten requested roles ran with requested model `gpt-6.2-astra` and effort `ultra`, in batches compatible with the three available helper slots. Effective backend routing is not separately exposed. Nine specialists cover [art direction](specialists/art-direction.md), [native architecture](specialists/native-architecture.md), [shader mathematics](specialists/shader-mathematics.md), [lighting](specialists/lighting.md), [materials](specialists/materials.md), [water](specialists/water.md), [atmosphere](specialists/atmosphere.md), [aviation](specialists/aviation.md) and [performance](specialists/performance.md); the tenth is the independent verifier. Several reports were reconstructed from retained review output after a temporary machine reset. Truncated recovered notes are marked as such and are not a substitute for the ledger or fresh measurements.

Research uses official rendering specifications, primary papers, developer presentations and aviation references. [The source list](research.md) explains the relevant transfer to this native stack. Godot source documents the existing host's contracts; it is not an implementation replacement.

## New experiment fixed before capture

The workflow contains 34 independent matrix jobs, each with both source sides on the same worker:

- 24 cumulative jobs: two renderers, six field views and six detail groups, comparing all 15 shaders with `d57e8b44`.
- Four focused cohesion jobs: lake shore and highway on both renderers, comparing the three-file final treatment with `1d93f9075`.
- Six component jobs: lily, rain and rotor on both renderers. These substitute exactly the three baseline workload shader blobs into the candidate runtime; all other 12 shader differences are held identical. This is a controlled ablation, not an unmodified-main full-game baseline.

All cases use the pinned 4.8 beta2 engine, 1920×1080 internal/output pixels, 4× MSAA, fixed camera and accepted clock, disabled VSync, and a verified Mesa software renderer. Field and component timing use A/B/B/A, discard warm-up, retain raw wall intervals and renderer counters, and sample direct-process CPU and RSS. Detail groups are image comparisons. Do not report image-only launches as measured field runs. A 75-minute outer job limit accommodates the previously slow software field views.

The independent component reader checks an immutable 15-file source roster, exact three substituted and 12 held files, all candidate runtime file hashes against Git checkout semantics, the frozen fixture, matched controls, natural exits, PNG identities, and per-process active shader SHA256. Before/after runtime manifest checks in the producer are distinguished from the retained per-process shader receipt.

### Predeclared image gates

Inspect semantic registration before using coordinates. The accepted references are original 1280×720 PNGs in Git, not gallery JPEGs. At 1080p multiply their half-open rectangles by 1.5:

| Measurement | Reference region |
| --- | --- |
| Highway grass median | `(1216,548,1224,552)` |
| Adjacent carriageway | `(1216,576,1224,580)` |
| Exposed lake bank | `(600,666,760,702)` |
| Lake sky control | `(640,60,740,88)` |

For Forward+, require at least a 50% reduction of mean-RGB vector distance to the accepted reference, independently for median-minus-road and exposed-bank-minus-sky. These differences control broad illumination offsets. Inspect the surrounding image for seams, clipping, glow, banding, lost detail or a newly disjoint palette. For Compatibility, require matched treatment images to be byte-identical when the A/A repeats are exact; if repeats are noisy, establish their noise floor before evaluating B. Preserve registered road, lane interior, headland, turf and sky controls. Water pixels showing the bank may change legitimately. The exposed-bank ROI is not a fully dry, fully opaque endpoint under the production masks.

The focused treatment includes both pigment conversion and lobe guards; its timing does not isolate either edit. Whole-scene performance will report each paired direction, wall mean/median/tails, render CPU/GPU counter semantics and memory coverage. Mixed small software changes do not establish physical FPS preservation or a repeatable speedup.

## Reproduction and retained evidence

Run from a full clean checkout; the renderer campaign requires the project's drawing renderer, runtime assets and pinned engine. Use a new output directory for every command. See the workflow and existing tool help for admission and disposable-checkout requirements.

```sh
python3 -m unittest discover -s tools/graphics -p test_native_visual_audit.py
python3 tools/graphics/native_visual_audit.py --plan --base d57e8b44cd7a8179788e84397de333a93c9ceab6 --renderer forward_plus --workload field:plain_highway
python3 research/performance/native_visual_audit/followup_capture.py --plan --base d57e8b44cd7a8179788e84397de333a93c9ceab6 --renderer forward_plus --workload rotor --out /tmp/openrc-component-plan
python3 docs/research/native-visual-continuation-2026-11-29/probes/palette_reference.py
python3 docs/research/native-visual-continuation-2026-11-29/probes/palette_gl.py
python3 docs/research/native-visual-continuation-2026-11-29/probes/fog_math.py
python3 docs/research/native-visual-continuation-2026-11-29/probes/fog_gl.py
```

The probes require Python, Pillow/NumPy where imported, and Mesa EGL/GL for compiled checks. They are finite-domain computation checks, not native scene captures or GPU benchmarks. Retained [palette](evidence/palette-gl.json) and [fog](evidence/fog-gl.json) receipts identify exact shader bytes. The palette passes 45 cases per material/domain; all Compatibility controls are exact. The fog program produces 720 paired RGBA vectors / 2,880 float32 components identically, plus 16,320 scalar controls. Source comments do not enter extracted program hashes.

The final campaign result, artifact hashes, selected complete runs, native image gallery and performance table will be added after independent replay. Until then this file deliberately reports those results as pending.
