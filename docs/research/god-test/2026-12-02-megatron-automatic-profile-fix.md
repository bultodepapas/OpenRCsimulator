# Complete Automatic profile and Megatron rerun, 2 December 2026

Owner: GOD-13 / GOD-12, benchmark configuration and exploratory performance.
Measured source: `f41d68d51843def7c1465bb270175afea11e8a57`, an isolated child
of `2dea0464e` containing only the GOD TEST correction and UID sidecars. Production
simulation/rendering source and native qualification inputs match the earlier
`883fc6e` baseline; benchmark instrumentation changes as described below.
Concurrent Kyoto work was excluded from this comparison. The corrected benchmark
files are also integrated on `main`; this does not qualify unrelated later changes.

## Defect and corrected contract

The [earlier tour](2026-12-02-megatron-tour.md#effective-graphics-preferences-checked-against-the-raw-runtime-records)
filtered the first-run recommendation through `GPU_MANAGED_KEYS`, an ownership and
migration list. It therefore retained Full tree/ground detail and ordinary effect
defaults while reporting Automatic. The correction applies every supported policy
key through the product preference writer. Unknown or normalized-away values refuse
startup. Benchmark-owned overrides remain explicit: window, scene detail, pacing,
camera, mute, Native reconstruction, DRS off by default and any explicit scale.
This is a full recommendation with those exceptions, not qualification of the
player's stock Compatibility adaptation controller.

The `openrc-godtest-graphics-v2` receipt retains policy inputs, the complete raw
recommendation, overrides, applied/skipped partitions and persisted readback. The
driver checks loaded Home and flight preferences and records each phase's values.
The reducer independently reconciles those partitions and values, matches GPU/OS/
renderer inputs with runtime diagnostics, and checks inferred fixed scale at flight
boundaries. Resume binds the validator's hash. Retained original reports keep their
original verdicts. The new reducer makes legacy Automatic receipts ineligible;
inspect historical evidence read-only or on a copy, preserving its original reducer.

## Software verification

- 239 Python tooling tests on Windows Python 3.12.10: 231 passed and eight optional
  tests skipped. Includes omitted policy fields, persistence/phase drift,
  invalid input/scale domains, diagnostic mismatch and missing/changed validator
  identities on resume.
- 152 checked Godot profile assertions passed on the benchmark's Linux engine:
  real UHD/RTX policy, product persistence, driver preparation and changed loaded
  values. The fixture uses explicit empty disposable directories, including on
  macOS where XDG_DATA_HOME/APPDATA do not redirect Godot. Native Mac/Windows
  Godot execution was not performed in this campaign.
- Existing menu-safety and startup-guard fixtures passed, including the production
  `user://settings.cfg.display` path and refusal to overwrite existing settings.
- A disposable mutation restoring the old `GPU_MANAGED_KEYS` filter failed on
  tree/ground, lens/rain/grime, impact, flag/shadow and VFX assertions. Positive
  source remained separate. Pinned-editor import, Bash syntax and tracked UID
  preflight passed; two pre-existing missing sidecars were also retained.
- The producer fixture is wired into `app/test.sh`'s required integration-runtime
  partition; the dedicated portable workflow triggers on the new helper too.
  Focused checks are local evidence, not a claim that full hosted CI passed.
- After the rendered campaign, the extracted integration gate passed the same
  152 assertions. An actual headless Automatic smoke run also had valid data,
  complete coverage and a complete graphics receipt; it supplies functional
  configuration evidence without GPU performance qualification.

## Rendered workload and measurement limits

The same Megatron CT206, physical i5-10500/UHD 630, official Godot
`4.8.beta2.official.cafc17a19` and qualified native library were reused. This task
did not change CPU/RAM allocation, drivers, governors or other guests. Frigate and
Bitcoin were observed running; the workload remained shared. A fresh private
profile was used for every launch.
The standard V1 tour requests three repeats of Stik, Avanti and Corsair: nine
applications, ordinary menus and airborne circuits. It does not test the planned
scenic/crash revision, takeoff or landing.

Output was virtual X11 on GPU-backed Weston/Xwayland, 1920x1080 borderless,
Compatibility/OpenGL3, Low scene detail, uncapped and VSync disabled. Native bilinear
scale stayed 75% (nominal 1440x810); DRS stayed off. Aircraft detail remained Balanced
because that is the policy/default result. Corrected controls were Simple trees and
ground, Static flags, Hard shadow softness, lens/rain/grime and impact effects Off,
and aircraft lighting VFX disabled. These are configured and loaded values;
individual rendered effects, internal drawable pixels and physical scanout were
not independently qualified.

Circuit statistics are callback intervals. Compare the baseline's single run
with the candidate's median and range of per-run statistics; do not pool frame
percentiles or infer an isolated setting effect. Baseline Stik remains exploratory
because its earlier Home draw evidence was incomplete. The other baseline cases
were complete under their original reducer. Shared workloads and instrumentation
also differ, so this is a descriptive comparison.

The [operational guide](../../../tools/godtest/PERFORMANCE_TOUR.md) owns reproduction,
profile semantics, host admission and post-stop evidence packaging. The private
HomeLab CT asset owns access and retained source paths; the local ProgramData
benchmark pointer locates raw archives without publishing workstation paths here.

## Results and remaining performance limits

The campaign ran **19:08:07–19:44:17 America/Bogota**, 2 December 2026. All nine
cases had valid streams, complete V1 coverage, complete v2 graphics receipts and
the actual native backend. Every application shut down normally with no reported
leaked objects. The suite admitted all three aircraft's repeat summaries after
checking source/import, engine, hardware, loaded preferences and phase identities.
All nine receipts were identical. Fixed 75% bilinear scaling and DRS off were
verified at the measured flight boundaries.

Values below are medians of three per-run circuit statistics; brackets show the
per-run range. Baseline values are single observations under the earlier workload.

| Aircraft | Earlier mean FPS | Corrected mean FPS | Corrected 1% low FPS | Corrected p95 / p99 ms |
| --- | ---: | ---: | ---: | ---: |
| Stik | 37.34 | 32.45 [31.72–32.81] | 19.99 [19.68–20.12] | 39.28 / 44.15 |
| Avanti | 27.54 | 28.86 [28.61–29.90] | 17.54 [17.18–17.88] | 47.50 / 52.46 |
| Corsair | 24.65 | 28.39 [28.24–28.77] | 17.60 [17.02–17.63] | 47.06 / 52.44 |

The correction makes the workload accurate; it does not establish a uniform FPS
gain. All measured circuit mean FPS values were below 60 FPS. Circuit samples
numbered 2,134–2,208 for Stik, 4,472–4,671 for Avanti and 3,859–3,929 for Corsair;
median durations were 67.31 / 156.27 / 136.63 seconds respectively.

Each circuit contained exactly one interval over 100 ms; maxima were
121.73–139.28 ms across the nine runs. The occurrences were repeatable within each
aircraft: approximately 13.733–13.758 seconds after circuit start for Stik,
17.129–17.194 for Avanti and 15.695–15.711 for Corsair. These are retained interval
locations, not a diagnosis of their cause. Intervals over 50 ms numbered 1–4,
61–131 and 79–106 per circuit respectively. Watcher stutter/stall totals cover
the whole post-arm route and must not be assigned to the circuit alone.

Phase-total simulation/wall ratios were 0.9983–0.9992. Supported one-second
windows still fell to 0.9147–0.9700, with maximum observed lag 0.2854 seconds and
one partial tail per circuit. Near-real-time phase averages therefore do not
establish a complete local pace pass.

## Temperatures, closure and primary evidence

There were 1,053 discrete host samples over the rendered campaign; the maximum
sample gap was 2.83 seconds. CPU package temperature was **62–77 °C**, mean
67.38 °C; NVMe composite was **32.85–42.85 °C**. No CPU throttle-counter increment,
selected kernel GPU error or thermal-guard activation was observed. Minimum
available host memory was 8.08 GiB. No independent iGPU temperature or GPU
thermal-throttle sensor was available.

The supplemental Intel series contains 2,122 whole-device samples: Render/3D busy
median approximately 100%, mean 90.95%. It includes Frigate and is not per-frame
OpenRC attribution. The built-in Intel utilization/timing gate remains unsupported.
Consequently the suite reports **valid / complete / not_qualified**, and exits 1;
that exit is not hidden or relabelled as hardware acceptance. The pacing targets
also remain unmet.

CT206 was returned to stopped, its temporary mount removed and normalized resource
configuration matched the original. Frigate was still running/healthy with the same
recorded start timestamp; Bitcoin was running. The thermal, Intel and campaign
writers were confirmed exited before final hashes. The full thermal file has
1,581 samples including preparation, post-campaign checks and cooldown.

The [compact measurement record](2026-12-02-megatron-automatic-profile-measurement.json)
retains per-run metrics, local pace coverage, the full graphics receipt, native
identities, thermal/GPU scope, closure and primary hashes. The raw archive is
17,724,755 bytes, SHA-256
`f6e640fb09436ea0ba743b4938c8fd090f7cbaaf58fb8ffac4197c123ba3b445`.
All **356 archived members**, including the manifest itself, were checked by size
and SHA-256; the downloaded copy was independently verified. Manifest SHA-256:
`1604aad651dc2f461578f6e8bd73bd6b3a7df4b60def70475eaff2173c843954`.
Source/import/engine ancestors remain on the host for revalidation at their original
logical mount; they are deliberately outside the raw archive. Preserve the earlier
archive and its original reducer alongside this distinct campaign.
