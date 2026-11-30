# Independent source refresh for the Extra 300 EP

Main advanced seven commits and 102 changed paths from measured `d2203ae6201db9bfaed8649d77181bb6d54869f0` to inspected `966793df6077df97f228bcbe0820676eb6773c37`. The original tree timing, off-origin example and four-material fixture retain their measured source. The newly integrated `extra-300-electric` has its own generated GLB, airframe, bindings and Workshop route. Its generator supplies alpha-blend fallbacks for the canopy and instruments. The aircraft owner documents a 1920 × 1080 Compatibility studio capture and a capped Windows 5900X / RTX 3090 close-up with 1,799 frames in 30.02 s, p50 16.66 ms, p95 22.29 ms and p99 29.65 ms. The close-up is a single reported configuration with no paired change in geometry. The earlier raw-source material observation cannot diagnose this generated aircraft. [Current aircraft record](https://github.com/bultodepapas/OpenRCsimulator/blob/966793df6077df97f228bcbe0820676eb6773c37/research/extra-300-electric/README.md) · [Source comparison](https://github.com/bultodepapas/OpenRCsimulator/compare/d2203ae6201db9bfaed8649d77181bb6d54869f0...966793df6077df97f228bcbe0820676eb6773c37)

## What the publication rebind establishes

The committed receipt compares `9b6f00d0a3f425a933d96b8423a724c33ec2311f` with `b302b701b5b0597b746f3da15b473978402135be`. The changed pin is `physics/wheel_profiles.gd`. Rehashing the source files at the inspected main reproduces the wheel pin `d46e2f0d7138e210050dfccb16dcbbc7dbc1f575b37875bc0e6b4898244e6e32`, the normalized fixture `f9cd2c8793e0661cfa7b6b5c2c3ff2ad353d80432e62d7baef388bffc4c3359a` and receipt `ede95f38ca310911e81e99597c2044304c618851274d229ec3f5eaf7911a7f19`. The separate companion rebind records nine Ugly Stik tapes of 2,881 rows each with identical before/after CSV hashes. Its stated scope is candidate parity on those tapes. [Publication receipt](https://github.com/bultodepapas/OpenRCsimulator/blob/966793df6077df97f228bcbe0820676eb6773c37/docs/research/release-readiness/PT1-CI-00/publication-rebind-2026-11-30-extra300.json) · [Evidence index](https://github.com/bultodepapas/OpenRCsimulator/blob/966793df6077df97f228bcbe0820676eb6773c37/docs/research/release-readiness/PT1-CI-00/publication-rebind-2026-11-30-extra300-evidence.json) · [AFC-02 record](https://github.com/bultodepapas/OpenRCsimulator/blob/966793df6077df97f228bcbe0820676eb6773c37/docs/research/ai-companions/AFC-02/rebinds/2026-11-30-7a45bfc7-to-402067d2.json)

| Hosted archive checked offline | ID | Bytes | SHA-256 |
| --- | ---: | ---: | --- |
| New accepted Linux | 15400866082 | 3,967,114 | `eb227f0dbce4bdbb18f5eccfbf8e952dd455674fafaf6d19b98caaba8244d023` |
| New rejected Windows | 15401561128 | 3,967,385 | `f2e9f397032cf6a5949b459889f64ceb76129605e5430b60beb0d81d9d0a4cc2` |
| Prior accepted Windows, retained in the source tree | 15303125934 | 3,869,085 | `4b2e1ded3dfeb48e3cf272e851f9ef4a20a7d60339241f06ade472a3733f9cb3` |
| Prior rejected Windows, retained in the source tree | 15300146244 | 3,869,090 | `b01f08bff7af0185515ba49ebdc1599b2221c4b2b9c825682d0d43c58ca55e72` |

All four ZIPs have 25 unique members and pass CRC. Each archive's baseline shaft/weather captures equal its own candidate byte for byte. The new hosted Windows shaft/weather captures exactly reproduce the earlier rejected cohort. Comparing against the previously accepted Windows archive gives identical event frames in all six cases and exact shaft, calm, cool-dense and gusty checkpoints. Only turbulent ticks 9–24 differ. An independent Godot Variant decode recovers **52 differing floating-point leaves**. The path counts are 9 in `simulation.state.10`, 16 in `state.11`, 9 in `previous.10`, 15 in `previous.11` and 3 in `last_loads.5`. The data establish the difference and its recurrence. Its cause is unresolved.

All four accepted Linux capture, engine-log and checked-report hashes match the committed receipt. The four new local-Windows capture and log hashes also match bytes available in the earlier accepted public Windows archive. The local checked reports have different hashes and the new local archive is kept on the owner's Windows host. This audit did not access that host or rerun its collection. The receipt records 214 shaft and 313 weather checks after promotion.

Hosted collection attempt 1 on the verification branch at `b302b701` passed both collection jobs. Semantic comparison subsequently rejected its Windows cohort. Attempt 2 was cancelled, which affects the overview for the combined workflow. At first inspection the separate integrated run on exact new main was in progress, although the telemetry, portable GOD TEST, MetalFX source-control and Windows test-queue workflows had passed. Linux and Windows native CI explicitly request `--require-native` and `EXTRA_NATIVE_OK` for the EP test. The existence of those commands alone establishes its configured coverage. [Collection attempt 1](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46462131120/attempts/1) · [Attempt 2](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46462131120/attempts/2) · [Exact-main integrated CI](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46472007555) · [Current workflow](https://github.com/bultodepapas/OpenRCsimulator/blob/966793df6077df97f228bcbe0820676eb6773c37/.github/workflows/ci.yml)

## Offline reproduction

Use the exact newer checkout and the two new hosted archives, named by numeric artifact ID with a `.zip` suffix. The checker locates the prior archives in the checkout's earlier publication evidence directory. An archive directory holding all four is also accepted. Pass the retained independent scenery decoder verbatim.

```sh
python3 verify_publication_archives.py /path/to/966793df-checkout /path/to/archives \
  --variant-reader /path/to/verify_scenery_independently.py \
  --report /tmp/publication-independent.json
```

The [machine-readable validation](../../../research/native-concurrency-2026-11-30/current-main/current-main-independent.json) and [offline verifier](../../../research/native-concurrency-2026-11-30/current-main/verify_publication_archives.py) are retained alongside the two new original archives. This review used only existing sources and captured bytes.
