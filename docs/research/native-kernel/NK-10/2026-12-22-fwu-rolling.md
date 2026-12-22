# FWU-61 · Powered rolling on Primis · 22 December 2026

All 16 timer-off runs stayed below the [Gate P](../../../../ROADMAP.md#phase-h--state-contract-and-measured-headroom)
budget of 500 µs per tick at the p95 of 120-tick batch means. The
highest was **286.3 µs** on the finite-pack Stik. **Gate P remains open.**
This is one headless regime on one accepted target.

## Results

Current and reduced values are the median of the two run p95s in µs
per tick. Deltas are current minus reduced, calculated before rounding.
Kernel self time is a mean from a separate flight. Distance is the
horizontal path length for the current installation.

| Aircraft | Throttle % | Distance m | Current | Reduced | Δ batch p95 | Δ kernel self |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ugly Stik | 10 | 26.4 | 207.8 | 201.1 | +6.8 | +13.9 |
| Stik 61FX | 4 | 30.8 | 261.0 | 246.9 | +14.1 | +11.4 |
| Stik electric 6S pack | 25 | 21.9 | 277.8 | 246.3 | +31.5 | +27.2 |
| Corsair | 6 | 68.5 | 251.2 | — | — | — |
| Avanti | 15 | 64.0 | 247.6 | — | — | — |

The installed terms increased measured kernel self time on all three
Stiks. The largest increase was 27.2 µs on the electric installation.
Its two current runs were 269.3 and 286.3 µs at batch p95, above both
reduced runs (247.7 and 244.9 µs). The 61FX batch delta is smaller than
its 18.4 µs repeat spread. Two repeats cannot establish a stable effect
size. Timer-on mean differences ranged from −6.5 to +19.3 µs, including
run-to-run variation.

The [per-run CSV](2026-12-22-fwu-rolling.csv) includes batch p50 and p95,
individual tick p50, p95, p99 and maximum, kernel and callback costs,
witness values, input hashes and trajectory fingerprints. Across 32
flights the native stage v2 (ABI 2) reported 76,800 successful integrations
in 76,800 sampled ticks, with zero refusals or faults. Only the two
timer-off runs per input supplied the budget statistic.

## Method

Primis CT405, Linux x86-64, i5-9500T with six logical CPUs, headless
Godot `4.8.beta2.official.cafc17a19`. One exclusive guest turn covered
the comparison. Other activity on the physical host can still affect
timings. Keep the [three Gate P targets](../../../decisions/native-execution.md#gate-p-targets)
separate. Uranio was offline. The enrolled Windows workstation lacked
a managed adapter for this research driver.

Each flight used the same runway start and default collision world, with
soft hull contacts and the session's contact cost observations enabled.
The detailed glow installation needed a starter command after reset.
After 1,800 idle ticks the probe raised throttle at the normal command
rate and held the requested percentage. The stopwatch covered input
and both session and simulation callbacks at 240 Hz. Sampling began
after 2,400 warm-up ticks and lasted another 2,400 ticks (10 simulated
seconds, 20 consecutive batches). With nearest rank, p95 is the
second-highest batch mean. The [idle runway study](2026-12-21-fwu-terms.md)
used a different workload and window.

The three Stik comparisons removed only propeller slipstream, normal
force and P-factor from a temporary copy. The command tape stayed fixed.
The paths can diverge, so each delta includes the trajectory change.
Corsair and Avanti were unchanged controls. Each comparison ran current,
reduced, reduced, current with kernel method timers off. Separate
timer-on flights supplied the kernel breakdown. The [driver](../../../../research/native-kernel/ledger/README.md#fwu-61-campaign-terms)
checked the build receipt, selected backend, stage coverage and C++
integration counters on every flight.

## Evidence for rolling

A fourth flight per input checked all sampled endpoints outside the
timing runs. All four numeric trajectory fingerprints had to match
within that input, including warm-up. Each accepted endpoint required
the requested effective throttle, a running source, positive RPM and
positive propeller or net turbine thrust. Where modeled, shaft torque
or shaft power also had to be positive. The basic Stik uses the RPM
lag model.

The witness rejected hull contact and measured horizontal travel from
successive positions. Aircraft speed over the tick, wheel longitudinal
speed and rim speed each had to exceed 0.02 m/s. At least one wheel
needed positive normal load and an absolute difference between rim and
longitudinal speed within 10% of longitudinal speed. That threshold
defines this workload only. Wheel extrema in the CSV refer to the first
qualifying wheel at each endpoint. Wheel speed uses the lesser of those
two speeds. These checks reconstruct endpoints and leave intermediate
integration stages unobserved.

The common window came from preliminary trials. Higher throttle led to
fence impacts on the basic and electric Stiks and propeller strikes
on the 61FX and Corsair. At 20% the electric Stik failed the motion
check at the start of sampling. No failed prefix contributed timings.

## Scope and reproduction

The detached session excludes device polling, rendering, audio, external
presentation observers and frame pacing. [NK-10](../../../plans/native-kernel-roadmap.md#nk-10--cost-ledger)
still needs a complete breakdown and live frame measurements. These
rows establish neither pilot acceptance nor physical calibration.

Use application revision `72bb17dcf` with the research scripts from
`e4abdd02a`. Apply the CSV aircraft, battery, throttle percentage and
sample count to the linked driver. All reports used the same 6,214
collision proxies. Imported textures with unresolved UIDs loaded
through their saved paths.

| Input | SHA-256 |
| --- | --- |
| Godot | `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564` |
| Linux library | `831cd8dfb2dc0f90608dd581e1e6bc4a2a3a398ea7fd9c01ccc2a95d1d235dcc` |
| Native source | `f3e6256ebf8cd0dd8fde3a69d7177f1097d373699e44fbd50fcde826a8204e6a` |
| Build receipt | `7e49d09ed00f31fe9d4519b7aaeb2cb6628c73aec49b3052f585da50f2966241` |
| Solver | `bad5c90d6c36d02e7d5abedfc995a18941d1b81a7f1aa97f8074edf8ef50623d` |
| Session probe | `63c767ed38d6981d298b93e14266be01996d919741e2dfbeb2d011f595d48aec` |
| FWU probe | `85e80b7cce26ba37f95986a2e0e7bdba5c978685b53f3fced38b85b184bef35a` |
| FWU driver | `41cab74b9f69157bb270b224ead58293897ff27b4c9d135f0caf0f16160e58e5` |
| Reducer | `4d4c4daf14ca6ea1284802a6ca773ac98fcf781119abf250bcf6a80b8ee7aff6` |
| Verifier | `06def0c31bfe209df10d264613585738f779ca5633f5314dd52dbd7663b79789` |
| Validator | `f2166b82e79f1f92a943772364126d99255d2bbcf77ca57abc786048f88df8e6` |
| Collision world | `f6b5825b0d10416d78981bcf2d4e8a1a26b3d905114fbdff4617f6a692aa3664` |
| Lake | `bcc3774dc2ef339bac49aaec42b6a47b6b6d1104470d9fff35db242f6ab61efa` |
