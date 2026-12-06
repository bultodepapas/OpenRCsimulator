# NVIDIA rendering qualification plan

2026-12-06 · Proposed follow-up to the [audit findings](findings.md), with the
[official-source comparison](sources.md). This is a research plan, not a new
release gate or a replacement for the
[roadmap](../../../ROADMAP.md), the [visual-quality guide](../../VISUAL-QUALITY-PLAN.md),
or existing qualification plans. No live GPU test was run for this audit.
Software checks, rendered quality, performance, Reflex instrumentation and
physical RC input latency are separate evidence. A passing SDK call does not
establish the others.

The [24-investigation follow-up](round-2/README.md) refines the implementation handoff with a selected-device capability matrix, source-checked developer preparation, flavor-aware player delivery, partial-initialization cases and low-end lifecycle work. Its proposed implementation contracts are integrated in [advanced graphics](../../plans/advanced-graphics.md#december-vendor-and-product-maturity-follow-up), [Automatic graphics](../../plans/automatic-graphics.md#capability-and-decision-contract-for-the-follow-up) and [low-end performance](../../plans/low-end-gpu-performance.md#december-implementation-follow-up-within-l0l6). These are planned contracts; neither round qualifies the current Windows package.

## Baseline and boundaries

Use the Windows/Vulkan NVIDIA package with its matched editor, export template,
application and runtime receipts. Its [engine and runtime](../../../tools/graphics/native/README.md#engine-provenance-and-historical-trial)
are distinct from the standard official Godot 4.8-beta2 build: the NVIDIA fork
is pinned to [`135dff3887a3d2ccf45cafbd9bdffa7b718e1e76`](https://github.com/NVIDIA-RTX/godot/commit/135dff3887a3d2ccf45cafbd9bdffa7b718e1e76),
with the ordered local patch stack, Streamline 2.11.1 and DLSS preset K. Keep
this baseline for the first investigation; the documented 2.14.16 trial was
rejected after additional initialization errors. A different engine, SDK,
preset, driver or asset import is a separate candidate. Use separate import
caches and profiles, and verify the actual editor/template/package identities.

The initial 1080p comparison is Native with the saved MSAA setting, DLAA, and
DLSS Quality on the same custom engine. Add Balanced and Performance after
those cases pass where their tradeoffs matter. Record actual output, drawable,
internal and SDK-selected dimensions, actual SDK mode and preset, and requested
and effective application settings; estimates and a saved request are not
execution receipts. Compare the stock engine on a common Native path as a
separate engine comparison; it cannot establish custom-engine DLSS behavior.
Keep Frame Generation, Ray Reconstruction and path tracing outside this plan.

Preserve the **float64 simulation state and fixed 240 Hz physics clock**.
Rendering consumes detached state at its own cadence and must not feed values
back into physics. Do not make simulation tick rate, control sampling semantics
or physics results dependent on Reflex or the graphics preset. A recorded
post-conditioning flight tape is useful for matched visual and performance
comparisons, but it does not retest the transmitter, USB path or input
conditioning; see the [flight-log contract](../../FLIGHT-LOGGING.md).

## Implementation and acceptance order

1. **Package and selection.** Resolve the audit's package, update and renderer
   selection findings before using the result as player evidence. Verify exact
   source and runtime hashes, selected adapter and rendering driver, profile,
   launch and restart recovery, saved requests, and unsupported-feature
   explanations in the actual exported executable. Exercise the standard and
   NVIDIA packages independently, including offline and failed-update paths.
   A build receipt or editor launch alone is insufficient.
2. **Fail safely and expose actual execution.** Add bounded diagnostics for the
   feature functions and selected DLSS mode, internal/output extent, per-viewport
   evaluation and reset, while keeping requested, accepted, executed and failed
   states distinct. Fault-inject missing feature entry points, rejected options,
   optimal-settings query failure, token expiry, resource initialization and
   callback-enqueue failures, and an SDK evaluation failure. For each, require
   an observable failure, no continuing claim of effective DLSS, and a valid
   Native result with the saved request and MSAA preserved. Cover the failure
   frame and the guard interval, including no sampling of unwritten or stale
   upscaled output. Verify a later settings reapply cannot silently revive the
   failed provider in that session. Exercise Reflex/PCL missing functions,
   SetOptions/GetState/Sleep/marker failures and loss of low-latency availability;
   report accepted Off or unconfirmed when the SDK refuses it. These are focused
   failure tests, not proof of GPU device-loss recovery.
3. **Verify temporal inputs and lifetime.** Establish the matrix, reverse-Z
   depth, color format, vector units/sign and camera motion, jitter convention,
   exposure choice, and tagged resource extents/lifetimes against the pinned
   [Streamline DLSS guide](https://github.com/NVIDIA-RTX/Streamline/blob/019994e18d256a3e92347888deb527feb7f58bc0/docs/ProgrammingGuideDLSS.md)
   and the actual patched buffers. Compare known static and moving geometry,
   camera-only and object-only motion, alpha-tested foliage, shader animation,
   water, smoke, propellers and disocclusions. Inspect motion-vector and jitter
   views as well as output. The missing exposure tag selects DLSS automatic
   exposure under the SDK contract; first establish whether a scene supplies a
   valid exposure multiplier before changing that behavior. Never substitute an
   average-luminance image without establishing its meaning and synchronization.
4. **Validate cuts and transitions.** Capture initial history, camera/view and
   scene changes, flight restart, teleports, crash focus, pause/resume, resize,
   fullscreen/window changes and Native ↔ DLAA ↔ Quality changes. For each
   intentional discontinuity, require a reset for the affected viewport's first
   successful evaluation with the new state; smooth motion must not reset every
   frame. Include requests during warmup, coalesced requests and delayed or
   failed callbacks. Confirm no cross-viewport reset. Reject unsupported
   multiview or implement independent eye state, then test each eye and its
   resets before claiming stereo/XR support. Keep synchronization validation
   clean and verify context/resource teardown over repeated cycles.
5. **Qualify moving-image quality and performance.** Execute the matched 1080p
   protocol below on each admitted device. Require a completed capture and
   review for all named scenes, with no unexplained validation errors, blank
   frames, persistent ghosts, unstable markings or unreadable aircraft attitude.
   Record every observed artifact and its reviewer, timing and severity. Pilot
   acceptance uses the existing visual-quality criteria; an unreviewed or
   inconclusive comparison is pending, not a pass. Assess performance against
   the existing workload and budget rather than promising a speedup.
6. **Qualify Reflex and physical controls separately.** Verify marker ownership,
   SDK state transitions and the driver-controlled flash trigger when reported;
   follow the pinned [Reflex](https://github.com/NVIDIA-RTX/Streamline/blob/019994e18d256a3e92347888deb527feb7f58bc0/docs/ProgrammingGuideReflex.md)
   and [PCL](https://github.com/NVIDIA-RTX/Streamline/blob/019994e18d256a3e92347888deb527feb7f58bc0/docs/ProgrammingGuidePCL.md)
   guides. Measure PCL and the real RC input path by the separate procedures
   below. SDK-accepted On/Boost is not an input-to-photon measurement.
7. **Repeat the affected package and release checks on the final candidate.**
   Retain editor and exported-game evidence, qualification limits and actual
   hardware identities. A change in engine, driver, DLL, instrumentation or
   input invalidates only evidence that depends on it; repeat those cases.
   Follow the repository's [verification scope](../../tools/shared.md#verification-scope)
   and required CI and packaging checks before any release claim.

## Device matrix

| Case | Purpose and minimum evidence |
| --- | --- |
| RTX 3090, Windows/Vulkan | Regression against the recorded host class. Repeat the 1080p baseline, mode/resize, reset, failure, PCL and exported-game cases with the actual driver and runtime recorded. Prior single-host results remain historical evidence, not a current pass. |
| RTX 3060 Ti, Windows/Vulkan | Mainstream RTX 30 comparison with the same workload and acceptance cases. Record VRAM pressure, thermal/power state, frame pacing and any mode the SDK actually declines. |
| Additional supported RTX generation and a supported-limited configuration | Exercise at least one independently selected supported generation and a real configuration that reports only a subset of the available features, if available. Include a driver/runtime mismatch or limited feature response only where its state is observed; do not infer capability from model name. |
| Non-NVIDIA and unsupported sessions | On representative AMD and Intel adapters or integrated graphics, verify the actual package and stock recovery paths, startup, saved requests, disabled options and a usable Native fallback. If a case cannot be obtained, retain it as unqualified rather than extrapolating. |
| Multiple adapters, resize and device disruption | Record the adapter that owns rendering and test window/display moves and repeated resize. Inject or reproduce device loss only in an isolated session. Require a truthful failure or controlled process exit and a usable recovery launch; do not claim in-process device recreation unless demonstrated. |

Run each device on its native Windows setup with one admitted rendered session.
Record OS, GPU and adapter identity, VRAM, driver, display resolution and refresh,
VRR/VSync, frame limit, power state, source and engine hashes, package/runtime
receipts, presets, scene, camera, weather, seed, input tape, physics backend and
observer configuration. Keep driver updates, overclocking, overlays and
background load controlled and recorded. Higher resolutions follow 1080p;
1280×720 is last under the [display policy](../../../AGENTS.md#display-resolution-priorities).

## Matched 1080p capture and timing

Use actual 1920×1080 output and the same recorded camera path, flight pose,
projected aircraft size, simulation time, sky/exposure and settings. Cover
close detail and attitude readability at 20, 50 and 100 m against ground, trees
and sky, plus the moving-object cases in step 3. Retain video or frame sequences
covering cuts and motion, not only settled screenshots. The
[graphics tools](../../tools/graphics.md#frame-diagnosis) provide capture and
frame-diagnosis routes. Run instrumented validation separately from clean
performance trials when the tooling changes workload.

For an initial reproducible performance protocol, collect at least three
independent, alternated paired runs per mode and workload after a documented
warmup; aim for at least 120 seconds of active matched flight per run. Report
actual duration and missed or excluded runs. Include CPU- and GPU-limited
workloads where reproducibly obtained, and distinguish Home, loading, active
flight and long-session results. Record CPU and GPU frame time distributions
(median, p95 and p99), frame pacing and worst-frame context, simulation/wall
pace, GPU utilization, CPU/RAM/VRAM and loading times. Retain paired run data,
not only average FPS; quantify run-to-run variation and investigate hitches.
Use the existing [baseline protocol](../../plans/global-performance-visual-quality.md#baseline-protocol)
for any project performance threshold. Quality, latency and performance may
have different winners, and no improvement is assumed.

## Reflex and RC transmitter measurement

First validate the software timeline in Off, On and Boost. On supported paths,
record monotonically associated frame IDs and simulation, render and present
start/end markers, successful Sleep and state/options results, and any expired
token or failure. Check marker ordering and the frame that consumes each ping;
exercise ordinary and separate render threads and a fixed-FPS capture separately.
PCL availability and Reflex low-latency availability are different facts. Enable
and validate the driver-controlled flash path when the SDK reports it. Use
[NVIDIA's latency methodology](https://developer.nvidia.com/blog/understanding-and-measuring-pc-latency/)
and, where available, an [optical latency instrument](https://developer.nvidia.com/nvidia-latency-display-analysis-tool)
to compare matched CPU- and GPU-limited conditions. Require complete, correctly
ordered marker records; do not equate successful calls with latency reduction.

Then measure the actual RC transmitter → receiver/USB → OS/input conditioning →
240 Hz simulation → rendering → display path. Use a repeatable physical control
actuation with a timestamped sensor at a declared stick threshold and an optical
sensor on a visible response. Record the transmitter and receiver, RF or cable
link, USB sampling, calibration, mapping, display/refresh, sensor threshold,
clock synchronization and instrument uncertainty. If a diagnostic on-screen
control indicator or flash is used, specify exactly which input or simulation
state drives it and confirm that it represents the frame under measurement;
measure its instrumentation overhead separately. A mouse click or injected F13
PCL ping is not a substitute for moving the transmitter. A post-conditioning
replay likewise cannot establish this physical path.

For each mode and load, alternate at least 100 valid physical actuations per run
across three independent paired runs when practical. Preserve dropped, missed
and ambiguous observations with reasons; report sample count, median, p95,
range or confidence intervals, display scanout position and uncertainty, not
just the best event. If an instrument or device is unavailable, mark that
measurement pending. Compare Off, On and Boost under the same cap, VSync/VRR,
scene and display configuration, and state when results are indistinguishable
within measurement variation. Validate the real control response separately
from any diagnostic indicator and obtain pilot feedback without treating it as
a replacement for timing data.

## Safe optimization candidates

The [DLSS resource teardown](../../../tools/graphics/native/dlss_validation.patch)
drains recorded and submitted work before freeing Streamline resources. The
pinned renderer recreates its context on reconfiguration and warms it up again.
Profile mode changes, repeated resize, frame tails and VRAM on target hardware
before attributing a hitch to this synchronization. Any narrower wait, resource
reuse or context caching proposal must preserve graph dependencies, frame-token
ownership, SDK lifetimes, reset behavior and device-loss handling; compare it
with the current safe path under validation and long-session cycling. Change
one dependency or optimization at a time. Keep any unmeasured benefit as a
hypothesis, and retain reproducible evidence for failures as well as successes.
