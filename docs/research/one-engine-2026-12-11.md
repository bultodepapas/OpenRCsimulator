# ONE-0 · Runtime inventory and branch reconciliation

**11 December 2026.** [Delivery plan](../plans/one-engine.md) · [Qualification](../plans/one-engine-qualification.md) · [Source tree](https://github.com/bultodepapas/OpenRCsimulator/tree/54cab7a4a09c31fd324dba1319e0da0c432448b9)

The first branch search returned 73 heads. The initial source inspection used `f30afb01`. Two main commits arrived during review, covering ray tracing and liveries. The publication base is `54cab7a4a09c31fd324dba1319e0da0c432448b9`. Repeating the inventory added two scanned scripts and changed no other measurement. All comparisons below use pinned tips against that publication base.

## Branch decisions

Ahead and behind count commits on each side of the merge base. They do not prove that a particular behavior is missing. GitHub PRs 16, 18 and 27 were open drafts at inspection. Historical pass counts, timings and binary receipts stay attached to their original commits.

| Branch and inspected material | Ahead / behind | Decision for ONE |
| --- | ---: | --- |
| [audit/vehicle-system-unification-2026-11-22](https://github.com/bultodepapas/OpenRCsimulator/blob/e26d5d92aa9b05fa062b49e0f6a6941617beb55e/docs/plans/vehicle-runtime-consolidation.md) · `e26d5d92` · [PR 27](https://github.com/bultodepapas/OpenRCsimulator/pull/27) | 19 / 230 | Port three extractions individually. Retain the [source audit](https://github.com/bultodepapas/OpenRCsimulator/blob/e26d5d92aa9b05fa062b49e0f6a6941617beb55e/docs/research/vehicle-system-unification-2026-11-22.md), [branch tests](https://github.com/bultodepapas/OpenRCsimulator/blob/e26d5d92aa9b05fa062b49e0f6a6941617beb55e/docs/research/vehicle-runtime-consolidation-2026-11-28/README.md) and forty control cases. Keep the adopted ONE schedule. The branch diff has 43 files including CI and companion evidence. |
| [audit/game-controls-2026-11-21](https://github.com/bultodepapas/OpenRCsimulator/blob/3095afd95220232e8e659d53635acab5104ee94c/docs/research/game-controls-audit-2026-11-21/AUDIT.md) · `3095afd9` | 6 / 559 | Recover the five historical witnesses and typed control expectations. The [older VRC drafts](branch-review-2026-11-28.md#documentation-and-findings-to-consolidate) are ancestry, not separate work queues. |
| [heli-native-lake](https://github.com/bultodepapas/OpenRCsimulator/blob/ef87c8b1cbfbc05a82df54e92ccac46b0baea71d/app/sim/native/helicopter_stage_adapter.gd) · `ef87c8b1` | 4 / 582 | Keep the v2 lake snapshot and refusal tests as a separate NK/HELI candidate. [Current native preparation](../../app/sim/native/helicopter_stage_adapter.gd#L43-L55) rejects lakes. Preserve that boundary until requalified. |
| [audit/native-physics-10-specialists-2026-11-28](https://github.com/bultodepapas/OpenRCsimulator/blob/6a3cbf73609e36a2e5d257e83d17102ab86f126a/docs/research/native-physics-audit-2026-11-28/domains/native-engine.md) · `6a3cbf73` | 3 / 231 | Retain stage versus integration distinctions. Recheck dispatch against today's C++ and NK-11 context path. |
| [research/edf-propulsion-2026-11-21](https://github.com/bultodepapas/OpenRCsimulator/blob/aaa219960a47eb173a5358b770c3912d570a6647/docs/plans/edf-propulsion.md) · `aaa21996` | 4 / 559 | Use the proposed EDF as a future test of installation reuse. It supplies research, no qualified flight model. |
| [codex/godtest-audit-and-plans-2026-12-07](https://github.com/bultodepapas/OpenRCsimulator/blob/4138e178091407c49427eb312c5ee2db290bd65c/docs/plans/god-test-physical-courses.md) · `4138e178` | 3 / 46 | Use runway contact, controlled gate and truck-course ideas as future tests. Use the existing main catalog for current commands. |
| [research/native-concurrency-2026-11-29](https://github.com/bultodepapas/OpenRCsimulator/blob/b37d8114e623647b60600b143664d0633d041f2e/docs/plans/native-concurrency.md) · `b37d8114` | 9 / 230 | Keep expensive setup and report preparation separate from control deadlines. Measure before scheduling jobs. Preserve tick ownership and cancellation. |
| [audit/telemetry-2026-11-22](https://github.com/bultodepapas/OpenRCsimulator/blob/2186d2d42246e8bb52cf934f29b8c70d1b3a2c84/docs/research/telemetry/TELEM-AUDIT-2026-11-22/README.md) · `2186d2d4` | 9 / 501 | Require agreement across client, schema, receiver and aggregate. Do not infer current receiver defects from dated evidence. |
| [feat/universal-fpv-runtime-20261128](https://github.com/bultodepapas/OpenRCsimulator/commit/783a3224ad85d9c7f56a2dcd4ad5fac938c5ea27) and [feat/aircraft-physical-leds-2026-11-30](https://github.com/bultodepapas/OpenRCsimulator/commit/6135e5963d0b5668582bf99a1e5c452d54b12357) | 0 / 274 and 0 / 165 | Both tips are ancestors. Reuse [current FPV](../plans/universal-fpv.md) and [lighting](../AIRCRAFT-LIGHTING.md) integrations. No second import. |

## Reproduce the baseline

From the repository root, in a checkout containing the specified commit, run the [read-only scanner](../../research/one-engine/inventory.py). Omit `--summary` to emit every path, line number and matched ID. It reads Git objects, so uncommitted edits are deliberately excluded.

```sh
python3 research/one-engine/inventory.py 54cab7a4a09c31fd324dba1319e0da0c432448b9 --summary
python3 -B -m unittest discover -s research/one-engine -v
```

| Family | Session lines | Activity lines |
| --- | ---: | ---: |
| Fixed wing | 8,107 | 4,401 |
| Helicopter | 1,444 | 713 |
| Airship | 647 | 997 |
| Multirotor | 1,305 | 1,662 |
| Ground | 2,340 | 1,332 |
| **Total** | **13,843** | **9,105** |

Physical source lines include comments and blanks. The five pairs exclude AppRoot, supporting services and model laws. Record extracted helpers as part of the future comparison. File size alone measures neither duplication nor time.

Of **878** tracked `app/**/*.gd` scripts including root scripts and excluding `app/tests`, `app/data` and `app/tools`, **71** name a current vehicle with an exact single-line string. Excluding [AircraftCatalog](../../app/app_state/aircraft_catalog.gd) and [VehicleRoster](../../app/app_state/vehicle_roster.gd) leaves **239 occurrences in 69 files**. Their declarations cover 14 aircraft entries, including three hidden Stik configurations, and four other entries. Home exposes 15 choices. The P-51 alone has 15 occurrences in 12 of the 69 files.

This lexical scan includes generated data, debug tools, other catalogs and identity tables. It skips comments and multiline strings. It does not interpret aliases, compound strings, indirect IDs, C++ or shaders. The packet pattern matches the current spelling only. The older 72-file number had a different baseline and no matching executable definition here. No improvement is inferred from the difference.

**How to convert this to a guard.** Classify each hit before CI enforcement. Record owner, path, ID, semantic use and retirement step. Gate additions by occurrence and purpose, including new uses in an existing file. A generated table needs a generator check. A compatibility entry needs round-trip tests. A runtime decision needs an equipment or policy replacement. Expand the gate to catalog aliases and native code with targeted fixtures. Review each inventory definition change separately. This scanner is an audit aid and does not install a CI rule.

| P-51 example | Evidence | Classification |
| --- | --- | --- |
| Sound | [Bank and blades](../../app/audio/powertrain_audio.gd#L27-L44), [live blade count](../../app/audio/flight_audio.gd#L458-L463), [rotor audio](../../app/audio/helicopter_audio.gd#L58-L67) | Share the prepared installation binding. |
| Camera mount and paint | [Pinned mount](../../app/render/camera/fpv_stock_mounts.gd#L27), [finish selection](../../app/render/vehicle_paint.gd#L85-L86) | Preserve the mount revision and material behavior through generated bindings. |
| Landing statistics, Mac and telemetry | [Supports](../../app/statistics/profiles.gd#L56-L73), [qualified domain](../../app/sim/native_macos_domain.gd#L37-L50), [wire list](../../app/telemetry/telemetry_contract.gd#L27-L36) | Keep distinct reviewed approvals. Never replace these with “has gear”, “has engine” or “is in Home”. |
| Handling | [Mustang controls](../../app/data/aircraft/p51d_mustang_120.json#L1273-L1301) and [Stik controls](../../app/data/aircraft/jensen_ugly_stik_60.json#L1062-L1090) | Preserve data differences. Normal elevator travel is 0.80 versus 0.50, with 0 versus 0.15 aircraft expo. Compare the effective rates owner before diagnosing drift. |

## Port PR 27 by behavior

These are proposed ports. The original branch still owns its tests and evidence.

| Packet | Current code and useful old work | Implementation and rejection test |
| --- | --- | --- |
| ONE-1a | [Service](../../app/statistics/service.gd#L685-L705), [screen](../../app/ui/statistics_screen.gd#L958-L969), [old helper](https://github.com/bultodepapas/OpenRCsimulator/blob/e26d5d92aa9b05fa062b49e0f6a6941617beb55e/app/statistics/aircraft_label.gd) | Share display resolution using [existing alias semantics](../../app/statistics/aircraft_identity.gd). The picker chooses the installed alias. History keeps the stored ID. Keep bare and `stock:` scopes separate, preserve Workshop fallback and test reset/delete isolation. |
| ONE-1b | [Current streamed writer](../../app/sim/flight_log.gd#L360-L375), [blimp](../../app/sim/airship/flight_log.gd#L187-L205), [quad](../../app/sim/multirotor/flight_log.gd#L212-L232), [old packet helper](https://github.com/bultodepapas/OpenRCsimulator/blob/e26d5d92aa9b05fa062b49e0f6a6941617beb55e/app/sim/orfl_packet.gd) | Extract a bytes writer accepting the trusted precomputed digest or computing it once. Keep a dictionary facade for current callers. Preserve 36-byte header, 16 MiB packet cap, family size limits, single flush, chain and pre-footer digest. Test 239/240/241 rows, event-only and partial blocks, exact and over-limit sizes, checksum and foreign formats. |
| ONE-1c | [Write-failure probe](https://github.com/bultodepapas/OpenRCsimulator/blob/e26d5d92aa9b05fa062b49e0f6a6941617beb55e/app/tests/probe_orfl_packet_write_error.gd), [packet fixtures](https://github.com/bultodepapas/OpenRCsimulator/blob/e26d5d92aa9b05fa062b49e0f6a6941617beb55e/app/tests/test_orfl_packet.gd) | Separate repair. Check all three store results, flush status and exact end position before advancing the chain. Force short writes at each boundary. Preserve family-specific close, retry, error and incomplete-tail behavior. |
| ONE-1d | [Stage context](../../app/sim/native_stage.gd#L772-L786), [wake](../../app/sim/native_stage.gd#L807-L814), [pre-step](../../app/sim/native_stage.gd#L905-L915), four family adapters and [prior fixtures](https://github.com/bultodepapas/OpenRCsimulator/blob/e26d5d92aa9b05fa062b49e0f6a6941617beb55e/app/tests/test_native_control_packet.gd) | One `StageConfig.pack_deflections` for elevator, right aileron, left aileron, rudder and optional flap defaulting to zero. Keep old versus returned servo sampling, fresh buffers, an empty no-downwash packet, four-lane research callers and [NK-11 fast-path tests](../../app/tests/test_native_tick_context.gd#L2-L12). Swap ailerons deliberately to prove detection. |

[The source fingerprint](../../app/sim/flight_log.gd#L497-L526) includes simulation, physics, failure and other inputs. A new simulation helper can change it even when every payload is identical. Retain original identities, requalify companion tapes and compare payloads independently of the new header. Do not import historical rebinds, CI workflows or generated receipts wholesale.

## Five controls witnesses

The [original definitions](https://github.com/bultodepapas/OpenRCsimulator/blob/e26d5d92aa9b05fa062b49e0f6a6941617beb55e/docs/research/vehicle-system-unification-2026-11-22-control-cases.json) describe test obligations. The following is a source review. No current gameplay failure or repair is asserted without the specified reproduction.

| Case | What is visible now | First discriminating test |
| --- | --- | --- |
| GCA-01 / C10 | [Actions](../../app/input/controller_actions.gd#L123-L148) admit learned Pause axes. The [quad shortcut](../../app/input/multirotor_input.gd#L233-L252) selects a gamepad button and the [scene](../../app/vehicles/multirotor/multirotor_scene.gd#L772-L778) checks that route. | Save an admissible axis or radio button. Observe OFF then ON through the real managed and direct scenes. Count menu transitions and verify AUX conflict handling. |
| GCA-02 / C11 | [Airship selection](../../app/vehicles/airship/airship_scene.gd#L509-L513) now refreshes Pause bindings on role changes. That does not establish actual menu navigation. | Release UI ownership, reuse the handle without selection, then explicitly select the replacement. Verify focus, navigation, Pause and held-edge reset independently. |
| GCA-03 / C12 | [Profile resolution](../../app/vehicles/airship/airship_scene.gd#L450-L464) can refuse, while [Continue](../../app/vehicles/airship/airship_scene.gd#L675-L689) samples the current input. | Refuse the first uncached lookup, restore availability and retry with the same generation. Verify explicit recovery without authorizing an unverified default. |
| GCA-04 / C13 | [Legacy calibration and smoke writers](../../app/input/rc_calibration.gd#L327-L374) both load, change and save a file. | Interleave two writers against disposable profiles, then restart. Both acknowledged changes must survive or one writer must report a conflict. Confirm real caller reachability. |
| GCA-05 / C14 | [Range validation](../../app/input/controller_profile.gd#L523-L545) accepts ordered endpoints at this check. [Normalization](../../app/input/controller_profile.gd#L626-L641) floors the denominator at 1e−6. | For absolute travel 0 to 5e−7, the formula gives 0.5 at maximum. Test full validation and persistence. Either reject unusable travel explicitly or map every admitted endpoint correctly. |

## Transaction hazards found during review

- [Airship preparation](../../app/sim/airship/session.gd#L178-L195) installs a new model before reset. [Reset](../../app/sim/airship/session.gd#L235-L244) assigns live arrays before the kernel may refuse. Inject late refusal and compare model identity, field, controls, arrays, recorder and observers. If changed, repair in a separate commit before lifecycle adoption.
- [Airship restore](../../app/sim/airship/session.gd#L599-L627) uses [reset publication](../../app/sim/simulation.gd#L191-L205) and relative ticks. [Quad restore](../../app/sim/multirotor/session.gd#L1194-L1210) respects the saved pause flag. Preserve both behaviors during migration.
- [Airship verification](../../app/sim/airship/flight_log.gd#L288-L351) reports a changed solver separately and may still set `exact` after row and crash checks. [Quad verification](../../app/sim/multirotor/flight_log.gd#L433-L456) rejects the changed solver. Require the independent identity check in the common reader.
- [Truck replay](../../app/sim/ground_vehicle/session.gd#L783-L795) checks advancement against the supplied control array. A shortened but otherwise valid array needs an independent expected end tick and checkpoint hash.

## Checks performed

The scanner and five scanner unit tests ran locally. [GOD TEST campaign expansion](../plans/one-engine-qualification.md#campaign-and-platform-checks) resolved seven scenarios across all five families at requested 1920×1080. Only the dry run was executed. No vehicle flight, frame-time, hardware, installed-native, package, physical accuracy or pilot acceptance result follows from these checks.
