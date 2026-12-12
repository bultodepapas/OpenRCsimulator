# Apple GPU ray tracing for OpenRC

**VQ-RT-X4 · DT-MAC-13d · proposed implementation sequence · 12 December 2026**

Start with one question. When an Ugly Stik crosses the edge of a Club shelter on final approach, can the pilot see a more accurate moving shadow on the roof, the slope and the runway, without losing a frame or a landing cue?

Build a native C++ visibility pass in the pinned Godot Forward+ renderer on Metal. Start with one hard Sun ray and a separate diagnostic texture. Compare it to the existing raster path before changing a single flight pixel. A soft Sun, lamps, reflections and denoised lighting each earn their own acceptance. A good shadow can ship independently of MetalFX denoising.

[Source audit, patch experiment and external research](../../research/ray-tracing/2026-12-12-apple-metal.md) · [Renderer design](renderer.md) · [Qualification and rollback](qualification.md) · [Parent RT contract](../optional-ray-tracing.md) · [Apple reconstruction](../apple-metalfx.md#8-denoised-upscaling-and-its-rt-prerequisite) · [Frame generation](../apple-frame-generation.md) · [Roadmap](../../../ROADMAP.md#graphics-landscape-and-readability)

## What changes for a pilot

Nothing in this planning branch. Keep RT Off by default and outside Automatic. Preserve the existing renderer, saved quality, native shadow choice, anti-aliasing and recovery. A future optional Mac build may offer **Aircraft shadows** only where its actual provider and quality level have passed the release checks. No change to the flight model, controls, 240 Hz clock, collision, replay, vehicle data or scenery authoring.

| Configuration | Proposed role | Required outcome |
| --- | --- | --- |
| Native Apple Silicon, Metal, Forward+, Apple family 9 support and compute RT | First performance candidate, starting with an available M3-class or newer Mac | Qualify each exact device, OS, binary, display and quality. A family match alone earns no performance label. |
| M1 Air, 8 GiB, and M2-class Macs | Essential regression targets. Explicit developer query and small visibility experiments if supported | Normal Mobile/Metal remains usable. No automatic trial, dedicated hardware claim or paid memory cost while Off. A future expansion needs separate evidence. |
| Intel Mac, translated process, Compatibility, Mobile, stock editor or missing patch | Negative and recovery controls for this first flight provider | Existing raster path, retained request and a precise reason if requested. Some devices can expose the compute API despite being outside this trial. |
| Windows and Linux | Existing Vulkan comparisons and regression tests | Preserve their device checks, engine lane, settings visibility, NVIDIA integration and budgets. |

The existing M1 work proved real GPU operations in bounded scenes. The current Windows and Linux implementation traces more effects, but depends on Vulkan. The [audit](../../research/ray-tracing/2026-12-12-apple-metal.md) shows exactly where they meet and why enabling a flag is insufficient.

## Work order

The numbers below are local subdivisions of **VQ-RT-X4**. GDU owns Godot and its patches, VQ rendering, DT the Mac build, PT measurement, UI preferences and FW the lighting policy. Keep each change independently reversible. Record the tested commit, open failures and gate decision in the existing [RT evidence area](../../research/README.md#visual-quality-and-landscape). All new Mac gates below remain open.

| Milestone | Must already work | Proof required to proceed |
| --- | --- | --- |
| X4.0–2 · The engine can trace | Official and unmodified source controls | Matched editor/template, a real main-device hit test, a clean refusal and measured startup costs |
| X4.3–4 · The moving scene is correct | X4.2 | Current poses and an independently checked raw visibility texture while the displayed image stays raster |
| X4.5–6 · A useful flight shadow | X4.4 | Exactly one direct shadow, same-frame fallback, correct MSAA edges, moving Stik and P-51, acceptable cost |
| X4.7 · Optional release | X4.6 and the applicable S3/S6 reviews | Measured pilot benefit, sustained pacing, package and recovery evidence for named configurations |
| X4.8 · Other lighting | X4.5 plus the affected receiver, light and budget gates | Independent before/after image and timing evidence for each effect |
| X4.9 · Denoised lighting | X4.3 scene data, then separate 13d1–3 gates | Actual noisy radiance, validated guides, reconstruction and normal-flight evidence |

### X4.0 · Freeze the experiment

1. **0a · Reconcile the source.** Recheck the [audited revision](https://github.com/bultodepapas/OpenRCsimulator/tree/1a9c2ea3ef9470c8c6e069a1cfc4713e1e917453), current main, Godot pin, RT patch order, MetalFX catalog, shader hashes and startup settings. Read the current implementation before the older “Starting point” table in the parent plan. Re-run the [patch matrix](../../research/ray-tracing/2026-12-12-apple-metal.md#patch-composition-experiment) on any change. Keep desktop RT, Apple GPU work and the standalone C++ shadows proposal separate.
2. **0b · Save reference frames.** On the same machine capture stock Standard, stock High with actual Forward+/Metal and an unpatched source build. Record output, drawable, internal pixels, camera/projection, Sun identity, MSAA, scaling, backend actually executing, clock and content. Save a Stik pass at 2, 30 and 100 m above receivers, a P-51 gear cycle and a no-aircraft view. Record existing defects before proposing a fix.
3. **0c · Freeze success.** PT preregisters crops, frame keys, permitted geometric boundary band, numerical tolerances, memory cap and paired timing rules from [qualification](qualification.md). Include full native Retina output on a 2× display. If stock High already misses the declared target, keep the engineering study and withhold a product recommendation.

### X4.1 · Build the smallest maintainable Mac engine

1. **1a · Reproduce.** Build separate clean ARM64 editor and release template intakes from the same source using [engine.py](../../../tools/graphics/metalfx/engine.py). Retain the official getter and templates. Reproduce the historical query fixture separately if a matching archive and SDK are available. Preserve hashes of every patch and order.
2. **1b · Isolate dependencies.** Start from Metal patch 0005, the lazy command-buffer helper in 0007, the empty-submit fix 0010 and the checked integer ABI repair 0021. Extract the helper as a small reviewed prerequisite with attribution and a new hash. The first trial needs no MetalFX SDK bridge, frame interpolation, denoiser or Vulkan shader injection. Verify compile dependencies, engine API dump and native extension load before developing the consumer. Do not change frozen experiment files.
3. **1c · Establish a new manifest.** Proposed home `tools/graphics/raytracing/metal/` with explicit ordered paths, hashes, SDK floor, deployment target and tests. Reference unchanged inputs in place. Keep this list out of the desktop wrapper's wildcard. Add extracted completion/failure handling before live use. Keep a matrix for the separate desktop builds and a combined-source conflict check. A combined binary is unnecessary for the first release.
4. **1d · Price startup.** Compare stock, unpatched source, patched Off, allocator-only and armed idle. The old Metal opt-in changes synchronization before allocator creation. Use an isolated startup choice for development. Before product integration support the normal barriers correctly or implement the guarded restart in [activation](renderer.md#activation-and-recovery). Stop on an unexplained Off delta or extension ABI change.

### X4.2 · Prove Metal admission and execution

1. **2a · Bind capability to the selected device.** Implement a versioned engine query and provider-specific policy. Test a stock build with missing symbols, a wrong driver, API-only hardware and a qualifying family. Exercise real pressure and failure to persist the crash marker. Never interpret a shader compile or allocation as a successful trace.
2. **2b · Run known answers.** Port the CPU expectations for hit, miss, mask, distance, transformed geometry and winding to the bounded Metal format. Exercise both binding paths, negative cases and a forced GPU failure. Test the main rendering device in Forward+ after the isolated local-device fixture.
3. **2c · Observe the actual pass.** Correlate encoder, pipeline, acceleration structures, dispatch, GPU completion and result. Check the non-RT build can parse all shared scripts. Keep delivery hidden. The exit is a known hit and a known refusal in both editor and template, without a flight effect.

### X4.3 · Build a current aircraft scene

1. **3a · Census.** Compare engine marks with what the aircraft actually casts. Record every omitted reason, including blend shapes, alpha, blur disc, shell, broken parts and unsupported material. Start with an explicitly rigid component, then the complete supported aircraft. Include a caster behind the camera that shadows a visible receiver.
2. **3b · Cache.** Validate and expand indices once per geometry revision. Build immutable bottom-level acceleration structures (BLAS) and one fresh top-level structure (TLAS) for each changed pose in a bounded set of in-flight slots. Prove the actual submitted pose matches the raster draw after control, wheel and damage updates. Record rebuild causes, bytes, time and retirement.
3. **3c · Stress.** Move an instance during capture, reverse a hinge, replace a mesh under the same name, unload during a build and reuse a resource ID. Make the Stik gear flex under wheel load. Incomplete coverage retains full raster. A passing rigid view cannot close touchdown. [Scene contract](renderer.md#scene-and-memory)

### X4.4 · Measure light visibility without changing flight color

1. **4a · Establish the receiver.** Start in a single perspective main view with native scale, MSAA Off in an isolated fixture, no temporal jitter, one directional light and known opaque geometry. Prove the depth prepass wrote a sampleable result on this frame. Reconstruct it from the actual camera, reject sky and compare with CPU points on a plane, ramp and shelter.
2. **4b · Trace.** Add a renderer-owned compute pass after valid depth and before opaque lighting. Emit one hard binary result plus validity. Keep ordinary maps and cues intact. Show blocker ID, receiver depth, world position error and visibility in separate debug views. Compare the whole image with the pass disconnected to detect side effects.
3. **4c · Move.** Fly past the shelter faster than one shadow width per frame. Validate the same pose at each frame, including pause, restart, camera cuts, offscreen entry, low Sun and a second viewport. A lost, delayed or stale signal must never become the next frame's shadow.

### X4.5 · Replace one lighting term

1. **5a · Preserve fallback.** First support a controlled, independently verified clear light path except for the aircraft. Keep the full native map. Add an aircraft-free world test or a conservative proof of clear space for any wider scene. Price both paths in the same frame. If the proof or backup cannot be produced, keep raster in that region.
2. **5b · Integrate.** Add a sampled visibility variant in the Forward+ directional loop. Select one light and one owner before strength and fade. Verify cloudy ground, soil highlights, aircraft self-shadow, a roof crossing, emission, transparent canopy and an unrelated lamp. [Composition rules](renderer.md#one-shadow-at-the-receiver)
3. **5c · Restore real settings.** Test 2× and the project's normal 4× MSAA with per-sample depth checks. Handle edge and uncovered samples conservatively. Verify actual renderer selection, the user's reconstruction and unchanged native-to-projected fade. Qualify resize, split views and daylight transitions before widening coverage.
4. **5d · Test ordinary flight.** Repeat in Home → Fly → Pause → Resume → Home with the full Stik and a retractable P-51. Report which pixels and frames actually adopted the candidate. If the batched flight shell prevents adoption, integrate its authoritative posed surfaces or keep that configuration unavailable. A special unbatched capture cannot establish ordinary flight.

### X4.6 · Earn soft shadows and optimize

1. **6a · Freeze a reference.** Use physical angular radius, deterministic solar-disc samples and an independent high-sample reference. Test the saved 4/8/16-ray levels independently, including struts, wires, parked propeller and mixed blockers. No screen-space shadow history. Do not pass a hard-only experiment off as a player quality level.
2. **6b · Reduce work.** Start with conservative tile rejection from swept caster bounds, inflated for the whole solar disc, bias and filter footprint. Prove equivalence against an uncropped dispatch for moving and low-angle cases. Measure candidate pixels, actual rays, branch divergence, bandwidth, tile stores, queue gaps and tail cost. Compare a hand-written Metal intersector only after profiling the translated query.
3. **6c · Decide.** Compare with a well-posed raster aircraft map and the existing projected silhouette. Run the [paired campaign](qualification.md#performance-and-resource-gates). If an improvement only survives a frozen close-up or fails to pay for fallback, keep the lab result and stop release work for that mode.

### X4.7 · Deliver and recover

1. **7a · Integrate Settings.** Use the shared saved keys and provider-scoped availability. Display request, restart or next-flight eligibility, observed use and fallback reason separately. Test all supported languages, hidden focus, Keep/Revert, Restore and cross-platform preferences.
2. **7b · Qualify release bytes.** Pair the editor/template, preserve notices and native companion identity, verify package launch and shutdown, then repeat device, flight, replay, latency, pilot and recovery checks with the actual candidate. Verify the stock and M1 recovery paths independently.
3. **7c · Make the decision.** Publish a per-configuration matrix with evidence and no Automatic recommendation. After a mode is delivered, follow the [owner's untested-device rule](../optional-ray-tracing.md#10-owner-decisions) inside the supported capability envelope, with an explicit label, self-test and crash protection. A failed or unsupported configuration remains on raster.

### X4.8 · Expand only when each scene benefits

| Subphase and dependency | Implement first | Compare and stop condition |
| --- | --- | --- |
| 8a · Moon and opaque scenery after 5 | Follow the actual selected celestial light through twilight. Add opaque sheds and parked vehicles by stable cells, then instanced batches. | Switch light identity at equal directions. Retain ambient contact decals and restore native or projected cues on partial batches. Stop on gaps or doubled shading. |
| 8b · Night after 5 and FW grants | Start with one existing Club flood, then landing light, then aircraft LED spill. Use finite rays to the emitter with approved near-emitter treatment. | Confirm the fuselage blocks the intended beam, the runway still receives light, adjacent lamps retain their identity and a lost grant restores the prior route. |
| 8c · Ambient after stable scene coverage | Reproduce O1 on an overcast parked aircraft. Change ambient occlusion alone, with SSAO-only, RT-only and combined controls. | Preserve direct Sun and emission. Reject double darkening, crawling noise and slower images with no pilot benefit. |
| 8d · Specular then reflection | Reproduce R0 sky occlusion and R0b hit color on opaque glossy surfaces. Add a material-indexed nearest hit with sky/probe fallback as a separate experiment. | Check roughness endpoints, offscreen objects, canopy edges and lake views. Keep the planar route unless matched reflection quality and total cost justify replacement. |
| 8e · Cutouts and deformation | Use the same UVs, mip policy, alpha threshold and posed geometry as raster. Evaluate explicit candidate rejection or intersection functions with a new ABI. | Compare against wind-driven foliage, moving people and control surfaces. Keep unsupported casters in raster. Never broaden 0005's opaque contract silently. |

Use the [lighting budget](../adaptive-lighting-budget.md) and [light selection](../../../app/render/ray_tracing/light_selection.gd) for 8b. Trace only useful, granted lights within the shared ceiling of eight. Match a stable light ID and generation, then verify the packed light index. Refuse ambiguous positional matches. Count the shadow cost separately from visibility, bloom and the light's energy. No frame generation or full path tracer is required.

### X4.9 · Close the separate MetalFX work

- **9a / 13d1.** Reuse the current scene and completion machinery. Execute the [radiance experiment](renderer.md#denoised-lighting) with one real opaque OpenRC aircraft and ground material. A shadow mask alone leaves this milestone open.
- **9b / 13d2.** After 13d1 and DT-MAC-07a2, validate all guides and masks, motion, history, real denoised upscale and failure isolation in normal flight.
- **9c / 13d3.** Qualify the distinct reconstruction option on a supported newer Mac. Exercise the same package on M1 for safe refusal and preserved alternatives. Keep it independently removable from shadows.

## First review request

Submit **X4.0 and X4.1a–b** first. Include the dependency manifest, source checks, new ARM64 build logs, extension API comparison and stock-versus-patched Off captures. The reviewer should be able to remove the trial by selecting the official engine. Keep UI exposure, caster admission and lighting changes out of that review.
