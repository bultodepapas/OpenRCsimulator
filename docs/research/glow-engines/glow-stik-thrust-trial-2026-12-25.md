# Glow Stik thrust trial

2026-12-25 · **Status: in the simulator since 2026-12-25, with the [lower idle](#idle-and-glide), by the owner's decision.** No pilot has flown it yet. In the tables, "today" is the Stik before the change. Tests the [proposed change](published-bench-tests.md#proposed-change) for the MAX-55AX and MAX-61FX Stiks.

**Result: adopted, with changed values.** The two-strokes do pull too hard. The measured blade section fixes most of it, and it predicts propellers it was never fitted to. The two proposed engine curves needed correcting:

- **61FX.** The `installed` profile is 6 to 14 % weak where the propeller holds the engine at rest. It would have given 32.1 N, not the 34.2 N first quoted. The engine now follows its own dynamometer test.
- **55AX.** Scaling the 46AX curve by displacement overshoots the one rpm reading that exists for this engine and propeller. The curve is now scaled to that reading.

Both Stiks end near the same thrust. Climb falls by a fifth to two fifths and level speed by about 5 %. The full-throttle dive no longer passes APC's rpm limit for these propellers (15,833), though the 61FX comes within 100 rpm of it. On its own the change makes [the idle glide flatter](#idle-and-glide); the lower idle corrects that.

## Before and after

`section` changes only the blades. `proposed` is the first proposal. `trial` is the adopted change before the lower idle.

| | 55AX today | section | proposed | **trial** | 61FX today | section | proposed | **trial** |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Rest thrust, N | 41.4 | 29.5 | 34.3 | **32.4** | 56.1 | 38.7 | 32.1 | **34.1** |
| Rest rpm | 10,330 | 9,862 | 10,628 | **10,330** | 12,550 | 11,284 | 10,288 | **10,592** |
| Thrust / weight | 1.53 | 1.09 | 1.26 | **1.19** | 1.89 | 1.30 | 1.08 | **1.15** |
| Take-off roll, m | 15.4 | 18.8 | 15.0 | **16.2** | 14.3 | 16.6 | 19.5 | **17.4** |
| Best climb, m/s | 15.6 | 9.6 | 13.5 | **12.2** | 19.7 | 13.9 | 10.8 | **11.8** |
| Vertical: speed after 25 s, m/s | 12.2 | 2.9 | 7.7 | **4.9** | 18.8 | 8.3 | 3.0 | **5.3** |
| Level top speed, km/h | 140 | 133 | 137 | **133** | 137 | 146 | 131 | **131** |
| Rpm at top speed | 15,850 | 12,060 | 12,368 | **12,022** | 17,698 | 14,397 | 12,866 | **12,875** |
| Full-throttle dive, km/h | 184 | 198 | 195 | **193** | 178 | 205 | 194 | **193** |
| Rpm in that dive | 18,357 | 15,063 | 14,750 | **14,560** | 20,091 | 17,142 | 15,778 | **15,750** |
| Stall, power off, km/h | 34.5 | 34.5 | 34.5 | **34.5** | 36.0 | 36.0 | 36.0 | **36.0** |
| Stall, power on, km/h | 25.3 | 29.7 | 28.0 | **28.9** | none | 28.8 | 31.0 | **30.5** |
| Glide at idle, 1.3 Vs | 14.3 | 16.8 | 16.8 | **16.8** | 12.5 | 16.3 | 16.3 | **16.3** |
| Loop: height, m / top load, g | 44 / 10.2 | 41 / 8.9 | 43 / 9.7 | **41 / 9.3** | 46 / 10.1 | 48 / 10.0 | 42 / 8.5 | **42 / 8.7** |
| Throttle to hover | 62 % | – | 73 % | **80 %** | 44 % | – | 89 % | **78 %** |
| Full tank at full throttle, min | 5.4 | – | 6.9 | **7.2** | 4.7 | – | 7.4 | **5.9** |

- Both were still climbing after 25 s straight up, still hover, and still loop cleanly from 1.3 Vs.
- Knife edge at full throttle still holds on both, 2 to 3 m/s slower. At half throttle the 61FX no longer holds it: the rudder reaches its stop and it sinks at 4.5 m/s. The 55AX did not pass that case before or after (0.7 m/s sink).
- **Both steps are needed.** With the section alone the 61FX flies faster in level flight than today and passes 17,000 rpm in the dive.

Flights used the GDScript reference; the test machine has no native library. Today's values match the native FT-07 run where the data are the same.

## Evidence

**The blades.** The symmetric section turns more power into rest thrust than any measured APC Sport propeller can: a figure of merit near 0.9, against 0.60 to 0.68 at UIUC. In flight it does the opposite and runs out of thrust far too early. The cambered section was fitted to the APC 11×6 alone, so the other three sizes check it.

| UIUC APC Sport | Rest thrust coefficient: measured / today / trial | Error in flight, thrust coefficient: today / trial | Power coefficient: today / trial |
| --- | ---: | ---: | ---: |
| 11×5 | 0.103 / 0.114 / 0.103 | 0.027 / 0.004 | 0.016 / 0.005 |
| 11×6 (fitted) | 0.113 / 0.128 / 0.103 | 0.044 / 0.002 | 0.030 / 0.001 |
| 11×7 | 0.120 / 0.137 / 0.103 | 0.041 / 0.003 | 0.031 / 0.003 |
| 11×8 | 0.124 / 0.141 / 0.103 | 0.033 / 0.005 | 0.027 / 0.007 |

**Can a 61FX pull no harder than a 55AX?** Yes. The dynamometer gave the 61FX 0.73 N·m near 10,000 rpm; the calibrated 55AX gives 0.76. The larger engine is the older FX design, and thrust from propellers of equal diameter grows only with power to the two thirds. The 61FX is ahead by 5 % at rest. Its Stik weighs 0.26 kg more, so it climbs slightly worse.

**The 55AX curve.** Factor on the 46AX dynamometer curve: 1.03 from the makers' ratings, **1.13 from the 10,330 rpm that O.S. read on a 55AX with an APC 12×7**, 1.20 from displacement. The reading decides. It is one engine on a 3 °C day.

**Is about 34 N right for the 61FX?** Probably 34 to 38 N.

- Measured shaft power of about 800 W with the best measured figure of merit allows 37 N. Today's 56 N would need a propeller far better than any of these.
- A [2012 thesis](https://eprints.qut.edu.au/61052/) ran an O.S. FX 10 cc on a 12×6: 41.6 N at 10,791 rpm at rest, 16.5 N at 11,000 rpm at 30 m/s. The rig reports up to 93 % propeller efficiency, so its thrust reads high. At 30 m/s our trial gives 19.5 N at 11,870 rpm; today 28.0 N at 16,170.
- Two Brazilian stands report 44 to 61 N for the same engine. Momentum theory needs more shaft power for most of that than the engine makes. We do not use them.

**Real 60-size Stiks.** We found no instrumented flight. Hobby lore, from search extracts of forum posts: good vertical with a 61FX, and hovering is possible. That fits a thrust-to-weight ratio of 1.15 to 1.2 and cannot tell it from 1.5.

## Idle and glide

The new blades keep pulling at the high idle this model uses, about 2,750 rpm at rest and 3,500 in the glide. So the idle glide goes from 14:1 to 17:1 and the idle dive gains 11 to 16 km/h. The idle landing touches down 1 m/s faster and rolls out as far as today. With the engine stopped the glide is near 8.5:1 (today 7.3 and 6.6), because the new blades drag less when they windmill.

The blades are not the fault. O.S. read an **1,800 rpm idle** in the same test that gives the 10,330 rpm. Closing the idle stop to match (`lowidle` stage) gives a glide of 11.4:1 on the 55AX and 11.1:1 on the 61FX. It also restores today's touchdown speed and shortens the rollout from 82–84 m to 63–69 m. The engine kept running through the throttle steps and landings. **The simulator uses this idle**, with 1,800 rpm declared for the 55AX and 1,980 for the 61FX.

Response to the throttle barely changes: 3.4 s from 10 to 90 % of the rpm rise on both, against 3.5 s (55AX) and 2.8 s (61FX).

## Limits

- **Rest thrust may be up to 10 % low.** The model's blades stall at the same lift for every pitch, so it gives 0.103 where UIUC measures about 0.105 to 0.117 for these sizes. The 65AX stand measured less, 0.094.
- **The 12×6 absorbs about 12 % too much power at flying rpm**, judged from 46AX readings, so the 61FX turns a few percent too slowly. The 13×6 alternative, which is not in the catalog, is worse: 8,680 rpm at rest. It needs its own section fit first.
- The 46AX shape is borrowed, for all of the 55AX curve and for the 61FX above 13,000 rpm. Torque below 4,000 rpm is still an estimate.
- The FS-64V Stik keeps the symmetric section and a thrust-to-weight ratio of 1.70. It is probably too strong for the same reason and is the next one to try.
- No pilot has flown it. No Windows or macOS run was made.
- [`calibration_report.json`](NITRO-2T/calibration_report.json) and [`trim-performance.json`](NITRO-02/trim-performance.json) describe the engine and blades before this change. The FT-07 rows for both Stiks do too.

## What the change touches

Every other aircraft file is byte-identical, including the Extra 300S and the six Mega Sticks, whose generator reads the 61FX Stik.

| Kind | What |
| --- | --- |
| Aircraft hashes | `app/data/workshop/stik-glow-{55ax,61fx}-2t.json`, `app/sim/native_macos_domain.gd`, `research/crash-economics/cost-profiles.json`, then `app/data/economy/{catalog,cost-profiles}.json` |
| Native receipts | The library binds the two `*_measured_candidate.json` profiles too. State of each system: [adoption record](../fixed-wing-unification/2026-12-25-study-corrections.md) |
| Saved builds | Workshop documents keep the base they were made on |
| Goldens and companions | None pins these two aircraft. The four golden flights use the basic Stik |

**Tests.** 76 Godot tests ran on the trial data: those that name these Stiks, the golden flights and the contact policy. 69 passed at once. Three had the old data written into them and pass after an update: the frozen propeller check, a last-drop-of-fuel fixture and an engine file name. Four failed only on the hashes above and pass since they were renewed. With the lower idle, `test_glow_session` gives every Stik half a second more to climb, because the 13×6 reaches 2 m later.

## Repeat it

```sh
python3 research/glow-engines/test_glow_stik_trial.py
python3 research/glow-engines/glow_stik_trial.py /tmp/stages     # writes installations into app/data/glow; delete them afterwards
python3 research/flight-test/run.py --out /tmp/out --aircraft stik-glow-55ax-2t --data /tmp/stages/measured_55ax_2t.json \
  --only trim_sweep,stall_power_off,vmax,takeoff,climb,vertical_climb
```

The curves are in [build_profiles.py](../../../research/glow-engines/build_profiles.py) and the blades in [build_installations.py](../../../research/glow-engines/build_installations.py). The measurements are in [published_bench_tests.json](../../../research/glow-engines/reference/published_bench_tests.json).
