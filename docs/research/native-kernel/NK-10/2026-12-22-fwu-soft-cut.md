# FWU-61 · Electric Stik 6S low-voltage soft cut · 22 December 2026

On both Primis and Uranio the Stik with its installed aerodynamic terms
entered soft cut at tick 5,928. The ESC reduced its duty limit from 100%
to 50% over the next 720 ticks. The comparison aircraft reached cutoff
28 ticks earlier under the same command sequence.

## Results

Times are µs per complete tick. Each pair gives the two runs with
kernel timers off. The p95 covers all 40 consecutive 120-tick batch
means. The event batch is the mean for ticks 5,881 through 6,000,
which contains both configurations' decisions. The [Primis CSV](2026-12-22-fwu-soft-cut-primis.csv)
and [Uranio CSV](2026-12-22-fwu-soft-cut-uranio.csv) retain individual
tick percentiles, event readings, kernel timing and input identities.

| Host | Terms | Batch p95 | Event batch | Decision tick | Next tick |
| --- | --- | ---: | ---: | ---: | ---: |
| Primis | Current | 273.7 / 266.7 | 205.8 / 199.4 | 211 / 198 | 206 / 198 |
| Primis | Reduced | 244.4 / 243.6 | 186.0 / 181.1 | 186 / 179 | 186 / 179 |
| Uranio | Current | 179.2 / 178.6 | 132.1 / 132.8 | 131 / 132 | 133 / 131 |
| Uranio | Reduced | 163.2 / 166.1 | 123.9 / 124.7 | 122 / 124 | 124 / 124 |

All eight timer-off runs met the [500 µs budget](../../../../ROADMAP.md#phase-h--state-contract-and-measured-headroom)
on the batch statistic. Individual ticks reached 589 µs on Primis and
385 µs on Uranio. The window includes runway acceleration, takeoff
and climb. Two observations of an individual transition per input and
host give limited precision.

Median run p95 increased by 26.2 µs on Primis and 14.3 µs on Uranio
with the three Stik terms present. Mean kernel self time increased by
15.8 and 10.0 µs respectively. Removing slipstream, normal force and
P-factor changed the solved start and trajectory. The differences
therefore include the altered path and its timing.

## Electrical evidence

The [fixture](../../../../research/native-kernel/ledger/README.md#finite-pack-esc-soft-cut)
uses the 8% starting charge from the [battery session test](../../../../app/tests/test_battery_session.gd).
It retains the catalog pack and ESC parameters. Each flight used
production trim, a runway reset, 2,400 idle ticks and a 4,800-tick
sample at 240 Hz. Throttle demand rose to full over two seconds and
stayed there. This is a low-charge start. The measurement excludes
discharge from a fresh pack.

| Terms | First sensed below 19.2 V | Decision tick | Sensed V at decision | Ramp end tick | Shaft W at decision | Shaft W at ramp end |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Current | 5,809 | 5,928 | 19.178 | 6,648 | 533.15 | −18.46 |
| Reduced | 5,781 | 5,900 | 19.165 | 6,620 | 545.67 | −3.33 |

The [supervisor](../../../../app/physics/battery/esc_supervisor.gd)
counts the first low reading toward its 120 consecutive samples. The
decision endpoint still reports a limit of 1. The first decrement
appears at the next endpoint and controls the following integration.
At the end of the ramp, motor current was zero on the current aircraft
and 1.46 A on the reduced aircraft. The [motor model](../../../../app/physics/electric_motor.gd)
subtracts rotational losses from shaft output and clamps current
at zero. Negative net shaft power here represents drag without regeneration.

## Verification and scope

Each host ran eight flights with session contact observations enabled.
Each input had two timer-off flights, a kernel timing flight and a separate
electrical witness. The stage v2 C++ backend answered all 76,800 sampled
integrations without refusals or faults. Within each configuration
the solved start and numeric trajectory fingerprint matched across
flights and hosts. The two hosts also agreed on every witness endpoint.
Two additional Uranio flights with the GDScript reference reproduced
the corresponding native trajectory fingerprints and all 9,600 sampled
electrical readings. The reference check used the session probe with
the same temporary aircraft, runway throttle sequence and endpoint
queries. Its timings are excluded.

Use application `fcc17074f` and [ledger scripts](../../../../research/native-kernel/ledger/README.md#finite-pack-esc-soft-cut)
at `d9c1a2e4a`. The Linux build, solver, world, lake and session probe
match the [airborne campaign](2026-12-22-fwu-airborne.md#reproduction-and-limits).
Primis CT405 used an i5-9500T and Uranio CT603 a Ryzen 5 5500.
Both had exclusive guest turns on shared hosts. Uranio reported
0% GPU utilization and 1 MiB used before and after the campaign.
Both used the pinned headless Godot build with 6,214 collision proxies.

**Gate P remains open.** Windows still lacks a managed adapter for
this driver. This case covers one soft cutoff profile. It does not
qualify pack exhaustion, other electrical events, real ESC calibration,
rendered frame cost or the other [NK-10 regimes](../../../plans/native-kernel-roadmap.md#nk-10--cost-ledger).
