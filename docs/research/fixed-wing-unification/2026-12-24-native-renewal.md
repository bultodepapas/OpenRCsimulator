# Native library renewal, 24 December 2026

Linux x86-64 only. This is implementation evidence, not physical validation. It covers the new MoonRunner X99 data ([X8-13](../skywalker-x8/X8-13/README.md#identities-and-native-evidence), [X8-14](../skywalker-x8/X8-14/README.md)) and F4U Corsair data ([F4U-22](../f4u-corsair/F4U-22/README.md)). No C++ changed.

**Status: library rebuilt and installed, all gates pass, MoonRunner stops observed again. The [fleet campaign](#fleet-campaign) is running.**

## Library

[build.py](../../../research/native-kernel/build.py) rebuilt the library from commit `465800072` plus the F4U-22 data. The previous installation refused every aircraft, because its receipt binds the aircraft files.

| Input | SHA-256 |
| --- | --- |
| Library | `59551dfb47559b9325e899bd11186ae7f35eea312c3e8d72f559f0865b2ed132` |
| Source digest | `e1df0c6cabc9f893b7e222d9f07ba7bb0675f3a784a4355723266bc55887a398` |
| Build receipt | `d99e96b421c122634e2bd0c9c068d9e0b52d4ff01de2c5374f1a4db5bea1bac7` |
| MoonRunner, ideal supply | `63f5888c5e5a3d2fd06dead1f8f2f2e5b84d7f2524519744ae58fa1ac6b77116` |
| MoonRunner, pack | `6c7d47a48a5c0a63ace59bf0502f2307d47d85ca6bb6318c4c3346be30a263d3` |
| F4U Corsair | `b127ebac4381299268e22f21a1b632aafd429d76f1033f9359e1b4bf17dd7e1d` |

The library is byte-identical with and without the Corsair change; only the receipt differs. Every gate ran on the final data. Every comparison in the 21 stage gates and the component oracle was identical between the two backends. The mutant failed as required, with 120,547 of 140,732 identical.

| Gate | Compared | Gate | Compared | Gate | Compared | Gate | Compared |
| --- | ---: | --- | ---: | --- | ---: | --- | ---: |
| stage_oracle | 140,732 | trajectory | 21,881 | propeller | 125,708 | electric | 43,662 |
| electric_stage | 100,641 | liquid | 55,819 | electric_propeller_terms | 118,640 | liquid_stage | 213,836 |
| glow | 49,716 | glow_stage | 85,651 | helicopter | 50,446 | helicopter_stage | 61,592 |
| weather | 21,812 | weather_stage | 59,615 | wake | 39,248 | wake_spatial | 21,428 |
| gear | 63,926 | prescribed_stage | 49,683 | legacy_ground | 14,916 | rc_track | 149,833 |
| toy_drop | 232,557 | component | 709,551 | | | | |

After installation, the 15 affected native suites passed. `test_fleet.gd --require-runtime-domain` passes 612 checks; before the renewal it failed 12, all of them MoonRunner rows. `test_fleet_campaign.py` passes 75 tests.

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

## Fleet campaign

The full matrix of 2,564 rows runs on Primis CT 405 from a frozen copy of the tree above, checked by hash against this checkout. Every row flies 600 warmup and 2,400 sample ticks on both backends. An earlier run with the old Corsair data was stopped after 641 rows without a failure; its results are not used.

## Not covered

- Windows and macOS have not been renewed. Their native builds and campaigns still describe the older MoonRunner data.
- Any later change to an aircraft file needs its own renewal: the installed library refuses changed data.
