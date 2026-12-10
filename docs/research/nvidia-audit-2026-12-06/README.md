# NVIDIA / DLSS / Reflex audit — 6 December 2026

## Verdict

The NVIDIA integration contains substantial working policy and engine integration: DLSS Super Resolution, DLAA, capability-gated Reflex, frame-token ownership, temporal-history resets and several important Vulkan lifetime repairs. **The current-source NVIDIA product is not ready for a new release.** Its packaging path has not kept up with mandatory native-kernel and aircraft-overlay contracts, and its Forward+ default conflicts with the application's persisted Standard selection. A completed current Windows build and fresh NVIDIA hardware qualification are still required.

This is a dated audit and implementation handoff, with reproducible counterexamples. It changes no production renderer, physics, settings, build, update or release code. The existing [advanced graphics plan](../../plans/advanced-graphics.md), native-kernel work and [desktop-delivery investigations](../desktop-delivery-investigations/DT-UPD-00/README.md) retain ownership of implementation and acceptance. `NV-01`…`NV-18` are identifiers local to this report, not a new roadmap.

### Read the deliverables

- [RTX 3090 experiments for DLSS 5](rtx-3090-neural-rendering.md) separates a community-modified NVIDIA runtime from an independent INT8 model, with a Windows test procedure and an offline sequence check.
- [10 December follow-up on Reflex 2 and DLSS 5](reflex-2-dlss-5-2026-12-10.md) covers SDK access, RC camera limits, the native rendering path and a reproducible Vulkan source experiment.
- [NVIDIA and ray tracing: branch reconciliation and implementation handoff](ray-tracing/README.md): the located `ray-tracing` branch, its preserved specification, eight current-code integration findings, twelve official source contracts and the current-intake plan amendment.
- [Round 2: 24 additional investigations and owning-plan updates](round-2/README.md): Automatic configuration, selected-device/vendor policy, developer/player installation and low-end scene/lifecycle optimization, with separate evidence and acceptance criteria.
- [Findings, evidence, corrections and acceptance](findings.md): 18 prioritized defects, conditional risks and qualification gaps.
- [Official requirements and upstream comparison](sources.md): matching Streamline 2.11.1 contracts, current NVIDIA endpoints, and optional technologies.
- [Qualification and optimization plan](qualification-plan.md): Windows/GPU tests, image quality, Reflex/input latency and measured optimization order.
- [Evidence and limitations](evidence/README.md): source fingerprints, raw checked-run results, offline probes and the invalid first baseline fixture.
- [Reproduction tools](../../../research/nvidia-audit-2026-12-06/README.md): bounded, isolated probes; success means a counterexample was observed, not fixed.

## Exact scope and baseline

| Item | Audited identity or scope |
| --- | --- |
| Application | [`1c7bcdd9189acf895a98c269478e1ab80282eddd`](https://github.com/bultodepapas/OpenRCsimulator/commit/1c7bcdd9189acf895a98c269478e1ab80282eddd), immutable source baseline |
| Audit branch | `audit/nvidia-dlss-reflex-2026-12-06` |
| Standard engine | Official Godot **4.8-beta2**, `cafc17a19`; the Linux executable was obtained with the repository's pinned getter and checksum verification |
| NVIDIA engine | NVIDIA Godot [`135dff3887a3d2ccf45cafbd9bdffa7b718e1e76`](https://github.com/NVIDIA-RTX/godot/tree/135dff3887a3d2ccf45cafbd9bdffa7b718e1e76), based on 4.8-dev, plus the repository's 13 engine patches |
| NVIDIA runtime | **Streamline 2.11.1** archive pin, intended matching headers/release DLLs; completeness/provenance gaps in NV-06/07; **DLSS preset K** |
| Product target | Custom Windows x86_64 / Vulkan / Forward+; a distinct delivery path from standard Godot |
| Review sectors | Player settings and persistence; capability/fallback policy; DLSS buffers, lifetime and resets; Reflex/input/threading; source/build provenance; native export and replay identity; update/release/site identity; import/fork parity; diagnostics, temporal quality, performance and optional RTX technologies |
| Execution here | Linux x86_64, no NVIDIA GPU or display device; offline Python tests and stock-engine headless GDScript policies only |
| Not executed here | Windows editor/template build, current product export, Streamline DLL loading, Vulkan rendering, GPU capture, image-quality comparison, physical latency or FPS benchmark |

The source checkout was sparse and text-oriented. Missing local assets were never counted as repository defects. The packaging findings compare the production collectors with mandatory consumers and tracked manifests. Historical October RTX evidence is retained as evidence of those exact builds; it does not qualify the December application or the new mandatory native-kernel path. The engine and SDK pins come from [build.py](../../../tools/graphics/native/build.py); the existing [native guide](../../../tools/graphics/native/README.md) explains the intentional K/2.11.1 workaround and rejected 2.14.16 trial.

## What is implemented, and what remains

| Option or subsystem | Current implementation | Readiness / next requirement |
| --- | --- | --- |
| Native rendering | Existing default for NVIDIA reconstruction policy; player's saved render scale applies | Preserve as failure recovery; fix persisted Standard renderer selection |
| DLAA | Exposed as `dlss_native`, native-resolution temporal AA | Current Windows package and moving-image qualification required |
| DLSS Quality / Balanced / Performance | Exposed with nominal scales 2/3, 1/1.7 and 1/2; actual SDK selection can differ | Report accepted mode/dimensions and validate distant aircraft at 1080p |
| DLSS preset | Project currently forces **K**, deliberately | Current packager lacks the documented preflight guard; do not blindly replace the preset |
| NVIDIA Reflex | Off / On / Boost, capability checks; On is default when supported; requested and SDK-accepted states are separate | Preserve Off-mode Sleep/PCL and state serialization; finish official QA and latency measurement |
| MSAA and sharpening | Temporal reconstruction disables MSAA and restores the saved request on return; FSR sharpness is disabled for DLSS | Preserve; do not advertise an ineffective DLSS sharpening slider |
| Temporal resets | Camera/discontinuity generation forwarded through viewport to successful SDK evaluation | Already repaired since the earlier audit; verify moving camera/reset/resize cases on the current package |
| Runtime fallback | Known SDK/callback errors latch and application can revert to Native while retaining requests | Close the missing-function lookup path; distinguish policy selection from observed evaluation |
| Dynamic resolution | Existing native-only controller; no qualified adaptive DLSS controller | Optional later work using SDK-supported ranges and measured context costs |
| NVIDIA Frame Generation / Multi Frame Generation | Disabled / not integrated as a player feature | Dedicated presentation, UI, latency and appropriate hardware work; do not confuse the MetalFX frame-generation policy with NVIDIA FG |
| Ray Reconstruction / path tracing | Not qualified product features | Requires a ray-traced renderer and matching signals; not a generic quality toggle |
| NIS, CUDA, TensorRT, OptiX, RTX IO, NVENC | No demonstrated player-facing requirement or integration in this audit's rendering scope | Evaluate only against a concrete workload; their absence is not a defect in DLSS/Reflex |
| Accessibility / companion / import parity | Custom fork intentionally lacks qualified companions, AccessKit and some newer importer/render features | Keep honest capability UI and distinct import caches; qualify parity before widening distribution |

Application evidence: [reconstruction](../../../app/render/reconstruction.gd), [Reflex](../../../app/render/nvidia_reflex.gd), [dynamic resolution](../../../app/render/flight_dynamic_resolution.gd), [frame generation](../../../app/render/frame_generation.gd), [settings](../../../app/ui/settings_screen.gd) and [native guide](../../../tools/graphics/native/README.md). Vendor feature distinctions are documented in [sources](sources.md).

## Prioritized findings

P1 means resolve before qualifying or distributing the proposed current NVIDIA product. P2 means a correctness, reproducibility, observability or qualification issue to address in its owning track. P3 is conditional on adding an optional capability. No P0 emergency is claimed. Priority does not mean a hardware failure was observed.

| ID | Priority | Finding | Evidence class |
| --- | --- | --- | --- |
| NV-01 | P1 | Native-kernel preparation, snapshot inputs and final sidecar staging are absent | Source contract; ignored-path probe |
| NV-02 | P1 | Overlay authoring proofs are omitted from the product snapshot | Actual collector/manifests: seven missing paths |
| NV-03 | P1 | Standard selection inherits the NVIDIA package's Forward+ default | Two pinned-engine policy counterexamples |
| NV-04 | P1 | Split PCK is outside Windows native/replay executable identity | Source inference, masked by export blockers |
| NV-05 | P1 | Update/release/site identity cannot distinguish NVIDIA distribution | Synthetic asset-selection counterexample and source contract |
| NV-06 | P2 | Valid ZIP hashes do not verify the reused extracted source tree | Offline cache-mutation witness |
| NV-07 | P2 | Runtime DLL and notice verification lacks required membership | Source verifier and permissive unit fixture |
| NV-08 | P2 | Current product preflight does not enforce the required preset K | Actual transformation accepts absent, J and K |
| NV-09 | P1 | Missing DLSS feature functions bypass the failure latch | Exact upstream plus local patch reconstruction; conditional |
| NV-10 | P2 | Calibration identity merges different reconstruction/engine workloads | Pinned-engine equal-size workload collision |
| NV-11 | P2 | “Active” and nominal dimensions do not prove successful SDK execution | Application/UI and fork source |
| NV-12 | P2 | Conditional exposure input is not tagged into Streamline | Source and pinned SDK behavior; active flight path unproven |
| NV-13 | P2 | Reflex flash/official QA and physical RC latency remain open | Source/history and official requirements |
| NV-14 | P1 | Current product has no complete matching Windows/GPU qualification | Evidence and workflow coverage gap |
| NV-15 | P2 | Moving RC image quality and custom deformation buffers remain unqualified | Required acceptance evidence absent |
| NV-16 | P2 | Fork/import/companion parity and upgrade reconciliation remain explicit limits | Current source and newer upstream comparison |
| NV-17 | P2 | GPU/pacing measurements need device, frame and presentation association | Existing diagnostic semantics and historical capture limits |
| NV-18 | P3 | DLSS multiview shares context/history if XR is exposed | Source-supported optional-path risk; no XR image test |

Full triggers, counterevidence, proposed corrections and acceptance criteria are in [findings.md](findings.md). The first implementation slice should reconcile package contracts and identities, followed by renderer/update policy, runtime fallback and instrumentation. Only then should a fresh Windows build become the subject of performance and visual qualification.

## Verification performed

| Check | Result | What it establishes |
| --- | --- | --- |
| Six focused Python unit modules | **87 tests: 85 passed, 2 skipped, 0 failures/errors** | Existing build/product/patch/launcher/release logic in their fixture scopes |
| Three unchanged stock GDScript test scripts in a disclosed isolated fixture | **261 checks: 92 renderer + 36 Reflex + 133 reconstruction; 0 failures, engine errors or warnings** | Existing policy checks on the exact stock Linux engine; no SDK execution |
| New GDScript policy counterexamples | **4 of 4 observed; 0 engine errors or warnings** | Standard decision, Standard restart, update asset identity and calibration collision |
| Offline packaging/cache probes | Expected gaps observed | Reused extraction drift, ignored kernel inputs, seven omitted overlay proofs, missing K preflight |
| Independent review | Four delegated workstreams, including adversarial review | Official contracts, exact fork/patch path, product/release boundaries, and evidence-claim challenge |

The two Python skips are the real pinned-engine archive patch test (archive absent from its cache) and a real-engine research-identity test whose explicit opt-in environment variable was not set. They remain skips. The first stock-policy fixture attempt was invalid: it inadvertently retained production autoload/translation settings without their resources and lacked the source file used by one text assertion. Its error results are retained and excluded from passing counts. The corrected fixture changes only the unrelated autoload/internationalization sections, preserves renderer/override settings under test and includes the unchanged text-inspected file. See the [evidence index](evidence/README.md).

## Optimization direction

Start at **1080p**, where distant aircraft readability and CPU/presentation pacing matter. Compare identical deterministic flights, physics backend, visual settings and output resolution; report Native, DLAA and Quality before considering the lower input resolutions of Balanced and Performance. At 1080p their nominal inputs are approximately 1280×720, 1129×635 and 960×540 respectively; these are arithmetic estimates, not queried SDK allocations. DLAA remains 1920×1080. Preserve the 240 Hz float64 simulation independently of render rate.

Use Nsight to identify GPU pass cost and synchronization, and presentation/input tools to separate real rendered frames from callback FPS and any future generated frames. Investigate CPU/pacing hitches before assuming lower render resolution will help. Measure context destruction, resize warmup and VRAM lifetime before changing protective GPU drains. Bind calibration to the actual engine/provider/mode/driver workload and inspect temporal image buffers before adjusting custom shaders. The [qualification plan](qualification-plan.md) supplies concrete acceptance protocols; this audit claims no FPS gain, latency reduction or measured visual improvement.
