# FWU-61 · Powered rolling with production trim · 22 December 2026

Home and Quick Flight solve cruise trim at 0.5 throttle before placing
the aircraft on the runway. The runway command starts at zero. This
study applies that same selection to the [powered rolling workload](2026-12-22-fwu-rolling.md#method).
The earlier [Primis](2026-12-22-fwu-rolling.md) and [Uranio](2026-12-22-fwu-rolling-uranio.md)
studies used reference trim.

## Results

The [Primis CSV](2026-12-22-fwu-production-trim-primis.csv) and
[Uranio CSV](2026-12-22-fwu-production-trim-uranio.csv) keep the individual
runs, timing breakdown, rolling observations, aircraft bytes by hash,
solved start and trajectory fingerprints. Each table entry gives the
median of two timer-off run p95s in µs per tick. Kernel self time is the
mean from a separate timer-on flight. Deltas are current minus reduced
before rounding. Distance is the horizontal path length for the installed
aircraft over ten simulated seconds.

| Host | Aircraft | Throttle % | Distance m | Current | Reduced | Δ batch p95 | Δ kernel self |
| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Primis | Ugly Stik | 10 | 26.6 | 210.9 | 202.4 | +8.4 | +12.0 |
| Primis | Stik 61FX | 4 | 30.9 | 264.7 | 245.6 | +19.2 | +10.3 |
| Primis | Stik electric 6S pack | 25 | 21.9 | 271.4 | 258.9 | +12.5 | +23.4 |
| Primis | Corsair | 6 | 59.6 | 288.4 | — | — | — |
| Primis | Avanti | 15 | 64.1 | 230.9 | — | — | — |
| Uranio | Ugly Stik | 10 | 26.6 | 138.1 | 126.7 | +11.5 | +8.1 |
| Uranio | Stik 61FX | 4 | 30.9 | 172.0 | 160.5 | +11.5 | +9.8 |
| Uranio | Stik electric 6S pack | 25 | 21.9 | 183.8 | 164.0 | +19.8 | +15.1 |
| Uranio | Corsair | 6 | 59.6 | 199.7 | — | — | — |
| Uranio | Avanti | 15 | 64.1 | 149.7 | — | — | — |

All 32 timer-off runs were below the [500 µs budget](../../../../ROADMAP.md#phase-h--state-contract-and-measured-headroom)
at the p95 of consecutive 120-tick means. The highest single-run batch
p95 came from the Corsair on each host, 292.1 µs on Primis and 200.5 µs
on Uranio. Individual ticks reached 670 µs on Primis and 496 µs on Uranio.

The Corsair illustrates why the trim profile matters. At 6% throttle
its path shortened from 68.5 m with reference trim to 59.6 m here.
Both Corsair runs on each host exceeded the corresponding reference
study's batch p95s. The earlier runs used a different probe revision
and launch configuration. These observations do not isolate a code
regression. Corsair and Avanti are unchanged controls.

For all three Stiks the installed terms increased measured kernel self
time on each host. Removing slipstream, normal force and P-factor also
changed each solved start. A comparison therefore includes the effect
of the altered path. Two repeats give limited evidence of the size of
the difference.

## Verification

Each host ran 32 flights at 240 Hz with 2,400 warm-up and 2,400 sampled
ticks per flight. Each input had two timer-off flights, one timer-on
flight and a separate [rolling witness](2026-12-22-fwu-rolling.md#evidence-for-rolling).
The probe checked selected and requested throttle, the solved start
hash before and after the flight, and the platform guard at setup
and on both sides of every tick. The Mac guard stayed absent on Linux.
Only native macOS ARM64 requires that guard and the research opt-in.

Across 64 flights the stage v2 C++ backend answered all 153,600 sampled
integrations with zero refusals or faults. All eight corresponding inputs
matched across hosts on the solved start, numeric trajectory fingerprint
and unrounded rolling evidence. The offline checker reproduced each
host's CSV byte for byte.

The 25 [probe checks](../../../../research/performance/verify_session_probe.py)
on Uranio included a deliberately wrong trim selector, a displaced
native stage, an unsupported session owner and a successful native P-51
flight. On each host additional 360-tick idle runway flights matched
the GDScript reference to native for both the Ugly Stik and finite-pack
Stik. Each pair had identical solved starts and numeric trajectory
fingerprints. These short checks are separate from the rolling timings.

## Reproduction and limits

Use application `48ae9d965` and research scripts `bcfc42e8c` with the
[ledger commands](../../../../research/native-kernel/ledger/README.md#verify-a-powered-rolling-campaign)
and `--trim-profile production` for both collection and verification.
The [earlier build identities](2026-12-22-fwu-rolling.md#scope-and-reproduction)
still apply to Godot, the Linux library, receipt, native source, solver,
world, lake, FWU GDScript, reducer and verifier. The changed inputs are
listed below.

| Input | SHA-256 |
| --- | --- |
| Session probe | `be2023e114a89556b080a67becf85a8b6848b4aa1b44e1d06947b30756899ef7` |
| Validator | `9c5be94823f5d21acbe41867889e1fdb8db07f0f94c07d8cf1cf028ae1548ae0` |
| Driver | `a6435ef323344a52c2f0afcf8c5ec6c6ddba25aa121f0db7133f3ec534b4b527` |

Primis CT405 used an i5-9500T with six logical CPUs. Uranio CT603 used
a Ryzen 5 5500 with twelve. Each guest had an exclusive turn. Physical
hosts were shared. The RTX 3060 Ti showed 0% utilization and 1 MiB used
at all seven workload boundaries. Both runs used the pinned headless
Linux engine with 6,214 collision proxies. Imported textures with
unresolved UIDs loaded via their saved paths.

**Gate P remains open.** The Windows coordinator lacks a managed adapter
for this research driver. The detached flights include session contact
observations and exclude presentation observers, rendering, audio and
device polling. [NK-10](../../../plans/native-kernel-roadmap.md#nk-10--cost-ledger)
still requires other regimes, a complete cost breakdown and live frames.
