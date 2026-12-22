# Apple MetalFX: Spatial, Temporal, Frame Interpolation and Denoised Upscaling

Owner: DT/VQ/GDU, with PT for measurement and UI for settings. This subplan of the [Apple master plan](apple-silicon-performance.md) owns the four MetalFX features. The master keeps platform defaults, performance budgets and release gates. Public signed distribution is deferred by the owner.

**State.** Only **Spatial** is a regular player option. **Temporal** and **Frame Interpolation** run as developer trials on a patched engine. **Denoised Upscaling** has engine-level proofs only, because no OpenRC lighting pass feeds it yet. None of the four is qualified.

## 1. What exists

| Feature | In the code today | Missing before it can be offered |
| --- | --- | --- |
| Spatial | [Regular choice](../../app/render/metalfx_policy.gd) on supported Metal, Mobile or Forward+, at 85% or Quality. [Automatic](../../app/render/reconstruction.gd) uses it only with at least 1,000 input rows, so 1080p stays Native. Failure returns to Native. | Moving readability, M1 1080p comparison, execution proof on the intended drawable |
| Temporal | Needs `OPENRC_METALFX_TRIAL=1`, Forward+/Metal and valid scale limits. History resets carry a serial and the patched engine confirms them after encoding. The official engine cannot confirm them. | Complete motion for transparent objects, moving quality, a qualified engine package |
| Frame Interpolation | [Controller](../../app/render/frame_generation.gd) and [rate policy](../../app/render/frame_generation_policy.gd), installed only with `OPENRC_METALFX_FRAME_GENERATION=1` and `OPENRC_METALFX_DISPLAY_LINK=1`, on top of the Temporal trial. No player setting. | Transparent composition, sustained pacing, UI route, latency |
| Denoised Upscaling | Engine binding and bounded ray-tracing patches; no app route | A real noisy lighting pass, guides, masks, coverage, product controls |

**Engine.** The [pinned official engine](../../app/get-godot.sh) stays the default. The [intake tool](../../tools/graphics/metalfx/README.md) builds a separate ARM64 engine from the same commit with ordered [patches](../../tools/graphics/metalfx/patches/) 0001–0021 and 0024–0027. The matched pair of 2026-11-16 used 0001–0019, 0021, 0024 and 0025.

**What the evidence shows.** All results are in the [implementation record](../research/desktop-delivery-investigations/DT-MAC-11a/README.md).

- A generated 1080p image was presented in a bounded fixture. This does not prove pacing, flight quality, latency or a frame-rate gain.
- In Home and flight, Temporal does real GPU work, then the renderer **refuses the transparent draw list**, because that pass has no complete motion vectors. A research-only alpha workaround failed eight moving-image gates, so the refusal stays.
- One sky-heavy 1080p sample measured Spatial and Temporal faster than Native. Physics and input were off and AA differed, so it proves no gain.
- A disposable trial completed ray-traced opaque geometry → denoiser → GPU use. It is not a product lighting pass.
- The [native-physics package](../research/desktop-delivery-investigations/DT-MAC-11a/README.md#2026-11-16-owner-directed-native-default) is separate work and does not qualify MetalFX.

Earlier findings: [frame-generation research](../research/desktop-delivery-investigations/metalfx-frame-generation-2026-11-14.md) · [twenty investigations, I01–I20](../research/desktop-delivery-investigations/metalfx-20-investigations-2026-11-14.md) · [external handoffs](../research/desktop-delivery-investigations/external-handoffs-2026-11-14.md)

## 2. Completion and support

| Level | Required result |
| --- | --- |
| Integrated | Real inputs, native dispatch, app adapter, capability rejection, recovery and focused checks |
| Qualified | A named device, OS, output and profile passes execution, motion, lifecycle, performance and control gates. A sample or mocked device is not enough |
| Promoted | A qualified configuration is offered normally or picked by a documented Automatic rule. The four need not become defaults |

| Feature | macOS | Engine route | Hardware evidence |
| --- | --- | --- | --- |
| Spatial | 13+ | Mobile/Metal and Forward+/Metal | M1, plus one newer Mac before a wider claim |
| Temporal | 13+ | Forward+/Metal | M1 when the device supports it, plus one newer Mac |
| Frame Interpolation | 26+ | Forward+/Metal, engine-owned presentation | Supported M1, plus a supported Mac and display at 120 Hz or higher |
| Denoised Upscaling | 26+ | Forward+/Metal with real ray-traced inputs | Real descriptor, inputs and execution; keep a newer-Mac row |

Check symbols, descriptor support and successful creation on the actual device. Never gate on a model name: Apple's [feature table](https://developer.apple.com/metal/Metal-Feature-Set-Tables.pdf) lists denoising from Apple9, yet the test M1 on macOS 27.0.1 created and ran it. Do not make a macOS 27 property, such as [`requiresPrevColorTexture`](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatordescriptor/requiresprevcolortexture.md), a requirement for the macOS 26 path. An unsupported feature must refuse safely while flight continues.

## 3. Ownership and engine intake

| Boundary | Home |
| --- | --- |
| Provider policy and receipts | [metalfx_policy.gd](../../app/render/metalfx_policy.gd), [reconstruction.gd](../../app/render/reconstruction.gd); FSR and DLSS behaviour stays intact |
| Camera cuts | [camera_rig.gd](../../app/render/camera/camera_rig.gd) and its existing notifications; no second history system |
| Settings and recovery | [display_preferences.gd](../../app/app_state/display_preferences.gd), [renderer_guard.gd](../../app/app_state/renderer_guard.gd), [settings_screen.gd](../../app/ui/settings_screen.gd) |
| Measurements | [frame_samples.gd](../../app/render/frame_samples.gd), [frame_diagnostics.gd](../../app/render/frame_diagnostics.gd), `research/performance/` |
| Engine patches | [tools/graphics/metalfx/](../../tools/graphics/metalfx/) |
| Evidence | `docs/research/desktop-delivery-investigations/`; binaries, traces and caches stay out of Git |

- Prefer an upstream implementation. Otherwise keep the smallest patch set on one engine commit. Bind upstream SHA, patch hashes, SDK, deployment target, options, editor and template hashes, architectures and notices in the manifest. Build editor and template from the same inputs.
- A GDExtension that duplicates Godot's Metal device, queue or drawable ownership is not the route. Moving to Metal 4 is a separate decision.
- Leads to check for licence and fit: Apple's [scaling sample](https://developer.apple.com/documentation/metalfx/applying-temporal-antialiasing-and-upscaling-using-metalfx), [interpolation guide](https://github.com/apple/game-porting-toolkit/tree/main/game-porting-skills/skills/using-metalfx-frame-interpolation) and [session](https://developer.apple.com/videos/play/wwdc2025/211/), [Godot PR 114670](https://github.com/godotengine/godot/pull/114670), and the [Metal ray-tracing fork](https://github.com/josephsmithberger/godot-metal-path-tracing) at `eeac9e05dbff0b273b6e4c483c4675530ead992b`, which replaces whole passes and is not a drop-in.

## 4. Shared contracts

### Capability, execution and fallback

- Report compiled, OS, device, renderer, input, creation and execution facts separately, with a reason. Unknown is never success. Record whether scale limits came from the device or an engine assumption.
- A context is active only after encoding and error-free GPU completion for its generation. That still does not prove a correct image, presentation or acceptance. A fixture must check a prefilled marker and the expected image; a copy of the current frame cannot pass as interpolation.
- Guard failed scaler creation before using the object. Slow asynchronous optimization is not a failure.
- **Local failure:** frame generation turns off and real rendering continues; denoising returns to full raster and Native; Spatial or Temporal returns to Native with saved AA. Keep the player's request and show the reason. No per-frame retries.
- **Device failure:** stop submissions, try one bounded recovery, then one guarded restart into Compatibility. No restart loop.
- Bind crash records to engine, patch and provider identity, so a new build can try again.

### History and observability

- Reset on camera cut, teleport, session change, and size, scale, provider or projection change. Ordinary motion never resets. Collapse several cuts into the final pose before the next draw.
- Track requested, submitted, encoded, completed and failed resets per generation. A late completion cannot confirm a later cut.
- Discard interpolation pairs that cross a reset, pause or size change, and prime with real frames again.
- One view only, until each view has its own scaler, history and reset.
- Record identity, image sizes and formats, history, real/generated/presented counts with their clock, and pass cost with memory. Missing presentation data stays unavailable. A drawable timestamp of zero means not presented yet or dropped. Never block shutdown for a missing callback.
- A disabled feature creates no scaler, history ring, acceleration structure or thread.

### Product controls and valid combinations

Keep one reconstruction picker. Add an independent frame-generation control and an optional ray-traced lighting control only when their paths are real. Denoised scaling replaces Temporal; they never run in series. Explain an unsupported combination before Apply, and never change renderer or lighting silently.

| Combination | Reconstruction | Frame generation |
| --- | --- | --- |
| Mobile/Metal | Native or Spatial | Off |
| Forward+/Metal | Native, Spatial or qualified Temporal | First with qualified Temporal |
| Forward+/Metal with ray tracing | Denoised scaler with valid inputs | Off until each works alone |
| Compatibility, other drivers, unsupported device | Existing raster choices | Rejected; flight stays available |

Generated frames never run simulation, sample controls again, advance audio or enter recordings. Keep the [kernel boundary](../STACK.md#boundaries-and-data-flow).

## 5. Work packages

Source work can overlap; native builds and measurements on one host cannot. Sizes are relative.

| Step · owner · size | Status | Exit |
| --- | --- | --- |
| DT-MAC-11a · GDU/DT · M | Tooling, manifests and matched pairs exist | Rollback kept; missing hardware rows named |
| DT-MAC-07a1 · GDU/VQ · M | App status adapter, guards and creation-failure patch exist | Failure, error and stale-generation cases on native Metal |
| DT-MAC-07a2 · GDU/VQ · M | Serial-based acknowledgement and GPU observation exist on the patched engine | Multi-view, cut, race and destruction cases pass |
| DT-MAC-07b1 · VQ/PT · S–M | Open | Spatial M1 1080p comparison, motion, fallback, AA and UI proof |
| DT-MAC-07b2 · GDU/VQ/PT · M | Open; blocked by transparent motion | Moving and reset evidence; trial switch removed only for a proven engine |
| DT-MAC-12a · GDU · L | Fixture passed at 1080p | A real pair makes one verified image in the game; invalid input is bypassed |
| DT-MAC-12b · GDU/PT · L | Bounded presentation fixture passed | Real and generated cadence on a suitable display; no duplicate UI, unbounded queue or extra tick |
| DT-MAC-12c · VQ/UI/PT · M | Rate policy coded; no setting | Optional path, fallback, sustained and pilot evidence |
| DT-MAC-13d1 · GDU/VQ · L | Diagnostics and disposable trial only | One real scene produces validated radiance and guides |
| DT-MAC-13d2 · GDU/VQ · L | Binding exists | Noisy, denoised and reference comparison with raster recovery in flight |
| DT-MAC-13d3 · VQ/UI/PT · M–L | Open | A supported Mac passes all gates; unsupported Macs refuse safely |
| DT-MAC-07c1 · DT/GDU/UI/PT · L | Open | Lifecycle, combinations, package and CI; four statuses reported separately |

Order: 11a → 07a1 → 07b1 → 07a2/07b2 → 12a → 12b → 12c. The 13d steps are independent after 11a. Do not hold a working Spatial fix for the ray-tracing branch.

## 6. Spatial and Temporal

- **Spatial.** Compare Native with 0.85 on the same Mobile workload (nominally 1632×918 at 1080p). Try 2/3 only after 0.85 is readable. Do not lower the 1,000-row rule to show a gain. Inspect formats, sRGB views, alpha and tone-map placement before changing the scaler's colour mode. A fallback restores jitter as well as AA.
- **Temporal.** Compare Forward+ Native and Temporal at 1.0, 0.85 and 2/3 where the device allows, then the winner against Mobile, reporting AA changes. Test limits at both ends ±0.000001 and reject NaN, zero or inverted values. Check sign, scale and space of depth, motion, jitter and exposure with known movement. Cover hinges, propellers, wind, particles and transparency, not only camera motion. Do not stack TAA or MSAA, or FSR sharpening.

## 7. Frame Interpolation

- **Inputs.** One main view, one generated image between two real ones from the same generation. A generated image never becomes an input. For macOS 26 bind real-pair time, vertical field of view, near and far, depth convention, current-to-previous pixel motion and explicit previous colour. A +10 px movement is a −10 px vector at scale one. [Descriptor](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatordescriptor) · [Inputs](https://developer.apple.com/documentation/metalfx/mtlfxframeinterpolatorbase.md)
- **Presentation.** The engine owns drawables, a bounded frame ring, events and teardown. Choose manual timed drawables **or** `CAMetalDisplayLink`, never a mix. Keep real–generated–real order, drop late generated work, and never delay a due real frame. A missing signal must not block shutdown.
- **UI.** One verified route with HUD, cursor, menus and radio text drawn exactly once at full resolution. The first path interpolates tone-mapped colour. Test smoke and bright lights explicitly.
- **Rate rule.** Suspend below 30 real FPS over 2 s, or after a gap above 100 ms. Resume after three 1 s observations at 35 FPS or more with fresh history. A 30 FPS cap can keep it off; show that reason. First target: 60 real / 120 presented. At 60 Hz never imply 120 visible refreshes.
- **Latency** must be measured, not assumed. [Apple's warning](https://developer.apple.com/videos/play/wwdc2026/357/)

## 8. Denoised Upscaling and its RT prerequisite

The missing piece is a real ray-traced lighting pass. Raster colour is not a noisy signal, and a grey visibility mask cannot replace noisy HDR radiance.

1. **First slice.** One sample per pixel, one diffuse bounce, for opaque aircraft and ground, composited with raster in linear HDR. Reuse existing meshes, materials and read-only transforms. If this needs a general shader compiler or scene renderer, split that work out and keep 13d1 open.
2. **Scene input.** Patch 0018 adds an opt-in scene-geometry diagnostic with a one-shot ray check against the CPU. It makes no lighting or guides and cannot close 13d1. A consumer must check scene generation, transforms, materials and the full caster set itself.
3. **Shadows.** A hybrid Sun visibility pass must split the light's existing shadow so nothing darkens twice. Keep raster and candidate output apart until GPU completion allows use.
4. **Geometry updates.** Rigid motion updates the instance structure; same-topology deformation may refit; topology, asset or detail changes rebuild. Measure build, refit and tracing together. No collision mesh silently becomes a render proxy. Unsupported materials return to raster.
5. **Guides.** Feed noisy HDR colour, clean depth and motion, diffuse and specular albedo, world normals and roughness, with matching exposure, jitter and reset. Freeze formats and spaces in the 13d1 fixture. Keep sky, smoke and fog out. Mirror and glass need their own coverage. [Inputs](https://developer.apple.com/documentation/metalfx/mtlfxtemporaldenoisedscalerbase.md) · [Session](https://developer.apple.com/videos/play/wwdc2026/359/)
6. **Strength mask.** Apple's documents disagree on its polarity. Keep it off until a 0/1 split-mask test settles it.
7. **Compare** the same workload without and with denoising, and against a converged high-sample reference with the same lights and camera. Report raster against ray-traced product cost separately. If 60 real FPS at 1080p is missed, label the feature below target; it may stay experimental, never Automatic.

A static demo cannot close 13d3; moving aircraft, controls and scenery must be covered. The raster ray-tracing programme is [separate](optional-ray-tracing.md).

## 9. Verification and acceptance

| Layer | Required cases |
| --- | --- |
| Policy and UI | `test_metalfx_policy.gd`, `test_reconstruction.gd`, `test_reconstruction_history.gd`, `test_camera_history.gd`, `test_display_preferences.gd`, `test_advanced_graphics_settings.gd` and restart tests |
| Engine | Failed creation, unsupported descriptor or OS, encode or GPU error, reset races, two views, removal with pending work. Inject faults only in disposable builds |
| Readers | Old or missing data, clock mismatch, real and generated separation; incomplete runs fail honestly |
| Native execution | Each provider captured on real Metal, clean validation, matching hashes; repeat timing without capture |
| Motion | Distant orientation, landing, propellers, trees, smoke, water, fast pan, zoom, all cameras, night, readable UI |
| Lifecycle | Provider switch, failure and retry, Home/Fly, resize, fullscreen, refresh change, pause, minimize, sleep, shutdown with pending work |
| Simulation | Same-host exact replay and 240 Hz. No golden or tolerance change |
| Unsupported hosts | Missing symbol or older OS, Compatibility, non-Metal, official engine; Windows and Linux start without Apple frameworks |

Hardware rows are independent: M1 raster, Spatial and Temporal; M1 interpolation if supported; a newer Mac at high refresh; supported denoising; and non-Apple regression. Do not raise the app's minimum OS for an optional feature. Test actual 1920×1080 first, then 1440p/Retina and 4K where claimed, 720p last. Record logical, internal, drawable and presented sizes separately.

Use the master's [campaign protocol](apple-silicon-performance.md#campaign-protocol-and-acceptance-budgets): five alternating pairs, three 30-minute flights per finalist role, 20 resource transitions and 50 Home/flight cycles. Freeze these before measuring:

| Decision | Acceptance |
| --- | --- |
| Spatial/Temporal promotion | ≥5% whole-workload gain beyond variation, or a named defect repaired; readable motion; no unexplained >5% regression |
| Loop pacing | p95 ≤18 ms, p99 ≤25 ms |
| Real-render pacing | At a 60 FPS target: p95 ≤18 ms, p99 ≤25 ms and ≥59 completed real frames/s in every 10 s window. Callbacks and generated frames cannot satisfy it |
| High-refresh frame generation | On/off at the same real cap; real, generated, dropped and presented intervals; a missed-deadline tolerance set in advance |
| Control latency | Physical transmitter or electrical witness and screen on one high-speed clock, at least 100 events per role, with uncertainty and p50/p95/p99 |
| Frame-generation latency | Proposed limit: one real-render interval of added p95, plus pilot acceptance. Without a physical method it stays experimental |
| Denoised quality | Reference clips with tolerances set before the trial; quality and speed reported separately |
| Memory and disabled cost | Live allocations and headroom recorded; no sustained pressure or growth; disabled paths allocate nothing |

One 1080p RGBA16F image is 15.82 MiB. Do not add aliased GPU allocations to process memory. Treat `recommendedMaxWorkingSetSize` as a recommendation. The Metal HUD can include interpolated frames, so report real, generated and presented FPS, physics rate and latency separately.

## 10. Package and rollback

- The custom engine imports current sources and passes renderer, AA, history and UI checks, CI and the full gates for an engine-wide change.
- Build an isolated development package with a matching engine and template. Verify exact replay, all capabilities, older-engine and unsupported-device starts, preference recovery and crash markers.
- Inspect every binary slice for SDK, weak imports and minimum OS, and launch below the new API floor. Metal shader baking needs a native, non-headless export; test baked and unbaked packages with fresh and warm profiles.
- Each step carries its owner ID, exact identities, tests, missing hardware and rollback. The final report covers all four features separately. An Apple demo or a fork's screenshot closes nothing.

## 11. Fixtures

Fixture IDs are test cases, not track steps. Every receipt carries schema, source, engine, patch, SDK and package identity, host, case, generation, clock, expected and observed results, and unavailable fields. An injected fact cannot qualify hardware.

| Fixture | Discriminating case | Research |
| --- | --- | --- |
| F01 intake | Reject a mismatched engine pair or missing reference | I01/I13/I19/I20 |
| F02 factories | Failed Spatial, failed Temporal, stale callback, fatal device | I02/I03 |
| F03 bounds | Native against Godot ratios, end points, unequal rounding | I02 |
| F04 signals | Moving camera, moving surface and exposure step against known displacement | I04/I12 |
| F05 history | Two views, one-view reset, two quick cuts, late completion | I05 |
| F06 AA and colour | Native after a failed Temporal with no jitter; gradients, HDR, alpha | I06/I07 |
| F07 interpolation API | macOS 26 inputs against 27 additions; rendered midpoint reference | I08 |
| F08 presentation | 60/120/144 Hz/VRR, exhausted drawables, missing callbacks | I09 |
| F09 composition | Small changing HUD and bright particles; UI drawn once | I10 |
| F10 dispatch and lifetime | Marker image, interrupted signal, destroy with pending work | I11 |
| F11 RT scene | CPU-checked rigid, deforming, detail and alpha geometry | I14 |
| F12 denoise | Raw, no mask, split mask, reference, then motion | I15 |
| F13 resources | Repeated provider, size and Home/Fly cycles | I16/I17 |
| F14 measurements | Real, generated and presented IDs, clocks, radio witness | I18 |
| F15 package | Baked/unbaked, fresh/warm, older OS | I19 |
