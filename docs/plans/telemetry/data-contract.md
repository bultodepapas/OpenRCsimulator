# Data, measurement and retention contract

Scope: automatic payloads, measurement semantics, retention and disclosure rules. The client emits schema 2. The receiver accepts two exact schema/notice pairs. Every object is closed, and the receiver validates each batch independently. The [schema generator](../../../research/telemetry/generate_contracts.py) owns the wire types, bounds and enums. See the [generated batch schema](../../../research/telemetry/contracts/batch.schema.json), [synthetic 30-second batch](../../../research/telemetry/examples/batch.json) and [client validator](../../../app/telemetry/telemetry_contract.gd).

## What the initial data can answer

| Question | Evidence and limit |
| --- | --- |
| Which configurations struggle, or did a release regress? | Use eligible exposure, engine draw counts and the interval histogram within comparable machine, renderer, pacing and resolution classes. A change in the mix alone can move pooled FPS. Predeclare the release, channel and context, then confirm suspected regressions in a controlled benchmark or replay. |
| Which vehicles run, and for how long? | Accepted activity summaries supply vehicle, active and simulated seconds, outcome and supported classifications. A Home selection or failed load contributes no successful activity. Simulated versus active time can flag a slowdown. The payload contains no tick-cost measurement. |
| Which failures recur? | Bounded software-error counts can flag a recurring category. Model-aircraft crashes are activity observations. An abrupt process exit may leave no observation. |

The population consists of received observations from consenting, eligible runs. Short sessions and lost uploads can be absent. Downloads cannot supply the denominator. These data cannot identify unique players or machines, daily or monthly active users, retention, countries, marketing sources or individual journeys across launches. [Statistical interpretation](validation-lab.md#statistical-interpretation-and-follow-through)

## Envelope

| Required fields | Representation |
| --- | --- |
| `schema_version`, `notice_version` | Integer `2` with string `2026-11-20` requires `physics_backend` on each activity summary. Integer `1` with `2026-11-18` forbids that field. Other pairings fail. |
| `session_id`, `batch_id` | Two independently generated 128-bit random values, each encoded as exactly 32 lowercase hex characters. One groups a collection epoch. The other identifies immutable batch bytes for retry. |
| `build` | `release_id` is a release tag of at most 32 characters. The form is `vX.Y.Z` with one to three decimal digits per component and an optional `-alpha`, `-beta` or `-rc` followed by an optional dot and one to three digits. `channel` is `stable` or `preview`. `engine_minor` is the string `4.8`. |
| `context`, `events` | One hardware/settings context for all 1–16 events. Every event has an approved `name` and integer `seq` from 1 through 1,000,000, strictly increasing within the batch. Gaps are allowed. |

The receiver assigns the UTC receipt day. The client sends no absolute timestamps. A modified sender can invent a release, token, hardware class or measurement. Even honest tokens can be correlated through configurations and arrival times.

## Hardware and effective graphics

All fourteen context values are required enum strings. After grant, the client classifies raw engine values locally and builds a fresh object. An empty or ambiguous CPU/GPU name maps to `unknown` or `other`. The [hardware classifier](../../../app/telemetry/telemetry_hardware.gd) and [AppRoot context provider](../../../app/app_root.gd) own these projections.

| Fields | Meaning |
| --- | --- |
| `os_family`, `architecture`, `cpu_family`, `gpu_family` | OS families are Windows, macOS and Linux. Architectures are x86-64 and ARM64. CPU classes distinguish Intel Core, AMD Ryzen and Apple Silicon. GPU classes distinguish NVIDIA GTX/RTX, AMD Radeon, Intel Arc/integrated, Apple Silicon and software. Each field also allows `other` and `unknown`. |
| `logical_threads_bucket`, `ram_gib_bucket` | Positive logical thread counts use upper bounds 4, 8 and 16, then 17+. Usable physical bytes use GiB (2³⁰ bytes) and upper bounds 4, 8, 16, 32 and 64, then the top bucket. The client subtracts 0.01 GiB before comparison to tolerate rounding just above a boundary. Nonpositive readings yield `unknown`. |
| `renderer`, `driver`, `vsync`, `fps_cap_bucket` | Methods are `gl_compatibility`, `mobile`, `forward_plus` or `unknown`. Drivers are `opengl3`, `opengl3_es`, `opengl3_angle`, `metal`, `vulkan`, `d3d12` or `unknown`. VSync is off, on, adaptive, mailbox or unknown. A zero cap means unlimited. Positive caps use upper bounds 30, 60 and 120, then 121+. A negative cap is unknown. |
| `resolution_class`, `resolution_basis` | Multiply the Godot window width by height. Areas below 1.6, 2.9, 5.5 and 10 million pixels map in order to `below1080p`, `1080p`, `1440p` and `2160p`. Areas at or above 10 million map to `above2160p`. A nonpositive dimension yields `unknown`. This covers windowed, ultrawide and 16:10 sizes. The current adapter supplies `viewport_coordinates` or `unknown`. The schema retains `other` for the class and `native_drawable_verified` for the basis. Retina backing-pixel interpretation needs a native check. |
| `graphics_profile`, `input_class` | `current_default`, `custom` or `unknown` describes the effective Settings defaults. Different reconstruction, MSAA, scene detail, shadows and effects can share a label. Local automatic graphics detection operates independently. The selected flight input maps to `keyboard`, `gamepad`, `rc`, `other` or `unknown`. A ground activity can use a different controller selection. |

## Event catalog

| Event | Fields and meaning |
| --- | --- |
| `session_started` | Only `name` and `seq`. Emitted on admission. Four-hour and UTC-day rotations can create tokens without this event. |
| `performance_window` | `mode` (`home`, `flight`, `workshop`, `other`), `vehicle_id`, `phase` (`warmup` or `steady`), Boolean `window_complete` and the [interval/draw](#measurement-mathematics) and [GPU](#gpu-and-memory-truthfulness) fields below. |
| `activity_summary` | `vehicle_id`, `active_seconds` (integer 0–1,800), `simulated_seconds` (integer 0–3,600), `outcome` (`returned_home`, `reset`, `interrupted`, `slice` or `unknown`), Boolean `complete_observation`, `classification` and three outcome counts. Schema 2 adds the evaluator category. |
| `error_count` | `category` and integer `count` from 1 to 1,000. The client coalesces and caps counts. AppRoot emits `asset_load_failed` and `renderer_unavailable`. `aircraft_validation_failed` and `simulation_fault` are reserved. |

A vehicle activity begins when its session runs after loading. Use the reviewed [stock aircraft](../../../app/app_state/aircraft_catalog.gd) and [vehicle roster](../../../app/app_state/vehicle_roster.gd) IDs in the wire enum. The visible X-Cell helicopter (`xcell-60-research`) is approved. The hidden Stik engine variants have no stock wire identity. Workshop/player content maps to `custom`, unrecognized IDs to `unknown`, and a performance window without a vehicle to `none`. Activity summaries exclude `none`. Mode, stock vehicle and arrival time reveal a short-lived activity trace.

`accepted_fixed_wing` requires a listed fixed-wing vehicle observed by the statistics service. `takeoffs`, `landings` and `aircraft_crashes` are integers 0–1,000 each. Accepted crash revisions/duplicates count once per detector accident. Unsupported observations, including helicopters, multirotors, airships, cars and custom aircraft, use `unsupported` and three nulls. Only new post-grant events enter the collector. Schema 2 projects the [backend kind](../../../app/app_state/native_fallback.gd) as `native`, `reference_selected`, `reference_domain`, `reference_stale`, `reference_missing`, `not_applicable` or `unknown`. Refusal text stays local.

TELEM-19 cuts a slice after 300 eligible active seconds. The [service](../../../app/telemetry/telemetry_service.gd) truncates durations to whole seconds and bounds them at emission. A complete observation requires an observed beginning, an available simulated clock at the start and a finished close before a slice. An observation without a simulated clock reports zero simulated seconds and is incomplete. Compare complete counts only across compatible slicing rules. Quitting drops the open slice, unsealed events and queued batches. Five-minute slicing and normal sealing limit the unsealed tail to roughly six minutes of ordinary activity. Delivery loss can cover more.

## Measurement mathematics

Prime the monotonic clock before admitting an interval. The app excludes loading, Home construction, an overlaid menu on an activity, tree or simulation pause, minimized and unfocused windows. A context or activity change closes the old window as partial. Separate warmup through the interval that first brings eligible time to ten seconds after a transition. Known lifecycle boundaries require re-priming. Native suspend, occlusion and drawable coverage need platform evidence. Focus alone cannot establish physical visibility.

| Wire fields | Rule |
| --- | --- |
| `interval_count`, `interval_sum_us` | Integer count 1–60,000, duration 1–60,000,000 µs. A claimed complete window requires at least 30,000,000 µs in unchanged context. Test after each admitted interval. |
| `interval_histogram`, `excluded_gap_count` | Eight integer counts (0–60,000 each). Inclusive upper bounds in µs are **8,333, 16,667, 33,333, 50,000, 100,000, 250,000, 1,000,000, 5,000,000**. Each bin starts one µs above the preceding bound, the first at 1. Counts sum to `interval_count`. The sums of bin counts times their lower/upper bounds must bracket `interval_sum_us`. Intervals over five seconds only increment the excluded-gap count (0–1,000). |
| `draw_counter_status`, `rendered_frames` | A separately observed engine draw-counter delta contributes frames. `observed` allows integer 0–60,000. A missing or reset draw count makes the window `unavailable` with null frames. Zero observed draws is a valid measurement. |

Before overflowing a bound, seal the existing window as partial and retry the observation once in a fresh window. If it cannot fit an empty window (for example, over 60,000 draws), drop it, increment the local drop counter and re-prime. Emit no empty window. The [window accumulator](../../../app/telemetry/telemetry_frame_window.gd) checks capacity before changing its counters.

For eligible intervals with total duration `T` µs, interval count `N` and observed draws `R`, observed seconds = `T / 1,000,000`, mean process interval in ms = `T / (1,000 × N)`, and engine render-cadence FPS = `1,000,000 × R / T`. Pool the numerators and denominators. One draw in 10 ms and one in 50 ms gives **33.33 FPS**. The histogram yields percentile bounds only. It measures neither an exact p99 nor an exact reciprocal mean of the slowest 1%.

A 100 ms hitch stays in the histogram. A foreground freeze above five seconds disappears from exposure along with any suspend-like gap. Preserve exclusion and coverage information. The interval length cannot reveal the cause. Engine draws, PresentMon presents/display changes and MangoHud percentiles measure different things. Keep modeled coordinated-omission samples outside the observed histogram. VSync, caps and software rendering affect cadence. Display presentation, generated frames and GPU utilization need separate instruments. [Measurement qualification and counterexamples](validation-lab.md#measurement-qualification)

## GPU and memory truthfulness

Base telemetry leaves GPU timing off and sends `gpu_status=not_measured` with `gpu_ms=null`. The schema also allows `zero_ambiguous` and `invalid_reading` with null. Only `positive_freshness_unverified` carries a finite number in (0, 10,000] ms. A future timing adapter needs cost qualification and the shared timing lease. A positive reading establishes neither per-frame freshness nor alignment to a particular interval.

An engine monitor can return zero for an unavailable exported-build measure. Usable physical RAM class is the only memory figure on the wire. Rendering-memory estimates, total/free VRAM, process RSS, temperatures, utilization, refresh rates, exact driver versions and detailed OS versions need a separate field proposal and capability evidence.

## Strict ingestion and versioning

`POST /v1/batches` accepts uncompressed UTF-8 `application/json`. The accepted body limit is **32,768 bytes**. The receiver checks the declared length and accumulated stream before JSON parsing. The ASGI layer can supply a larger chunk, so the limit does not bound peak allocation. The validator rejects duplicate keys, nesting beyond depth 16, nonfinite numbers, unknown fields, invalid event order, impossible histograms and releases outside its configured exact tags or series prefixes. A schema integer can arrive in a mathematically integral notation such as `1.0`. Reducers cast validated metrics to integers for addition while original bytes still determine retry identity. [Receiver validator](../../../services/telemetry/openrc_telemetry/contract.py) · [Ingress](../../../services/telemetry/openrc_telemetry/ingress.py)

One SQLite transaction stores the body, digest, receipt and unique `(session_id, seq)` keys. `202` acknowledges the whole committed batch or an identical retry. Reusing a batch ID for other bytes or overlapping a sequence in another batch yields `409`. An identical retry leaves the original expiry intact. Capacity checks precede duplicate lookup, so full storage can still return `503` for a previously committed batch. Failure logs use fixed categories. Once dedup rows expire, a replay can count again. [Storage](../../../services/telemetry/openrc_telemetry/storage.py) · [Transport and retry rules](architecture.md#transport-contract)

Review each proposed field for purpose and privacy before changing the generator, client and receiver. Broader identifiers, recipients, data categories or retention can require a new notice and grant. Preserve a prior decline. From the repository root, `python3 research/telemetry/generate_contracts.py --check` and `python3 research/telemetry/generate_examples.py --check` compare committed products with their generators. See the [offline reproduction](verification.md#offline-prototype-reproduction), [client fixtures](../../../app/tests/test_telemetry_contract.gd) and [receiver equivalence fixtures](../../../services/telemetry/tests/test_equivalence.py).

## Retention and aggregation lifetimes

| Surface | Required lifetime and current implementation |
| --- | --- |
| Client observation counters, events and sealed bytes | RAM only. Ten minutes from the oldest included **observation**, including time before sealing. Drop expired open data or the whole expired batch, cancel its active send and ignore late completion. Revoking consent or exiting discards pending data immediately. |
| Client session token and consent | Create a new token on admission/re-enable and rotate before the next observation at four hours or a UTC day change. Rotation discards unsealed data. Already sealed bytes keep the old token and original deadline. A restart starts a new epoch. Only the local choice and notice persist until changed/reset. [Consent storage and recovery](consent.md#settings--interface) |
| Raw receiver records and dedup keys | Required maximum: **48 hours from each receipt** across readable copies. Isolate `raw.sqlite`, WAL and shared-memory files from backups, snapshots and replicas. `serve` purges at startup and periodically with an advance margin of the configured interval plus 60 s. A busy WAL checkpoint logs a category and schedules a 15 s retry. |
| IP-derived abuse keys | Required maximum: **15 minutes**, in memory only. The receiver processes the network address and uses a rotating keyed digest for rate limits. Rotation is checked on requests; idle keys can outlive the limit. Enforce idle expiry and qualify the proxy/log surfaces. |
| ID-free internal daily aggregates | Required maximum: **180 days**, including backups. The database prunes UTC dates older than `today − 180 days`, retaining the cutoff date. This is not an exact elapsed-time limit or proof of erasure from all copies. |
| Publication ledger and private artifacts | `AggStore.purge` does not expire `publications` rows, which can retain frozen title/body and unresolved intent. Preserve ambiguous write state while defining and qualifying private-artifact expiry, audience and restore policy under [TELEM-23](../telemetry.md#phase-9--deliver-private-reports-and-act-on-them--p1). |
| Reviewed public GitHub reports | Indefinite. Retraction or editing cannot remove all copies or previous disclosures. |

Rollup checks a trusted UTC day on entry, from **day start +25 h inclusive to +47 h exclusive**. This admits recovery after close while the earliest receipts are still available. Completion under load needs separate verification. The [daily job](../../../services/telemetry/openrc_telemetry/rollup.py) validates bodies, groups by release and atomically replaces the day's tables, statuses and completion marker. A missed window yields missing coverage. Preserve the raw deadline even if recovery fails. Logical row ages, WAL checkpoint success and snapshot age each cover only part of the [all-copy and logging drill](delivery.md#retention-and-logging-feasibility). The [2026-11-21 deployment inspection](../../research/telemetry/TELEM-AUDIT-2026-11-21/README.md) covers the then-visible raw store and three v0.3.2 packages. Later packages and other readable copies need their own receipts.

### Daily tables and weekly reports

The GPU table takes complete, steady `flight` windows with observed draws, including zero. The vehicle table counts activity summaries and their active seconds, including slices and the `custom`/`unknown` categories. Each table caps a token at **120** qualifying windows or summaries per receipt day and release across its cells. Count a token once in each cell it contributes to. If any nonempty cell has fewer than **20 distinct tokens** that day, suppress the entire table and all its totals. A computed table with no eligible input is `no_data`. An absent release/table record is `missing`, even when a whole-day completion marker exists.

For a daily GPU cell with `S` tokens, exposure is between `S × 30,000,000` and `S × 120 × 60,000,000` µs. Frames and total histogram intervals are each at most `S × 120 × 60,000`. The eight bins must bracket the exposure. Excluded gaps are at most `S × 120 × 1,000`. Independent row ceilings are 10⁹ tokens, 10¹² frames, 10¹² per bin or gap field, and 9,007,199,254,740,991 µs. In a vehicle row, `S ≤ summaries ≤ 120 × S` and `0 ≤ active_seconds ≤ 1,800 × summaries`. Reject the whole invalid report. Qualify deployment capacity and retain missing/error coverage for capacity failures. [Daily GPU schema](../../../research/telemetry/contracts/report.schema.json) · [Report validation](../../../services/telemetry/openrc_telemetry/contract.py)

The [weekly report](../../../services/telemetry/openrc_telemetry/report.py) pools ready days for one release, lists all seven daily statuses and excludes suppressed, missing and no-data days. `ready` alone cannot establish uninterrupted intake. Rows in the form eligible for public review pool channels and other contexts within each GPU family. They preserve no channel or matched-settings exposure. GPU report v2 sums the eight-bin histograms and gap counts. From eligible counts, the weekly text shows weighted FPS (two decimals), interval shares above 33,333 and 50,000 µs (one decimal percent) and intervals above 100,000 µs per observed minute (two decimals). Vehicle hours use two decimals. The text omits the numeric gap total. The [offline reducer](../../../research/telemetry/README.md#contract-coverage) models the one-day GPU gate. The service also implements weekly pooling, vehicle tables and SQLite retention. It refuses older aggregate databases missing the GPU histogram columns. Preserve their data and publication ledger and verify compatibility on a disposable copy. [Storage compatibility](../../../services/telemetry/README.md#storage-and-retention)

Report counts are **contributing session-day observations**. Rotation, relaunch, re-enabling, repeated players and receipt-day boundaries can add observations. The same token can appear in multiple cells. A 19-to-20 transition or an overlapping correction can reveal information. The floor provides neither formal k-anonymity, differential privacy nor resistance to fabricated cohorts. The initial publication policy requires a private destination. Before any public release, review the inventory of related disclosures and the exact frozen title/body, including changed statuses or audience. [Publication protocol](publication-protocol.md)

### Operator-only insights

TELEM-16/17 also stores unsuppressed, ID-free `daily_cells` for the operator. Fixed dimensions cover flight cadence by GPU, pacing limit, resolution, OS/driver and vehicle, nonflight cadence by screen, vehicle and vehicle/backend usage, errors and hardware/settings mix. A schema 1 summary contributes `unknown` for backend. Private window and activity contributions cap at 120 per token, day, release **and cell**. The [insights reducer](../../../services/telemetry/openrc_telemetry/insights.py) revalidates stored cells on read.

Weekly named cells require 20 session-day observations by default. The minimum is 10. An operator-selected floor of 10–19 is labelled private. Combine small cells using the sum of the **largest constituent count on each day** as a lower bound because cells can overlap. Include the smallest eligible row when necessary to reach the floor or avoid exposing a single small cell. Withhold the table if a valid grouping cannot reach the floor. Insights v2 marks a conservative combined count with `≥` (`sessions_lower_bound` in JSON) when adding the cell counts could double-count session-days. Nested tables can still be differenced and one active player can fill a weekly floor. Keep insights private. Never publish both forms for the same week and release.

## Never collect automatically

Exclude names, email addresses, accounts, persistent installation/device/statistics IDs, MAC addresses, serial numbers, hostnames, environment values, paths, file/project names, custom aircraft or paint labels and hashes, exact locations, IP/GeoIP analytics, raw user agents, controller identities and axis sequences, screenshots, microphone/audio, raw logs, exception text, crash dumps, full flight tapes and arbitrary event properties. Hashing an excluded identifier is still collection. [Player-reviewed manual diagnostics](consent.md#manual-diagnostics-and-crash-reporting)
