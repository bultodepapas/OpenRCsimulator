# DT-MAC-04n-R1: Mac native default after the DR-19e collision world (2026-11-18)

The [Apple plan](../../../plans/apple-silicon-performance.md#dt-mac-04n-r1--keep-the-mac-native-default-after-world-changes)
owns the procedure and remaining scope. This page records the evidence.

## Symptom

DR-19e (`3c91936ab`) changed only `app/scenery/collision_world.gd`: round-bale
core boxes and a stepped pit-shelter roof. `app/sim/native_macos_domain.gd` still
pinned the old world (`ea0bdec4…`, 6,092 proxies). Every ordinary macOS ARM64
flight was refused with "collision world differs from the screened stock context"
and ran the reference evaluator. The required `native-kernel-macos` job failed
"stock collision identity and proxy count match the screened world".

## Measured identities

The identity hashes trigonometric results, so it is platform-specific. The
proxy count and the portable fingerprint are not.

| World | Platform | Identity | Proxies | Source |
| --- | --- | --- | ---: | --- |
| Before DR-19e | macOS ARM64, physical M1 | `ea0bdec4c9ae6307…` | 6,092 | [AFC-02 Mac route record](../../ai-companions/AFC-02/rebinds/2026-11-13-main-macos-route-behavior.json) |
| Before DR-19e | macOS ARM64, hosted virtual M1 | `ea0bdec4c9ae6307…` | 6,092 | CI run 44170648090 at `a986b99ca`, `domain-guard.log` |
| Before DR-19e | Windows x86_64 | `8c49e45696cbd0c1…` | 6,092 | Local probe of `3c91936ab^` builder |
| Current | macOS ARM64, hosted virtual M1 | `4077c4fd3e1d78ef8bb2d612c7206bc397c06df8261b69c3d6b3ca23a8e12d55` | 6,139 | CI run 44394589553 at `3ab7ffd40` |
| Current | Windows x86_64 | `6a958e685bebc70b…` | 6,139 | Local probe, official 4.8-beta2 |
| Current | Linux x86_64 | `4c71cacccb1dee71…` | 6,139 | WSL, official 4.8-beta2 |

The hosted virtual M1 (`Apple M1 (Virtual)`, `VirtualMac2,1`) reproduced the
physical M1 value before DR-19e, so its current value is the renewed pin. No
application file that feeds the collision world changed between `3ab7ffd40`
and the candidate.

The portable fingerprint `2cfce9a5108d593b…` was identical on Windows and Linux.
It quantizes lengths in steps of 1000·π/3 per metre (about 0.95 mm). Decimal and
power-of-two steps put exact authored values on rounding edges: 121 values at
1 mm and 64 at 1/1024 m. With the irrational step, no value lies within 1e-12
(relative) of an edge.

## Local verification (Windows, official 4.8-beta2)

- `test_native_macos_domain_world.gd`: 9 checks, 0 failures. With the old pins it
  fails "6139 != 6092" and the fingerprint check, which is the regression witness.
- `test_ui_pause_physics.gd`: 11/0. `test_ui_pause.gd`: all checks pass, including
  the real flight's physics line. `test_ui_language.gd`: all catalog checks pass.
- `test_macos_diagnostics.py`: 13 tests; `test_ci_macos.py` with
  `test_ci_macos_selection.py`: 11 tests.

## Companion admission

- Solver: all nine retained tapes replayed byte-identically (2,881 rows each);
  pin `90499aa6` → `8cdbbf8b`,
  [receipt](../../ai-companions/AFC-02/rebinds/2026-11-18-90499aa6-to-8cdbbf8b.json).
- Behavior manifest: the telemetry commit `1c9199b5a` had changed the pinned
  `app/app_root.gd` without renewal, so `test_companions_profiles.gd` refused both
  profiles. Its 188 lines touch no companion code; only that hash was renewed.
  Profiles 95/0, behavior manifest 39/0, airspace 48/0, external rejection 63/0.

## Local Windows native install

The domain file is a mirrored native source, so the edit made this workstation's
install stale. The rebuilt DLL (`5c64d4e7…`) passed all 18 positive gates, the
mutant failed as required, and the installed receipt binds the new domain bytes.
`test_native_session.gd`: 343 checks, 0 failures, native verdict pass.

## Hosted Mac CI

`native-macos.yml` dispatched on `7dbc30243` (run 44410231374, `Apple M1 (Virtual)`,
`VirtualMac2,1`) passed every step of `ci_macos.py`:

- Domain guard: 72 checks; the stock profile measured `4077c4fd…`, 6,139 proxies.
- Oracle roster, mutant, FPCR control, install, and installed stage, lifecycle
  and replay qualification.
- New `installed-default-route`: `MACOS_DEFAULT_ROUTE verdict=pass checks=74`,
  checked report `ok`, zero errors and warnings. The ordinary Quick Flight logged
  `requested: native`, `backend: native`, binary `ee7c6126e629f535…`, with no
  refusal reason. Its `--alt=31` control stayed on the reference evaluator with
  "custom spawn is outside the screened stock scope".

This is source-editor evidence on a hosted virtual M1. It does not qualify a
package, the fleet, performance or physical hardware.

## Main CI

Run 44420818679 on `f7b348e40` repeated the Mac job with success, and the Linux
unit roster passed `test_native_macos_domain_world.gd` (9/0, fingerprint
`2cfce9a5…`), `test_ui_pause_physics.gd` (11/0), `test_ui_pause.gd`,
`test_ui_pause_responsive.gd` (1,857), `test_ui_language.gd` and
`test_companions_profiles.gd` (95/0). The run's two failures predate this
change: the H6 guard's bare `pow(` in `app/physics/event_step.gd` (`793f76ccc`)
and the telemetry Settings overflow in `test_ui_modal_responsive.gd`, fixed by
`2c8d768fb`.

## November physical coverage

On November 18, Ángel was running another rendered campaign and Ángela had 1.4 GiB free. The hosted result above is the evidence for that historical world.

## December 12 · Club pilot bays

The new Club scenery kept 6,139 collision proxies and changed the stock geometry. A regular Home flight on Ángel requested native physics and fell back to reference. The physical M1 guard rejected the old ARM64 identity and portable fingerprint. The hosted M1 independently measured the same revised world. Both pins now identify that world. The existing custom-start, field, lake, data, trim and replay checks still apply. [Original Home flight](../../ai-companions/AFC-00-R1/2026-12-12/angel-metal.md) · [Hosted regression witness](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48983854947/job/150664684086)

The new ARM64 identity is `0310f7eb2388dd3ac01ced1beb7b2247552f4f2c5c8696508cff6acf22672974`. The portable geometry fingerprint is `9c3d0edec0697d22f59855c1881b5d4fc3e3150642daa99ad0080dbfa1c9f499`. The renewed guard passed 10 checks on Ángel and nine on Linux. The nine retained companion tapes reproduced all 2,881 rows per tape on both sides. [Companion solver receipt](../../ai-companions/AFC-02/rebinds/2026-12-12-030cca40-to-67e66b68.json)

The Linux fleet test also pins the live configuration at eight refused runway starts. Changing only the Club scenery on a disposable control reproduced the eight previous proofs byte for byte. The revised proof keeps the precise refusal and requires both backend requests to supply their expected owners. The updated policy passed all 638 checks using a matching local native installation, including the runtime-domain and forgery controls. [Fleet evidence and reproduction](../NK-3/fleet-collision-world-2026-12-12/README.md)

On the physical M1, the hosted macOS 27.0.1 install correctly refused the different OS build. Ángel compiled and qualified its own Apple Silicon library on macOS 27.2.1 (26B131), using the pinned editor, Apple Clang 21.0.0 and SDK 27.2. Its 18 oracle records included the deliberately incorrect library. The domain guard passed 307 checks. The installed stage, lifecycle, replay and ordinary default-route checks all passed, including 76 checks for default selection and fallback.

With that installation on the merged game source, Home → Fly → Home selected native automatically for the stock Ugly Stik. Its first drawn flight frame observed simulation tick 15. The 2880×1800 Mobile Metal window used CoreAudio and VSync and released all tracked audio on return. A fresh first-use profile was necessary for the Home fixture. An earlier occupied private test profile was rejected before flight. The stock F4U Corsair also selected native at its calm airborne start with ideal battery and 0.5 trim. Four accepted ticks advanced the native context counter four times and the native stage counter 16 times. [Physical receipts and effective backends](2026-12-12-physical-m1.json)

Hosted Linux, Windows and macOS ARM64 native kernel jobs passed the qualification source used on Ángel. [Linux native kernel](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/49001120819/job/150719486440) · [Windows native kernel](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/49001120819/job/150719486473) · [Hosted Mac source qualification](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/49001120819/job/150719486658)

The automatic Mac selection applies to a source install with a matching editor, library, OS and screened flight. Generic macOS exports use reference physics. The candidate's separate Windows RC geometry check reproduced the baseline's 1,530 failures in 16,422 comparisons and the release-build job was skipped. Native kernel qualification and public package publication have separate gates. [Mac distribution routes](../../../../research/native-kernel/README.md#experimental-macos-arm64) · [Baseline Windows geometry](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/48983854947/job/150664683854) · [Candidate Windows geometry](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/49001120819/job/150719486531)

## Rendered solo flight on Ángel

The control reproduced the previous default. The stock-world check declined native and the Ugly Stik flew using GDScript. The renewed build automatically selected its verified native stage. Both used the same Club scenery, pilot camera, neutral controls, medium detail, Mobile Metal, Safe render thread, CoreAudio and 60 Hz VSync. Each fresh process flew straight from the same airborne start for 30 seconds before the 120-second observation. The aircraft continued beyond the field. The fullscreen window reported 2880×1800 on the built-in 2560×1600 panel. Physical drawable size and internal 3D resolution were unavailable.

| Power | Eligible pairs | Step (µs) | Process CPU (s/s) | Mean FPS | Frame p95 (ms) | Frame p99 (ms) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| AC Power | 2 | 804.5 → 227.2 | 0.567 → 0.578 | 59.97 → 59.99 | 17.16 → 17.32 | 17.36 → 17.68 |
| Battery Power | 1 | 780.4 → 231.7 | 0.557 → 0.583 | 59.93 → 59.93 | 17.13 → 17.41 | 17.36 → 18.64 |

Values are medians across eligible flights in each arm, shown as previous → renewed. On AC the median paired change was -71.8% for the timed portion of a physics tick and +2.0% for whole-process CPU. The tick measurement samples the simulator’s smoothed wall time once per frame and ends before publication and signal delivery. Process CPU uses user plus system time from the checked sampler, aligned inside the measured interval. Both arms averaged about 60 FPS. The results support restoring the qualified solo backend. A higher frame rate, battery-life gain and sustained thermal behavior require separate evidence.

Pairs alternated AB and BA. Pair 02 was excluded because the candidate switched from battery to AC and the reference lost active flight. Both flights of pair 05 lost focus. The first flight of supplemental pair 06 also lost focus and its second arm was retired when the Club geometry changed. Two AC pairs and one battery pair passed the capture checks. This is below the five-pair screen for either power source. On AC the median of the per-run sampled peak RSS values was 426.6 → 408.6 MiB. Median in-flight RSS was 257.4 → 264.4 MiB. Host swap was already in use. These observations cover the scored window and include the frame and resource observers. [Per-flight measurements, exclusions, settings and capture hashes](2026-12-12-solo-frames.json)

To repeat, use the [checked rendered fixture](../../../../research/ai-companions/native_performance_probe.gd) in two fresh source installations with their own verified binaries and matching source identities. Compare the previous stock guard and the renewed one on the same Club field. Use CoreAudio, fullscreen Mobile Metal, Safe render thread and the default VSync. Pass `--quick-flight --start=airborne --companions=0 --companions-seed=20261020 --warmup=30 --t=120 --scene_detail=medium`, supply fresh fixture/frame output paths, and leave backend selection automatic. Use the [capture assessor](../../../../research/ai-companions/native_performance_report.py) with count zero, the checked report and the observed player backend on each arm.
