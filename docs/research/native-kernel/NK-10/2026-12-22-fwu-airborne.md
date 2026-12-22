# FWU-61 · Airborne cruise and native propeller wake · 22 December 2026

The Corsair had the highest single-run p95 of 120-tick means on both
hosts, 235.9 µs per tick on Primis and 162.4 µs on Uranio. All 32 runs
with kernel timers off were below [500 µs](../../../../ROADMAP.md#phase-h--state-contract-and-measured-headroom)
on that statistic. Individual ticks reached 612 and 433 µs respectively.

## Results

The [Primis CSV](2026-12-22-fwu-airborne-primis.csv) and
[Uranio CSV](2026-12-22-fwu-airborne-uranio.csv) preserve both runs,
individual tick tails, timing breakdown, aircraft and start hashes,
trajectory fingerprints and minimum observed flight values.

Current and reduced costs are the median of the two run p95s in µs
per tick. Deltas subtract the reduced result before rounding. Kernel
self time comes from a separate flight with timers on. The wake column
gives the minimum native propeller disc induced velocity for the installed
aircraft at sampled endpoints.

| Host | Aircraft | Wake m/s | Current | Reduced | Δ batch p95 | Δ kernel self |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Primis | Ugly Stik | 1.375 | 161.5 | 149.4 | +12.1 | +11.9 |
| Primis | Stik 61FX | 2.085 | 210.0 | 188.6 | +21.5 | +16.3 |
| Primis | Stik electric 6S pack | 1.326 | 198.7 | 188.1 | +10.6 | +9.1 |
| Primis | Corsair | 1.139 | 235.8 | — | — | — |
| Primis | Avanti | — | 185.2 | — | — | — |
| Uranio | Ugly Stik | 1.375 | 105.4 | 99.3 | +6.1 | +6.4 |
| Uranio | Stik 61FX | 2.085 | 141.4 | 128.8 | +12.6 | +10.6 |
| Uranio | Stik electric 6S pack | 1.326 | 134.4 | 127.5 | +6.9 | +7.3 |
| Uranio | Corsair | 1.139 | 160.3 | — | — | — |
| Uranio | Avanti | — | 117.0 | — | — | — |

The largest measured increase on both hosts was on the 61FX. Removing
slipstream, normal force and P-factor from each Stik also changed its
solved start and trajectory. These differences include the cost of
following a different path. Two repeats give limited precision.
Corsair and Avanti were unchanged controls.

## Workload and verification

Each host ran 32 detached flights at 240 Hz. The session solved for
0.5 cruise throttle and received neutral control inputs after reset.
The stopwatch covered session input and simulation callbacks, including
contact observations. After 2,400 warm-up ticks the probe sampled
2,400 ticks, or 20 non-overlapping batches. The Corsair hit a pylon in
the initial Primis trial at tick 3,934. That trial was excluded. Both
hosts used 1,440 samples for the Corsair, ending at tick 3,840 with
the same scenery. Nearest-rank p95 selects the highest of 12 batch
means on that window and the second-highest of 20 on the others.

Each input had two flights with kernel timers off, one with timers on
and a separate [airborne witness](../../../../research/native-kernel/ledger/README.md#airborne-cruise-and-propeller-wake).
All four agreed on the solved start and numeric trajectory fingerprint
including warm-up. The stage v2 C++ backend answered all 145,920 sampled
integrations across the 64 flights without refusals or faults. All eight
configurations matched across hosts on aircraft bytes, solved start,
trajectory and unrounded observations. Minimum height across both
campaigns was 29.42 m above field datum.

On Uranio eight additional witness flights rejected any non-null
`last_scenery_event()` or `last_lake_event()` after every tick, including
warm-up. All completed and reproduced the corresponding fingerprints
and observations. The check covers the reported events on those extra
flights. Event history is outside the numeric fingerprint.

Each installed propeller aircraft returned positive disc velocity on
every sampled witness tick. The Avanti and the three reduced Stiks
have no slipstream installation. The [native endpoint query](../../../../research/native-kernel/src/nk_kernel.cpp)
evaluates the wake separately. Surface immersion, applied wake loads
and transient response still need their own evidence.

## Reproduction and limits

Use application `012734f9d` and research tools `5e7bd5434`. Follow the
[ledger commands](../../../../research/native-kernel/ledger/README.md#verify-a-powered-rolling-campaign)
with `--case airborne --trim-profile production` and the aircraft,
battery and sample counts in the CSVs. The [production rolling study](2026-12-22-fwu-production-trim.md#reproduction-and-limits)
identifies the same engine, library, receipt, solver, world, lake,
session probe, validator, reducer and verifier. The two changed
measurement inputs are listed below.

| Input | SHA-256 |
| --- | --- |
| FWU probe | `69584623f9c0ad138003332407c4ec1a5a942431b53eaf9090ac82b7e89b39f2` |
| FWU driver | `47c0f693f7968bed5376e70851f775440b71dbf42cf4fa74a5eb4aac6254f668` |

Primis CT405 used an i5-9500T with six logical CPUs. Uranio CT603 used a
Ryzen 5 5500 with twelve. Both had exclusive guest turns on shared hosts.
The RTX 3060 Ti reported 0% utilization and 1 MiB in use at each workload
boundary. Both worlds had 6,214 collision proxies. Imported textures with
unresolved UIDs used their saved paths.

**Gate P remains open.** Windows lacks an exclusive managed adapter
for the research runner. These headless rows exclude rendering, device
polling, presentation observers and audio. The remaining regimes, full
cost breakdown and rendered frame measurements belong to
[NK-10](../../../plans/native-kernel-roadmap.md#nk-10--cost-ledger).
