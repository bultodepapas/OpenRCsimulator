# Unmerged optimization proposals ranked by return on effort

Reviewed **2026-12-04** against source `e61f5e1f9fe889aee4bf1e62fb8c90aa4d7162b8`. This record consolidates the optimization proposals held in 24 unmerged branches and pull requests, plus the external evaluators' pending queue, into one ordered list. It ran no benchmark and changes no code.

It is a dated triage, not a plan. The [roadmap](../../ROADMAP.md) owns priority, the [performance plan](../plans/global-performance-visual-quality.md#gates-to-freeze-in-vq-01c) owns acceptance and the [native kernel plan](../plans/native-kernel-roadmap.md#admission-rule) owns admission of kernel work. Recheck each row against current source before acting; line numbers below are valid only at the reviewed source.

The [1080p graphics plan](../plans/graphics-performance-1080p.md#5-partition-the-scenery-where-it-reduces-submitted-geometry) tracks subsequent rendering work, including the measured FPV treeline update.

## How the order was made

**Return** is main-thread time per tick or frame, a removed hitch, shorter loading, or less memory, weighted by how many players meet it. **Effort** covers one bounded change and its focused verification for one developer: **S** up to 3 days, **M** 3–7 days, **L** more than a week. Qualification that the change triggers (exact replay, three-platform native parity, real-GPU checks at 1920×1080) counts as effort.

The order is an engineering estimate. Only rows graded A or B carry a measured number, and no row carries a measured frame-rate gain.

| Grade | Evidence behind the claimed return |
| --- | --- |
| A | Measured on the production path |
| B | Measured on a component, a synthetic fixture or an older source |
| C | Counted operations, no timing |
| D | Source reading only |

**Checked** says who read the current source for the row: **L** the lead, **H** a research helper, **–** nobody. A row marked **–** restates its report and may be stale.

Two existing thresholds decide whether a small saving is worth shipping. A performance change must improve its complete workload by at least 5% beyond paired-run variation, or remove a named reproducible hitch. A native kernel batch must return at least 10 µs per tick, or 40 µs per frame at 60 FPS, or remove a single-frame cost of 2 ms.

## Before measuring anything

The benchmark that would price these rows has open eligibility defects. Repair them first; otherwise a tour can report a number that the run did not earn.

| Finding | Effect | State in current source | Checked |
| --- | --- | --- | --- |
| M01: focus-wait frames are counted in the selection phase | A fixture with four 1 s waits reports 20.8 FPS and 1,000 ms p99 instead of 100 FPS and 10 ms | Present: [`godtest_driver.gd`](../../app/debug/godtest_driver.gd) awaits focus at line 196 before the first phase opens at 233, and samples carry `phase_index = phases.size()` at 1173 | L |
| M03: an unfocused Wayland window passes the focus probe | An ineligible run is recorded as eligible | Present, documented as an override | H |
| M05: lap re-verification accepts zero accepted samples | An empty lap counts | Present | H |
| M06: a queue preset accepts a timeout far below the 14,924 s roster | A campaign is killed partway | Present in `tools/testqueue/presets.py` | H |
| M02: the window-transition exemption is too wide | Undrawable frames can complete a phase | Partly repaired in the driver; the reducer still checks only bit consistency | H |

Draft PR #22 already holds fixes for M01 and M02 and for the adaptive-resolution evidence (its X06 commits). They need porting to the current driver, which has changed. Effort S–M. [GOD TEST audit][godtest] · [graphics audit][gfx]

## Ranked queue

| # | Proposal and source IDs | Where it is now | Expected return | Grade | Effort and qualification | Checked |
| ---: | --- | --- | --- | :---: | --- | :---: |
| 1 | **Home reads lifetime statistics through the summary.** X16, D01 | [`home.gd`](../../app/ui/home.gd) lines 1739–1740 call `query(…, "lifetime")` twice per selection; [`Service.summary`](../../app/statistics/service.gd) exists at line 661 and Home does not use it | Warm data path 13.6 → 0.021 ms at 1,000 flights and 156 → 0.023 ms at 10,000. The cold path stays near 1.7 s at 10,000. Every player, every aircraft selection; the saving grows with the size of the flight history | B | S, 0.5–1 day. `summary` skips ledger validation and does not apply the service's availability flag, so the repair must keep the "Statistics unavailable" text correct. No simulation contract | L |
| 2 | **Nitro truck identity guard rereads two files on every tick.** N1, RCV-41 | [`session.gd`](../../app/sim/ground_vehicle/session.gd) `tick_once` calls the guard at line 474; [`nitro_dynamics.gd`](../../app/physics/ground_vehicle/nitro_dynamics.gd) `backend_identity()` rereads both source files, about 124 KiB, then serializes and hashes the identity each time. The electric truck's identity is cached | An older measurement attributed 0.92 ms of a 6.2 ms tick to this guard, far above the kernel admission threshold. Nitro truck only | B | S–M. Owner decision: byte verification is deliberate, and a size or timestamp shortcut was rejected. Bind the identity at preparation and verify at a slower boundary | L |
| 3 | **Radio button scan on every tick.** F41 | [`rc_input.gd`](../../app/input/rc_input.gd) lines 348–353 call `read_button` 128 times per poll; [`flight_session.gd`](../../app/sim/flight_session.gd) line 3235 polls once per tick | 30,720 calls per second counted, no timing. Every flight with a connected radio or gamepad; the poll returns early when none is connected. Price it first: half a day with the existing tick timers | C | S to price, S–M to repair. Per-tick button evidence must survive, so no throttling; track presses from input events or scan only bound and release-relevant buttons. Input-boundary tests, not replay | L |
| 4 | **Cloud-shadow tile is read back from the GPU on a flight frame.** R5, F29, A28 §3 (DT-MAC-06b) | [`cloud_shadow_map.gd`](../../app/render/cloud_shadow_map.gd) line 446, `get_image()` on a 2048² HDR target | A 32–64 MiB synchronous readback each time a tile completes. Three independent audits name it; none timed it. Every player with cloud shadows | D | M. Attribute first on a real GPU with the frame phases. Keep the analytic fallback, seed and generation checks. An asynchronous readback can also stall | L |
| 5 | **Exact patches already written in draft PR #22.** V04, T10, T11, U03, U12, X01 | Each site is unchanged: `app_root.gd` 2850, `settings_screen.gd` 1235, `flyby_view.gd` 104, ground `session.gd` 645, `lighting_vfx.gd` 756, `imported_hedge.gd` 75–81 | V04: input handler 324.8 → 286.0 µs per radio event and 98.1 → 62.4 µs per key. X01: 768–1,023 deep copies removed per field build. The others remove counted repeats | B | S each, M for the set. The PR is 396 commits behind the reviewed source, so port by hand and rerun each patch's own byte-equality test. Each saving is microseconds per event; whether V04 clears a threshold depends on the radio's event rate | H |
| 6 | **Hidden aircraft lights still receive uniforms.** PERF-06, F48 | [`aircraft_lighting_rig_3d.gd`](../../app/render/lighting/aircraft_lighting_rig_3d.gd) `advance()` returns early only when disabled, not when the mode hides a lamp. Each enabled strip also builds a JSON signature per frame at line 245 | 660 shader writes per 60 frames with 11 hidden bindings. Two audits. Applies when lights are Off or partly hidden | C | S, 1–2 days. A plain early return is unsafe: reconcile clock, sequence and exposure when a lamp becomes visible again, and keep retired effects aging | L |
| 7 | **Statistics screen refreshes twice on open.** X17, step 1 | [`statistics_screen.gd`](../../app/ui/statistics_screen.gd) calls `_refresh()` at lines 97 and 274 and deep-copies the history | The collapsed overview's data path was 20.5–20.8% shorter at 10,000 flights in the component test. The per-page validation variant lost and must not ship | B | S, 1–3 days. Build hidden detail on first show; keep one validated snapshot | L |
| 8 | **A cancelled launch still builds the world.** F47, F46 | [`app_root.gd`](../../app/app_root.gd) lines 1726–1730: the wait loop does not recheck `_loading_cancelled` before `_create_flight` | Avoids a whole candidate build after cancel. Reproduced with a stand-in. Helicopter, quad and car routes | C | S. Also keep the queued Home rebuild on early cancel. Check retry, stale selection and return Home | L |
| 9 | **Optional HUD instruments are built before they are shown.** PERF-05 | [`overlay_manager.gd`](../../app/render/overlays/overlay_manager.gd) `_build()` constructs every player widget | 426 of 710 nodes belong to 19 hidden instruments in the default presets. Shorter instrument preparation and less retained memory; neither was timed | C | M. Preserve saved positions and shared summary, peak, fuel, battery and alert state on first reveal | L |
| 10 | **One selection, one refresh in the vehicle selector.** D03, D04, D05–D07, D14 | `home.gd` runs `_update_catalog_texts` from three call sites; `airplane.gd` line 356 enumerates skin archives for an empty skin | Unmeasured on the current engine. Every catalog click and every Fly | D | S–M. Profile the current hot path first; UI-T2 and UI-T3 already changed these stages | H |
| 11 | **First-use construction.** X12 Timber repair templates; X15 prepared light layout; collision build and install | In-process caches only: `timber_visual_details.gd` line 15, `aircraft_lights.gd` line 1068 | Older rows: Timber repair 396–464 ms cold against 12–14 ms warm; first Home aircraft 937 ms; collision build and install 123–139 ms of the contact stage | B | 0.5–1 day of attribution each on the packaged player, then 2–4 days. Lighting fit changed with FW-RGB-17, so remeasure before X15. Fix the custom-field tree offset below before any tree-search work | H |
| 12 | **Qualify the dynamic resolution that already ships, on GPU-limited hosts.** DRS, R6, rain clip | Both controllers are in `app/render/`. The [owning plan](../plans/dynamic-resolution.md) still lacks a matched fixed-against-adaptive flight comparison | The only broad lever for GPU-limited players. R6 (half-resolution sky pass) is a hypothesis to test only if GPU attribution shows the sky. The rain zero-fade clip wastes 34.1% of rain-quad area but its software-renderer timings disagree in sign | B | M, measurement. Needs the UHD 630 and M1 hosts at their display targets. No shader change before a real-GPU A/B | H |
| 13 | **Exact reuse inside the native stage.** ENG-03, R2-PERF-03; PERF-01; F25 | [`nk_stage.hpp`](../../research/native-kernel/src/nk_stage.hpp) lines 359–371 evaluate the same propeller pair twice with spatial weather and wake. [`nk_aero.hpp`](../../research/native-kernel/src/nk_aero.hpp) lines 799–819 compute analytic lift and drag that an enabled polar overwrites. [`aero.gd`](../../app/physics/aero.gd) lines 557–561 repeat clean-station terms in the flap loop | 12 discarded `pow` calls per six-strip evaluation on polar wings (Avanti, Extra 300S); one or two repeated propeller evaluations. Likely under the 10 µs per tick threshold alone | C | S each, plus parity on Linux, Windows and macOS. Ship only as one batch that clears admission | L |
| 14 | **Flight-log writer flushes on the tick path.** X18, F13 | [`flight_log.gd`](../../app/sim/flight_log.gd) `_write_packet` hashes, stores and flushes inline every 240 rows | No hitch has been measured. Only while recording | D | 0.5–1 day to attribute, then M. Keep packet order, hash chain, footer and recovered-prefix semantics | L |
| 15 | **Truck native evaluator decodes its model and solves corner geometry twice per call.** ENG-04 | [`ground_vehicle_native.cpp`](../../research/rc-monster-truck/native/src/ground_vehicle_native.cpp) lines 678 and 689 | Counted duplicates, no timing. Truck only | C | M, 4–7 days. Separate ABI and receipts; keep the ground tolerance and same-backend replay | L |
| 16 | **Small exact drone changes.** X02, X04, V05 | `race_model.gd` 264, `allocator.gd` 434, `multirotor_input.gd` 116 | X04 saves 1.2–1.3% of the isolated allocator; V05 samples 1.5–4.4% faster with a radio and 0.2–1.6% slower on keyboard | B | S each, with race replay and the companion rebind | H |
| 17 | **Dormant presentation work.** R2-PERF-01 expired splash; R2-PERF-02 Birds Off; PERF-04 Mac FPV identity prewarm | [`water_effects.gd`](../../app/render/lake/water_effects.gd) `update()` resyncs after expiry (L); the other two were not opened | 1,140 calls per 60 frames after a water impact; 4,680 hidden bird-state visits over 120 settled Off frames | C | S each. Keep the sunk-aircraft pose, departures and live re-enable | L / – |
| 18 | **Input latency measured before any vendor work.** LAT-5, LAT-1 | Reflex Off/On/Boost is selectable; no latency number exists | Unknown. A cap, VSync and frame-queue comparison works on every vendor and costs no SDK | D | M, and it needs the optical rig and a physical transmitter | H |
| 19 | **Companions on the native evaluator, or stepped in parallel.** N2, AFC-27 | `agent.gd` steps each companion serially on the reference backend | High for companion users only. The parallel probe lost below 16 independent vehicles | B | L. Not before a current 0–3 companion attribution at 1080p | H |

Rows 1–8 are small and were checked against the reviewed source. None changes solver arithmetic. Row 2 touches the backend-identity guard, row 3 the input boundary, and rows 4 and 6 the timing of visual state, so each keeps its own contract check.

Row 2 leads the per-tick rows because it alone has a measured cost, though for one vehicle. Rows 3 and 4 are placed by how many players they reach, not by evidence: row 3 has a count and row 4 only a source reading. Half a day of timing each decides whether they keep their place. Row 4 stays above the measured row 5 because a synchronous readback is a candidate hitch, which the thresholds count, while row 5 saves microseconds per event.

**Follow-up, 11 December 2026.** The expired-splash change from row 17 is implemented. See the [LU-27 comparison and checkpoint checks](landscape-upgrade/LU-22/2026-12-11-expired-splash.md).

Row 17’s **R2-PERF-02 Birds Off** is also implemented. On the stock field, 120 settled Off polls visited zero individual states, down from 4,680. Six sun changes still refreshed the lighting and triggered zero per-bird target updates, down from six passes over the flock. Live re-enable restored the same 805 primitives. On Megatron’s i5-10500 Linux VM, median batch time per bird-layer poll fell from **5.13 to 2.04 µs** with Birds Off and **4.73 to 2.09 µs** at Normal across eight alternating headless pairs. [Paired measurements](scenery-implementation/SC-BIRD-08/2026-12-11-poll.json) · [Reproducer](../../research/performance/birds_off_pair.gd)

**12 December 2026.** Birds sharing a start now use the shortest duration to decide when to check the flock. Lighting updates rewrite only changed groups. On the same VM, median CPU time per poll fell from **13.24 to 4.40 µs** during reversals and **12.15 to 7.04 µs** over a stepped sunset. All eight pairs per scenario matched change frames, states and visible counts. [Transition measurements](scenery-implementation/SC-BIRD-08/2026-12-12-transitions.json)

**SC-BIRD-08 follow-up.** Settled layers skip group scans and read cloud cover without copying weather layers. On Megatron’s shared VM, median time per fixed-sky poll fell from **2.65 to 1.14 µs** at Normal and **2.97 to 1.13 µs** with Birds Off. All 14 stock views matched at 1080p on llvmpipe. [Paired measurements and scope](scenery-implementation/SC-BIRD-08/2026-12-12-weather.json)

The [10 December baseline](god-test/2026-12-10-baseline.md) followed changes for rows 1–11 and 14. In row 14, spreading flight-log encoding and hashing over the block cut its median write-tick cost from 3.3–4.0 ms to 0.34–0.49 ms on the development VM. The buffered flush itself took under 10 µs there. [Flight-log measurements](../FLIGHT-LOGGING.md#durability-cost-and-limits)

**R2 / L11a-R3 runway meadow, 12 December 2026.** Early filtering preserves High species ranks. Across ten alternating headless pairs on Megatron’s Linux VM, median build time with warm assets and an empty layout cache fell from **304.4 to 186.8 ms** on Low and **325.8 to 259.3 ms** on Balanced. All 12 layouts and placement plans matched byte for byte. High and cache hits showed no consistent gain. [Measurements](visual-quality-implementation/grass-quality/evidence/2026-12-12-runway-meadow.json) · [Reproducer](../../research/performance/runway_meadow_pair.gd)

**F18 helicopter HUD, 12 December 2026.** The helicopter skips hidden HUD formatting and writes the whole label once per visible update. Across six headless pairs on Uranio’s Ryzen 5 5500, median presentation time behind Pause fell from 169 to 112 µs with keyboard controls and from 496 to 112.5 µs with a synthetic gamepad. HUD crops matched on initial display, resume, restart and calibration. On the RTX 3060 Ti, the 1080p Pause menu averaged fewer FPS in all three gamepad pairs (median 183.8 before, 181.4 after). The reference-backend runs missed the 5% whole-workload target. Airship HUD work and per-tick helicopter telemetry remain open. [Measurements](helicopter/HELI-16/2026-12-12-hud.json) · [Benchmark](../../research/helicopter/bench_hud_presentation.gd) · [First-draw check](../../research/helicopter/check_hud_reveal.gd)

**Open proposals** include avoiding runtime [cloud tile](../../app/render/cloud_shadow_map.gd) readback (4), reusing [propeller evaluations](../../research/native-kernel/src/nk_stage.hpp) with spatial weather and wake (13), reducing truck model and corner calculations (15), trimming drone race, allocator and input work (16), and skipping the discarded macOS FPV identity prewarm (17). Measurement gaps include [fixed versus adaptive resolution](../plans/dynamic-resolution.md) (12), physical input latency (18) and repeated [companion comparisons](../plans/ai-flight-companions.md) across flight regimes (19).

### Leads with no source check

These were reported by an audit and not opened in current source. Treat each as a question.

- **Indivisible lake and field construction units** (R3, N5), **NearGrass collapse after submission** (F30, R9) and **projected-shadow preparation before Off** (F35, R4).
- **Per-frame audio work** (F12, F15, F16) needs fresh attribution on the current NK-7 path.
- **Reference-path glow, servo and fuel revalidation**: F20–F24.
- **Nitro audio synthesis on the process thread** (S01): 609 µs per 368 frames in a detached component test.
- **The external evaluators' queue.** It already has an owner in [the consolidated audits](../../external%20Audits/CONSOLIDATED-AUDITS.md#performance-candidates), last updated 2026-11-15. This review rechecked only the items that overlap a branch: A12 CF-07 is delivered as `flap_angle_deg()`, A26 §2A is delivered by the frame phases and the NK-10 ledger, and A28 §3 is row 4. Its shader items (M01–M12, A24 §5, A28 §4) need a compiled real-GPU comparison before any of them is worth a patch.

## Tooling and CI

These save developer time, not player time, so they sit outside the ranking.

- The required visual capture job takes 113–141 minutes and sets every run's length. The seven-group split already exists on main as an unqualified shadow; the [CI audit][ci] adds no new equivalence data. The [CI plan](../plans/release-ci-efficiency.md) owns it.
- Not on main, all small: store release ZIPs without recompression in the artifact upload; run the Python fixture suites as a job beside preflight (measured 153 s, and the audit says the net effect can go either way); narrow the aggregate checkout.
- Affected-path test selection and a shared import cache are the only CI items that could weaken a required gate. Leave them in shadow mode.
- The [queue audit][mcp] carries a watchdog that can block on the storage it should outlast (A1) and a supervisor that does not pick up a new host while every row waits (A2). Its code was not compared with main.

## Do not pursue

Each of these was measured or decided, and the result argues against it.

| Proposal | Result |
| --- | --- |
| Simulation thread (F6) | Not planned on main. The branch's own model frees 5–9% of one main-thread second and it carries the highest replay and lifetime risk |
| Worker pools for small batches | A one-state job ran at 0.008× of inline. With four states and two workers, p95 rose from 27.96 to 82.52 µs. Gains start at 16 independent vehicles |
| SIMD, fused multiply-add or plain `double` in the kernel | Closed by NK-14: about 7% of research-stage time, below admission, and every option changes result bits |
| Statistics pages validated one page at a time (X17, first design) | First page 42.1–42.8% slower and two pages 82.3–83.1% slower at 10,000 flights |
| Tree chunks in source order (X11, first design) | 53.5–54.2% faster on the stock layout, 24.3–30.2% slower on the same trees shuffled |
| Copy-on-mutation for contact evidence (X02) | +1.5% against an A/A spread of 4.0%; the fully charged precomputed variant gained 0.13% |
| Prepared-field or registry cache | The work it would cache is 0.58–0.61 ms of a 94–97 ms call |
| Startup pre-admission | 708–729 ms moved earlier; the total changed by −4.4 to +20.4 ms |
| Battery stage reusing the average-cell sample (X03) | Result bits differ in 4,739 of 70,007 evaluations |
| Temporal-wind remainder reuse (F26) | One preliminary pair; its four source changes invalidate the qualified native receipt fleet-wide |
| Ray-traced sun shadows | A quality feature with a cost budget of up to 2.0 ms GPU p95 and 128 MiB, a custom engine build and 6–12 engineer-weeks. Not an optimization |
| XeSS, XeLL, AMD Anti-Lag 2, Ray Regeneration | Weeks per integration; XeLL and Ray Regeneration need Direct3D 12, which this build does not use |

## Already delivered or superseded

Do not reopen these from a branch.

| Proposal | Where it landed |
| --- | --- |
| PR #11, bounded circuit mesh cache and shared parked texture reads | On main with its tests; the PR is closed |
| `perf/godtest-automatic-profile-20261202` (local branch) | `godtest_graphics.gd` and `graphics_evidence.py` are identical on main; the driver has moved further |
| T04 and A12 CF-07, angle-only flap read | `flight_session.gd` `flap_angle_deg()` |
| F28 cloud-cache cascade, F31 zero-opacity sky layers, F01–F08 | Recorded in the [audit's resolution table](performance-audit-2026-11-19/README.md) |
| Round-3 contact-key map | `aircraft_contact_events.gd` builds the set once at load |
| PERF-02, R2-PERF-04 and most of ENG-02, kernel allocations | [NK-13](native-kernel/NK-13/README.md) made the steady tick allocation-free. Event-only paths still allocate by design |
| ENG-01, tick ownership counters | [NK-10](native-kernel/NK-10/README.md) cost ledger |
| Timing lease, GPU sample validity, the dynamic resolution controller | `render_timing_lease.gd` and the two flight resolution controllers |
| Shadow cost findings SA-11, SA-12, SA-22, SA-23 | [Shadow plan](../plans/shadows.md); SA-22 released a 256 MiB atlas |
| CI keep-going after a failed unit script | `OPENRC_KEEP_GOING` in `app/test.sh` |

## Branches and pull requests reviewed

Counts are commits ahead of the reviewed source. Every branch below still holds material that main lacks, so none should be deleted on the strength of this record.

| Branch (PR) | Ahead | Optimization content | Rows |
| --- | ---: | --- | --- |
| [`audit/cpu-gpu-optimization-2026-11-19`][cpugpu] | 3 | Rounds 2 and 3 of the CPU/GPU audit: F36–F48 | 3, 4, 6, 8, 13, 14 |
| [`audit/performance-consolidation-2026-11-15`][intake] | 1 | Intake of three audit rounds; a subset of main's queue | Delivered |
| [`plan/vehicle-selector-performance-2026-11-17`][selector] | 3 | D01–D14 and a selector redesign | 1, 10 |
| [`graphics-audit`][gfx] (#22, draft) | 48 | Seven passes of findings and about twenty exact patches | Prerequisite, 2, 4, 5, 12, 16, 19 |
| [`audit/native-visual-cohesion-2026-11-28`][nvc] (#25, draft) | 14 | Fog-lobe and Moon shader guards; hosted timings within noise | 12 |
| [`audit/native-visual-followup-2026-11-28`][nvf] (#31) | 10 | Rain zero-fade clip | 12 |
| [`audit/graphics-performance-technologies-2026-11-15`][tech] | 8 | Dynamic resolution, latency and ray-tracing research | 12, 18, Do not pursue |
| [`ray-tracing`][rt] | 4 | Optional ray-traced shadow plan | Do not pursue |
| [`audit/shadows-2026-11-17`][shadows] | 1 | SA-01–SA-26 | Delivered |
| [`audit/swarm-physics-fps-2026-11-28`][swarm1] | 1 | PERF-01–PERF-06 | 6, 9, 13, 17 |
| [`audit/swarm-systems-fps-2026-11-28-r2`][swarm2] | 1 | R2-PERF-01–R2-PERF-04 | 13, 17 |
| [`audit/native-physics-10-specialists-2026-11-28`][nphys] (#28, draft) | 3 | ENG-01–ENG-04 | 13, 15 |
| [`research/native-concurrency-2026-11-29`][nc] | 9 | X01–X18, PT-MC plan and measured negatives | 1, 7, 11, 14, Do not pursue |
| [`research/advanced-multicore-performance-2026-11-29`][mc] | 6 | Simulation-thread and fleet-job research with a synthetic probe | 19, Do not pursue |
| `research/multicore-engineering-2026-11-29` (#34, draft) | 2 | Subset of the branch above | — |
| [`experiment/concurrency-roi-2026-11-29`][roi] | 4 | Field, startup and contact-evidence probes | Do not pursue |
| [`experiment/latency-deadlines-2026-11-30`][lat] and `experiment/latency-audit-2026-11-30` | 1, 2 | Statistics latency measurements behind rows 1 and 7 | 1, 7 |
| [`experiment/native-opportunities-2026-11-30`][opp] | 1 | Scenery probe and the tree-offset fixture | 11 |
| [`audit/ci-quality-performance-overhaul-2026-11-22`][ci] (#21, draft) | 25 | CI wall-time measurements and workflow changes | Tooling |
| [`audit/godtest-main-2026-11-22`][godtest] | 1 | M01–M06 | Prerequisite |
| [`audit/mcp-observability-master-2026-11-29`][mcp] (#33, draft) | 3 | Queue reliability and throughput | Tooling |
| `perf/godtest-automatic-profile-20261202` (local) and PR #11 (closed) | 1, 1 | See above | Delivered |

`research/aircraft-fidelity-2026-11-29` was read and holds visual-detail research with no optimization proposal. The physics, telemetry, controls and product branches listed in the [branch comparison](branch-review-2026-11-28.md) were out of scope.

**One correctness defect surfaced on the way.** [`scenery_loader.gd`](../../app/scenery/scenery_loader.gd) lines 154–160 copy pilot-relative tree offsets and compare them with world placements, so a custom field with a non-zero pilot origin accepts a clashing prop and refuses a clear one. Stock fields have a zero origin. The [fixture][opp] reproduces both directions. Fix it before any tree-search optimization.

## Limits of this review

- No engine, native library or GPU ran. Every "present" above is a reading of the reviewed source.
- Branch reports were read; their raw JSON, CSV and archive evidence was not, and no figure was recomputed. A timing or count in a row comes from its report even when the row is marked **L**; the lead confirmed the code, not the number.
- An independent challenge reread rows 1–3 and led to the order of rows 2 and 3, the grade of row 7 and the caution on row 1. It did not reach rows 4, 6, 7 and 8.
- The reviewed source is the v0.5.0 preparation tip. Line numbers will drift.
- Research helpers supplied most of the extraction. The lead reread the source for every row marked **L** and corrected one helper finding (the contact-key map, which is already repaired).

[cpugpu]: https://github.com/bultodepapas/OpenRCsimulator/blob/3967f0020145821ea12c357b2f64745aff1a1a7b/docs/research/performance-audit-2026-11-19/round-3.md
[intake]: https://github.com/bultodepapas/OpenRCsimulator/blob/2961387f105b0c362776d2afdb8236eed1593c6e/docs/research/performance-audit-intake-2026-11-15/README.md
[selector]: https://github.com/bultodepapas/OpenRCsimulator/blob/add7ddaeaa47c333ca15fa79d5edb25bbb8778e1/docs/plans/vehicle-selection-performance.md
[gfx]: https://github.com/bultodepapas/OpenRCsimulator/blob/eabf3f1109f5e069c99ceb066809cc29fa0bf3f2/docs/research/graphics-audit-2026-11-21/README.md
[nvc]: https://github.com/bultodepapas/OpenRCsimulator/blob/eb8f43705d0c429ab7247b0dba0e3ab50d6a7ce1/docs/research/native-visual-audit-2026-11-28/performance.md
[nvf]: https://github.com/bultodepapas/OpenRCsimulator/blob/db992f9da589117969b0057ef7092146c887f2d3/docs/research/native-visual-followup-2026-11-28/README.md
[tech]: https://github.com/bultodepapas/OpenRCsimulator/blob/0ccfa7d11cb5f24f8d84cf71738a7cdd4e8a6836/docs/research/graphics-performance-2026-11-15/README.md
[rt]: https://github.com/bultodepapas/OpenRCsimulator/blob/47468d9cca1ea22b49569f99aea8a2fb66e00bd6/docs/plans/optional-ray-tracing.md
[shadows]: https://github.com/bultodepapas/OpenRCsimulator/blob/f5d3c92059a1de0d5741619e9964449c1cb5f037/docs/research/shadow-audit-2026-11-17/findings.md
[swarm1]: https://github.com/bultodepapas/OpenRCsimulator/blob/f104b39a37377d0864b54a41766bba3f14979d3a/docs/research/swarm-audit-2026-11-28/README.md
[swarm2]: https://github.com/bultodepapas/OpenRCsimulator/blob/cf8b1242cd5aa4cb0cdc47f0c774e4edc55a9172/docs/research/swarm-systems-audit-2026-11-28/README.md
[nphys]: https://github.com/bultodepapas/OpenRCsimulator/blob/6a3cbf73609e36a2e5d257e83d17102ab86f126a/docs/research/native-physics-audit-2026-11-28/domains/native-engine.md
[nc]: https://github.com/bultodepapas/OpenRCsimulator/blob/b37d8114e623647b60600b143664d0633d041f2e/docs/research/native-concurrency-2026-11-29/README.md
[mc]: https://github.com/bultodepapas/OpenRCsimulator/blob/bedee5a6b8af4d3981599fde52866c1a4ccc4eb2/docs/research/native-kernel/multicore-engineering-part-2-2026-11-29.md
[roi]: https://github.com/bultodepapas/OpenRCsimulator/blob/40758c760bf5c861e9a5d47d42ac56b65739b105/research/native-concurrency-2026-11-29/field-probe/README.md
[lat]: https://github.com/bultodepapas/OpenRCsimulator/blob/77cddcbd807daab082f1b5b4bc74b81377e28ba9/research/native-concurrency-2026-11-30/latency-probe/README.md
[opp]: https://github.com/bultodepapas/OpenRCsimulator/blob/07dd54ff30661c23be2143609eeb2b51409053ee/research/native-concurrency-2026-11-30/scenery-probe/README.md
[ci]: https://github.com/bultodepapas/OpenRCsimulator/blob/1ea0affbd4013480805def174266c4b22728f183/docs/audits/CI_AUDIT_REPORT.md
[godtest]: https://github.com/bultodepapas/OpenRCsimulator/blob/cf939b82922ea3ae93e2293d67361640fc476e35/docs/research/god-test/2026-11-22-main-audit.md
[mcp]: https://github.com/bultodepapas/OpenRCsimulator/blob/b9110e7bc69e1c1edaacca8960c7657abc38a772/docs/research/testqueue/2026-11-29-devops-audit.md
