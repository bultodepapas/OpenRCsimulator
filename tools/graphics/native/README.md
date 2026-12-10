# NVIDIA graphics for Windows (VQ-07d)

## Play with DLSS, DLAA and Reflex

This separate Windows/Vulkan build targets the current application and opens at Home. The [public desktop ZIPs](../../../docs/releases/v0.5.0.md#downloads) use the official engine. Check the [package tests below](#verify-the-windows-fork) before relying on the fork for a player or performance comparison.
DLSS, DLAA and Reflex are regular, capability-checked graphics options, following
the owner's promotion request on 2026-10-28. Build and open it from the repository:

```powershell
python tools/graphics/native/product.py --package
python tools/graphics/native/product.py --verify --launch
```

The output is `dist/windows-nvidia/OpenRC Simulator.exe`. Open **Settings →
Graphics** and select **3D reconstruction** (DLSS or DLAA) and **Details → NVIDIA Reflex**
(Off, On, On + Boost), then keep the changes. Requests are saved; unavailable
features explain their status. Reflex defaults to On on supported hardware.
Auto reconstruction resolves to Native on this Windows path. The UI reports SDK acceptance
separately from the requested Reflex mode; acceptance is not a latency measurement.

The package project defaults to Forward+ and includes matched engine/runtime receipts,
licenses and source hashes. `Standard Graphics.cmd` starts Compatibility for
recovery. Source snapshots and import caches stay isolated under `tmp/nvidia-product`.
The official cross-platform engine pin remains unchanged. This Windows build does
not provide qualified AI companions, AccessKit, D3D12, Frame Generation or Ray
Reconstruction. Saved companion requests remain saved but player flights run
without companions, with their unavailability shown on Home.

The fork predates beta1's multi-bounce occlusion, contact shadows and maple-leaf
alpha-coverage mipmap preservation. Its import cache is therefore distinct;
restoring pinned authoring sidecars does not establish identical foliage mipmaps.
Title fitting and Compatibility crash marks use capability-based fallbacks.
The package tool records the fork's known import-sidecar rewrites, restores the
exact pinned authoring bytes and reconciles only the corresponding checked cache
identities. Unknown changes fail packaging. Receipts retain imported/restored
hashes and unsupported options; aircraft validation and export plugins stay enabled.

### Verify the Windows fork

These are source-level risks to test on a clean Windows build. A successful launch of an older package cannot settle them.

1. **Check physics independently.** [Product staging](product.py) copies the ground evaluator and exports a Windows pack. The ordinary [release script](../../../app/export.sh) also prepares and finalizes the aircraft kernel against the exact executable. The [export plugin](../../../app/addons/native_kernel/export_plugin.gd) requires its manifest on non-debug Windows x86_64 exports. Inspect the pack export flags and plugin diagnostics, verify the final sidecars and record the active evaluator and calls in a real flight. Do not borrow a receipt from a different executable.
2. **Test Standard across restarts.** The snapshot replaces the base Compatibility key with Forward+. [Saving Standard](../../../app/app_state/renderer_preference.gd) normally removes the override and [the restart](../../../app/render/high_graphics_profile.gd) reads the project method. That can leave Standard effects on Forward+ or restore High at the next launch. Check a fresh launch, High → Standard, cold reopen, failed startup and a return to the official build with the same test profile. Use `Standard Graphics.cmd` to force GL and verify the actual method separately.
3. **Check both snapshot builders before changing the project default.** [Product](product.py) expects a unique Compatibility line. The [SDK 2.4 candidate](product_sdk24.py) also verifies this rewrite and uses its own data directory. Preserve isolation and test both builders against the proposed project file.

## AMD SDK 2.4 candidate

The separate Windows/Vulkan upscaling candidate uses AMD's pinned SDK 2.4.0
headers and signed loader/effect DLLs. Build it without replacing the existing
engine cache or NVIDIA package:

```powershell
python tools/graphics/native/sdk24.py
python tools/graphics/native/build_sdk24.py --target editor --jobs 4
python tools/graphics/native/build_sdk24.py --target template_release --jobs 4
python tools/graphics/native/product_sdk24.py                 # read-only preflight
python tools/graphics/native/product_sdk24.py --package       # snapshot, import and export
python tools/graphics/native/product_sdk24.py --verify        # verify the candidate and its evidence
```

The destination machine needs a Vulkan-capable graphics driver and the
[Microsoft Visual C++ v14 x64 runtime](https://learn.microsoft.com/en-us/cpp/windows/latest-supported-vc-redist/).
The signed AMD DLLs import `MSVCP140.dll`, `VCRUNTIME140.dll` and
`VCRUNTIME140_1.dll`; the upscaler also imports `vulkan-1.dll`.

`build_sdk24.py --prepare-only` checks staging without compiling. The default
engine cache is `.tools/advanced-rendering-fsr24`; receipts bind the SDK intake,
patched engine sources, headers, runtime, notices and executable. Changed inputs
fail verification, and earlier receipts are retained before another preparation.
The separate `product_sdk24.py` wrapper uses the shared packaging helpers without
changing the legacy `product.py` default. It selects a matching editor/template
pair, including archived receipts; if discovery is ambiguous, supply
`--editor-receipt` and `--template-receipt`. `--cache` selects another isolated
engine cache.

The output is `dist/windows-fsr24-candidate/`: the release executable and PCK,
signed AMD runtime, other runtime DLLs, licenses, launchers and receipts. Its
snapshot and checked import/export reports are retained under `tmp/`; verification
requires those artifacts and the selected engine pair to remain available. A
verified previous candidate is preserved if a new export fails. This is an
experimental candidate, not a qualified release.

A bounded FSR3 fixture reported analytical 3.1.6 dispatches on the local RTX 3090,
but failed Vulkan validation with shader-feature and depth/stencil errors and
storage-format warnings. A later editor build removed the observed feature and
barrier errors in that fixture; storage-format warnings remain. The package is for
investigation, not a qualified FSR3 player mode; see the dated evidence below for
exact build and run identities.

The candidate snapshot sets a separate `OpenRC-FSR24-Candidate` user-data
directory, including when the executable is started directly. Its launchers use
the same player profile; `FSR3 Analytical.cmd` requests High and FSR3 Quality,
while `Standard Graphics.cmd` requests Compatibility. Headless import/export uses
a disposable, candidate-owned editor profile and temporary directory. Neither
changes the ordinary product's project import cache or player settings.

For an isolated candidate launch, `OPENRC_FSR_IMPLEMENTATION=analytical` (default)
pins the bundled FSR 3.1.6 provider; `ml` requests bundled FSR 4.1.2; `auto` allows
SDK selection. These are developer controls, not qualified player options. The
adapter queries available implementations, verifies the selected provider after
context creation and rejects unmet required render resources. Availability of the
loader alone does not establish ML hardware support. `RenderingServer.get_fsr3_status()`
reports the actual provider name/ID and requested implementation. SDK success and
provider identity do not establish visual quality or performance.

The shared reset patch advertises compiled temporal providers through
`RenderingServer.get_temporal_history_reset_providers()`. FSR2 keeps separate
history per view; FSR3 supports one view. Both acknowledge a captured history
generation only after a successful dispatch. The application only submits FSR
reset requests when this explicit capability is present; older DLSS-only engines
retain their existing behavior. FSR2 and FSR3 diagnostic counters expose successful
reset dispatches separately from requests.

See the [completion plan](../../../docs/plans/amd-fsr-completion.md) and
[dated SDK evidence](../../../docs/research/advanced-graphics-2026-10-21/amd-fsr-2026-10-28.md)
for completed checks and outstanding rendered gates. FSR4 qualification, frame
generation, ray regeneration and radiance caching remain pending.

## Engine provenance and historical trial

This opt-in Windows/Vulkan build connects NVIDIA's existing DLSS integration and
AMD's FSR 3.1.4 upscaler, built from the pinned SDK with Vulkan fixes. It remains separate from the
standard official Godot 4.8-beta2 build. The upstream NVIDIA commit is based on
Godot 4.8-dev; run it on a disposable application copy and qualify this distinct
engine build independently. The GPU used for local checks is not the product support boundary.

See the [implementation evidence and known limitations](../../../docs/research/visual-quality-implementation/VQ-07/native-reconstruction-2026-10-24/README.md).
The current trial pins Streamline 2.11.1 and DLSS **preset K**. On the RTX 3090,
automatic preset selection still reproduces the internal NGX image-layout error;
explicit K passes the tested mode/resize sequence with Vulkan synchronization
validation. This is a scoped workaround, not a repair to NVIDIA's closed runtime.
A 2.14.16 trial added startup errors and was rejected. Frame-based tagging now
captures the simulation token through the render queue with independent callback
parameters. The separate-thread shutdown fix and standalone reproduction live in
[repro](repro/README.md). Broader engine and release qualification remains open.

The engine candidate includes three further lifetime/synchronization fixes:
the exported Home LoadToken leak, reflection-atlas color-buffer retention, and
same-usage buffer writes across graph frames. The Home comparison reduced 121
retained LoadToken objects to zero; four reflection worlds reduced 28 retained texture
RIDs to zero; the [canvas regression](repro/README.md#canvas-buffer-synchronization-regression)
reduced ten reported Vulkan write hazards to zero. These bounded checks do not
establish long-session or cross-device release stability. A later fresh-profile
Home exit retained four audio stream/playback objects; its warm repeat retained
none. That separate shutdown finding remains open.

## Build

Requires Python 3.11+, Git, Visual Studio 2026 with C++ tools and Windows SDK,
CMake with the Visual Studio 18 2026 generator, LLVM's `llvm-readobj`, and
`python -m pip install scons==4.10.1`. Tested with CMake 4.4.2 and LLVM 22.1.8.
From the repository root:

```powershell
python tools/graphics/native/build.py --target editor --jobs 4
```

`--prepare-only` downloads and verifies dependencies, applies the checked patches,
and stages headers, NVIDIA runtime DLLs and licenses without compiling. It does
not build or install the AMD runtime and writes a separate preparation receipt.
The full build first compiles the patched FidelityFX runtime. `--cache`
selects a separate build directory. Downloads are pinned by SHA-256. A hash
mismatch is an error; the tool never silently refreshes a pin. Build receipts
record source, integration and runtime identities alongside the executable.
The experiment disables Streamline's automatic plugin downloads so the supplied
SDK runtime remains the tested dependency. Upgrade it as a separate change.

The patch stack is reconstructed from the pinned archive in a temporary directory.
Preparation accepts only pristine, known prefix or fully patched file contents;
unknown source edits fail before any engine source is replaced. This permits
overlapping patches and repeat builds. Offline regression checks:
`python -m unittest tools.graphics.native.test_build -v`.

`load_token_lifetime.patch` applies the still-open
[upstream LoadToken proposal](https://github.com/godotengine/godot/pull/121025),
with local exported-Home evidence. `reflection_atlas_lifetime.patch` is the merged
[upstream color-buffer fix](https://github.com/godotengine/godot/pull/124743).
`buffer_write_sync.patch` is a local, buffer-only render-graph correction: frame
reset must not discard the memory dependency between consecutive writes with
unchanged usage. All three patches are hashed in matching editor/template
receipts and required by package preflight.

The original signed AMD Vulkan DLL has a luma-history storage format mismatch
([upstream issue 161](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/issues/161))
and does not include the stencil aspect in imported depth/stencil barriers.
`fidelityfx.patch` corrects both in source. The resulting DLL is a local, unsigned
build, identified by its receipt; it is not the original AMD-signed binary.
The helper uses the pinned SDK's shader tools and Godot's Vulkan headers, and
creates an import library from the installed Vulkan loader's public exports.
It records the loader, header, compiler and library identities.

The default output is
`.tools/advanced-rendering/godot-135dff3887a3d2ccf45cafbd9bdffa7b718e1e76/bin/`.
Keep its runtime DLLs next to the executable. The same tool accepts
`--target template_debug` and `--target template_release` for matching custom
export templates; ordinary Godot export templates do not contain this integration.
Editor success alone does not qualify an exported game. This initial Vulkan
experiment builds without D3D12, WinRT and AccessKit; it is not a production
accessibility or platform qualification.

The existing [graphics launcher](../README.md) accepts `--godot <custom editor>`.
The application validates aircraft presentation source hashes and engine
identity. `prepare_candidate.py` extracts its pinned older project snapshot,
changes that snapshot's 4.7.2 presentation pin to 4.8.0, and regenerates its
aircraft customization registry through the existing generator. Its receipt
records all changed identities; the standard 4.8-beta2 project stays intact.
The current project's strict AI companion qualification does not admit this
custom engine merely because both builds have a 4.8 version number. Import the
disposable copy with the custom editor before using the [debug bridge](../../debug/README.md):

```powershell
python tools/graphics/native/prepare_candidate.py
$env:OPENRC_GODOT=(Resolve-Path '.tools/advanced-rendering/godot-135dff3887a3d2ccf45cafbd9bdffa7b718e1e76/bin/godot.windows.editor.x86_64.exe').Path
python tools/godot/run_checked.py --label native-import --timeout 900 -- $env:OPENRC_GODOT --headless --path tmp/native-reconstruction-candidate/app --import
$env:OPENRC_GRAPHICS_PROFILE='high'
$env:OPENRC_RECONSTRUCTION='fsr3_quality' # or dlss_quality, fsr3_native, dlss_native
python tools/debug/debugctl.py launch --app tmp/native-reconstruction-candidate/app --port 47941 --resolution 1920x1080 -- --quick-flight
```

Set `OPENRC_DEBUG_BRIDGE` to the returned port for subsequent bridge commands.
Confirm the actual viewport dimensions (`window mode=fullscreen` on the 1080p
test display); a requested window size may exclude desktop decorations. Keep
captures and raw logs outside tracked paths. Do not open the production import
cache with this experimental engine.

The preparer also imports the pinned initial-camera correction: only Main's
startup function and the pilot-camera helper change from the older trial sources.
This places the aircraft and selected view before the first `--quick-flight`
draw. The receipt records the additional startup source and function hashes.
Movie Maker uses a `movie` feature override for an actual 1920×1080 output;
`--resolution 1920x1080` alone does not change its fixed recording viewport.
See the [first-frame investigation](../../../docs/research/menu-investigations/UI-34c-R5/menu-preparation-2026-10-25/README.md#first-view-investigation-runway-start).

After both providers are available, their bridge smoke scripts exercise mode
changes, resizing and MSAA restoration:

```powershell
$env:OPENRC_DEBUG_BRIDGE='47941'
python tools/debug/debugctl.py run tools/graphics/native/fsr3-smoke.txt --fail-on-error
python tools/debug/debugctl.py run tools/graphics/native/dlss-smoke.txt --fail-on-error
python tools/debug/debugctl.py stop
```

Inspect the native engine log separately for Vulkan validation messages. A bridge
assertion or a successful SDK dispatch is not proof of valid image synchronization.

## Local experimental package

```powershell
python tools/graphics/native/build.py --target template_release --jobs 4
python tools/graphics/native/package.py
```

The packager verifies matching editor/template/runtime/source receipts and exports
through the existing checked Godot runner. Output is
`tmp/native-reconstruction-export/`, with the executable, PCK, runtime DLLs,
licenses and hash receipts. `FSR3 Quality.cmd`, `DLSS Quality.cmd` and `Native.cmd`
start a direct flight with separate local profiles. They do not use the player's
production preferences. Launchers request a borderless **1920×1080** window.
`DLAA.cmd`, `DLSS Balanced.cmd` and `DLSS Performance.cmd` select the other NVIDIA
reconstruction modes. NVIDIA launchers request Reflex On; the separate
`DLSS Quality - Reflex Off.cmd` and `DLSS Quality - Reflex Boost.cmd` launchers
allow explicit comparisons. `Native.cmd` and the FSR3 launcher request Reflex Off.
`Graphics Options.cmd` opens Home in High with its own
profile: Settings → Graphics exposes the available providers and preserves kept
choices. Its initial reconstruction is Native. The standard `app/export.sh` still uses the production
engine and must not be used to package this trial.

## NVIDIA Reflex trial

`reflex_lifecycle.patch` repairs the existing NVIDIA integration rather than
introducing another latency implementation. Availability requires the SDK's
`ReflexState.lowLatencyAvailable`, loaded Reflex/PCL functions and no latched
failure. Supported sessions call Sleep even when Off; PCL capability is separate.
`reflex_sync.patch` refreshes driver availability each frame and applies options
after rendering sync, before enqueueing the next draw. The SDK's non-thread-safe
state/options calls cannot overlap the previous draw's markers. Loss of reported
low-latency support also returns the accepted mode to Off.
Queued render/present markers use the token captured with their draw, rather
than the next simulation frame's token. SDK errors request Off and remain visible.

The trial-only autoload is copied from `reflex_startup.gd` with a checked hash in
the candidate/package receipts. `OPENRC_NVIDIA_REFLEX=off|on|boost` chooses its
request (unset defaults to Off). It reports requested and SDK-accepted mode after
a frame boundary and reports later availability/failure changes. The stock app
and official engine do not install this adapter. `Streamline.get_reflex_status()`
exposes capabilities, requested/accepted modes, SDK results, successful sleep and
marker counters, frame IDs and expired-token count. Accepted mode is not an
independent measurement of driver behavior or input-to-photon latency.

After launch, use the existing bridge with your session's port:

```powershell
python tools/debug/debugctl.py run tools/graphics/native/reflex-smoke.txt --fail-on-error
```

This exercises Off, On, Boost and Off again, requiring successful SDK calls and
progress in simulation/render/present markers. The [standalone fixture](repro/README.md)
also covers separate-thread rendering. Neither check establishes a latency gain.
Use NVIDIA's [pinned Reflex integration guide](https://github.com/NVIDIA-RTX/Streamline/blob/v2.11.1/docs/ProgrammingGuideReflex.md)
for hardware measurement and qualification. Frame Generation, Ray Reconstruction
and path tracing remain disabled; copying their SDK DLLs does not enable them.

## Integration contract

- Native and stock FSR2 remain available on their existing supported renderers.
- FSR3 requires Forward+, the dynamically discovered Viewport enum, and
  `RenderingServer.is_fsr3_available()`. The native adapter checks Vulkan and
  the AMD runtime. It does not infer support from a vendor/model string.
- DLSS requires Forward+, its engine enum and Streamline's actual DLSS
  capability result. No static reference to custom enums enters stock GDScript.
- The application and prepared candidate pin `rendering/streamline/dlss_preset="K"`.
  Package preflight rejects a missing pin. Preset selection is independent of the
  user-facing DLAA/Quality/Balanced/Performance resolution choice.
- `Streamline.get_dlss_status()` reports successful dispatches, context count,
  last frame ID and a latched backend failure. SDK failure, expired frame token,
  failed output initialization or rejected graph callback triggers Native fallback
  on the next application guard. The requested preset and saved MSAA are retained.
  An SDK success code does not imply a clean Vulkan validation result.
- `dlss_frame_lifecycle.patch` enables `slSetTagForFrame`, preserves one simulation
  token through queued draws and owns each callback's parameters. It also advances
  tokens in `--fixed-fps` capture mode. `dlss_failure_paths.patch` handles rejected
  callback ownership and output-clear failures. Both enter editor/template receipts.
- `dlss_history_reset.patch` adds per-viewport temporal-history generations.
  Camera/scenario replacement and explicit
  `RenderingServer.viewport_request_temporal_history_reset(viewport_rid)` requests
  reach DLSS at SDK evaluation. Only a successful evaluation acknowledges that
  generation; queued older callbacks cannot consume a newer request. New contexts
  reset on their first evaluation. The app submits cuts for view/style changes,
  camera snaps, flight restart and crash-focus transitions, while smooth motion
  retains history. `Reconstruction.describe()` distinguishes notifications from
  submitted requests; Streamline's `reset_dispatches` counts successful evaluations
  with reset set. Global diagnostic counters are not an atomic multi-field snapshot.
- Preferences retain the requested mode across devices. Unsupported requests
  render natively, with the effective mode reported separately. UI options are
  disabled when unavailable. Native remains the default.
- The settings page shows requested/active presets, estimated 3D input and output
  dimensions, and the reason for fallback. Estimated dimensions are not GPU
  allocation measurements; DLSS can choose different integer rounding.
- FSR sharpness controls AMD RCAS; they do not apply an extra sharpening pass to
  DLSS. Temporal reconstruction owns antialiasing. Returning to Native restores
  the saved MSAA preference.
- FSR3 is dispatched inside the engine render graph with linear HDR color,
  reverse-Z depth, decoded motion vectors, reactive mask, jitter and output
  resource dependencies. SDK imported image states are restored to the graph's
  declared states. Context destruction drains recorded and submitted GPU work.
- FSR3 uses its internal automatic exposure for HDR normalization. Godot's
  average-luminance texture is not an exposure multiplier and is not passed as
  one. Reverse-Z plane ordering follows the FFX dispatch contract.
- This adapter handles one view per context. Stereo/XR, uninstrumented arbitrary
  camera teleports, animated shader motion and transparency quality require
  separate work and evidence. The DLSS reset API does not establish temporal
  reset support for other providers without the explicit capability query described above.

FSR 3.1 **upscaling** is independent of frame generation. This implementation
does not enable generated frames, path tracing or ray reconstruction. FSR4 is
not exposed as an available player feature. The separate SDK 2.4 candidate above
supersedes the earlier Vulkan SDK availability limitation, with rendered
qualification still required.
Other GPUs, platforms and drivers require their own rendered qualification.

## Source and license identities

- [NVIDIA Godot fork](https://github.com/NVIDIA-RTX/godot/tree/135dff3887a3d2ccf45cafbd9bdffa7b718e1e76),
  MIT engine source, with the local integration/validation patches and
  `fsr3.h/.cpp` adapter.
- [FidelityFX SDK 1.1.4](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/releases/tag/v1.1.4),
  including FSR 3.1.4, MIT license; the local runtime is rebuilt with the recorded
  source patch. The SDK's unused frame interpolation dependencies do not enable
  frame generation in the game.
- [Streamline 2.11.1](https://github.com/NVIDIA-RTX/Streamline/releases/tag/v2.11.1),
  with matching headers and runtime. NVIDIA component licenses are copied with
  the runtime; SDK/source availability is not a replacement for those terms.

Do not swap arbitrary SDK DLL versions or distribute SDK development DLLs.
The tool copies the release `bin/x64` runtime, not `development` binaries.
