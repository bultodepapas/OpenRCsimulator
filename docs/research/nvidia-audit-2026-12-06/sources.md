# NVIDIA official-source comparison

2026-12-06 · VQ-07 · Source review of OpenRC commit
`1c7bcdd9189acf895a98c269478e1ab80282eddd`. This record distinguishes contracts
for the pinned experimental SDK from newer references and optional features.
No build, GPU capture, latency measurement or hardware qualification was run
for this review. The [native graphics guide](../../../tools/graphics/native/README.md)
owns integration commands; the [October source review](../advanced-graphics-2026-10-21/nvidia-dlss-reflex-2026-10-28.md)
and its linked evidence retain their original scope.

## Baselines and version discipline

The inspected Windows x86_64/Vulkan integration calls **Streamline** through a
patched NVIDIA Godot fork. It is separate from the standard Godot 4.8-beta2
delivery. Direct NGX and direct Vulkan low-latency extension examples are not
drop-in contracts for this adapter.

| Component | OpenRC baseline | Official endpoint retrieved on 2026-12-06 |
| --- | --- | --- |
| NVIDIA Godot | [`135dff3887a3d2ccf45cafbd9bdffa7b718e1e76`](https://github.com/NVIDIA-RTX/godot/tree/135dff3887a3d2ccf45cafbd9bdffa7b718e1e76), plus local patches | [`49a825dc52c0f1892ff5ce5cdbbe7572c638d41a`](https://github.com/NVIDIA-RTX/godot/tree/49a825dc52c0f1892ff5ce5cdbbe7572c638d41a), branch `nvidia-pt-dlss`, dated November 2 |
| Streamline | **2.11.1**; annotated release tag resolves to [`019994e18d256a3e92347888deb527feb7f58bc0`](https://github.com/NVIDIA-RTX/Streamline/tree/019994e18d256a3e92347888deb527feb7f58bc0) | **2.14.16**, [`625db07d4bca5abc67d781c42af7e7fb0761f1b6`](https://github.com/NVIDIA-RTX/Streamline/tree/625db07d4bca5abc67d781c42af7e7fb0761f1b6), dated October 16 |
| Native DLSS SDK | Not the project-owned API boundary | **310.9.16**, [`9981c6350dc58c0ce21f024fd65e31e851c31689`](https://github.com/NVIDIA/DLSS/tree/9981c6350dc58c0ce21f024fd65e31e851c31689), dated October 16 |

[build.py](../../../tools/graphics/native/build.py) pins SDK archive hashes and
intends to stage matching 2.11.1 headers and release DLLs, recording observed
file hashes. Whole extracted-tree verification and required runtime membership
remain open (NV-06/07); this audit did not validate a current Windows DLL pair.
OpenRC deliberately pins DLSS model preset
**K**, separately from the player's DLAA/Quality/Balanced/Performance choice.
The existing guide records internal NGX layout errors with automatic preset
selection and a rejected 2.14.16 trial with additional Vulkan startup errors.
These bounded results justify retaining the known baseline while investigating
one change at a time; they establish neither general superiority of K nor
support for every driver. Newer documentation does not silently redefine the
2.11.1 contract.

## Thirteen primary sources and their application

### S1 — Streamline core: pinned 2.11.1

[Programming guide](https://github.com/NVIDIA-RTX/Streamline/blob/019994e18d256a3e92347888deb527feb7f58bc0/docs/ProgrammingGuide.md)

Check initialization identity, feature requirements, device ownership, error
handling, frame tags, resource lifetime and shutdown. Use actual adapter/feature
queries instead of a GPU-name allowlist. Frame-based tagging requires its
corresponding initialization flag. Manual presentation hooks must maintain
common per-frame bookkeeping, including resource reclamation.

The distribution contract includes release binaries, component licenses and
interposer signature verification using an absolute path. Checksums and
receipts establish input identity; they do not independently establish signer
trust. Verify the inherited application ID's authorization. OTA policy is a
separate choice: OpenRC deliberately disables downloaded-plugin substitution.
Exercise missing-runtime and rejected-initialization fallback without losing
saved player preferences. This is runtime provenance work, not a general
security audit.

### S2 — DLSS Super Resolution and DLAA: pinned 2.11.1

[DLSS guide](https://github.com/NVIDIA-RTX/Streamline/blob/019994e18d256a3e92347888deb527feb7f58bc0/docs/ProgrammingGuideDLSS.md)

Required inputs include correctly sized color, depth, motion and output
resources, consistent viewport/frame identity, unjittered matrices and
render-pixel jitter. Query supported and optimal dimensions; report the actual
selected SDK mode and integer input/output sizes separately from UI estimates.
Restore command-buffer state after evaluation. Turning DLSS Off does not by
itself free its allocations; destruction must wait for GPU use to finish.

Missing exposure input enables automatic exposure even with
`useAutoExposure=false`. The inspected conditional exposure path is therefore
an intent/observability gap, not invalid SDK input or a proven flight defect.
Confirm texture meaning before treating Godot luminance as an exposure
multiplier. The pinned [plugin implementation](https://github.com/NVIDIA-RTX/Streamline/blob/019994e18d256a3e92347888deb527feb7f58bc0/source/plugins/sl.dlss/dlssEntry.cpp)
stores NGX instances per viewport ID: sharing that ID between eyes shares the
instance/history. That stereo consequence is a source-derived inference;
stereo remains separately unqualified.

### S3 — Reflex: pinned 2.11.1

[Reflex guide](https://github.com/NVIDIA-RTX/Streamline/blob/019994e18d256a3e92347888deb527feb7f58bc0/docs/ProgrammingGuideReflex.md)

Plugin support and actual `lowLatencyAvailable` are distinct. Initialize mode
options, gate UI on actual availability, and continue supported Sleep/marker
calls when the selected mode is Off. Reflex and PCL have independent support
queries.

Qualification uses Reflex Test Utility/FrameView, nonzero chronological
timestamps, Off/On/Boost changes, flash clicks and input-binding checks. Apply
the vendor procedure's display/VSync conditions, then test shipped presentation
modes separately. SDK counters and accepted mode do not measure latency gain.
Mouse-driven PC latency also does not establish physical RC-transmitter latency.

Pinned [Reflex headers](https://github.com/NVIDIA-RTX/Streamline/blob/019994e18d256a3e92347888deb527feb7f58bc0/include/sl_reflex.h)
declare Sleep thread safe and state/options calls not thread safe. Prior-frame
render completion overlapping Sleep is not itself prohibited.

### S4 — PC latency attribution: pinned 2.11.1

[PCL guide](https://github.com/NVIDIA-RTX/Streamline/blob/019994e18d256a3e92347888deb527feb7f58bc0/docs/ProgrammingGuidePCL.md)

PCL excludes peripheral and display latency. The ping must identify the frame
that consumes the simulated input; a ping handled before simulation starts may
need the next frame token. Advancing counters cannot prove this association.
Trace input receipt, consumption, simulation, queued render and presentation.
Do not disable PCL solely because a GPU is from another vendor.

The pinned [PCL header](https://github.com/NVIDIA-RTX/Streamline/blob/019994e18d256a3e92347888deb527feb7f58bc0/include/sl_pcl.h)
declares marker calls thread safe and state/options calls not thread safe.
Audit gamepad sampling independently of the Windows message pump. Preserve
OpenRC's fixed **240 Hz** simulation; render-frame attribution does not require
one physics tick per rendered frame.

### S5 — Vulkan manual integration: newer 2.14.16 reference

[Manual hooking guide](https://github.com/NVIDIA-RTX/Streamline/blob/625db07d4bca5abc67d781c42af7e7fb0761f1b6/docs/ProgrammingGuideManualHooking.md)

Check native/proxy boundaries, required swapchain hooks, device information,
initialization order, enabled Vulkan features/extensions and extra queues.
Responsibility differs when Streamline proxies device creation. Compare
requested capabilities with what the engine actually enables when investigating
the rejected upgrade's private-data/startup errors. This reference guides a
future upgrade investigation; it does not prove the current 2.11.1 backend
violates newer requirements.

### S6 — Current DLSS feature vocabulary: living product page

[NVIDIA DLSS](https://developer.nvidia.com/rtx/dlss)

The retrieved page describes DLSS 4.5, transformer Super Resolution and Dynamic
Multi Frame Generation, including up to five generated frames on supported
RTX 50/RTX PRO Blackwell hardware. SR, DLAA, Ray Reconstruction and frame
generation are distinct capabilities. This page establishes vocabulary and
opportunities; matched SDK contracts and runtime queries determine integration.
Shipping related DLLs does not enable those features in OpenRC.

### S7 — Frame Generation/Multi Frame Generation: optional future track

[2.14.16 FG guide](https://github.com/NVIDIA-RTX/Streamline/blob/625db07d4bca5abc67d781c42af7e7fb0761f1b6/docs/ProgrammingGuideDLSS_G.md)

FG requires presentation integration, synchronized depth/motion, HUD-less color
and UI handling, valid constants and resources through presentation. Menus,
loading, resize and enable/disable transitions must not reuse stale inputs.
Check minimum sizes, runtime status, VSync behavior and supported generation
counts rather than inferring them from an RTX label. Queue-parallelism changes
need explicit fence reasoning. Preserve OpenRC's disabled gate until image,
pacing and latency qualification passes. An RTX 3090 run cannot qualify FG
hardware behavior, and generated frames do not advance simulation.

### S8 — Ray Reconstruction: optional future track

[2.14.16 RR guide](https://github.com/NVIDIA-RTX/Streamline/blob/625db07d4bca5abc67d781c42af7e7fb0761f1b6/docs/ProgrammingGuideDLSS_RR.md)

RR consumes noisy ray-traced output and additional signals such as material
albedo, normals/roughness, depth and motion. It changes the denoising/SR path;
it is not a generic enhancement pass for rasterized output. The retrieved
guide specifies HDR and requires denoiser reinitialization for changing render
resolution. Recheck the selected SDK's exact restrictions before designing a
setting. OpenRC's disabled RR/path-tracing scope is not an SR correctness gap.

### S9 — NVIDIA Image Scaling: optional spatial/sharpening choice

[Official NIS README](https://github.com/NVIDIAGameWorks/NVIDIAImageScaling/blob/main/README.md)

NIS provides scaling with sharpening and a sharpening-only path. Do not stack
both. Preserve correct color space, range and post-process order; applying
grain afterward avoids amplifying it. This is an optional cross-vendor fallback
or sharpening design. OpenRC's FSR sharpness control does not imply DLSS
sharpening. The newer [Streamline DLSS header](https://github.com/NVIDIA-RTX/Streamline/blob/625db07d4bca5abc67d781c42af7e7fb0761f1b6/include/sl_dlss.h)
marks built-in sharpness deprecated; do not advertise an ineffective slider.
The NIS URL is a living reference, not an immutable adoption pin.

### S10 — Nsight GPU Trace: measurement before optimization

[GPU Trace guide](https://docs.nvidia.com/nsight-graphics/UserGuide/gpu-trace-overview.html)

Separate GPU-unit throughput, idle time, queue synchronization and potential
async overlap. First compare Native, DLAA and Quality at actual **1920×1080**
with the same scene, input tape, clock conditions and camera sequence. Record
CPU/render scheduling and GPU pass time separately. Higher FPS or lower input
resolution alone cannot identify the bottleneck or demonstrate improved input
latency. Profiling overhead belongs in the capture record.

### S11 — Nsight Shader Profiler: measured shader opportunities

[Shader Profiler guide](https://docs.nvidia.com/nsight-graphics/UserGuide/shader-profiler.html)

Inspect identified expensive shaders, SM activity, throughput and stalls. A
sampled stalled instruction may consume a result produced earlier; source-line
attribution requires care. Optimize measured hot paths, then inspect moving
vegetation, propellers, water and smoke for temporal regressions. Reduced shader
source size is not evidence of reduced GPU time.

### S12 — Barriers: preserve correctness while reducing unnecessary waits

[NVIDIA API performance guidance](https://developer.nvidia.com/blog/advanced-api-performance-barriers/)

False dependencies and unnecessary fences reduce useful overlap. For OpenRC,
retain fixes for established Vulkan hazards, identify expensive synchronization
in a trace, and compare a narrowly changed candidate under validation. A
conservative-looking barrier is not sufficient evidence to remove it. Report
both correctness and timing under the same hardware/workload conditions.

### S13 — Nsight Aftermath: optional crash diagnostics

[Aftermath SDK guide](https://docs.nvidia.com/nsight-aftermath/SDK/index.html)

GPU crash dumps, resource tracking and event markers can help diagnose repeated
device-lost failures. Integration order and tracing overhead matter. This is an
optional diagnostic track if a concrete failure warrants it, not a prerequisite
for exposing DLSS or a reason to expand this audit into unrelated platform work.

## Implemented repairs to preserve

Current [local patches](../../../tools/graphics/native/README.md#integration-contract)
already implement frame-based tags, queued token ownership, independent
callback parameters, failure fallback and per-viewport reset generations.
Only successful dispatch acknowledges a reset; an older callback cannot consume
a newer request. Covered camera/flight discontinuities now reach DLSS. The
October constant-false reset finding is resolved, while arbitrary teleports,
actual motion buffers and moving-image acceptance remain separate.

Reflex patches retain Sleep in Off, separate PCL support, serialize state/options
after render synchronization and retain render tokens with queued draws.
Release DLL/header matching, hashes, licenses and disabled OTA substitution
also have existing mechanisms. These strengths still require target-runtime
qualification; the four-phase smoke check measures API progress, not latency.

## New NVIDIA Godot endpoint: focused comparison, not blanket adoption

The November 2 branch is three commits ahead and three behind the pinned
endpoint; rewritten history makes a merge-base diff misleading. Direct endpoint
inspection found new valid-size clamping in
[streamline_context.cpp](https://github.com/NVIDIA-RTX/godot/blob/49a825dc52c0f1892ff5ce5cdbbe7572c638d41a/drivers/streamline/streamline_context.cpp),
and token guards, duplicate-constant handling, RR inputs and FG/Reflex/PCL
coordination in [dlss.cpp](https://github.com/NVIDIA-RTX/godot/blob/49a825dc52c0f1892ff5ce5cdbbe7572c638d41a/servers/rendering/renderer_rd/effects/dlss.cpp).
Compare these with the complete locally patched engine before porting anything.

The newer [streamline.cpp](https://github.com/NVIDIA-RTX/godot/blob/49a825dc52c0f1892ff5ce5cdbbe7572c638d41a/drivers/streamline/streamline.cpp)
still conditionally skips Sleep in Off; preserve OpenRC's repair. The upstream
Streamline version header and texture importer are byte-identical between the
two endpoints. This update neither upgrades OpenRC's SDK nor repairs its known
alpha-coverage mip import gap.

## API boundaries and retrieval limits

The [native NGX Vulkan helper](https://github.com/NVIDIA/DLSS/blob/9981c6350dc58c0ce21f024fd65e31e851c31689/include/nvsdk_ngx_helpers_vk.h)
scales motion into pixel space; Streamline common constants normalize vectors.
Do not transfer one convention into the other. Likewise,
[VK_NV_low_latency2](https://docs.vulkan.org/refpages/latest/refpages/source/VK_NV_low_latency2.html)
has its own revision-dependent submission attribution and sleep/wait contract.
Streamline owns that layer in the inspected implementation.

Pinned guides and headers were retrieved through GitHub when web rendering
failed. Git commit links freeze code; NVIDIA documentation sites and NIS main
can change. The official RTX UI PDF returned only its Git LFS pointer, so its
detailed label/order rules were not independently validated. Some guide examples
retain older API spellings; shipped headers resolve those discrepancies.
Older FAQs also conflict with newer API support. Prefer the matched SDK and
runtime query over a stale marketing statement. No source comparison here
establishes performance gains, complete driver support or release readiness.
