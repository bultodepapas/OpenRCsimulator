# Intel UHD 630 performance tour, 2 December 2026

Owner: GOD-12/GOD-13 performance screen; consumes the Intel graphics investigation.
Source `883fc6e767103fec4fe7c4ac47115a292c0b8879`, clean `main` at preparation.
One three-aircraft pass ran from 17:57:09 to 18:09:48 America/Bogota.

All three experimental circuits and menu routes completed with actual native physics,
clean application shutdown, no crash and no reported leaked objects. Performance is
below the 60 FPS screen target, with observed callback-interval spikes. This is an exploratory
engine measurement on a shared host; the suite is **partial / not qualified**, not a
successful hardware acceptance campaign.

## Configuration and evidence

- Benchmark CT 206: Debian 13, six allocated CPUs, 8 GiB RAM; physical i5-10500 and
  Intel UHD Graphics 630 (CML GT2), kernel `7.0.14-31-pve`, Mesa `25.0.7-2+deb13u1`.
- GPU-backed Weston/Xwayland virtual output, X11, 1920x1080 borderless; Compatibility /
  OpenGL 3. Automatic/Low selected 75% reconstruction scale, nominally **1440x810**
  internal 3D pixels, MSAA off. VSync disabled, uncapped. Physical monitor presentation
  and actual internal drawable pixels were not measured.
- Club Field, day, calm, clear, pilot camera, airborne circuit, one repeat. This is
  the implemented V1 tour; takeoff, landing and the planned scenic/crash revision
  were not exercised. Audio used Dummy, with mixing active and the private profile muted.
- Frigate remained running and healthy. Other CPU/I/O guest workloads remained
  active. This records the shared machine's condition, not an isolated
  OpenRC GPU-capacity comparison. No service, power policy or graphics driver was changed.
- Fresh application processes, prepared imports and unknown OS/driver cache state.
  Source preparation and native verification precede the measured campaign.

### Effective graphics preferences checked against the raw runtime records

All three `runtime.json` files have identical `identity.effective_display`
preferences. The requested `automatic` mode and Low scene detail did not mean
every independent graphics control was at its minimum:

| Control | Recorded effective preference |
| --- | --- |
| Renderer / driver | Compatibility / OpenGL 3 |
| Output / window | 1920x1080 / borderless |
| Reconstruction / scale | Native bilinear / fixed 75%; nominal 1440x810 internal 3D |
| Dynamic resolution | Off (`dynamic_resolution_fps=0`) |
| Scene / aircraft detail | Low / Balanced |
| Independent tree / ground detail | Full / Full |
| MSAA | Off |
| Shadows | Projected, Low, Near; cloud shadow Off; softness Auto |
| Birds / runway meadow | Off / Off |
| Aircraft lighting / VFX | Low / enabled |
| Lens effects | Auto; grime and rain preferences enabled; clear sky was selected |
| Flag animation / impact effects | Auto / Curtain |
| VSync / FPS cap | Disabled / uncapped (`max_fps=0`) |
| Camera | Pilot, 50 degree FOV, auto zoom Off |

In the measured source, `_apply_automatic_graphics()` copies only keys in
`DisplayPreferences.GPU_MANAGED_KEYS`. This omits independent tree/ground detail
and several lens/VFX/animation preferences from the policy's
`LIGHTWEIGHT_SETTINGS`, retaining their ordinary defaults. Therefore these FPS
results do not measure either all-minimum graphics or the full lightweight policy
bundle. The [correction and three-repeat rerun](2026-12-02-megatron-automatic-profile-fix.md)
are recorded separately; these records retain the settings actually used.
Reflex was requested in preferences but reported
unsupported on this Intel adapter; it was not active. The early diagnostic
reconstruction snapshot contains project defaults before settings application;
it does not establish the settings of a rendered interval.

The [compact measurement record](2026-12-02-megatron-measurement.json) retains phase
statistics, draw/stream integrity, backend identities, monitoring limitations,
temperatures, main-loop splits and raw-artifact hashes. Raw frames, events, engine
logs, watcher incidents, thermal samples, Intel GPU samples and native qualification
inputs are retained outside Git in `evidence.tar.gz`, SHA-256
`9071d3e50ec9b5cb5731379f13908f198877d2c374582e46a221069d6fbf2405`.
Raw-artifact hashes were finalized after the observers stopped; the complete
543-sample thermal file, including cooldown, is bound by its post-stop hash.
The source/import snapshots and exact engine remain on the benchmark host for
revalidation; their original absolute paths must be restored before using the reducer.

The official Godot `4.8.beta2.official.cafc17a19` executable was verified by
`app/get-godot.sh`: SHA-256
`34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564`.
The native library was reused from [CI run 46905027884](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46905027884),
artifact `15621606425`, after archive-hash verification and the current installer's
complete source/engine/oracle checks. Physics and native qualification inputs were
unchanged from that artifact's `0ff97cdaf3e5cac18d2cd47ec31c8556c12b8b49` source.
The current-source native stage/session/replay checks passed **104 / 348 / 249**
checks respectively, each with its required native-success marker. This does not
claim that the overall CI workflow passed.

## Preparation and artifact pitfalls

- The documented Linux SSH alias addressed a stopped development VM. The usable
  GPU workload was a different, initially stopped benchmark container on the
  physical parent. The private HomeLab CT asset record now owns that distinction,
  retained paths and teardown/revalidation procedure.
- A nested PowerShell/SSH/`bash -c` command lost its intended guest-shell
  boundaries, so later commands ran in the parent shell. The corrected route
  encoded a reviewed UTF-8/LF script for one remote Bash and explicitly invoked
  the guest shell, checking `hostname`/`pwd` inside it. The
  [Linux transport guide](../../tools/linux-ssh.md#powershell-remote-scripts)
  retains that pattern. An interrupted excessive asset fetch was reconciled and
  stopped before preparing the bounded sparse checkout; no application test was
  duplicated. Native installation also needed `research/native-slipstream/`,
  not only the kernel directory.
- The first thermal digest bound 522 complete lines while the observer still
  appended cooldown samples. The retained file contained 543 lines. Campaign
  values were unchanged, but its manifest was wrong until the observer stopped
  and all archived-member hashes were recalculated. Final packaging verified
  **45 member hashes**, including a separate teardown receipt. The
  [collection procedure](../../../tools/godtest/PERFORMANCE_TOUR.md#linux-thermal-and-supplemental-intel-observations)
  now requires that order.

## Circuit results

These are callback interval statistics, not presented-frame measurements. The
Stik row remains exploratory because its earlier Home phase made that case ineligible;
its flight stream and the other two case streams passed integrity checks. Every
circuit interval had valid main-loop split observations and positive drawing.

| Aircraft | Circuit seconds | Mean FPS | 1% low FPS | p95 / p99 ms | Worst ms | Frames >50 / >100 ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ugly Stik | 67.34 | 37.34 | 19.79 | 39.54 / 45.33 | 116.56 | 5 / 1 |
| Avanti jet | 156.67 | 27.54 | 16.89 | 51.05 / 55.58 | 137.70 | 276 / 1 |
| Corsair | 137.23 | 24.65 | 16.51 | 52.28 / 57.05 | 121.89 | 308 / 1 |

All miss the flight targets p95 <=18 ms and p99 <=25 ms. The 1% tails contain
25 / 43 / 33 frames. Different circuit durations and adaptive aircraft paths
prevent treating the raw hitch counts as matched comparisons.

Simulation/wall ratios over the complete circuits were **0.9989 / 0.9961 / 0.9942**.
The worst supported one-second local ratios were **0.9344 / 0.9118 / 0.9261**;
maximum observed accumulated lag was **0.086 / 0.625 / 0.812 s**. Thus a nearly
real-time phase average still hides short slowdowns. The local pace screen targets
were missed; this is not an unconditional real-time pass.

## Startup, loading and menus

| Aircraft | Startup seconds / worst frame | Flight loading seconds / worst frame |
| --- | ---: | ---: |
| Ugly Stik | 22.83 / 7.87 s | 12.74 / 3.33 s |
| Avanti jet | 19.34 / 3.79 s | 7.03 / 1.07 s |
| Corsair | 18.90 / 3.62 s | 8.93 / 1.07 s |

Settings/Controls phases contained worst intervals of **137-321 ms**. Their
approximately seven-second phase durations include intentional menu dwell and
resumed flight; they are not seven-second click-response times. The watcher also
records overall relative stutters and stalls, including transitions; those counts
must not be presented as circuit-only events.

## Resource and thermal observations

The separate host observer collected 365 thermal samples during the campaign,
normally every two seconds, with a maximum inter-sample gap of 2.63 s. It was also
active during preparation and cleanup: 543 samples in total. Sensors were discovered
by driver and label rather than assuming permanent hwmon numbering.

- CPU package: **60-76 C**, mean **66.52 C**; hottest core **76 C**. All per-CPU
  thermal throttle counters stayed zero. No new GPU hang, reset or selected kernel
  error appeared in the post-run journal query.
- NVMe composite: **35.85-42.85 C**. One Dell fan counter reported **817-821 rpm**;
  this does not verify every cooling device. No separately identified iGPU temperature
  channel was exposed; CPU package temperature is not a GPU temperature measurement.
- The temporary observer would stop only the dedicated test CT at 84 C, a new
  throttle event, a detected GPU failure, all coretemp inputs unavailable or host available
  memory below 2 GiB. It never triggered. The 84 C limit was a conservative test
  stop condition, informed by the exposed coretemp Tcontrol value, not a new BIOS setting.
- Device-wide `intel_gpu_top`: **742 samples**, Render/3D median approximately
  **100%**, mean **80.60%**; median observed GPU frequency **1148 MHz**. Frigate
  contributes to device-wide work; these are not per-game utilization readings.
- Host available memory stayed **7.83-11.58 GiB** during the campaign. Swap use
  increased by **654 MiB** over that interval, with other guests and source/cache
  activity present. Neither that increase nor available memory alone proves or
  excludes transient memory-related stalls.

The offline main-loop split puts the typical render segment at **18.04 / 26.42 /
28.87 ms**, against **3.62 / 5.42 / 6.76 ms** for physics callbacks per frame.
Render is also the largest extra segment in frames above 33.3 ms. That segment
includes CPU recording and GPU/driver waits; it is not a GPU-only duration.
Together with sustained GPU occupancy this supports graphics capacity as the
leading bottleneck hypothesis in this shared configuration. It does not isolate
Frigate's cost or establish the exact cause of each hitch. No CPU core/package
thermal-monitor throttling events were recorded; GPU thermal throttling was not
measured. Earlier thermal incidents remain separate.

For sensor interpretation see the Linux [coretemp](https://docs.kernel.org/hwmon/coretemp.html)
and [thermal throttle counter](https://docs.kernel.org/admin-guide/thermal/intel_thermal_throttle.html)
contracts. Discrete readings can miss short peaks.

## Tool verdict and next evidence

The command exited **1**. All applications completed normally, but the suite is
ineligible/partial because Stik's `0-3-home` phase lacked complete raw draw evidence.
Avanti and Corsair have valid data and complete route coverage. The built-in GPU
sampler does not support Intel utilization, leaving its monitoring verdict incomplete
for all cases. The supplemental Intel recording does not override that formal verdict.

The measurement establishes sub-60-FPS rendering and stutter under the recorded
conditions. A three-repeat campaign, a physical display/input review, matched
Frigate-on/off controls with owner-authorized service handling, and actual
render-scale/pixel comparisons remain separate evidence. Prioritize the render
path and the long startup/loading intervals; preserve the fixed physics clock.

Reproduce through the [performance-tour guide](../../../tools/godtest/PERFORMANCE_TOUR.md),
retaining the source/engine/native receipts and the host's admission rules. On a
genuinely unenrolled equivalent benchmark host, with an owned GPU compositor:

```sh
python3 tools/godtest/godtest.py performance-tour --repeats 1 \
  --graphics automatic --scene-detail low --resolution 1920x1080 \
  --window-mode borderless --rendering-method gl_compatibility \
  --rendering-driver opengl3 --godot <verified-pinned-editor> --out <fresh-directory>
python3 tools/godtest/frame_phases.py <suite-directory> --phase runway_circuit --json
```

CT 206 was returned to stopped, its temporary host-backed mount was removed,
and the campaign, GPU and thermal supervisors exited. Resources and mount settings
match the initial configuration; Proxmox added its normal runtime `meta` entry.
Frigate stayed healthy. No game source or saved player settings were changed.
