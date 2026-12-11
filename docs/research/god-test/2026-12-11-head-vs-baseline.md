# Performance tour of `main` at `d75432669` against the 10 December baseline

Date: 11 December 2026. Hosts: Primis CT 405 (Intel UHD 630) and Uranio CT 603
(RTX 3060 Ti). Each case is a single V1 [performance tour](../../../tools/godtest/PERFORMANCE_TOUR.md)
run with native physics on the God Test as delivered by GOD-14a–g (snapshot
cache, stricter admission, `diagnose`). The suite verdict is `not_qualified` on
both hosts because GPU utilization sampling is unavailable (Primis) or partial
(Uranio); the hosts are shared. These are exploratory screens, not hardware
acceptance.

## Sources compared

| Source | Content |
| --- | --- |
| `4577471af` | The [10 December baseline](2026-12-10-baseline.md) |
| `9a3762b08` | Low-detail changes measured by the [Primis tour A/B](2026-12-11-primis-tour-ab.md): cirrus off on Low, idle smoke pools hidden, ground horizon sectors |
| `d75432669` | Current `main`: GOD-14 God Test work (tools, driver), plus the offline-cooked vehicle shadow casters and projected-shadow changes in `app/render/` from the [shadow plan](../../plans/shadows.md). No change under `app/sim`, `app/physics` or the native kernel |

Both hosts reused their existing snapshot repositories: `git archive` of
`d75432669` (`app`, `tools`, `research`, aircraft authoring JSON) replaced the
previous trees, the installed native kernel and import cache were kept, and the
project was re-imported (no errors). Settings are unchanged from the earlier runs.

| | Primis CT 405 | Uranio CT 603 |
| --- | --- | --- |
| Renderer | Compatibility / OpenGL 3 on Weston/Xwayland | Forward+ / Vulkan on Weston/Xwayland |
| Graphics | Automatic, Low scene detail, 75% bilinear (recommended), DRS off | Automatic, Medium scene detail |
| Pacing | Uncapped, VSync off | 60 FPS cap, VSync off |
| Sky | `clear` (tour default) and `classic` (game default) | `clear` |
| Previous runs | `tour-4577471af`, `tour-9a3762b08` and their `classic` pairs | `tour-base-4577471af` |

## Flight circuit, Primis

Columns follow the baseline: `runway_circuit` phase; render and physics are the
typical (median) frame from `frame_phases.py`; physics per tick is typical
physics time divided by ticks in that frame.

### Clear sky

| Source | Aircraft | Mean FPS | Δ vs baseline | 1% low | p50 / p95 / p99 ms | Render ms | Physics ms/tick | Ticks/frame | Worst sim/wall |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `4577471af` | Stik | 54.7 | - | 35.9 | 17.8 / 22.7 / 24.3 | 11.89 | 0.56 | 4 | 0.92 |
| `9a3762b08` | Stik | 55.3 | +0.6 | 36.4 | 17.6 / 22.6 / 24.2 | 11.72 | 0.55 | 4 | 0.92 |
| `d75432669` | Stik | 55.4 | +0.7 | 36.5 | 17.6 / 22.5 / 24.1 | 11.71 | 0.54 | 4 | 0.92 |
| `4577471af` | Avanti | 48.0 | - | 31.8 | 20.5 / 28.5 / 29.6 | 14.41 | 0.56 | 5 | 0.93 |
| `9a3762b08` | Avanti | 48.2 | +0.3 | 31.9 | 20.5 / 28.4 / 29.5 | 14.30 | 0.56 | 5 | 0.92 |
| `d75432669` | Avanti | 49.0 | +1.0 | 32.4 | 20.1 / 28.0 / 29.0 | 13.92 | 0.55 | 5 | 0.93 |
| `4577471af` | Corsair | 47.7 | - | 32.1 | 20.7 / 28.3 / 29.2 | 14.13 | 0.60 | 5 | 0.93 |
| `9a3762b08` | Corsair | 47.9 | +0.2 | 32.0 | 20.6 / 28.4 / 29.4 | 14.04 | 0.59 | 5 | 0.93 |
| `d75432669` | Corsair | 48.7 | +1.0 | 32.1 | 20.3 / 28.0 / 29.2 | 13.73 | 0.59 | 5 | 0.93 |

### Classic sky (game default)

| Source | Aircraft | Mean FPS | Δ vs baseline | 1% low | p50 / p95 / p99 ms | Render ms | Physics ms/tick | Ticks/frame | Worst sim/wall |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `4577471af` | Stik | 41.9 | - | 28.2 | 22.9 / 29.6 / 31.2 | 16.21 | 0.48 | 6 | 0.93 |
| `9a3762b08` | Stik | 46.3 | +4.4 | 30.2 | 20.9 / 27.3 / 29.1 | 14.52 | 0.52 | 5 | 0.92 |
| `d75432669` | Stik | 47.0 | +5.1 | 31.4 | 20.6 / 26.6 / 28.2 | 14.32 | 0.52 | 5 | 0.92 |
| `4577471af` | Avanti | 40.7 | - | 28.4 | 23.8 / 32.0 / 33.1 | 17.23 | 0.54 | 6 | 0.93 |
| `9a3762b08` | Avanti | 43.4 | +2.8 | 29.7 | 22.3 / 30.4 / 31.5 | 16.01 | 0.61 | 5 | 0.93 |
| `d75432669` | Avanti | 44.0 | +3.3 | 30.2 | 22.1 / 30.1 / 31.1 | 15.69 | 0.61 | 5 | 0.93 |
| `4577471af` | Corsair | 40.4 | - | 28.0 | 24.1 / 32.0 / 33.4 | 17.07 | 0.57 | 6 | 0.94 |
| `9a3762b08` | Corsair | 43.0 | +2.6 | 29.2 | 22.7 / 30.8 / 32.0 | 15.78 | 0.65 | 5 | 0.94 |
| `d75432669` | Corsair | 43.6 | +3.3 | 29.9 | 22.4 / 30.2 / 31.5 | 15.63 | 0.65 | 5 | 0.93 |

**Against the baseline**, current `main` renders the default classic sky 8–12%
faster (+5.1 Stik, +3.3 Avanti, +3.3 Corsair mean FPS; render 1.4–1.9 ms lower;
1% lows up 1.8–3.2 FPS) and the clear tour 1–2% faster. Almost all of the
classic gain is the cirrus change already measured in the A/B.

**Against `9a3762b08`**, the shadow-caster commit moves every circuit the same
way: +0.1 to +0.9 FPS, render 0.0–0.4 ms lower, p50 0.0–0.4 ms lower, on both
skies. The direction is consistent across six circuits, but each is a single run
and the size is within the spread seen between repeated runs on this host.
Pause and recover phases moved by the same small amounts; loading, startup, CPU,
RSS and texture memory are unchanged (Primis whole-case figures are in the
evidence JSON).

## Uranio, capped 60 FPS

| Source | Aircraft | Mean FPS | 1% low | p50 / p95 / p99 ms | Render ms | Physics ms/tick | Ticks/frame | Worst sim/wall | Max lag s |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| `4577471af` | Stik | 60.0 | 48.7 | 16.6 / 17.5 / 18.2 | 1.46 | 0.34 | 4 | 1.00 | 0.006 |
| `d75432669` | Stik | 60.0 | 50.8 | 16.6 / 17.7 / 18.4 | 1.43 | 0.33 | 4 | 1.00 | 0.004 |
| `4577471af` | Avanti | 60.0 | 49.0 | 16.6 / 17.4 / 18.0 | 1.34 | 0.37 | 4 | 0.94 | 0.054 |
| `d75432669` | Avanti | 60.0 | 50.7 | 16.6 / 17.5 / 18.0 | 1.33 | 0.35 | 4 | 1.00 | 0.004 |
| `4577471af` | Corsair | 60.0 | 51.2 | 16.6 / 17.7 / 18.2 | 1.36 | 0.38 | 4 | 1.00 | 0.003 |
| `d75432669` | Corsair | 60.0 | 49.3 | 16.6 / 17.8 / 18.4 | 1.32 | 0.37 | 4 | 1.00 | 0.005 |

The 60 FPS cap sets the frame on the RTX 3060 Ti; render stays under 1.5 ms and
the 1% lows move within ±2 FPS. The Avanti's baseline sim/wall dip (0.94, lag
0.054 s) did not repeat. Whole case: startup 14.7–14.8 s and Fly loading 3.0–4.5 s
on every aircraft (the baseline Stik's 39.6 s / 19.3 s was a cold import cache);
CPU mean 37–41%, RSS peak 2.7–2.8 GiB, texture memory unchanged except the
Corsair (1052 → 1028 MiB). The GPU peaked at 48 °C; the 80 °C guard never fired.

## Notes and limits

- **Uranio first attempt.** When the second case started, Weston's kiosk shell
  crashed (`general protection fault … kiosk-shell.so` on the node); cases 2 and 3
  are ineligible (`X connection to :0 broken`). The identical retry
  `tour-head-d75432669-r2` is the reported suite. The baseline's Weston survived
  all three window handovers; this is an intermittent compositor fault, not the
  source.
- **Primis.** All six cases valid and complete; no ineligible case this time (the
  `9a3762b08` clear Stik had lacked Home draw evidence). Node `MemAvailable` fell
  to about 2.0 GiB during a tour, above the 1.5 GiB watchdog line.
- **Single runs** on shared containers. GPU utilization coverage is absent or
  partial, so render cost is not attributed to GPU load.
- **Evidence.** Compact per-case summaries produced by
  [`tour_compact.py`](../../../tools/godtest/tour_compact.py) are in
  [`2026-12-11-evidence/`](2026-12-11-evidence/) (Primis: three sources × two
  skies; Uranio: baseline and retry). Raw suites stay on the containers:
  `/srv/openrc/testpool/manual-godtour-20261121/tour-d75432669`,
  `tour-classic-d75432669` (Primis) and `/srv/openrc/tour-head-d75432669-r2`
  plus the failed `tour-head-d75432669` (Uranio). Frozen source copies live in
  each host's snapshot cache and may be pruned; the commits reproduce them.
