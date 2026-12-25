# Native library renewal, 24 and 25 December 2026

Linux x86-64 only. This is implementation evidence, not physical validation. It covers the new MoonRunner X99 data ([X8-13](../skywalker-x8/X8-13/README.md#identities-and-native-evidence), [X8-14](../skywalker-x8/X8-14/README.md)) F4U Corsair data ([F4U-22](../f4u-corsair/F4U-22/README.md)), P-51D data ([P51-27](../p51-realism/P51-27/README.md)) and the six aircraft of [FWU-38 step 3](FWU-38-step3-aileron-dihedral.md). No C++ changed.

**Status: in progress.** The library below was rebuilt, tested and installed on 25 December. The [Extra 300 EP](../extra-300-electric/2026-12-25-post-stall.md) data changed afterwards, so a second rebuild is running and this page still lists the first one. The [fleet campaign](#fleet-campaign) has no complete result yet.

## Library

[build.py](../../../research/native-kernel/build.py) rebuilt the library from commit `0afeb1af8` plus the uncommitted P-51D and FWU-38 step 3 data. The previous installation refused every aircraft, because its receipt binds the aircraft files.

| Input | SHA-256 |
| --- | --- |
| Library | `59551dfb47559b9325e899bd11186ae7f35eea312c3e8d72f559f0865b2ed132` |
| Source digest | `e1df0c6cabc9f893b7e222d9f07ba7bb0675f3a784a4355723266bc55887a398` |
| Build receipt | `7ddec6027bf9d27fccff20b7316c32930b67f9092ccb064242e2793e97518c19` |
| MoonRunner, ideal supply | `63f5888c5e5a3d2fd06dead1f8f2f2e5b84d7f2524519744ae58fa1ac6b77116` |
| MoonRunner, pack | `6c7d47a48a5c0a63ace59bf0502f2307d47d85ca6bb6318c4c3346be30a263d3` |
| F4U Corsair | `b127ebac4381299268e22f21a1b632aafd429d76f1033f9359e1b4bf17dd7e1d` |
| P-51D Mustang | `039b62f2f9f0c0089bfc6fe00c925df3bf7d321b407211a639418c09782ec00c` |
| Extra 300S | `8aa2973d08e9e42bb8a1227225802cb4c3fbaddb76ab0467e618b9edad4dfba0` |
| Extra 300 EP | `4c5d2e3379644d6904b9441b23519d438b23bb7b69a48512496addba1feb896c` |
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

The full matrix is 2,564 rows, each flying 600 warmup and 2,400 sample ticks on both backends. No run has finished on the current data. Three partial runs were stopped without a failure because aircraft data changed under them: two on Primis CT 405 and one on Uranio CT 603. Their results are not used. The final run starts on Uranio once the second rebuild passes its gates.

## Not covered

- Windows and macOS have not been renewed. Their native builds and campaigns still describe the older MoonRunner data.
- Any later change to an aircraft file needs its own renewal: the installed library refuses changed data.
