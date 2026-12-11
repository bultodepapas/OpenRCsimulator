# Performance tour A/B on Primis, 10–11 December 2026

This rerun of the [10 December baseline](2026-12-10-baseline.md) measures the Low-detail changes that followed the [GPU attribution study](2026-12-10-uhd630-gpu-attribution.md): cirrus off on Low, idle smoke pools hidden, smoke without proximity fade on Low, and the ground split into horizon sectors.

- **Old source:** `4577471af`, the baseline.
- **New source:** `9a3762b08`. Its only differences from `4a6c11a5a` are documentation.

Every case is a single V1 [performance tour](../../../tools/godtest/PERFORMANCE_TOUR.md) run with native physics. The suite verdict is `not_qualified` because GPU utilization sampling is unavailable. These are exploratory screens, not hardware acceptance.

## Hosts and configuration

Both hosts used the baseline's Megatron settings:
- Automatic graphics, Low scene detail, fixed 75% bilinear render scale, DRS off;
- 1920×1080 borderless;
- Compatibility / OpenGL 3 on Weston/Xwayland;
- uncapped, VSync off;
- calm weather, day.

| | Primis CT 405 | Megatron CT 206 |
| --- | --- | --- |
| Hardware | i5-9500T, UHD 630 (CFL GT2), Mesa 25.0.7 | i5-10500, UHD 630 (CML GT2), Mesa 25.0.7 |
| Other GPU users | none observed | Frigate: `intel_gpu_top` showed its detector and ffmpeg holding Render/3D 62–67% busy with OpenRC idle |

The two hosts have the same 24-EU GPU and driver, but Megatron renders the same circuit in about 20 ms where Primis needs 12–14 ms. Megatron's absolute FPS is therefore limited by contention and follows Frigate's load. Compare code versions on Primis. Use Megatron only for alternating A/B tests within one session.

## Sky choice

The V1 tour selects the **clear** sky, which has no cloud layers. The game's default sky is **classic**: a cumulus deck plus thin cirrus on the legacy sky path. The cirrus change therefore cannot appear in the standard tour. The A/B was repeated with `--sky classic` to measure what a player sees by default.

## Flight circuit, Primis

Columns follow the baseline. Render, physics and ticks per frame are the typical frame from `frame_phases.py`.

| Sky | Source | Aircraft | Mean FPS | 1% low | p50 / p95 / p99 ms | Render ms | Physics ms/tick | Ticks/frame |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| classic | `4577471af` | Stik | 41.9 | 28.2 | 22.9 / 29.6 / 31.2 | 16.21 | 0.48 | 6 |
| classic | `9a3762b08` | Stik | **46.3** | **30.2** | 20.9 / 27.3 / 29.1 | 14.52 | 0.52 | 5 |
| classic | `4577471af` | Avanti | 40.7 | 28.4 | 23.8 / 32.0 / 33.1 | 17.23 | 0.54 | 6 |
| classic | `9a3762b08` | Avanti | **43.4** | **29.7** | 22.3 / 30.4 / 31.5 | 16.01 | 0.61 | 5 |
| classic | `4577471af` | Corsair | 40.4 | 28.0 | 24.1 / 32.0 / 33.4 | 17.07 | 0.57 | 6 |
| classic | `9a3762b08` | Corsair | **43.0** | **29.2** | 22.7 / 30.8 / 32.0 | 15.78 | 0.65 | 5 |
| clear | `4577471af` | Stik | 54.7 | 35.9 | 17.8 / 22.7 / 24.3 | 11.89 | 0.56 | 4 |
| clear | `9a3762b08` | Stik | 55.3 | 36.4 | 17.6 / 22.6 / 24.2 | 11.72 | 0.55 | 4 |
| clear | `4577471af` | Avanti | 48.0 | 31.8 | 20.5 / 28.5 / 29.6 | 14.41 | 0.56 | 5 |
| clear | `9a3762b08` | Avanti | 48.2 | 31.9 | 20.5 / 28.4 / 29.5 | 14.30 | 0.56 | 5 |
| clear | `4577471af` | Corsair | 47.7 | 32.1 | 20.7 / 28.3 / 29.2 | 14.13 | 0.60 | 5 |
| clear | `9a3762b08` | Corsair | 47.9 | 32.0 | 20.6 / 28.4 / 29.4 | 14.04 | 0.59 | 5 |

**Classic sky (game default):**
- Mean FPS rose 6–11%: +4.4 Stik, +2.7 Avanti, +2.6 Corsair.
- The 1% lows rose 1.2–2.0 FPS.
- Typical frame (p50) fell 1.4–2.0 ms.
- Render time fell 1.2–1.7 ms.

The direction matches the in-session 2.3 ms cirrus cost. The p50 is smaller because the frame also contains other work.

**Clear sky:** the versions differ by +0.1 to +0.6 FPS, which is within single-run spread. That is consistent with the ground-sector saving of about 0.3 ms GPU. Idle smoke pools did not change any measured figure.

**Classic versus clear on the new source:** classic still costs about 3.3 ms p50 for the Stik and 1.8–2.1 ms for the two heavier aircraft. It also uses 42 MiB more texture memory. The base cloud deck remains the largest sky cost, as listed under the attribution study's open candidates.

Whole-case figures did not move between versions:
- startup 19.8–20.1 s;
- Fly loading 7.3–9.2 s;
- CPU mean 53–69%;
- RSS peak 1.86–2.15 GiB;
- texture memory: same per aircraft and sky.

With the classic sky, Recover rose from 45.5–48.7 to 50.1–55.3 FPS. In the clear-sky new-source run, Fly loading for the Stik was 10.3 s.

## Megatron rerun

With the clear sky, the new source showed:
- mean FPS 35.1 / 34.7 / 31.7, against the baseline's 30.4 / 28.4 / 28.2;
- render 19.6–21.2 ms, against 23.1–25.0 ms.

The clean Primis A/B with the same sky shows no such change, so this apparent gain is Megatron contention drift, not the code.

## Notes and limits

- **Ineligible Stik case.** In the clear-sky new-source run on Primis, the first Home phase drew one frame in 2.7 s. Its data is `ineligible` because that phase lacks complete raw draw evidence. Its circuit, recover and pause phases are complete. The same case on the old source, and both classic runs, were valid.
- **Single runs.** Each value comes from one run per case on one shared container. The classic-sky gain repeats in all three aircraft and in every circuit statistic, but its exact size is not established.
- **Raw evidence.** Raw suites stay on Primis under `/srv/openrc/testpool/manual-godtour-20261121/` (`tour-4577471af`, `tour-9a3762b08`, `tour-classic-4577471af`, `tour-classic-9a3762b08`) and on Megatron (`/opt/openrc/godtour/tour-9a3762b08`). Their frozen source copies were deleted to free disk; the commits above reproduce them.
