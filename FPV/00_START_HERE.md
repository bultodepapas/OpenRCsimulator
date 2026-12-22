# FPV research pack: index

This folder holds the research, specifications and source evidence written in November 2026, **before the FPV quad existed**. The quad now flies and races.

**For anything current, use the code and the [drone racing plan](../docs/plans/drone-racing.md).** It owns status, open work, budgets and release gates. FPV views on other vehicles are in [Universal FPV](../docs/plans/universal-fpv.md). If a file here disagrees with the code, the code is right.

Code and tests cite these files by number and section, such as "FPV/03 §2" or "SET-33-D". Several of those source files are hash-pinned, so **keep the file numbers, section numbers and case IDs**.

| File | Use it for | Cited by code |
| --- | --- | --- |
| [02 Contracts](02_ENGINEERING_CONTRACTS.md) | Session, recovery and race rules, planning decisions D-DR-A…J, and where the code differs from the proposal | §3, §4, §6, §8 |
| [03 Flight dynamics](03_FLIGHT_DYNAMICS_AND_RESEARCH.md) | Rates, allocation, momentum and shared-bus equations with worked numbers; motor, prop and frame sources | §1, §2, §4, §5, §6, §8 |
| [04 Camera, input, gates](04_FPV_RACING_INPUT_AND_PRESENTATION.md) | Camera pose and FOV, stick calibration, gate-crossing geometry, latency method | §1, §2, §3 |
| [05 Cases and open ideas](05_VALIDATION_AND_IMPLEMENTATION_BACKLOG.md) | Meaning of test IDs (TX, DATA, PHY, CTRL, RACE and others); ideas not built: practice, authoring, comparison and firmware studies | Case IDs |
| [06 Baseline audit](06_SOURCE_AUDIT_AND_EVIDENCE.md) | Executed evidence from the starting commit, with hashes | §E.4, §E.5 |
| [07 Settings evidence](07_BETAFLIGHT_INAV_SETTINGS_RESEARCH.md) | 34 Betaflight and INAV settings at pinned source, with what OpenRC does | SET-xx |
| [08 Settings import](08_SETTINGS_SCHEMA_IMPORT_AND_TESTS.md) | Import rules and the open rates/settings screen | §5 |
| [09 Settings audit](09_SETTINGS_EVIDENCE_AND_REFERENCE_PROBE.md) | Source hashes and the throttle-lookup probe behind 07 | |
| [10 Simulator approaches](10_FPV_SIMULATOR_APPROACHES.md) | 28 product patterns and the OpenRC position on each | |
| [12 Simulator ledger](12_SIMULATOR_EVIDENCE_LEDGER.md) | Products, 23 user threads and source links behind 10 | |
| [13 Open-source projects](13_OPEN_SOURCE_FPV_AND_DRONE_APPROACHES.md) | 25 projects and what could be reused | |
| [15 Open-source ledger](15_OPEN_SOURCE_LICENSE_SOURCE_AND_USER_EVIDENCE.md) | Commits, licenses, rights limits and user reports behind 13 | |

Files 01, 11 and 14 were merged: 01 into 02, and 11 and 14 into 05 and 13. The numbers stay unused.

`ION_R5.blend` is the owner-supplied source model of the quad's default visual. See its [intake record](../research/drone-racing/DR-29/ION_R5.md) before moving or changing it.

The original, longer texts are in Git: `git show 598db79d0:FPV/<file>`.
