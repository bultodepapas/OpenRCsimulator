# NVIDIA audit findings

Baseline: application [`1c7bcdd9189acf895a98c269478e1ab80282eddd`](https://github.com/bultodepapas/OpenRCsimulator/commit/1c7bcdd9189acf895a98c269478e1ab80282eddd), NVIDIA Godot [`135dff3887a3d2ccf45cafbd9bdffa7b718e1e76`](https://github.com/NVIDIA-RTX/godot/tree/135dff3887a3d2ccf45cafbd9bdffa7b718e1e76), local patch stack and Streamline 2.11.1. Local source links refer to unchanged baseline code in this audit branch; the [source fingerprints](evidence/source-inventory.json) bind the inspected files. [Overview](README.md), [official sources](sources.md), [acceptance plan](qualification-plan.md), [execution evidence](evidence/README.md).

**Evidence classes:** reproduced means the stated policy/collector/cache behavior was executed with the disclosed inputs; source-supported means producer and consumer contracts conflict without a completed target-platform run; conditional means a specific unqualified trigger is necessary; qualification gap means sufficient current evidence is absent. None means a new NVIDIA GPU failure or performance result was observed here.

The [24-investigation follow-up](round-2/README.md) retains these NV-01–18 identifiers and adds Automatic/low-end/vendor research under existing owners. Its Pause/cache mismatch, conditional initialization-state concern, capability contracts and optimization hypotheses have their own evidence and limits; the investigation count is not an additional defect count.

## NV-01 — P1: reconcile the complete native-kernel package contract

**Class / owner:** source-supported release blocker, with ignored-path probe; VQ-07d product integration and NK-4 packaging.

The current Windows release exporter requires an engine-matched `native/kernel/package-windows.json`, the native DLL and qualification sources. The NVIDIA snapshot collects tracked/nonignored `app/` files, explicitly adds only ground-vehicle inputs, and returns an empty `additional_snapshot_files()`. Both kernel paths are ignored. The sibling `research/performance/session_probe.gd` is also outside the collector. A fresh current snapshot therefore cannot satisfy the enabled export plugin. The plugin logs an engine error and poisons its manifest; the checked runner treats the error as failure and `package_product()` rejects the export even if Godot otherwise returns zero.

There are two further boundaries. The manifest must bind the **custom NVIDIA editor's exact version and executable hash**, alongside DLL, mirrored solver and qualification-source hashes; copying a stock-engine manifest is insufficient. After export, `package_product()` stages the ground-vehicle DLL but never runs the kernel finalizer or creates its executable-adjacent `native/kernel` DLL/descriptor/license/receipt set. Merely adding ignored inputs does not produce a native-capable package.

**Evidence:** [snapshot collector and native inputs](../../../tools/graphics/native/product.py) lines 93–188 and 524–547; [native export plugin](../../../app/addons/native_kernel/export_plugin.gd) lines 87–145 and 262; [checked runner](../../../tools/godot/run_checked.py) lines 333–350; [Windows finalizer](../../../research/native-kernel/package.py) lines 237–265; [packaging receipt](evidence/packaging-probes/receipt.json). The enabled plugin is listed in [project.godot](../../../app/project.godot).

**Correction and acceptance:** qualify the native kernel against the exact custom engine; include every required source and artifact in a canonical snapshot manifest; preserve validation; finalize and verify the sidecar set; run the completed Windows executable through native session/reset/replay qualification. Fresh export must succeed and missing/stale/wrong-engine inputs must fail explicitly. No Windows export was attempted in this audit; October packages predate the current mandatory contract.

## NV-02 — P1: include overlay aircraft authoring proofs

**Class / owner:** reproduced collector omission, source-supported export blocker; VQ-07d and aircraft contract/export ownership.

`external_proof_files()` scans `app/data/aircraft_models/*.json`, while the aircraft export plugin also validates registered overlay families. Comparing the actual collector with the two overlay manifests produces seven omitted paths:

- Moonrunner X99 overlay: `customization-bindings.json`, `model-bindings.json`, `model-geometry.json`, `runtime-proof.json` under `assets/aircraft/moonrunner-x99-overlay/`.
- Stik Electric: `customization-bindings.json`, `model-bindings.json`, `runtime-proof.json` under `assets/aircraft/stik-electric-6s/`.

These are outside `app/`, so the general snapshot cannot supply them. This is independent of the native-kernel blocker and independent of the audit's sparse checkout: the witness compares paths returned by production code, not physical absence from the local checkout.

**Evidence:** [collector](../../../tools/graphics/native/product.py) lines 114–133; [aircraft exporter](../../../app/addons/aircraft_contract/export_plugin.gd) lines 40–45 and 116–121; [overlay registry](../../../app/aircraft/model_overlay_registry.gd); [exact omitted-path receipt](evidence/packaging-probes/receipt.json).

**Correction and acceptance:** derive source proof closure from the same base/overlay registry consumed by export, preserving file hashes and path boundaries. A fresh snapshot must validate both overlay families; removing or changing each required proof must yield a targeted export failure. Add a collector/consumer contract test, then confirm through the real Windows export.

## NV-03 — P1: persist Standard independently of the package default

**Class / owner:** two reproduced policy counterexamples; renderer preference/guard and VQ-07d.

The NVIDIA snapshot rewrites the project renderer from Compatibility to Forward+. Standard selection, however, is encoded by clearing the renderer override. `plan()` can return Standard with `write=false` and `restart=false` when the saved renderer is empty, although both the session and project base are Forward+. `HighGraphics.restart_arguments()` can also resolve Standard to explicit `--rendering-method forward_plus`. Both behaviors reproduced using unchanged policy code, synthetic Windows/template facts and the exact pinned stock Linux engine.

An immediate Settings restart may look different from a subsequent cold launch because it sets a Standard environment request for that process. A normal cold launch has no such request; High detection then follows actual Forward+. This is a persistent choice/default conflict, not proof of an unavoidable restart loop. The explicit Compatibility CLI/launcher recovery remains available for that session.

**Evidence:** [snapshot transformation](../../../tools/graphics/native/product.py) lines 204–209; [preference planning/persistence](../../../app/app_state/renderer_preference.gd) lines 71–75, 93–143 and 200–205; [High profile](../../../app/render/high_graphics_profile.gd) lines 17–24 and 72–88; [policy observations](evidence/policy-probes/receipt.json).

**Correction and acceptance:** give Standard an explicit renderer meaning independent of distribution defaults, and use it consistently for plan/save/restart/guard recovery. Test blank profile, Auto/High/Standard transitions, failed High startup, Settings restart and a later cold launch on both stock and NVIDIA packages. Preserve CLI precedence and recoverable saved settings.

## NV-04 — P1: bind the external PCK into native and replay identity

**Class / owner:** conditional source inference, currently masked by NV-01/02; VQ-07d, NK-4 and replay identity.

The standard Windows preset embeds game content in the executable. The NVIDIA product instead exports a separate `OpenRC Simulator.pck` and copies an unmodified release template as the EXE. Windows `NativePackage._inspect()` validates the embedded manifest against a sidecar receipt and hashes the executable, but does not hash the adjacent PCK. `NativeStage` explicitly relies on executable identity to bind compiled GDScript. `FlightLog` returns only that executable hash as `packaged-executable-v1` replay identity.

If packaging is repaired without reconciling this contract, two products with the same template and different PCK content can share replay identity. This is not a demonstrated accepted mismatching replay: native backend identity checks remain, and the replay tool still compares sample bytes. External `product.verify_tree()` also hashes the PCK, but normal runtime/replay identity does not consume that product receipt. The PCK-aware Mac identity path does not cover Windows.

**Evidence:** [product export/staging](../../../tools/graphics/native/product.py) lines 717–750; [native package](../../../app/app_state/native_package.gd) lines 39–60; [compiled-source assumption](../../../app/sim/native_stage.gd) lines 1587–1597; [replay identity](../../../app/sim/flight_log.gd) lines 452–490; [replay admission/comparison](../../../app/tools/flight_log_cli.gd) lines 155–159, 297–351 and 544–566.

**Correction and acceptance:** use a fully qualified embedded-pack export or introduce a versioned identity binding the executable, PCK and required native artifacts. Complete two target-Windows packages using the same template but different in-scope solver resources: they must report different identities and reject incompatible exact-replay admission, including the case where native binary identity is unchanged. Replacing a PCK must invalidate package admission. Do not weaken numerical replay checks.

## NV-05 — P1: carry NVIDIA flavor through update and release discovery

**Class / owner:** reproduced synthetic asset-selection mismatch and source contract gap; desktop delivery/update, VQ-07d and website/release packaging.

BuildInfo carries generic Git/build identity and runtime Godot information; it has no NVIDIA distribution flavor. The updater derives a package key from OS/architecture and recognizes only the standard Windows/Linux/macOS suffixes. With illustrative standard and NVIDIA Windows assets, it selects the standard Windows asset and ignores the distinct NVIDIA asset. Its cache identity likewise has no distribution flavor. The strict release manifest, release uploads and website download mapping expect the standard three artifacts.

This matters when offering both distributions or updating a NVIDIA installation: displayed package identity/size and available-package status cannot reliably remain in the same product flavor. The example `v9.9.9` assets in the probe are fictional test input. **The Download button opens the release page; it does not silently download or install the ordinary build.** No accidental update was performed or observed.

**Evidence:** [build identity](../../../app/app_state/build_info.gd) lines 13–26; [update selector/cache](../../../app/app_state/update_check.gd) lines 32, 118–123, 243–254 and 363–393; [update UI](../../../app/ui/update_notice.gd); [release manifest](../../../tools/release/manifest.py); [website download map](../../../site/downloads.js); [policy receipt](evidence/policy-probes/receipt.json).

**Correction and acceptance:** define a stable distribution identifier in build/export metadata, package/manifest schema, updater and cache, website and recovery instructions. Keep ordinary and NVIDIA identities distinct through restart and update handoff. Test both assets, only one flavor, no compatible flavor, prereleases and stale caches; never silently reinterpret a missing NVIDIA artifact as a standard upgrade. Keep the current release-page interaction honest until any separately authorized installer exists.

## NV-06 — P2: verify extracted build inputs, not only their ZIPs

**Class / owner:** reproduced offline cache behavior; native engine build provenance.

`fetch()` rechecks the source ZIP hash on every call, but trusts the existence of an extraction stamp; it does not inspect the stamp contents or verify the whole extracted tree. A synthetic valid ZIP was extracted, one C++ member changed and one dummy DLL member deleted, then passed through the real function again. The archive still matched; the changed file and missing member remained.

The patch applicator does reconstruct and verify every engine file touched by its patch stack. That protection is valuable, but excludes untouched engine sources and the SDK tree subsequently copied into the build. Build receipts identify the original archive and hash currently staged headers/DLLs; those self-hashes do not establish that all inputs still match the pinned archive. No altered real engine or DLL was built in this audit.

**Evidence:** [fetch and patch validation](../../../tools/graphics/native/build.py) lines 45–111; [SDK copy/receipts](../../../tools/graphics/native/build.py) lines 126–159; [offline witness](evidence/packaging-probes/receipt.json).

**Correction and acceptance:** use clean content-addressed extraction or validate the complete expected tree, with declared patch/overlay transformations and no unexplained extra/missing files. Mutate an unpatched source, SDK header and expected DLL in separate fixtures; each must be rejected or deterministically reconstructed. Preserve overlapping-patch prefix verification and candidate-cache separation. This is reproducibility work, not evidence of tampering or a separate security audit.

## NV-07 — P2: require complete runtime and notice sets

**Class / owner:** source-supported verifier gap; native build/product distribution.

The builder collects whichever Streamline DLLs match a wildcard, and receipts describe the files found. The product verifier checks nonempty matching header/runtime maps and file self-hashes, not a pinned required set. Its unit fixture accepts an arbitrary `runtime.dll`. A missing required component can therefore be omitted from a self-consistent receipt rather than rejected as an incomplete runtime. For example, the engine's initialization needs the interposer, so a package lacking it is not equivalent to the intended DLSS product.

License validation likewise accepts a nonempty directory without requiring all expected notices or binding their bytes to pinned source inputs. Normal builder execution copies Godot, OpenRC, FidelityFX, Streamline and component notices; the finding is permissive validation, **not a proven licensing violation**. The NVIDIA route should also reconcile the ordinary product's consolidated legal payload rather than treating any one license file as completeness.

**Evidence:** [runtime and notice staging](../../../tools/graphics/native/build.py) lines 136–159; [engine/product verification](../../../tools/graphics/native/product.py) lines 623–638 and 689–690; [permissive fixture](../../../tools/graphics/native/test_product.py) lines 238–262; [initialization patch](../../../tools/graphics/native/engine.patch).

**Correction and acceptance:** define required/optional components for the chosen enabled features, exact versions/hashes, and complete associated notices. Reject missing/renamed/mixed/stale required components before export; keep optional disabled-feature files explicitly classified. Test missing interposer, feature DLL and notice independently, and verify release-runtime provenance against the pinned SDK. Confirm application/SDK identity ownership through the appropriate project/vendor records without inventing an application ID.

## NV-08 — P2: enforce the documented preset-K preflight

**Class / owner:** reproduced missing regression guard; VQ-07d packaging.

The current project correctly sets preset K. The native guide states that the product snapshot rejects other/missing presets, but the current `product.snapshot_project()` transformation accepts absent, J and K values. The older `package.py` trial has an explicit guard; the current product route does not. The SDK24 candidate reuses the same transformation.

The risk is a changed working tree or later edit slipping through an intended packaging guard. The probe does not establish that the current project uses J, that a complete package exported, or that an NGX error occurred. K remains a deliberate RTX 3090 workaround documented alongside the rejected Streamline 2.14.16 trial.

**Evidence:** [current project](../../../app/project.godot) lines 63–64; [product transformation](../../../tools/graphics/native/product.py) lines 204–209; [older guard](../../../tools/graphics/native/package.py) lines 119–120; [guide](../../../tools/graphics/native/README.md) lines 304–306; [observations](evidence/packaging-probes/receipt.json).

**Correction and acceptance:** validate the current baseline's K requirement explicitly in every relevant packaging entry point, or introduce a separately qualified preset policy and update the guide. Absent/incorrect values must fail before expensive import/export; approved K must preserve all four exposed resolution choices.

## NV-09 — P1: latch missing DLSS feature functions before readiness

**Class / owner:** conditional source-supported failure path; NVIDIA fork integration and VQ-07d fallback.

The pinned fork obtains `slDLSSGetOptimalSettings` and `slDLSSSetOptions` without checking lookup results. Availability is based on the SDK support query plus the local failure latch. If the optimal-settings function is null, mode selection silently returns Off. If SetOptions is null, upscale returns without dispatch and without setting that latch. The application runtime guard therefore has no failure signal to consume. With the second condition, the context's warmup/readiness mechanism can eventually allow selection of an unwritten or stale upscaled output despite no successful evaluation.

This requires a failed feature-function lookup; neither condition was injected into a live SDK runtime in this audit. Existing resource/callback/SDK-result latching is a positive safeguard, but it does not cover these earlier returns.

**Evidence:** pinned [Streamline context](https://github.com/NVIDIA-RTX/godot/blob/135dff3887a3d2ccf45cafbd9bdffa7b718e1e76/drivers/streamline/streamline_context.cpp#L107-L138); pinned [DLSS implementation](https://github.com/NVIDIA-RTX/godot/blob/135dff3887a3d2ccf45cafbd9bdffa7b718e1e76/servers/rendering/renderer_rd/effects/dlss.cpp); local [frame lifecycle](../../../tools/graphics/native/dlss_frame_lifecycle.patch), [failure paths](../../../tools/graphics/native/dlss_failure_paths.patch) and [application guard](../../../app/render/reconstruction.gd). The integration reviewer reconstructed applicable patches against this exact upstream source.

**Correction and acceptance:** validate every required feature lookup at initialization; make availability/readiness depend on usable functions and successful output production; latch a specific failure and let the application restore Native. Fault-inject each missing function separately, preserve the saved user choice, verify no stale output is presented, and confirm error/UI/counter agreement. Do not test solely by mocking the final application status dictionary.

## NV-10 — P2: identify the actual calibration workload

**Class / owner:** reproduced policy collision; automatic graphics/calibration.

The persistent calibration key primarily distinguishes adapter name and rendering method. The workload comparison and attempted-run key use output pixels, internal pixels and MSAA, without reconstruction provider/mode or engine/driver identity. Native without MSAA and DLAA at equal full-resolution pixels can therefore share a verdict/attempt identity despite different GPU work. Standard and NVIDIA products also use the same default user profile; a shared renderer/adapter name is not a complete build identity.

The probe injects provider labels into otherwise equal dictionaries and confirms that both comparison and attempt key ignore them. Production `current_workload()` does not return provider at all. This demonstrates an identity omission, not measured wrong frame time, image output or an observed real-device calibration decision.

**Evidence:** [calibration storage and comparison](../../../app/render/auto_calibration.gd) lines 342–372, 432–434 and 457–479; [policy receipt](evidence/policy-probes/receipt.json); distinct-profile precedent in [SDK24 candidate](../../../tools/graphics/native/product_sdk24.py).

**Correction and acceptance:** version calibration identity around distribution/engine build, actual adapter/driver, provider/mode/preset and effective dimensions/MSAA, with deliberate invalidation for material renderer changes. Reject unknown old entries conservatively. Equal pixels with Native versus DLAA must not collide; neither should a changed engine or provider version. Preserve settings migration without pretending old measurements qualify a new workload.

## NV-11 — P2: report selected, supported and successfully evaluated states separately

**Class / owner:** source-supported observability/UI gap; reconstruction status, settings and fork diagnostics.

The application resolves an effective policy and marks `execution_status=policy_selected`; its description can append backend counters. The settings UI can nevertheless print “Active” from the effective method without requiring a successful SDK evaluation. During warmup or before the first dispatch, a selected and supported policy is not yet proof that the displayed frame used DLSS.

The app also starts with fixed nominal scales while the fork chooses among supported SDK modes/settings. The diagnostic surface does not fully expose accepted mode, actual input/output extents and effective preset. Existing documentation appropriately calls dimensions nominal; that distinction should remain visible in status and evidence.

**Evidence:** [policy resolution/description](../../../app/render/reconstruction.gd) lines 136–159 and 692–714; [settings label](../../../app/ui/settings_screen.gd) lines 1247–1257; pinned [mode selection](https://github.com/NVIDIA-RTX/godot/blob/135dff3887a3d2ccf45cafbd9bdffa7b718e1e76/servers/rendering/renderer_rd/effects/dlss.cpp); [DLSS guide](sources.md).

**Correction and acceptance:** expose requested policy, runtime support/reason, accepted mode/preset/dimensions, warmup, last successful evaluation and latched failure. Keep player text concise; place detailed counters in diagnostics. The UI must distinguish preparing/unavailable/fallback from active evaluation, and logs must agree after startup, mode switch, resize and injected failure.

## NV-12 — P2: resolve the conditional exposure contract explicitly

**Class / owner:** known conditional integration gap, not a proven current flight defect; NVIDIA fork and render/exposure ownership.

The fork can receive a Godot exposure RID and set DLSS `useAutoExposure=false`, without supplying a corresponding Streamline exposure tag and render-graph dependency. In pinned Streamline 2.11.1, absence of that resource causes automatic exposure even when the option appears to request otherwise. This is a difference between intended and actual exposure ownership, not automatically invalid SDK input or a dispatch error.

The application's scripted sky/adaptation controls do not establish that this optional Godot camera exposure texture is active in current flights. First identify an active reproducer and the texture's encoding/scale; wiring an unrelated texture would introduce a new correctness problem.

**Evidence:** pinned [DLSS exposure path](https://github.com/NVIDIA-RTX/godot/blob/135dff3887a3d2ccf45cafbd9bdffa7b718e1e76/servers/rendering/renderer_rd/effects/dlss.cpp); [existing dated audit](../advanced-graphics-2026-10-21/nvidia-dlss-reflex-2026-10-28.md); [matching official requirements](sources.md).

**Correction and acceptance:** either supply a semantically correct exposure resource with dependency/lifetime coverage or deliberately select automatic exposure and report it. Verify dusk/night transitions, abrupt exposure changes and HDR/tone-mapping boundaries on the actual supported path. Preserve normal history accumulation while testing discontinuity resets.

## NV-13 — P2: finish Reflex QA and measure the RC input path

**Class / owner:** known source/qualification gap; Reflex integration and input/performance ownership.

The local patches correctly keep supported Sleep/PCL calls alive in Off, separate PCL availability from Reflex hardware support, carry queued frame tokens and serialize state/options. The main-loop placement can serve next-frame Sleep before the next Windows event pump, including SDL joypad processing. Sleep and PCL marker functions are thread-safe in the pinned headers; state/options calls have a different contract. Do not reintroduce a false blanket threading defect.

The driver-controlled flash-trigger path is still absent, and current matching Reflex Test Utility / FrameView QA evidence is not supplied. Existing phase/counter checks establish SDK acceptance and progress, not timestamp correctness or lower physical latency. PCL excludes peripheral and display latency; mouse-trigger QA does not measure RC transmitter/USB sampling through 240 Hz physics and scanout.

**Evidence:** [Reflex lifecycle](../../../tools/graphics/native/reflex_lifecycle.patch), [synchronization](../../../tools/graphics/native/reflex_sync.patch), [probe](../../../tools/graphics/native/repro/reflex.gd), [application policy](../../../app/render/nvidia_reflex.gd) and official Reflex/PCL sources in [sources.md](sources.md).

**Correction and acceptance:** implement or explicitly gate the required flash/ping path; run vendor QA with chronological, nonzero, correctly attributed simulation/render/present markers for Off/On/Boost. Separately measure physical RC input-to-photon and control freshness under real player display settings. Preserve the independent float64 240 Hz solver; do not force physics to render cadence. Any latency or On-mode performance claim must be measured on the completed package.

## NV-14 — P1: qualify the current package, not a historical one

**Class / owner:** current-release evidence gap; VQ-07d, release qualification and test-fleet ownership.

The repository preserves valuable October build/package/runtime records, including RTX 3090 observations and rejected alternatives. They refer to older source, native contracts and in some cases explicitly documented working-tree overlays. The current mandatory Windows native-kernel path was introduced later. Stock-engine policy tests and native C++ stubs cannot qualify a freshly exported NVIDIA product.

The audited workflows contain ordinary platform/native testing, but no complete custom NVIDIA build/export plus actual RTX DLSS/Reflex acceptance gate for this exact source. This does not mean all NVIDIA-related Python tests are absent from general test discovery. The local audit results are deliberately narrower: 85 Python passes, two skips, 261 stock policy checks and synthetic counterexamples.

**Evidence:** [historical reconstruction evidence](../visual-quality-implementation/VQ-07/native-reconstruction-2026-10-24/README.md); [October NVIDIA audit](../advanced-graphics-2026-10-21/nvidia-dlss-reflex-2026-10-28.md); [CI](../../../.github/workflows/ci.yml); [local evidence](evidence/README.md).

**Correction and acceptance:** after package repairs, bind source/patch/editor/template/DLL/PCK/kernel/driver/GPU identities in a fresh export and runtime receipt. Run package install/launch/native/replay, DLSS modes, Reflex phases, unsupported-device recovery, Vulkan validation, mode/resize/exit soak and moving-image review. Add inexpensive collector/identity/failure-path checks to automated tests and route actual GPU work through the existing fleet/admission mechanism. Do not relabel historical evidence as current qualification.

## NV-15 — P2: qualify moving aircraft and temporal shader signals

**Class / owner:** image-quality and resource-evidence gap; visual quality, aircraft/shader owners and VQ-07d.

A static screenshot or incrementing evaluation counter does not prove acceptable temporal reconstruction for RC flight. Small distant silhouettes, thin control surfaces/wires, alpha-tested foliage, propeller blur, smoke, transparent cockpit elements, water, camera cuts and fast foreground crossings expose different history/disocclusion behavior. Custom shader deformation needs inspection of current/previous positions and actual depth/motion coverage. This audit does not assert that those motion vectors are wrong without buffer evidence.

The history-reset repair already exists and must be credited. Open work is current-package moving-image acceptance, complete discontinuity coverage and inspection of the signals actually sent to the SDK. At 1080p, lower input resolutions may alter readability enough to outweigh a measured GPU benefit; that is a question for paired captures and pilot review.

**Evidence:** [history-reset patch](../../../tools/graphics/native/dlss_history_reset.patch); [reconstruction policy](../../../app/render/reconstruction.gd); [render subsystem contract](../../../app/render/AGENTS.md); [official resource requirements](sources.md); [qualification matrix](qualification-plan.md).

**Correction and acceptance:** retain deterministic replay/camera/conditions, capture paired Native/DLAA/Quality motion and depth/motion/exposure buffers, and separately inspect Balanced/Performance. Include teleport/reset/crash/scene change and ordinary uninterrupted motion. Define readability, ghosting, shimmer and UI criteria before measuring; preserve simulation-clock shader animation and physics fingerprints.

## NV-16 — P2: maintain explicit fork parity and reconcile upstream selectively

**Class / owner:** known platform limitations and upgrade work; engine/import, accessibility, companions and VQ-07d.

The custom fork lacks qualified AI companions, AccessKit, D3D12/WinRT build features and newer importer/render parity such as alpha-coverage mip preservation. The project already exposes/gates several differences. A restored import sidecar does not prove that the older importer produced equivalent mipmaps; caches and evidence must stay engine-specific. These are explicit limitations, not newly discovered promises that all fail.

Official NVIDIA Godot `nvidia-pt-dlss` at `49a825dc52c0f1892ff5ce5cdbbe7572c638d41a` (2 November 2026) diverges from the pin, three commits ahead and three behind. Endpoint changes include size clamping, token/constant handling, FG/Reflex coordination and RR signals. The newer importer and Streamline version header are unchanged, and its conditional Sleep still needs reconciliation with OpenRC's Off-mode fix. Upstream adoption is not a small assumed fast-forward.

**Evidence:** [native guide](../../../tools/graphics/native/README.md); [source and upstream comparison](sources.md); [candidate snapshot/import handling](../../../tools/graphics/native/product.py); [new official endpoint](https://github.com/NVIDIA-RTX/godot/tree/49a825dc52c0f1892ff5ce5cdbbe7572c638d41a).

**Correction and acceptance:** maintain a capability/parity manifest, explicit player availability and separate import cache identity. Compare complete patched endpoint trees, then isolate individual fixes with regression evidence. Preserve the intentional 2.11.1/K baseline until a candidate addresses the documented 2.14.16 failures and passes validation. Companion/native/physics qualification must bind the exact new engine; a similar version string is insufficient.

## NV-17 — P2: associate performance samples with the actual device and frame

**Class / owner:** existing measurement limitations and optimization opportunity; frame diagnostics, GOD TEST and performance tooling.

Current diagnostics already disclose that positive cached GPU timing lacks verified freshness/frame association. Hardware sampling describes whole-device usage rather than application-only work. A GPU name is not sufficient association on multi-adapter or shared hosts, and callback FPS does not establish presentation cadence. Preserve these honest labels instead of combining different clocks/devices into apparently precise per-frame claims.

The dated 4 December RTX 3060 Ti study is useful context: its capped stock-renderer runs found recurring roughly 31 ms late-process hitches at about five-second multiples despite relatively small GPU pass times. That suggests a CPU/pacing investigation for that captured workload, not proof of the cause or a December NVIDIA-DLSS benchmark. Shared-host load and sampling granularity further limit extrapolation.

**Evidence:** [frame diagnostics](../../../app/render/frame_diagnostics.gd); [hardware sampling](../../../tools/godtest/hardware.py); [tour measurement contract](../../../tools/godtest/PERFORMANCE_TOUR.md); [dated RTX 3060 Ti study](../god-test/2026-12-04-automatic-defaults-uhd630-rtx3060ti.md); [Nsight sources](sources.md).

**Correction and acceptance:** bind render adapter identity to sampled UUID/PCI/LUID where available, record process/device scope and time alignment, correlate completed GPU frames with CPU/presentation events, and preserve raw traces. Measure warm/cold runs and periodic hitches separately. Profile actual pass cost, shader stalls, context release and synchronization before optimization; report distributions and comparison conditions without promising a gain from DLSS or fewer barriers.

## NV-18 — P3: reject or independently support multiview DLSS history

**Class / owner:** conditional optional-path risk; future XR/multiview and NVIDIA fork ownership.

The pinned Forward+ caller loops through views while reusing one DLSS context and Streamline viewport. Local history-reset acknowledgement also lives on that single context; the first successful view can acknowledge a generation before the next. Pinned Streamline's DLSS feature/history is keyed by viewport ID. Temporal interference between eyes is therefore an engineering inference from shared state, not a quoted stereo-specific rule or observed headset artifact.

The current product's XR exposure is not established, so this must not block ordinary single-view flight merely because upstream contains multiview code. The nearby FSR3 path already rejects more than one view; DLSS should have an equally explicit supported boundary until independent histories are implemented.

**Evidence:** pinned [Forward+ caller](https://github.com/NVIDIA-RTX/godot/blob/135dff3887a3d2ccf45cafbd9bdffa7b718e1e76/servers/rendering/renderer_rd/forward_clustered/render_forward_clustered.cpp#L1843-L1898); [history-reset patch](../../../tools/graphics/native/dlss_history_reset.patch); [pinned Streamline DLSS plugin](https://github.com/NVIDIA-RTX/Streamline/tree/019994e18d256a3e92347888deb527feb7f58bc0/source/plugins/sl.dlss).

**Correction and acceptance:** explicitly refuse unsupported multiview, or use per-view contexts/viewports/resources/reset acknowledgements. Before exposing XR, test each eye's jitter/history, asymmetric resize/reset and camera motion on target hardware. Do not count a single-view evaluation test as stereo qualification.

## Cross-cutting optimization opportunities

These are experiments, not measured improvements or additional mandatory product features.

| Opportunity | Hypothesis and safe next step | Decision evidence |
| --- | --- | --- |
| CPU / presentation pacing | At 1080p a CPU or presentation stall may dominate before SR can help. Trace periodic work with identical physics backend/input tape before lowering resolution. | Correlated CPU/GPU/present timeline; p50/p95/p99 and hitch distribution |
| Context lifecycle | DLSS context release drains submitted/recorded work and replacement has four warmup calls. Measure resize/mode-switch cost before considering deferred retirement or reuse. | Validation-clean lifetime trace, VRAM stability and reduced measured hitch without stale frames |
| GPU hot passes / shaders | Capture Native, DLAA and Quality; use Nsight GPU Trace and Shader Profiler to identify bandwidth, occupancy, stalls or overdraw. | Same scene, clocks and rendered output; hot-path evidence and paired pass times |
| Adaptive DLSS resolution | The existing DRS controller is native-only. A future controller must use accepted SDK bounds, hysteresis and context/reset semantics. | Stable timing, dimensions/history, quality and no oscillation in a distinct experiment |
| Profiling / crash diagnosis | Add targeted GPU markers or optional Aftermath only for a concrete attribution/device-lost need, measuring overhead. | A reproducible failure or bottleneck becomes diagnosable without changing normal physics |
| Future FG/MFG/RR | FG needs presentation/UI/latency integration and eligible hardware; RR needs ray-traced signals. Preserve disabled gates until independent acceptance. | Appropriate feature/device matrix, real base versus generated FPS, image quality and input latency |

See [official sources](sources.md) and the [qualification plan](qualification-plan.md) for the matching contracts and proposed protocols. Any implementation should record rejected candidates and preserve existing synchronization fixes, exact package provenance, input freshness and the independent 240 Hz float64 physics contract.
