# What the offline model can tell us

[Beta plan](README.md) · [Protocol](protocol.md) · [Hosting costs](hosting.md)

**MP-PUB-00, 12 December 2026.** At 2 Hz, using the same 250 ms buffer as nearby planes leaves 75.645% of simulated frames without a later sample. Keep everyone at 20 Hz for the first public test. Only try slower tiers after measuring where bandwidth or client load becomes limiting.

## Reproduce

Run the [standard-library model](../../../research/multiplayer-public-beta/model.py) from the repository root with Python 3.12.16. It checks a byte vector, group boundaries, fan-out and synthetic delivery invariants before printing the tables. The second command changes occupied hours and deliberately increases the assumed per-group overhead. It does not change the timing model.

```sh
python3 research/multiplayer-public-beta/model.py
python3 research/multiplayer-public-beta/model.py --hours 720 --overhead 120
```

## How crowded can the field get?

The relay sends at most one copy of each selected pose per recipient per send opportunity. The full-rate model assumes fresh poses from every other pilot. It includes the [grouping and network allowance](hosting.md#server-egress-for-flight-updates). Units below are decimal megabits per second and binary GiB. One client's upstream at full rate is about 23.04 kbit/s before control traffic. CPU, loss and rendering are independent limits.

| Pilots | Full egress Mbit/s | Tiered Mbit/s | Full GiB for 60 occupied hours | Tiered GiB for 60 hours | Full / tiered groups per second |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 8 | 0.553 | 0.553 | 13.90 | 13.90 | 160 / 160 |
| 16 | 2.089 | 1.659 | 52.53 | 41.71 | 320 / 320 |
| 32 | 8.602 | 4.841 | 216.29 | 121.74 | 1,280 / 960 |
| 64 | 34.898 | 11.452 | 877.53 | 287.98 | 5,120 / 2,176 |
| 96 | 77.414 | 19.685 | 1,946.64 | 495.00 | 9,600 / 3,456 |
| 128 | 138.609 | 29.786 | 3,485.41 | 748.99 | 17,920 / 5,120 |

**Peak check.** At 64 pilots the aligned tier schedule still emits up to 218,112 bytes in a single 50 ms opportunity, the same as full rate. On an ideal 50 Mbit/s link those bytes alone take about 34.9 ms. At 96 pilots the comparable 483,840 bytes take 77.4 ms. Averages can hide a queue that grows exactly when everybody turns over the runway. Compare staggered far-plane phases against aligned sends with identical coverage, remeasure header costs and keep the concentrated fly-by as a separate worst case. Multiple 16-pilot rooms do not prove capacity for one 64-pilot room.

## How far behind should a replica be drawn?

Synthetic link from one pilot through a relay to one viewer. At 20 Hz the pilot sends a new capture. Each direction independently drops 2% of its messages and otherwise delays them by a uniform 30–70 ms. The relay has a random initial phase, picks the latest unsent sample at its scheduled rate, and never refreshes an old capture. The observer samples at 60 Hz with a separate random sub-frame phase (seed + 9999). Each rate pools 64 runs of 120 seconds, seeds 1000–1063, discarding the first two seconds per run. That leaves 453,120 viewer frames per rate.

The table shows age of the newest received capture in milliseconds and distinct arrivals per second. Jitter can put two captures into a single send interval. The relay then forwards only the newer one, so the scheduled rate can exceed the delivered rate even without loss. The last columns show how often even the newest sample is older than the intended display time. In those frames the renderer has no later point to interpolate toward.

| Scheduled Hz | Fresh/s | Age p95 | Age p99 | Missing at 200 ms | At 250 ms | At 300 ms | At 750 ms |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 20 | 16.62 | 201.2 | 225.7 | 5.255% | 0.347% | 0.035% | 0.000% |
| 10 | 9.77 | 241.1 | 284.0 | 28.303% | 3.477% | 0.624% | 0.000% |
| 2 | 1.96 | 616.2 | 879.5 | 85.439% | 75.645% | 65.845% | 1.509% |

Try **250 ms near, 300 ms medium and 750 ms far** under this profile. Compare against 200 ms and a shallower buffer on faster paths. At 30 m/s a 250 ms view already trails by 7.5 m. Let pilots judge whether formation passes feel connected. A visibly delayed far silhouette must be promoted well before a crossing. Even with zero loss, a 2 Hz snapshot stream cannot reliably convey a fast roll.

The model assumes perfect clocks, continuous new poses, a single logical record, fixed slots, independent losses and no congestion. It omits multi-record loss correlation, catch-up frames, transport pacing, processing, asset loads and rendering. It never checks the earlier interpolation point, rotation ambiguity or tracking accuracy. A missing-bracket rate is neither stale time nor a measured frame rate. Require the [real qualification runs](qualification.md) before setting any room limit.
