# NVIDIA RTX SDKs, AMD and open alternatives under an MIT project — 13 December 2026

[Ray-traced realism plan](../../plans/ray-traced-realism.md#49-licensing-and-third-party-components) · [VQ-RTL-00 review](VQ-RTL-00/README.md) · [Project licensing](../../../LICENSING.md) · [Windows NVIDIA package](../../../tools/graphics/native/README.md#source-and-license-identities)

**Question (owner, 13 December 2026):** the realism plan said NVIDIA's denoisers could not be used because OpenRC is MIT. Why can an open-source game not use NVIDIA technology? Could those components stay outside the MIT licence? What are the options for denoising and the other NVIDIA technologies?

**Answer:** the plan's statement was wrong and is withdrawn. MIT is permissive: it does not require anything combined with OpenRC to become open source, so an MIT game may ship NVIDIA's proprietary components beside its own code. The project already does this in the Windows NVIDIA package with DLSS and Reflex. What the NVIDIA RTX SDKs licence forbids is putting the NVIDIA code itself under an open-source licence: committing or redistributing its source, presenting it as MIT, or shipping it without NVIDIA's terms. The rule is **separation**:

- NVIDIA code never enters the repository and never falls under the MIT grant.
- It is fetched from NVIDIA at build time, compiled into an optional NVIDIA module and shipped only in NVIDIA packages, with NVIDIA's licence and the required credits.
- Every build also works without it.

This is a reading of the licence text, not legal advice. The authoritative route for a written answer is NVIDIA's licence contact (clause 19, below).

## Primary licence texts

Read in full from each project's repository on 13 December 2026.

| Component | Licence | What it means for OpenRC |
| --- | --- | --- |
| NRD (ReBLUR, ReLAX, SIGMA) v4.18 | NVIDIA RTX SDKs licence (v. 12 April 2021) | Usable in an optional NVIDIA module; object code only |
| RTXDI 3.2, RTXGI 2 (SHaRC, NRC), RTXGI-DDGI 1.3, RTXPT, OMM SDK, RTXNTC, RTXTF, RTXMG, RTXCR, RTXNS | NVIDIA RTX SDKs licence (2021 to 2025 revisions) | Same |
| DLSS (Super Resolution, DLAA, Ray Reconstruction) | NVIDIA RTX SDKs licence, DLSS supplement | NVIDIA GPUs only; splash, about-box and credits attribution; notify NVIDIA before release |
| Reflex | Same licence (2025 revision) with the DLSS-group terms | Same as DLSS |
| Streamline, NRI, Donut | MIT | Free to vendor (OpenRC vendors only Streamline's headers today) |
| NVIDIA's Godot fork | MIT; its tree carries only `thirdparty/streamline/include` | NVIDIA itself keeps the proprietary parts out of its open-source tree |
| RTX Remix runtime | `rtx-remix` MIT, `dxvk-remix` zlib; RTXDI, DLSS, NRC and SHaRC enter as git submodules pointing at NVIDIA's repositories | NVIDIA's own open-source renderer uses the same separation |
| AMD FidelityFX SDK 1.1.4 (shadow and reflection denoisers, Brixelizer GI, FSR 3.1) | MIT, with full source and GLSL shader variants | Can live in our repository; already rebuilt from source for the NVIDIA package |
| AMD FSR SDK 2.x ("Redstone": Ray Regeneration, Radiance Caching, ML upscaling) | Binary-only redistribution and no reverse engineering, except a listed set of MIT headers, docs and samples | Proprietary in practice; the ML denoiser is DX12, RDNA 4 and Windows 11 only, with no Vulkan support |
| Intel XeSS | Intel Simplified Software License, binary only | Optional upscaler; no denoiser |
| Intel Open Image Denoise 2.5 | Apache 2.0 | Open, but CUDA, HIP, SYCL and Metal, not Vulkan; the README says it is not temporally stable; offline stills only |
| Falcor | BSD-3 | Reference code |
| Embark kajiya | Apache 2.0 or MIT | Reference code; archived June 2026 |
| Q2RTX | GPL-2 | Do not copy; read the SVGF and A-SVGF papers instead |

### The clauses that decide it (NVIDIA RTX SDKs licence)

- **1(c) Distribution:** "as incorporated in object code format into a software application", which must have "material additional functionality" (2(a)). Compiling NRD into our engine binary is object-code incorporation. Committing NRD's source to our repository or a source archive is not permitted (4(b)), even though NVIDIA publishes it on GitHub.
- **2(c) Flow-down:** we distribute the SDK "subject to the terms at least as protective" as NVIDIA's. The NVIDIA licence travels with every package that contains NVIDIA code, and the package says which parts it covers.
- **4(e) Open source:** "You may not use the SDK in any manner that would cause it to become subject to an open source software license" — one that would require the SDK be disclosed in source form, licensed for derivative works, or redistributable at no charge. MIT imposes none of these conditions on code it does not cover. It becomes a problem only if NVIDIA code is placed under OpenRC's MIT grant, for example a repository or binary labelled "all MIT" that contains it. Copyleft (GPL, LGPL) would conflict, because it extends its terms to the combined work. OpenRC's engine contains no GPL or LGPL code; Godot's one GPL entry carries the Bison exception. The GPLv3 FPV frame is an asset beside the code, not part of the engine binary.
- **4(f) Life-critical use:** excludes "avionics, navigation … life critical applications". OpenRC is a recreational RC simulator and its website describes it that way. Keep it out of real-aircraft or certified training claims and out of real vehicle control, ground stations and hardware-in-the-loop use.
- **Supplement 1:** applications must remain interoperable with NVIDIA GPUs. DLSS, Reflex and NGX are for NVIDIA GPUs only; NRD, RTXDI and SHaRC are not restricted to NVIDIA hardware.
- **Supplement, attribution:**
  - DLSS and Reflex: NVIDIA marks on splash screens, in the about box and in game credits.
  - Other RTX SDKs: the credit screen, or prominent end-user documentation.
  - Mark use needs NVIDIA's prior approval (two weeks in the 2025 text).
- **Supplement, notification:** notify NVIDIA through `developer.nvidia.com/sw-notification` before the "commercial release" of an application with DLSS or Reflex. The term is undefined for a free game; notifying costs nothing.
- **19:** questions about the licence go to `nvidia-rtx-license-questions@nvidia.com`.

## Current practice and a gap

The [Windows NVIDIA package](../../../tools/graphics/native/README.md#source-and-license-identities) already follows the separation rule:
- it vendors only Streamline's MIT headers;
- it copies the release runtime and NVIDIA's licences into the package;
- it is built outside the official releases (the website and GitHub releases carry only the official Windows, Linux and macOS builds).

Before that package is published, it needs:

1. The DLSS and Reflex attribution. The boot splash is disabled, and no NVIDIA credit was found in the Help, Home or Settings screens. Mark use needs NVIDIA's prior approval.
2. The notification to NVIDIA.
3. A third-party notice that names the NVIDIA components and excludes them from MIT. [LICENSING.md](../../../LICENSING.md) already says that separately licensed material keeps its own terms, but it does not name NVIDIA.

## Capabilities on our targets (Vulkan, Windows and Linux)

| Technology | Windows | Linux | GPU vendors | Use for OpenRC |
| --- | --- | --- | --- | --- |
| NRD | Yes | Yes | Any (compute shaders) | Best non-ML denoiser for shadows (SIGMA), reflections and indirect light (ReBLUR, ReLAX) |
| DLSS Ray Reconstruction | Yes | Yes: NGX Vulkan API, driver 580+ | NVIDIA RTX | Best denoiser on NVIDIA; DLAA mode runs without upscaling (needs input size = output size) |
| DLSS Super Resolution / DLAA | Yes | Yes | NVIDIA RTX | Already in the Windows package |
| Streamline | Yes | No (Windows only) | NVIDIA | On Linux, call NGX directly |
| Reflex | Yes | Yes, through `VK_NV_low_latency2` (driver 615+) | NVIDIA | Already in the Windows package |
| RTXDI | Yes | Yes (Vulkan through HLSL to SPIR-V) | Not restricted | Many-light sampling; the algorithm (ReSTIR) can also be written from the paper |
| SHaRC | Yes | Shaders are OS-independent | Any ray-tracing GPU | Radiance cache for indirect light |
| NRC | Windows samples | Not shown | Tensor cores | Experimental; skip |
| OMM SDK | Baker only | Baker only | — | The Vulkan extension works without the SDK |
| RTXPT, RTX Mega Geometry | Windows samples only | No | NVIDIA | Reference code only |
| AMD FidelityFX 1.1.4 denoisers, Brixelizer GI | Yes | Yes (GLSL variants) | Any | Open default; frozen since SDK 2.2, maintained by us |
| AMD FSR Ray Regeneration | DX12, Windows 11, RDNA 4 only | No | AMD RDNA 4 | Not usable |

Sources: [NRD](https://github.com/NVIDIA-RTX/NRD), [DLSS RR integration guide](https://github.com/NVIDIA/DLSS/blob/main/doc/DLSS-RR%20Integration%20Guide.pdf) (DLAA mode, Linux, NGX Vulkan, driver 580), [Streamline](https://github.com/NVIDIA-RTX/Streamline), [RTXDI](https://github.com/NVIDIA-RTX/RTXDI), [RTXGI](https://github.com/NVIDIA-RTX/RTXGI), [OMM](https://github.com/NVIDIA-RTX/OMM), [NVIDIA Linux driver guide](https://docs.nvidia.com/datacenter/tesla/driver-installation-guide/gaming.html), [FidelityFX SDK 1.1.4](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/tree/v1.1.4), [FSR SDK 2.x licence](https://github.com/GPUOpen-LibrariesAndSDKs/FidelityFX-SDK/blob/main/docs/license.md), [FSR Ray Regeneration](https://gpuopen.com/amd-fsr-rayregeneration/), [XeSS](https://github.com/intel/xess), [OIDN](https://github.com/RenderKit/oidn), [kajiya](https://github.com/EmbarkStudios/kajiya), [dlss_wgpu](https://github.com/bevyengine/dlss_wgpu) ("the DLSS SDK cannot be redistributed by this crate"), [dxvk-remix](https://github.com/NVIDIAGameWorks/dxvk-remix) (`.gitmodules`, `ThirdPartyLicenses.txt`).

## Precedents

- **NVIDIA's Godot fork** (MIT): only Streamline headers in the tree; no NRD or DLSS source; DLLs are added beside the executable at packaging time.
- **RTX Remix runtime** (MIT and zlib, NVIDIA): RTXDI, DLSS, NRC and SHaRC as submodules from NVIDIA's repositories; NVIDIA RTX SDKs licence in `ThirdPartyLicenses.txt`. How NRD enters was not determined.
- **Bevy `dlss_wgpu`** (MIT or Apache 2.0): the user supplies the DLSS SDK at build time; the crate never redistributes it and tells the shipping developer to include the DLLs, the licence and the copyright notice.
- **Blender**'s DLSS integration is reported stalled on distribution of the runtime files (secondary source, [summary](https://news.lavx.hu/article/nvidia-dlss-for-blender-under-review-but-licensing-concerns-persist)). Blender is GPL, where the conflict is real.
- No open-source project was found that vendors NRD source.

## Options for OpenRC

1. **Open default for every GPU and every build:** our own spatial filters plus the AMD FidelityFX 1.1.4 shadow and reflection denoisers (MIT, vendored with their notice), with indirect light from our own probes. This keeps the public, fully open build complete.
2. **NVIDIA module, optional, Windows and Linux:** NRD for every effect, DLSS Ray Reconstruction (DLAA mode) as the top denoiser on RTX cards, and RTXDI or SHaRC where they beat our own code. Compiled from NVIDIA's pinned sources at build time, shipped in NVIDIA packages only.
3. **Ask NVIDIA:** a short message to the licence contact describing the separation model. A written confirmation would remove the remaining uncertainty about passive notices and third-party redistribution.

Open points for counsel or NVIDIA:
- Whether a passive notice in a download satisfies clause 2(c) or a click-through is needed.
- Whether forks, mirrors and Linux distributions may re-host an NVIDIA package (Debian main cannot; Flathub only through extra-data, if at all).
- Whether a free game is a "commercial release".
- Who accepts the licence and its indemnity (4(g)): the maintainer personally or a legal entity.
