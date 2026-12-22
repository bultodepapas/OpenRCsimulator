# In-game graphics benchmark and automatic tuning

**VQ-07h-A5 · proposed, not started.** A player picks an FPS target and watches an Ugly Stik depart, bank against the trees and flare at Club Field. Settings then offers the best tested configuration that passes **every leg twice** on that machine. The [roadmap](../../ROADMAP.md) sets priority.

## What exists today

| Piece | Current behaviour |
| --- | --- |
| [Automatic graphics](automatic-graphics.md) | GPU recommendation on first launch and Restore. One [passive calibration](../../app/render/auto_calibration.gd) during an eligible flight can move Automatic detail or reject Automatic High. |
| [Settings](../../app/ui/settings_screen.gd) | Manual controls and Restore graphics defaults, with Keep and Revert. The safety timer restores display-trial keys. **There is no "Find recommended settings" entry.** |
| [Display store](../../app/app_state/display_preferences.gd) | Saves take a lock, keep a recoverable previous file and check the revision ([preferences_file.gd](../../app/app_state/preferences_file.gd)). `gpu_defaults` metadata tracks which values Automatic wrote: `GPU_MANAGED_KEYS`, which it may refresh, and `GPU_REVIEW_ONLY_KEYS`, including tree and ground detail, which it only offers to change. It does not know about benchmark results. |
| Developer tools | The [performance tour](../../tools/godtest/PERFORMANCE_TOUR.md), [graphics tools](../../tools/graphics/README.md), [frame statistics](../../app/debug/frame_statistics.gd) and [timing lease](../../app/render/render_timing_lease.gd) are reusable. A developer run does not qualify a player's settings. |

## Proposed setup and flight

Add **Find recommended settings** to Home → Settings → Graphics, and beside the first-launch recommendation. From Pause, explain how to return Home. Settings owns navigation and Keep. A disposable offline coordinator owns the run, input, viewport and teardown. Package the fixture under `app/data/` and keep the selector and verdict pure under `app/render/`. The export must run in one process without Python, a debug bridge or a recorder service. Use the qualified native flight backend.

- **Target.** Offer **30, 60, 90, 120 and 144 FPS**, limited by the display. Suggest 30 on lightweight hardware and 60 elsewhere. Treat 59.94 as 60 and 143.86 as 144 (within 1%). Disable targets above a known refresh, with a reason; allow and label an unknown refresh. If a saved cap binds, offer an explicit cap change or a lower target. The benchmark target, frame limiter and dynamic-resolution target are separate choices.
- **Settings included.** Start from the Automatic configuration for this renderer, adapter and size. Lock manual, unsupported and unknown-ownership fields; the player can include a supported one for this run. Always measure the real starting point.
- **Workload.** Fly a versioned 240 Hz command tape with pinned backend, start state, field, RC circuit, daylight, weather, seeds, camera and zoom. Keep the player's aircraft, mappings, logbook, hours and recordings intact, and exclude the run from passive calibration. [Replay contract](../FLIGHT-LOGGING.md)

| Leg | What the player sees |
| --- | --- |
| A · Runway departure | The aircraft leaves its shadow over runway markings, with near objects and ground filling the view |
| B · Distant bank | Small wings cross sky and trees and reverse bank |
| C · Low return and flare | A broadside pass leads into a ground-heavy approach with trees and the landing cue |

## Effective controls and the readable floor

Keep output, renderer and the broad Scene detail preset fixed. Record the renderer that actually runs. Exclude settings that hide obstacles: Tree detail Off hides trees while their collisions stay. If a locked choice prevents a readable result, explain the conflict.

Native scale offers 100/85/75/67/50%. FSR and DLSS need High and their runtime; MetalFX has its own checks. Temporal modes disable MSAA while keeping the saved choice, so remove duplicate effective states. Adaptive flight scaling follows the [controller rules](dynamic-resolution.md#current-controllers-and-player-controls). A requested scale or provider does not prove execution.

Protect the aircraft outline and markings, runway edge, obstacle silhouettes, landing cue and HUD. A setting that repeatedly loses the aircraft, an obstacle or touchdown is excluded at any FPS.

| Art order | Compare one visible change |
| --- | --- |
| 1. Wing and surface clarity | Native scale, MSAA, and Simple → Full ground, separately |
| 2. Trees and landing depth | Simple → Full trees, or one shadow step that keeps the landing cue |
| 3. Field detail | Runway meadow Off → On (Off hides at once; On needs the next field build), or one lighting change |
| 4. Ambient detail | Birds Off → Few → Normal → Many; later, independent cloud or effect steps |

For each step record keys, dependencies, renderer, apply or rebuild point, readback, affected leg and cost range. Validate on a physical display with randomized A/B clips at 20/50/100 m and the established far range. Start with three RC pilots of mixed experience and two contrasting aircraft. Record bank and touchdown accuracy, response time, artifacts and preference separately. [Moving-visibility evidence](../research/visual-quality-implementation/VQ-01d/README.md)

## Measurement and search

### Define a pass before tuning

These thresholds are **proposed**; B5.1 calibrates them. For target `F`, budget `B = 1000 / F`. Score main-loop intervals with independent draw progress and report **engine FPS**. Exclude repeated GPU polls from frame counts. [Frame diagnosis](../tools/graphics.md#frame-diagnosis) · [Stutter measurement](stutter-diagnostics.md)

| Stage | Per leg |
| --- | --- |
| Probe | Suspend Home scaling and passive collection, hold the candidate's scale fixed and read settings back. Pre-roll at least **2 s**, then score the same **4 s of simulated flight** on mean FPS, p95 and pace. A probe can reject or shortlist only. |
| Final | Normal flight presentation with the intended dynamic policy. **Two full circuits, 10 scored seconds per leg per circuit**, each after warmup. Every reachable scale must meet the visual floor, even if not visited. |
| Metrics | Interval count, mean FPS, nearest-rank p50/p95/p99, maximum, share over budget, excess time, and sim/wall over matching ticks. Time loading, rebuilds, warmup and cuts separately. |
| Verdict | **Mean ≥ 0.98 × F, p95 ≤ 1.08 × B, p99 ≤ 1.5 × B, and 0.99 ≤ sim/wall ≤ 1.01** on every leg. Reject a hitch over 50 ms that repeats in the same manoeuvre. Two passes verify, two valid failures miss, and anything split or interrupted is inconclusive. |

Require focus, a drawable viewport, the right route, ticks and camera, and matching settings. A fallback or changed workload invalidates the result. A complete slow flight is a miss. The passive collector uses a different p95 convention.

### Bounded candidate search

Aim for **2–5 minutes** and stop at **six minutes** of active time. Allow **six probes** in total, including one repeat for unstable or marginal results (within 2% of a limit). Always reserve time for two final circuits.

1. Save entry settings and ownership. Try the Automatic seed. On a miss, drop the least valuable costly feature that explains the limiting leg, then try the readable floor. Trial scale or MSAA only for a verified pixel limit, and density for a CPU limit. Label unclear causes unknown.
2. After a pass, try adjacent upgrades by art order, then pilot preference, then cheapest first. Skip a perceptual tie unless it saves time. Revert and verify a miss. Allow one exchange, such as fewer birds for a clearer wing. Never retry the same effective state.
3. Rank candidates by approved visible upgrades, then lower worst-leg p95, then fewer changes. Verify the best under normal flight policy; if it fails, verify the previous one only if time remains.
4. If every probe misses, use the final circuits on the best readable settings with the intended adaptive policy. At the deadline, return inconclusive. Dispose of the flight and restore the entry state before showing results.

## Player flow and recovery

- **Before Start:** target, cap change, duration, reloads, Cancel, and the rule that only Keep saves. **During:** setting, leg, target, recent FPS and elapsed time in a small panel, with warmup labelled. Respect reduced motion, opaque panels and UI scale.
- **Interruptions:** Cancel always works. On focus loss, discard the partial window and offer Resume or Cancel. A display, adapter or renderer change returns to setup.
- **Results:** target, limiting leg, actual FPS, current → recommended changes and one reason each. A pass offers **Apply recommendation**, **Keep current settings** and **Run again**. A miss names the leg and metric. Only verified configurations can be saved.
- **Apply** previews all changes at once and needs **Keep changes** within 15 seconds, including scenery-only edits. Cancel, Revert, timeout, quitting or a failed save leaves the earlier settings recoverable. Support keyboard, mouse and controller.

### Persistence and handoff

Only the Settings Keep handler commits benchmark edits, through the display store's locked save. Add a benchmark-kept ownership state beside the automatic and manual ones. A later manual Keep releases the field, and a kept Restore retires the result. Block overlapping previews and check the entry revision at commit.

Store a compact local result: schema, fixture, build, backend, GPU, renderer, provider, scale range, target, camera, sizes with source or **unknown**, settings, per-leg metrics, attempts and stop reason. Settings and the debug report share it. A hardware or workload change marks it out of date. Per-frame traces stay opt-in and local.

## Implementation sequence and acceptance

All twelve substeps are open. Start with B0.1 and a one-configuration B1 flight. B0.2 needs B1.2. B4 saving starts after end-to-end verification. B5 gates release.

| Step | Deliverable and exit evidence |
| --- | --- |
| B0.1 · VQ/UI | Inventory of owners, levels, provenance, readback, physical effects and apply points, with eligible, locked and deferred keys and equal collision identities |
| B0.2 · Art/CAM | Versioned readable floor and first useful steps against all legs, with ties and unsupported combinations |
| B1.1 · UI/flight | One offline 30 FPS circuit in an export from Home. Cancel from every leg; session, logs, counters and bindings match entry |
| B1.2 · Flight | Versioned checkpoints, seeds, tape, windows and cameras. Two runs reach the same states, ticks and poses; teardown releases everything |
| B2.1 · PT | Bounded per-leg buffers and validity reasons. Known sequences reproduce percentiles and verdicts. Observer cost measured |
| B2.2 · UI/render | One transient owner for trials. Apply and revert ground, MSAA, scale and rebuilt trees; reject no-ops, stale confirmations and hidden obstacles |
| B3.1 · VQ | Deterministic tests: seed pass and fail, floor miss, cheap upgrade after an expensive miss, exchange, duplicates, final-time reserve |
| B3.2 · Flight/render | Fallback after a failed flare, VSync, fractional refresh, lower cap, 144 FPS. A reachable 67% fails a 75% floor even if unused |
| B4.1 · UI | Localized setup, progress and results by keyboard and controller, at 1080p, large UI scale and narrow width |
| B4.2 · UI/store | Relaunch after Keep, Cancel, timeout, storage failure and a kill during replacement; old and future profile versions |
| B5.1 · VQ/PT | Short results against **three interleaved long runs per configuration** (≥10 s warmup + ≥60 s). Reproducible false passes or lost readability block a combination |
| B5.2 · Desktop/flight/UI | Native exports on the matrix below, matching physics state, rollback, CI, package smoke and pilot review. Enable only qualified combinations |

**Hardware matrix.** Physical 1920×1080 first, then higher, then 1280×720. Intel UHD 630 on Compatibility at 30/60; Windows RTX 3090 at 60/90/120/144 on capable displays; Apple Retina at native pixels with drawable, internal size and scaler execution recorded. Include an unreachable target and a manual cap. The [Primis](../tools/primis-testlab.md) display is virtual, so it can check rendering but not presentation. Hold out the jet, the Corsair and another field before generalizing. [Graphics ladder](../../research/performance/graphics_ladder/README.md) · [Apple qualification](apple-silicon-performance.md)

## Design references

- Benchmarks and options: [SuperTuxKart](https://blog.supertuxkart.net/2024/07/why-average-fps-and-1-low-fps-are.html) · [X-Plane](https://www.x-plane.com/manuals/desktop/#configuringtherenderingoptions) · [Forza Motorsport](https://support.forza.net/hc/en-us/articles/19789919468435-Forza-Motorsport-PC-FAQ-gamescom-2023) · [F1 2021](https://www.ea.com/able/resources/f1-2021/steam/benchmark) · [PresentMon metrics](https://github.com/GameTechDev/PresentMon/blob/main/README-CaptureApplication.md)
- Perception: [aircraft visibility](https://journals.plos.org/plosone/article?id=10.1371/journal.pone.0005594) · [moving cast shadows](https://www.cns.nyu.edu/csh/csh04/Articles/Kersten-etal-97.pdf) · [Godot antialiasing](https://docs.godotengine.org/en/stable/tutorials/3d/3d_antialiasing.html)
- Local cost inventory: [source audit](../research/visual-quality-implementation/VQ-07/automatic-graphics-audit-2026-11-21/research.md) · [Intel controls](low-end-gpu-performance.md) · [Intel field experiments](../research/god-test/2026-11-22-intel-green-club-screen.md)
