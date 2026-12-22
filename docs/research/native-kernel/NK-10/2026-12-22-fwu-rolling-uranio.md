# FWU-61 · Powered rolling on Uranio · 22 December 2026

All 16 timer-off runs stayed below the [Gate P](../../../../ROADMAP.md#phase-h--state-contract-and-measured-headroom)
budget of 500 µs per tick. The highest p95 of 120-tick batch means was
**185.6 µs** on the finite-pack Stik. The largest individual tick was
325 µs. **Gate P remains open.**

## Results

Each current or reduced entry gives the median of two run p95s in µs
per tick. Kernel self time comes from a separate timer-on flight. Deltas
are current minus reduced before rounding. Distance is the horizontal
path length of the current aircraft. The [CSV](2026-12-22-fwu-rolling-uranio.csv)
retains the two runs, individual tick tails, timer differences, callback
breakdown, aircraft hashes, fingerprints and rolling evidence.

| Aircraft | Throttle % | Distance m | Current | Reduced | Δ batch p95 | Δ kernel self |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ugly Stik | 10 | 26.4 | 138.2 | 129.3 | +8.9 | +7.9 |
| Stik 61FX | 4 | 30.8 | 174.0 | 162.1 | +11.9 | +8.8 |
| Stik electric 6S pack | 25 | 21.9 | 184.2 | 165.0 | +19.2 | +16.7 |
| Corsair | 6 | 68.5 | 163.4 | — | — | — |
| Avanti | 15 | 64.0 | 151.8 | — | — | — |

The installed terms increased measured batch p95 and kernel self time
on each Stik. The largest increase was on the finite-pack electric Stik.
Its current runs measured 182.9 and 185.6 µs against 166.2 and 163.8 µs
without slipstream, normal force and P-factor. Removing terms changes
the aircraft's path as well as the computation. Two repeats per input
give a limited estimate of the cost. Corsair and Avanti were unchanged
controls.

## Matched Linux workloads

Uranio CT603 ran Linux x86-64 on a Ryzen 5 5500 with 12 logical CPUs.
One exclusive turn covered all five installations in the guest. The
physical host also serves other guests. The shared RTX 3060 Ti reported
0% utilization and 1 MiB in use at each of seven checks before, between
and after flights grouped by aircraft. The workload was headless.

The [Primis method and source identities](2026-12-22-fwu-rolling.md#method)
apply here. Both runs used application `72bb17dcf` and research scripts
from `e4abdd02a`. Each flight warmed up for 2,400 ticks and sampled
2,400 more at 240 Hz. Across 32 Uranio flights the stage v2 C++ backend
answered all 76,800 sampled integrations with zero refusals or faults.

The [offline checker](../../../../research/native-kernel/ledger/README.md#verify-a-powered-rolling-campaign)
rebuilt both CSVs from 64 raw flights. All eight corresponding inputs
matched across hosts on engine, build receipt, native binary and source,
solver, scripts, world, lake, aircraft bytes, numeric trajectory fingerprint
and unrounded rolling evidence. Each host retained its own timing samples.

Both studies use reference trim and the detached session with contact
observations. Home and Quick Flight normally solve trim at 0.5 throttle
before runway placement. The measurements cover only the frozen inputs
and exclude live presentation, audio and frame pacing. Windows rolling,
production trim and the remaining [NK-10 work](../../../plans/native-kernel-roadmap.md#nk-10--cost-ledger)
still need evidence.
