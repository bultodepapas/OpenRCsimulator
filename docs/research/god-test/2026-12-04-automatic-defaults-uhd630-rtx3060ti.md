# Automatic first-launch defaults on a UHD 630 and an RTX 3060 Ti

2026-12-04. Two host-agent studies of what [Automatic graphics](../../plans/automatic-graphics.md) chooses on the
owner's Linux hosts, how that default performs, and what a settings ladder says the default should be. Source
`45ed897d5` (megatron) and `ea6a73c02` (uranio), whose graphics code is the same; native physics backend confirmed in
every flight; 1920×1080 output unless stated.

**Scope of the evidence.** Both outputs are virtual (Weston with Xwayland inside a container), on GPUs shared with a
video-surveillance service. The figures establish relative cost and headroom on these two GPUs. They do not establish
presentation, VSync behaviour or pacing on a physical display, and no other GPU was measured. The studies ran before
the aircraft lighting integration was merged.

## Decision

| Hardware class | Before | After | Reason |
| --- | --- | --- | --- |
| Lightweight bundle (recognized software, rows below 0.04, non-Apple integrated below 0.10) | Birds off, static flags | Few birds, Automatic flags (Basic at Low detail) | Each costs less than the ladder resolves on the UHD 630, in flight and in Home |
| Desktop discrete `rel` 0.60–0.75 passing the Extreme gate (8 GB, 8 threads, predicted cost) | High scene detail, 2× MSAA, Medium shadows | Extreme scene detail, 4× MSAA, High shadows | The RTX 3060 Ti holds the flight target with about a third of the GPU in use |

Everything else the policy sets is unchanged, including VSync on and no frame cap. Saved settings are not touched: the
bundle applies to a first launch and to Restore.

Not adopted from the RTX 3060 Ti proposal: High aircraft lighting and Many birds. Cards between 0.75 and 1.50 keep the
product defaults (Standard lighting, Normal birds), so a weaker card would have started above a stronger one, and the
lighting cost was not measured on the merged lighting code.

The change moves 96 of 1,558 snapshot decisions, all in the 0.60–0.75 band (RTX 3060 Ti, 3070, 3070 Ti, 4060 Ti,
5060 Ti, 2080 Super, 2080 Ti, RX 6700 XT, 6750, 7600 XT, 9060). The snapshot does not record birds or flags, so the
lightweight rows, software and low-end discrete rows included, change without appearing in it. Only the two named
GPUs were measured; the others follow the rule through relative-throughput values that are extrapolated.

## UHD 630

megatron: i5-10500, Intel UHD Graphics 630, guest with 6 threads. The detector of the surveillance service kept the
GPU 19–33% busy throughout, so every row is a shared-GPU measurement. Package temperature stayed at or below 77 °C in
every valid row.

**What Automatic chooses** (real first launch, fresh profile): row `uhd_630_igpu`, `rel` 0.025, Standard renderer
(Compatibility on OpenGL 3), Low scene detail, Simple trees and ground, MSAA off, 75% render scale with the 30 FPS
Compatibility adaptation, low projected shadows, lens and aircraft VFX off. All 21 policy keys reached the product. In
flight the adaptation settled at 67%.

**How it performs.** Two complete tours at a fixed 75% (the tour cannot run the adaptation on OpenGL):

| Aircraft | Mean FPS | 1% low | p95, ms | p99, ms |
| --- | ---: | ---: | ---: | ---: |
| Stik | 34.6 / 39.7 | 19.7 / 20.5 | 39.2 / 36.6 | 44.4 / 42.3 |
| Avanti | 29.7 / 31.9 | 17.6 / 18.2 | 46.0 / 45.5 | 52.3 / 51.0 |
| Corsair | 29.4 / 31.9 | 17.1 / 19.1 | 47.6 / 42.9 | 53.6 / 48.0 |

A typical frame is 16–24 ms of render and 4–6 ms of physics. The same settings varied by up to 15% between the two
tours, which is the noise floor of a single tour on this host. With the adaptation active, as shipped, a bridge-driven
Stik orbit ran at 35.2–36.5 FPS against 31.6–33.2 at the fixed 75%.

**Ladder** (bracketed one-lap windows around the Automatic bundle; resolution about 1 ms per frame):

| Change | Mean frame cost, ms |
| --- | ---: |
| Render scale 100% | +7.1 |
| Render scale 67% | −2.4 to −3.1 |
| Render scale 50% | 50 FPS in a tour, p95 29.6 ms; visibly blocky edges |
| MSAA 2× | +3.6 |
| Mobile renderer / Forward+ at 75% | +5.5 / +17, the second below real time |
| Ground detail Full | about 0 in flight, about +8 in Home |
| Shadows off, cloud shadows on, birds, flags, lens, standard lighting by day | each under 1 |

No offered configuration reaches the 60 FPS flight target (p95 ≤ 18 ms) at 1080p output. A 30 FPS cap did not improve
pacing: about half the frames still exceeded 33.3 ms, with p95 37.6–39.3 ms. It did lower GPU load from 98% to 75%.
The shipped default is therefore kept, except for birds and flags. A confirmation tour of that candidate gave 35.1,
34.5 and 32.5 FPS, inside the spread of the two baseline tours.

Not measured: night, rain and lens costs, takeoff and landing views, Scene Medium beyond one run, the Windows driver.
The second host with this GPU was not run.

## RTX 3060 Ti

uranio: Ryzen 5 5500, RTX 3060 Ti 8 GiB, guest with 6 threads (the processor has 12). Every rendered run carried a
60 FPS application cap with VSync off; the surveillance service held about 372 MiB of VRAM throughout.

**What Automatic chooses:** row `rtx_3060_ti`, `rel` 0.60, High renderer (Forward+), High scene detail, 2× MSAA, Medium
shadows, borderless; VSync on and no cap are product defaults. This comes from the policy receipts and the code: a
player-route first launch was not run. With 6 threads the guest would not pass the Extreme gate either way; a
12-thread machine with this card does after the change.

**Baseline** (two tours): 60.0 FPS in every circuit, 1% low 48–52, p95 17.6–17.7 ms, p99 18.2–18.5 ms; GPU time p95
2.7–3.6 ms, utilization 21–26%, 2.2 GiB of device VRAM, at most 64 °C.

**Ladder** (Stik, one circuit per step, GPU time p95 against a 2.7 ms baseline):

| Change | GPU ms p95 | Note |
| --- | ---: | --- |
| Scene Extreme | 3.30 | |
| MSAA 4× / 8× | 2.87 / 3.33 | 8× adds 256 MiB of VRAM |
| Shadows High / Ultra with Far | 2.91 / 3.68 | |
| Aircraft Full with High lighting, Many birds, Ultra lens | 2.68–2.71 | within run-to-run noise |
| Extreme, 4× MSAA, High shadows, High lighting, Many birds: three-aircraft tour | 3.8–4.9 | 60.0 FPS, p95 ≤ 17.8 ms, ≤ 36% utilization, ≤ 66 °C |
| Maximum bundle (8× MSAA, Ultra/Far shadows): two tours | 5.2–6.2 | 60 FPS held, 73–74 °C |
| 1440p output: baseline / enhanced / maximum | 4.1 / 5.5 / 6.8 | maximum reached 74.8 °C |
| 4K output, baseline | 7.4 | stopped at 78 °C on the return to Home |

The limit on this host is heat, not frame time, so the maximum bundle is not a default for this class. The adopted
default is the measured enhanced tour without its two free items.

**Pacing.** The 1% low near 49 FPS under the cap has two parts: the limiter alone spreads intervals between 16.0 and
18.5 ms, and each circuit has 2–8 hitches of 37–44 ms that recur at multiples of 5.04 s and spend about 31 ms in late
`_process` callbacks. The hitches appear at every quality level and resolution, so no graphics default removes them.
VSync on together with the 60 FPS cap gave 39.8 FPS on this virtual output.

Not measured: image quality (the tour captures no stills), sessions longer than about ten minutes, 4K above the
baseline, first-flight calibration, the exported build's renderer restart.

## Open items found

- The policy's cost model predicts 1.79 ms for High on the RTX 3060 Ti at 1080p; 2.2–3.1 ms was measured.
- The policy cannot recommend VSync: `vsync_mode` is not a managed key.
- The periodic 31 ms `_process` stall at 5.04 s multiples has no owner.
- Home at 1440p and 4K drew 150–187 W on the RTX 3060 Ti under the 60 FPS cap.
- The tour refuses dynamic resolution on the Compatibility renderer, so an Automatic tour understates the shipped
  UHD 630 default by about 3 ms per frame; it also cannot set MSAA, shadows, lighting, birds or lens.
- A Stik circuit on the UHD 630 ran at 35–40 FPS against 47 FPS at the same settings on 22 November; not investigated.

Evidence is retained outside the repository with the host records of both sessions.
