# Testing DLSS 5 Neural Rendering with one RTX 3090

**10 December 2026 · OpenRC Simulator · VQ-07h** · [Audit](README.md) · [Owning plan](../../plans/advanced-graphics.md#december-vendor-and-product-maturity-follow-up) · [Official path](reflex-2-dlss-5-2026-12-10.md#neural-rendering-experiment)

**Use AnyWindow to investigate the modified NVIDIA model. Use Display Filter preset 28 to rehearse visual tests with an independent model.** Both work outside the game window's rendering pipeline. We can identify which details need protection and build repeatable scenes before we have an RTX 50. Keep the actual parameter values, timing and acceptance results specific to each implementation.

[NVIDIA's matrix](https://www.nvidia.com/en-us/geforce/technologies/dlss/) excludes RTX 30 from 3D-Guided Neural Rendering (NR). The [OpenRC renderer review](reflex-2-dlss-5-2026-12-10.md#what-the-code-actually-requests) covers [main 330d3a68](https://github.com/bultodepapas/OpenRCsimulator/tree/330d3a6816db0d54f6eb77fe35c2cac57c2be7ed) and the audit branch through [eead5600](https://github.com/bultodepapas/OpenRCsimulator/tree/eead56003aaedc7b3cdd2beed822aa45ed57d416). Our Windows Vulkan path does not request NR. Changing the DLSS Super Resolution preset or replacing its DLL alone cannot add that pass.

## What has run on a 3090

| Evidence | Observation | Limit |
| --- | --- | --- |
| [AnyWindow 1.7 field report](https://github.com/Shangyuwang11/DLSS5-AnyWindow/blob/v1.9.2-dlss5-anywindow/docs/RELEASE_NOTES_v1.7.0-rtx30-runtime.md#L5-L21) | An external 3090 tester reported automatic RTX 30 selection, NGX Feature 18 startup and a visible effect. The project identifies a patched 310.8.0.0 runtime. | No timings or parity check. The downloadable 1.9.2 package is a separate revision. |
| [P.T. PC port v1.0.4](https://github.com/LoreanXavier/pt-pc/releases/tag/v1.0.4) | The author reports about 12 ms added at 720p (260 → 62 FPS) and 45 ms at 1440p (150 → 19 FPS) on one 3090. | DirectX 12, RenoDX, modified runtime, another game. Use this to choose test sizes only. |
| [OptiScaler issue 151, 8 December](https://github.com/wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass/issues/151#issuecomment-7515604910) | The 3090 tester reports 6.15 ms at 1720×720 and 8.35 ms at 2133×893 with moving inputs after the [v0.10.3.3 fix](https://github.com/wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass/releases/tag/v0.10.3.3). | Independent INT8 model, GPU pass only. This excludes full window capture, presentation and simulation. |

These are third-party reports. This review inspected source and release metadata. It ran CPU checks on synthetic data only. No Windows binaries were installed or evaluated here.

## Two Windows experiments

Use a separate test account or disposable machine with no work credentials. Keep system protections enabled. Use only components you have permission to use. Review the package and provenance before execution. Keep each unpacked directory separate from the game, SDK, repository and the other experiment. Never include these runtimes in a release. Stop on device loss, freezing or corruption. A [3090 freeze report for NeuralScreen](https://github.com/perseval-BLR/NeuralScreen/issues/181) is a reason to avoid starting with that application.

Start with a short saved OpenRC clip in a window, then try the live simulator. Use 1920×1080 SDR, one pass, frame generation off, fixed resolution, a fixed camera and no other overlays. Keep the existing 240 Hz simulation unchanged. If too slow, repeat at 1280×720 as a diagnostic. Store large captures on the workstation's F: drive.

### A. Modified NVIDIA runtime

1. Use the [AnyWindow 1.9.2 full Windows x64 portable package](https://github.com/Shangyuwang11/DLSS5-AnyWindow/releases/tag/v1.9.2-dlss5-anywindow). Start from clean settings. Open `DLSS5任意窗口滤镜.exe`, choose **选择窗口并开启** (select window and start) and target only the clip or OpenRC window. Check **RTX30 PATCH** and record the selected runtime, processing dimensions and settings.
2. Play motion. In [DLSS5-Double.log](https://github.com/Shangyuwang11/DLSS5-AnyWindow/blob/v1.9.2-dlss5-anywindow/src/DLSSNRWindowDouble/DLSSNRWindowDouble.cpp#L348), look for Feature 18 creation, then [evaluation records](https://github.com/Shangyuwang11/DLSS5-AnyWindow/blob/v1.9.2-dlss5-anywindow/src/Magpie.Core/DLSSNRFilter.cpp#L2289-L2299) with rising `success`, `failures=0` and `disabled=false`. The code logs the first eight attempts and every 120th thereafter, plus failures.
3. Pause on a detailed frame. [Default shortcuts](https://github.com/Shangyuwang11/DLSS5-AnyWindow/blob/v1.9.2-dlss5-anywindow/src/DLSS5FloatingController/DLSS5FloatingController.cpp#L196-L209) use **Ctrl+Alt+F10** for the effect and **Ctrl+Alt+F9** for controller visibility. Require an actual image change. Save the log with the comparison. A badge or a successful feature creation alone leaves the result inconclusive.

### B. Independent INT8 model

1. Choose [display-filter-v0.10.3.3.zip](https://github.com/wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass/releases/tag/v0.10.3.3). Keep `runtime/` and `nvfp4/` beside `display_filter.exe`. Use the [standalone app](https://github.com/wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass/blob/v0.10.3.3/standalone/NrCapture/README.md#L15-L26) without elevation. Select **Window**, the target, [INT8 2xPass-in-one – Alternate training](https://github.com/wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass/blob/v0.10.3.3/standalone/NrCapture/App.h#L46-L53), one evaluation and **Start capture**. Stop with **Ctrl+Alt+End**.
2. Check `%LOCALAPPDATA%\OptiScalerNR\capture.log` for model 28 and [the project's own execution path](https://github.com/wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass/blob/v0.10.3.3/standalone/NrCapture/Runtime.cpp#L154-L171). This model runs without the NVIDIA NR feature. Judge the 3090 window path independently of the reported benchmark.
3. In [Inspect and compare](https://github.com/wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass/blob/v0.10.3.3/standalone/NrCapture/AppControls.cpp#L272-L284), hold a captured frame, compare with **Original picture** by wipe, then inspect **Difference (20x)**. Stop capture entirely for the unfiltered timing baseline.

### Release fingerprints

Compare `Get-FileHash -Algorithm SHA256 <archive>` with the GitHub release metadata below. Record actual loaded versions and hashes again after any update. Matching an archive identifies the published bytes. It provides no independent assurance of safety or rights.

| Archive | SHA-256 from release metadata |
| --- | --- |
| `DLSS5-AnyWindow-1.9.2-Portable-RTX20-50.zip` | `3eeab2b26d188519e52586e3e390e214f55f04544f2a56aa415c1e511bf72e16` |
| `display-filter-v0.10.3.3.zip` | `b3765e96db5e1e20eb2c461fe9baef69fbcbfaea1169da3c03865b680789e05d` |

## What transfers to the native integration

Use the [capture suite](../../tools/graphics.md#single-capture) for source references. A game screenshot can omit the processed overlay. Verify a visible filter toggle or wipe in the recording first. Then hide controls and align full-frame pairs by source frame identity. Preserve identical scaling, color settings and crop. Discard ambiguous pairs.

| Repeatable shot | Inspect in motion and freeze-frame | Reject or investigate |
| --- | --- | --- |
| OgleStick at 20, 50 and 100 m against sky, trees and runway | Wingtip visibility, livery, orientation, silhouette | Lost contrast, changed numbers or misleading roll cues. Use [Weber contrast](../../../app/tests/compare_captures.py) with matched `-noplane` views as a cross-check. |
| Avanti bank over water at dusk | Highlights, reflections, LEDs, control surfaces | Extra lights, apparent movement or trails after a cut |
| FPV gate crossing and camera switch | Gate edges, thin wires, OSD digits, reset | Doubled obstacles, delayed image, altered telemetry or stale history |

The [next eight commits on main](https://github.com/bultodepapas/OpenRCsimulator/compare/330d3a6816db0d54f6eb77fe35c2cac57c2be7ed...a67e35732500fa3e7693dc0bcb765d8707d1530a) changed 104 paths and left the native graphics patch set untouched. Add three controls when using that newer build. Keep the baseline and processed run on the same commit.

- Spin up the [Noche de Marfil Twin Porter](https://github.com/bultodepapas/OpenRCsimulator/blob/a67e35732500fa3e7693dc0bcb765d8707d1530a/app/tests/test_propeller_blur.gd#L79-L99) to 6,000 RPM. Check that both blurred propellers retain their brighter ivory tip bands. Flag a hard blade appearing inside a blurred disc.
- Fly out and back on a non-low lighting setting with inset views off. [Light spill fades from 20 to 40 m and VFX from 60 to 120 m](https://github.com/bultodepapas/OpenRCsimulator/blob/a67e35732500fa3e7693dc0bcb765d8707d1530a/app/render/lighting/lighting_vfx.gd#L165-L175). Compare at the same distance before blaming the model for a disappearing light.
- [Reveal previously hidden instruments](https://github.com/bultodepapas/OpenRCsimulator/blob/a67e35732500fa3e7693dc0bcb765d8707d1530a/app/tests/test_overlay_lazy_widgets.gd#L65-L86) mid-flight. Compare the first visible speed, height and attitude against an always-visible reference at the same tick. Check the unfiltered readings first.

Run a clean baseline, then vary intensity alone at low, medium and high settings. Hold structure and tone fixed. Repeat the best candidate twice from the same input. Inspect [aligned PNG sequences](../../../research/nvidia-audit-2026-12-06/README.md#compare-neural-rendering-sequences) with moving masks for protected areas. Keep build, driver, model, settings, logs, representative frame IDs and artifacts. Measure game frame time and displayed cadence separately, including p95 and p99 frame times. A repeated frame can hide latency behind high game FPS.

Window capture sees composited UI and lacks the engine's true motion, depth and object masks. On authorized RTX 50 hardware, repeat the same shots with the supported SDK. Start with scenery only, preserve the aircraft and composite UI afterwards. Confirm reset, timing, input response and same-frame fallback with the [native acceptance criteria](reflex-2-dlss-5-2026-12-10.md#acceptance) before selecting defaults.

## Other routes worth keeping

- [OpenNR](https://github.com/clshortfuse/openNR) provides C++20 source for reconstructing a compatibility runtime from a user-supplied pinned 310.8.0.0 or 310.9.16.0 input. Useful for reproducibility when an authorized input is available. [The Ampere Small-model port](https://github.com/lmxxf/DLSS5-RTX-3080-laptop) targets 310.9.16.0, preset 2. Its v0.4.0 1080p median of about 11 ms comes from a 3080 Laptop GPU, model only.
- [ComfyUI-DLSS5-Enhancer](https://github.com/Blueforcer/ComfyUI-DLSS5-Enhancer) and [Merserk Visual Enhancer](https://github.com/Merserk/dlss5-visual-enhancer) are offline candidates for identical image batches. A Blender vector pass can help isolate motion artifacts in the latter. Check runtime and executable provenance separately. Neither establishes in-game latency.
- [dlss-bridge](https://github.com/numsu/dlss-bridge) intercepts Vulkan NGX and runs a D3D12 worker. The documented Proton setup uses two 3090s. The [OptiScaler Vulkan integration](https://github.com/wilsjo2/OptiScaler-DLSSNR-PreSR-Multipass/blob/v0.10.3.3/docs/NR-VULKAN.md) needs a live upscaling boundary and device capabilities. Neither approach is a verified drop-in for OpenRC. Defer engine hooks until the external trials show a benefit.
