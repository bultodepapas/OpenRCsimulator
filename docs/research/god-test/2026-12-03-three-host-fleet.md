# GOD-10 · Three-host vehicle run, 3 December 2026

Megatron, Uranio and ANGEL each received the same 15 vehicle scenarios at commit `7e83f4d545f63861026882ebc95fd49bd50dee9d`, using Godot `4.8.beta2.official.cafc17a19`. The [attempt ledger](2026-12-03-three-host-attempts.csv) records the vehicle, scenario, execution, coverage, eligibility and SHA-256 of the original God Test report for every attempt.

All 45 host/vehicle pairs completed their scripted route. The first pass produced 27 eligible results. After repeats, 44 pairs had a completed route, valid data and full coverage. The ledger retains all 63 vehicle attempts. The separate ANGEL sizing control brings the total to 64 God Test runs.

| Host | First-pass approvals | Approvals after repeats | Vehicle attempts |
| --- | ---: | ---: | ---: |
| Megatron | 12/15 | 14/15 | 18 |
| Uranio | 15/15 | 15/15 | 15 |
| ANGEL | 0/15 | 15/15 | 30 |

The [frame-time analysis](2026-12-03-three-host-frame-times.md) locates sustained slow motion in the cars, intermittent circuit hitches on Uranio, render costs on the UHD 630 and M1, and delays before the player gets control.

## Workload

`godtest fleet` exercised ten fixed-wing models through airborne recovery, a right circuit, pause and return to Home. `godtest campaign helicopter-hover drone-hover bisonte-drive nitro-drive blimp-cruise` exercised two stationary hovers, two drives with braking and a low-speed airship cruise. Each host ran one vehicle at a time. The three hosts ran concurrently. UTC samples place all three Godot processes in their vehicle cases between 13:58:41.166 and 14:00:06.505, with the Extra 300S on Megatron, Mustang on Uranio and electric Stik on ANGEL.

All three original runs requested a borderless window with VSync disabled and a 60 FPS limit. Megatron and Uranio requested 1920×1080. ANGEL requested the 2560×1600 physical panel resolution, with a subsequent 1920×1080 windowed run. The Linux hosts used OpenGL Compatibility on the Intel UHD 630 and Forward+ Vulkan on the GeForce RTX 3060 Ti. The M1 used Forward+ Metal. Use the [God Test launcher](../../../tools/godtest/README.md#commands) at the recorded revision to expand the plans with `--dry-run` or repeat them with a fresh `--out` directory.

## Repeat attempts

Megatron completed all 15 original routes. The initial Home phase (`0-2-home`, before flight loading) had insufficient raw drawing evidence on both Stik variants and the Turbo Lumber. The other 12 passed on their first attempt. A single repetition per affected vehicle used the same requested manifest and frozen inputs. Both Stik variants passed. Turbo Lumber completed its circuit again and retained the same partial-coverage verdict. Each initial Home sample contained one frame and zero draw intervals for this aircraft.

On ANGEL all 15 original routes completed with full phase coverage. Each report marked the data ineligible because the borderless window measured 2880×1800. A separate control run at 1920×1080 in windowed mode matched the requested dimensions and passed. The ten aircraft and five activity scenarios then all passed in that mode. Native-panel borderless output remains unverified.

## Maneuver evidence on Uranio

All 15 scenarios completed with valid data, full coverage and the `gdscript_reference` physics backend. The X-Cell helicopter and FPV5 drone each held position for 5.00 simulated seconds. Their maximum horizontal drifts were 0.805 m and 0.0013 m respectively. The Bisonte advanced 9.07 m and the nitro car advanced 4.34 m. Both measured 0.28 m/s after braking. The airship advanced 6.94 m with a minimum clearance of 5.38 m. These measurements describe the scripted runs in the simulator.

All three hosts used the GDScript reference physics backend. Linux rendered to GPU-backed virtual desktops. Native-kernel behavior, physical display presentation on Linux and repeatable frame-rate targets require separate evidence.

## Retained evidence

The local evidence collection is named `three-host-20261203-a`. Its `README.md` links each vehicle to a case report. The file `summary/matrix.json` includes every attempt, phase metrics and process timestamps. The host directories retain requested and resolved manifests, runtime reports, engine logs, events, trajectories and frame samples. `summary/archives.sha256` identifies the compressed packages. Match a ledger row to an extracted `report.json` by SHA-256.
