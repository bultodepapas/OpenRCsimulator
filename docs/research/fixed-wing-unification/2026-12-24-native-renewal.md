# Native library renewal, 24 and 25 December 2026

Linux x86-64 only. This is implementation evidence, not physical validation. It covers the new MoonRunner X99 data ([X8-13](../skywalker-x8/X8-13/README.md#identities-and-native-evidence), [X8-14](../skywalker-x8/X8-14/README.md)), F4U Corsair data ([F4U-22](../f4u-corsair/F4U-22/README.md)), P-51D data ([P51-27](../p51-realism/P51-27/README.md)), the six aircraft of [FWU-38 step 3](FWU-38-step3-aileron-dihedral.md) and the [Extra 300 EP post-stall](../extra-300-electric/2026-12-25-post-stall.md) change. No C++ changed.

**Status: complete for Linux x86-64.** The library was rebuilt, tested and installed on 25 December, and the [fleet campaign](#fleet-campaign) passed on it.

## Library

[build.py](../../../research/native-kernel/build.py) rebuilt the library from the aircraft data in commit `601016374`. The previous installation refused every aircraft, because its receipt binds the aircraft files.

| Input | SHA-256 |
| --- | --- |
| Library | `59551dfb47559b9325e899bd11186ae7f35eea312c3e8d72f559f0865b2ed132` |
| Source digest | `e1df0c6cabc9f893b7e222d9f07ba7bb0675f3a784a4355723266bc55887a398` |
| Build receipt | `b08b148b3494be3e6c03ddb5c562812be123885b9df4fbed2a3ea347d1121939` |
| MoonRunner, ideal supply | `63f5888c5e5a3d2fd06dead1f8f2f2e5b84d7f2524519744ae58fa1ac6b77116` |
| MoonRunner, pack | `6c7d47a48a5c0a63ace59bf0502f2307d47d85ca6bb6318c4c3346be30a263d3` |
| F4U Corsair | `b127ebac4381299268e22f21a1b632aafd429d76f1033f9359e1b4bf17dd7e1d` |
| P-51D Mustang | `039b62f2f9f0c0089bfc6fe00c925df3bf7d321b407211a639418c09782ec00c` |
| Extra 300S | `8aa2973d08e9e42bb8a1227225802cb4c3fbaddb76ab0467e618b9edad4dfba0` |
| Extra 300 EP, ideal supply | `b2d1b0a7791a0c3a5b4c269315f82310c3abaa3550bd14ffef742949079cb502` |
| Extra 300 EP, pack | `fc2f01694c996b62fcdfe273e6dced72a0fdf2f30324d5726bad96f11f58426a` |
| Big Gasser | `ebb101470d3a26cbff18fbb3cfdf440a26c730e2332bfc5f66bcae20421eefa3` |
| Twin Porter | `b3f3a2ab422c51364790ada2017a09281cc950c8ccd3d218ed152afe507ab876` |
| Turbo Lumber | `6d79632ce5bfbc7ded4f1047b2daef2169ae68354f7bef80c462475a74b15e2c` |
| Avanti S | `d565ef5968bbfc554dce5286c8963254bcea53d3cc1aed9b4d8f1085c424e189` |

The library is byte-identical before and after the aircraft changes; only the receipt differs. Every gate ran on the final data. Every comparison in the 21 stage gates and the component oracle was identical between the two backends. The mutant failed as required, with 120,547 of 140,732 identical.

| Gate | Compared | Gate | Compared | Gate | Compared | Gate | Compared |
| --- | ---: | --- | ---: | --- | ---: | --- | ---: |
| stage_oracle | 140,732 | trajectory | 21,881 | propeller | 125,708 | electric | 43,662 |
| electric_stage | 100,645 | liquid | 55,819 | electric_propeller_terms | 118,504 | liquid_stage | 213,836 |
| glow | 49,716 | glow_stage | 85,651 | helicopter | 50,446 | helicopter_stage | 61,592 |
| weather | 21,812 | weather_stage | 59,615 | wake | 39,248 | wake_spatial | 21,422 |
| gear | 63,926 | prescribed_stage | 49,683 | legacy_ground | 14,916 | rc_track | 149,833 |
| toy_drop | 232,557 | component | 709,551 | | | | |

After installation, all 64 test files with `native` in their name passed. `test_fleet.gd --require-runtime-domain` passes 612 checks; before the renewal it failed 12, all of them MoonRunner rows. `test_fleet_campaign.py` passes 75 tests.

## MoonRunner stops

With the new roll and pitch data the hand launch flies a slightly different path into the same obstacles. Each stop was flown again on both backends for up to 3,000 ticks, and the pins in [fleet.gd](../../../research/native-kernel/fleet.gd) and [fleet_campaign.py](../../../research/native-kernel/fleet_campaign.py) come from those flights. Both backends agreed at every boundary.

| Weather | Supply | Soft hull | Last accepted tick before | Now | Contact |
| --- | --- | --- | ---: | ---: | --- |
| `spatial-crosswind-v1` | Pack | Both | 1,582 | 1,585 | Tree crown 06, now at the right wing tip leading edge instead of the root |
| `spatial-crosswind-v1` | Ideal | Both | 2,015 | 2,014 | Tree crown 08 |
| `crosswind` | Pack | On | 1,769 | 1,768 | Ground; the session stops before the next step |
| `crosswind` | Pack | Off | 1,761 | 1,760 | Ground |
| `crosswind` | Ideal | Both | 2,047 | 2,047 | Tree crown 08 |

The hand launch reached 3,000 ticks in every other weather preset.

## Twin Porter starts

In the `hot-high` weather preset the Twin Porter cannot hold level flight at its 13 m/s start speed, so the simulator refuses that start. This covers four cases: ideal supply and pack, each with the soft hull on and off. The new data changes the recorded identities of those cases. Each one was run again on both backends, which agreed exactly, and the pins in the same two files come from those runs. The reason is unchanged: `trim: level trim exceeds the attached-flow angle limit at 13.00 m/s`.

## Fleet campaign

**All 2,564 declared rows passed on 25 December.** Every row flew 600 warmup and 2,400 sample ticks on both backends, unless it was refused or stopped as listed below. The [per-aircraft ledger](2026-12-25-linux-campaign.csv) gives the counts, the data hash of every aircraft and supply, and the report hashes.

| Start | Declared | Completed flights | Reset refusals | Runtime refusals | Physical stops |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fixed-wing trim | 850 | 850 | 0 | 0 | 0 |
| Fixed-wing airborne half power | 850 | 844 | 6 | 0 | 0 |
| Runway | 782 | 772 | 4 | 6 | 0 |
| Hand launch | 68 | 60 | 0 | 0 | 8 |
| XCell ground and airborne | 14 | 12 | 2 | 0 | 0 |
| Total | 2,564 | 2,538 | 12 | 6 | 8 |

All 2,538 completed flights had equal fingerprints on the two backends. The 26 other rows stopped or were refused as pinned. The counts per aircraft match the [22 December campaign](FWU-01-linux-campaign.md#result), so the new data for nine aircraft neither added nor removed a refusal. The eight physical stops are the MoonRunner ones [above](#moonrunner-stops).

The campaign ran headless on Uranio CT 603 (Ryzen 5 5500) with four aircraft at a time and took 2 h 24 min. All 8,669 simulator and tool files on the host matched the build before and after it. Three earlier partial runs were stopped without a failure because aircraft data changed under them: two on Primis CT 405 and one on Uranio. Their results are not used.

| Input | SHA-256 |
| --- | --- |
| Engine | `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564` |
| Fleet harness | `4f580aee86a6127c1e072d81ef488ef31de57a5389dbef2f8fab5c04bb831134` |
| Campaign driver | `9b021eb111042257d6277a1a3523522f5cea6f0a94a7d1e5852009f56f1f48b3` |
| Manifest | `14219ec244c136335a7d86be5b96dd61cea578cf262aa8f31c4314b8ea8c1ea5` |
| Aggregate report | `3971baa60069c18fc3621fd811193c5eefd3126a67e52e7bc839041184de1f53` |

## Not covered

- Windows and macOS have not been renewed. Their native builds and campaigns still describe the older aircraft data.
- The publication fixtures `test_shaft_publication.gd` and `test_weather_publication.gd` stay red until the P-51 is captured again on Linux and Windows from commit `601016374` or later, by the [publication procedure](../release-readiness/PT1-CI-00/publication-fwu-2026-12-19.md).
- Any later change to an aircraft file needs its own renewal: the installed library refuses changed data.
