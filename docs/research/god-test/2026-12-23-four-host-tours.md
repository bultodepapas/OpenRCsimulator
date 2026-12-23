# `56dcd5cd4` against 11 December on four computers

23 December 2026. The same three-aircraft [performance tour](../../../tools/godtest/PERFORMANCE_TOUR.md) flew the current source and the 11 December source on each computer, on the same day. The [graphics-option study](2026-12-23-graphics-options.md) used the same build.

**Result.** The current version is faster on the two weak GPUs: 18–32% more FPS on the M1 and 8–17% on the UHD 630. On the RTX 3060 Ti and RTX 3090 mean FPS moved by −2% to +5% at 1080p, and the slowest frames mostly improved. Startup is 2–4 s shorter. Three things got worse: loading a flight, memory use, and a new freeze of 0.6–1.1 s after returning Home.

## Computers and conditions

| Host | Hardware | Output and renderer | December source |
| --- | --- | --- | --- |
| Uranio | RTX 3060 Ti, Ryzen 5 5500 | 1920×1080 virtual, Forward+ | `d73405fcd` |
| Windows PC | RTX 3090, Ryzen 9 5900X | 1920×1080 and 3840×2160, Forward+ | `d73405fcd` |
| Ángela | MacBook Air M1, fanless | 2880×1800, Mobile on Metal | `d73405fcd` |
| Primis | UHD 630 | 1920×1080 virtual at 75% scale, Compatibility | `d75432669` |

VSync and the frame limit were off. Scene detail was forced to Medium (Low on Primis), so these are not the Automatic settings. Sky was fixed to `clear` or `classic`, and the RC circuit was off. The aircraft were the Ugly Stik, Avanti S and Corsair. The flights examined ran native physics. Run counts are in the table.

## Flight

Mean FPS and, in brackets, the 1% low during the runway circuit: December → current.

| Host and sky | Runs | Ugly Stik | Avanti S | Corsair |
| --- | --- | ---: | ---: | ---: |
| Uranio, clear | 2 + 2 | 326 (155) → 321 (162) | 282 (139) → 297 (151) | 280 (149) → 295 (163) |
| Uranio, classic | 1 + 2 | 317 (158) → 319 (166) | 273 (134) → 282 (154) | 267 (137) → 279 (148) |
| Windows, clear | 2 + 2 | 425 (221) → 427 (256) | 442 (227) → 456 (270) | 424 (217) → 445 (267) |
| Windows, classic | 1 + 2 | 422 (222) → 420 (243) | 437 (232) → 429 (214) | 426 (223) → 429 (251) |
| Windows 4K, clear | 1 + 1 | 282 (176) → 323 (191) | 199 (152) → 203 (157) | 197 (147) → 201 (154) |
| Ángela, clear | 2 + 2 | 55.9 (46) → 73.8 (52) | 44.5 (32) → 58.4 (46) | 44.0 (32) → 58.2 (46) |
| Ángela, classic | 1 + 1 | 39.1 (32) → 46.0 (38) | 35.1 (24) → 43.9 (34) | 35.2 (26) → 44.0 (35) |

Repeats of one version differed by up to 5% in mean FPS on Uranio and 3% on Windows. Changes of that size on those two hosts are not established gains or losses.

**Primis** overheats in long flights, so its flights were cut at the temperature guard. The figures compare the simulation ticks both versions reached, which cover 4–31 s of the circuit.

| Sky | Ugly Stik | Avanti S | Corsair |
| --- | ---: | ---: | ---: |
| Clear | 60.1 → 64.9 (+8%) | 57.5–58.2 → 64.4–66.5 (+12–14%) | 56.8 → 63.3 (+11%) |
| Classic | 50.0 → 57.0 (+14%) | 50.4 → 59.0 (+17%) | 49.7 → 55.9 (+12%) |

## Stutter

- **M1:** p99 frame time under a clear sky fell from 20.5–30.6 ms to 18.7–20.8 ms.
- **UHD 630:** December had single frames of 112–128 ms early in most flights and a freeze of about 1 s at the start. The current version had no flight frame above 33 ms in the compared spans.
- **RTX 3060 Ti:** both versions still show 1–16 frames above 33 ms per circuit, at most 101 ms before and 71 ms now.
- **RTX 3090:** no circuit frame exceeded 30 ms in either version.

## What got worse

| Finding | December → current | What is known |
| --- | --- | --- |
| Freeze after returning Home | Stik worst frame about 0.1 s → 0.6–0.7 s (4K: 0.9 s) on Windows and 1.0 s on Ángela. Uranio's repeats stayed at 0.11 s | It falls in `_process` 1.3–2 s after Home appears, while about 400 resources load. [`warm_vehicle`](../../../app/ui/home_preview_resources.gd) is the suspect; this is not proven |
| Memory, median resident | +320–840 MiB on Uranio, +290–620 MiB on Windows | No clear change on Ángela |
| Loading a flight, warm | About +0.7–1.7 s on Uranio, +2.3–2.9 s on Primis, up to +1.1 s on Ángela; mixed on Windows | The time is in "Preparing resources" and "Preparing flight scene". On Primis 1.5 s is the draw warmup that removes the opening freeze, so part of this is a deliberate trade |
| First launch on a new profile | A Home frame of 5.2 s on Uranio and 2.2 s on Ángela | December had no such frame on Uranio's first launch |

Two older stalls remain in both versions: applying lighting in Settings (0.6–1.5 s) and returning Home from the Avanti or Corsair (0.5–1.5 s).

Turning the RC circuit on (Uranio, classic, one tour) gave 313, 280 and 280 FPS, within run-to-run variation. Loading took 0.6 s longer and startup about 3 s longer.

## Limits

- One or two runs per cell. Uranio and Primis draw to virtual displays, so nothing here measures presentation on a screen.
- The Windows 4K tours returned exit code 1 although all six reports were complete and valid. The cause was not found.
- The development VM restarted during the work and erased the frame streams of Uranio, Ángela and Primis. Their rows in the [CSV](2026-12-23-four-host-tours.csv) were recovered from the printed summaries and are marked in `origin`. They cannot be recomputed. The Windows reports remain in that host's test-queue attempts.
- The macOS kernel gate fails on the committed source. [`rc_track_oracle.gd`](../../../research/native-kernel/rc_track_oracle.gd) and [`legacy_ground_oracle.gd`](../../../research/native-kernel/legacy_ground_oracle.gd) create sessions without copying the experimental macOS flag to them. Ángela's kernel passed all oracles with that line added in a private copy; the repository is unchanged.
