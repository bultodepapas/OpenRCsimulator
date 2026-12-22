# FWU-61 · Windows production timing on DEVIL · 22 December 2026

All 52 runs with kernel timers off met the [500 µs budget](../../../../ROADMAP.md#phase-h--state-contract-and-measured-headroom)
on this Ryzen 9 5900X. The highest p95 of consecutive 120-tick means
was **435.45 µs per tick** for the installed 61FX in sustained hull
contact. The largest individual tick was 1,259 µs on the same workload.

## Results

Each pair gives the two run p95s in µs per complete tick. The batch
delta subtracts the reduced median from the installed median before
rounding. Kernel self deltas use means from separate timer-on flights.
The [hull](2026-12-22-fwu-windows-hull.csv),
[rolling](2026-12-22-fwu-windows-rolling.csv),
[cruise](2026-12-22-fwu-windows-airborne.csv) and
[soft-cut](2026-12-22-fwu-windows-soft-cut.csv) CSVs include individual
tick tails, timing components and witness observations.

| Regime | Aircraft | Installed | Reduced | Δ batch p95 | Δ kernel self |
| --- | --- | ---: | ---: | ---: | ---: |
| Hull | Ugly Stik | 373.4 / 380.7 | 371.8 / 374.7 | +3.8 | +1.0 |
| Hull | Stik 61FX | 433.3 / 435.4 | 432.6 / 422.3 | +6.9 | +0.4 |
| Hull | Stik 6S pack | 390.9 / 386.6 | 397.8 / 396.4 | −8.4 | +0.6 |
| Hull | Corsair | 299.2 / 293.9 | — | — | — |
| Hull | Avanti | 288.9 / 288.2 | — | — | — |
| Rolling | Ugly Stik | 153.0 / 152.8 | 136.7 / 138.0 | +15.6 | +16.0 |
| Rolling | Stik 61FX | 194.8 / 196.1 | 176.8 / 175.3 | +19.4 | +18.7 |
| Rolling | Stik 6S pack | 216.6 / 218.3 | 222.4 / 185.4 | +13.6 | +30.7 |
| Rolling | Corsair | 212.9 / 212.2 | — | — | — |
| Rolling | Avanti | 161.2 / 172.2 | — | — | — |
| Cruise | Ugly Stik | 123.0 / 122.7 | 108.5 / 108.2 | +14.5 | +11.1 |
| Cruise | Stik 61FX | 156.8 / 168.7 | 140.2 / 140.9 | +22.2 | +21.8 |
| Cruise | Stik 6S pack | 145.6 / 153.0 | 137.1 / 131.2 | +15.2 | +12.4 |
| Cruise | Corsair | 167.6 / 170.6 | — | — | — |
| Cruise | Avanti | 134.8 / 123.4 | — | — | — |
| Soft cut | Stik 6S pack | 217.8 / 219.8 | 183.7 / 185.4 | +34.2 | +18.7 |

The reduced Stiks omit slipstream, propeller normal force and P-factor.
Corsair and Avanti are unchanged controls. The installed Stiks cost
more in rolling and cruise. At rest the differences ran in both
directions. Two repeats give limited precision. The reduced electric
Stik's rolling p95 varied by 37 µs between runs. Removing terms can
change the solved start and the trajectory, so the deltas include
changes in the workload.

The largest increase was 34.2 µs during the low-charge workload. The
installed 6S Stik entered soft cut at tick 5,928 and reached 50% duty
at 6,648. The reduced aircraft reached both events 28 ticks earlier.
The batch containing both decision ticks averaged 147.78 and 147.73 µs
with installed terms and 128.17 and 129.34 µs without them.

## Verification

Two exclusive queue attempts on Windows x86_64 covered qualification
and timing. Both finished with complete evidence and confirmed cleanup.
The MinGW GCC 15.2.0 production DLL passed 19 installer checks
(1,338,895 comparisons). The negative control rejected the mutant.
All 160 mirrored source hashes and the gate report hashes matched.
Before timing, native stage (104 checks), session (368) and replay
(319) all passed with the required native markers.

The 104 headless flights used production trim at 240 Hz and 2,400
warm-up ticks each. Each configuration ran twice without kernel
timers, once with them and once with a separate witness. The four
numeric trajectory fingerprints agreed within every configuration.
Each flight sampled 2,400 ticks except the 1,440-tick Corsair cruise
and 4,800-tick soft cut. The stage v2 C++ backend answered all
264,960 sampled integrations with zero faults. Offline reduction
reproduced all four CSVs byte for byte. An independent calculation
from 1,104 complete batches reproduced all 52 p95s.

## Reproduction and limits

Use the [managed Windows partitions](../../../../research/native-kernel/ledger/README.md#managed-windows-campaign)
`nk4-qualify` and `fwu61` with application `e6a3694e6` and tooling
`cb628d2b2`. DEVIL reported 24 logical CPUs and official Godot
4.8-beta2. The disposable headless checkout on D: reused prepared
Linux import data including eight scenery scenes. It did not exercise
a full Windows import. The default field loaded 6,214 collision proxies
and matched the [earlier Windows world](../../ai-companions/AFC-00-R1/2026-12-12/planning-workers/windows-native.json).

| Input | SHA-256 |
| --- | --- |
| Timing snapshot source | `d729c091bbfb29c065b974efd7f03ec32c39b1e6c394561c3e80ceeaabddf9c5` |
| Windows executable | `9d735a72c1a06bf42379829257b0bf966a6cf0ea507c6d8efa051bcfc8faccf2` |
| Native DLL | `2e2c4a750de7736738547f15cc95e19d732bc5fe49e64178cee5cf67f3a1724b` |
| Windows receipt | `a8dcf392d2b6dc58422c4a873321d4fb262eb93eda98204cd23d72bb8e6341a9` |
| Native source | `f3e6256ebf8cd0dd8fde3a69d7177f1097d373699e44fbd50fcde826a8204e6a` |
| Solver | `bad5c90d6c36d02e7d5abedfc995a18941d1b81a7f1aa97f8074edf8ef50623d` |
| Collision world | `752f7bff0b5eceae129aea00f7df240ae665be76ab357f6083e74b81b231120b` |
| Lake | `bcc3774dc2ef339bac49aaec42b6a47b6b6d1104470d9fff35db242f6ab61efa` |

Uranio and DEVIL agreed on aircraft bytes, solver, native source, lake
and the regime observations at CSV precision for [hull contact](2026-12-22-fwu-hull.md),
[rolling](2026-12-22-fwu-production-trim.md), [cruise](2026-12-22-fwu-airborne.md)
and [soft cut](2026-12-22-fwu-soft-cut.md). The collision-world hashes
differed. Only the reduced Ugly Stik cruise matched across platforms
on the full numeric trajectory fingerprint. Keep timing results separate.

**Gate P remains open.** The Primis hull overruns remain. The detached
session includes contact observations. The full [NK-10 cost breakdown](../../../plans/native-kernel-roadmap.md#nk-10--cost-ledger),
rendered frames, audio, device input, package tests and pilot validation
are outside this measurement.
