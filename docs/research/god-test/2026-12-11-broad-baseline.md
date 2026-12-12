# Broad Megatron and Uranio baseline, 11 December 2026

Both hosts completed functional coverage of all 15 selectable vehicles, six skin/camera flights and three additional technical glow variants. Five continuous runway-to-impact flights have complete exact native replays: two on Megatron and three on Uranio. This tests frozen commit **`d73405fcdc9af01133a7647ce28df273f502e642`**, not the newer checkout HEAD. No application source was changed for this campaign.

The [evidence summary](2026-12-11-broad-baseline.json) contains each accepted report hash, requested profile, actual backend, phase timings, loading/hitches, original attempts, contact events, recording/replay identities and host receipts. Functional completion does **not** establish qualified performance: rendered God Tests remain `NOT_QUALIFIED` because mandatory GPU utilization sampling is unavailable/partial. Megatron also needed reduced workloads and headless confirmations to respect shared-host camera health.

## Inputs and coverage

Both Linux targets used pinned Godot `4.8.beta2.official.cafc17a19`, the same installed native kernel and source digest `de98e05a5843b7e35b139c03bc20c53948a187c5f5c509c8e80df7138f82bb55`. Target native admission passed **104 checks, zero failures on each host**. Full engine, library and source-pack SHA-256 identities are in the summary; imported caches differ by host.

| Scope | Megatron, CT206 / UHD 630 | Uranio, CT603 / RTX 3060 Ti |
| --- | --- | --- |
| Accepted selectable roster | 15 valid, complete functional cases; 14 rendered, helicopter confirmation headless | 15 valid, complete rendered cases |
| Actual plane physics | 10 native | 10 native |
| Other five vehicles | GDScript reference | GDScript reference |
| Core rendered setup | Compatibility/OpenGL, 1920×1080; Automatic Low, first two planes 75% uncapped, remaining cases 50% / cap 30 | Forward+/Vulkan, 1920×1080; Automatic Medium, 100%, uncapped |
| Main plane maneuvers | Stik and electric Stik circuits; eight remaining models use shorter airborne recoveries | All ten circuits |
| Skin/view supplement | Six flights, five paints, 16 JPEGs | Six flights, five paints, 16 JPEGs |
| Additional technical variants | Three short native rendered observations | Three short native rendered observations |

Rendered core God Test graphics receipts verify policy, persisted and loaded consistency, with VSync disabled. The headless helicopter has no display/VSync observation. Supplement quality, scale, FPS and VSync values are **saved/requested**, without an independent effective viewport/preference readback. Its renderer, 1080p captures, native flight state, skins, world lighting and camera changes are observed. Direct quick-flight impact/technical launches likewise do not inherit an effective graphics-profile claim merely from their copied profile.

The ten selectable planes are `jensen-das-ugly-stik-60`, `stik-electric-6s`, `gp-extra-300s-60`, `extra-300-electric`, `guaro3d-twin-porter`, `p51d-mustang-120`, `f4u-corsair-250`, `sebart-avanti-s-a200-p100rx`, `turbo-lumber-evolution` and `moonrunner-x99`. Electric Stik, Mustang and Moonrunner received night core cases; Porter and Corsair received sunset cases.

| Other vehicle | Observed behavior on both hosts |
| --- | --- |
| `xcell-60-research` | 8 s hover; 0.94–1.19 m AGL; maximum drift 0.80 m Megatron / 0.81 m Uranio |
| `openrc-fpv5-x1` | About 8 s hover; 1.27–1.53 m AGL; drift about 0.001 m |
| `mt8-bisonte` | 8 s commanded drive, 18.99 m; braking speed 0.30 / 0.27 m/s |
| `monster-car-2` | 8 s commanded drive, 9.13 m; braking speed 0.29 m/s |
| `rc-blimp-5m` | 8 s commanded cruise, 17.02 m; minimum clearance 5.29 m |

All 30 accepted core cases have zero formal engine errors, complete routes and unforced exit 0 without leaked objects. Helicopter native admission excludes the default ClubField lake; the optional separate ground-vehicle native extension is absent. Reference coverage for these domains is deliberate. Megatron's first rendered helicopter hover completed, but our overbroad native requirement made that report ineligible; a subsequent rendered correction was guard-interrupted, so the accepted confirmation is headless. Original car native-required refusals and all corrections remain retained.

The hidden CLI installations `stik-glow-61fx-2t`, `stik-glow-55ax-2t` and `stik-glow-fs64v-4t` advanced 2.75–2.90 simulated seconds on Megatron and about 5.06 seconds on Uranio, using native physics with no fault/crash and clean closure. These are short observations of candidate engine installations sharing Stik geometry, outside the selectable Home roster. Data-only propeller variants and explicitly non-flyable research entries were not counted as playable aircraft.

## Skins, FPV and lighting

Each host exercised Stik `neon_ronin` by day and night, electric Stik `honeybee` at night, Corsair `blueangels` at sunset, Turbo Lumber `vitral` by day and Moonrunner `bolido` at night. Selected and loaded paint identities agreed. All six flights advanced healthy native states without pilot failure.

The Stik day/night flights covered pilot, chase, FPV, flyby, orbit and closeup, with asserted ordinary **C** forward and **Shift+C** reverse cycling. Night World receipts give Sun elevation **−22.7901858°**; sunset gives **+0.4999754°**. The session time preset, actual World readback and captures establish lighting; a legacy midday preference field alone does not. Day/night FPV and night-aircraft images were inspected. Night terrain is very dark, leaving pilot visibility/acceptance unresolved.

## Runway contact, takeoff and deliberate crashes

Both hosts additionally completed the supported stock-Stik God Test runway-takeoff phase, about 9.5 simulated seconds: rendered on Uranio and headless on Megatron. The following continuous flights are separate normal-input evidence. Each recording starts at tick zero, has positive initial wheel compression, reaches two rising observations above 18 m AGL with unsupported wheels, then receives guided dive commands before a terminal impact. No pose, velocity or collision state was overwritten.

| Host | Aircraft | Airborne observations, m AGL | Terminal impact tick | Rendering scope |
| --- | --- | --- | --- | --- |
| Megatron | Stik | 18.404 → 19.231 | 3089 | llvmpipe software image |
| Megatron | Electric Stik | 18.091 → 18.870 | 2740 | Headless functional confirmation |
| Uranio | Stik | 18.992 → 19.406 | 2962 | RTX Forward+/Vulkan, 1080p |
| Uranio | Electric Stik | 18.848 → 19.238 | 2757 | RTX Forward+/Vulkan, 1080p |
| Uranio | GP Extra | 18.044 → 18.433 | 3981 | RTX Forward+/Vulkan, 1080p |

All five original recordings have complete exact replays from tick 0 through their impact tick, `status=ok`, `solver_changed=false`, matching recorded/current solver and native backend identities, and matching recording hashes. Their feedback command tapes differ; this is replay of each observed flight, not a controlled cross-host physics comparison. Analytic exports recompute reference-backend analysis with `solver_changed=true`; they are separate from exact native replay evidence.

Megatron's software Stik observation changed viewport scale to 0.5, MSAA to 0 and the per-frame physics catch-up allowance to 240; fixed physics frequency remained 240 Hz and the replay retained `dt=1/240`. This slow software-rendered observation does not qualify UHD 630 rendering or real-time performance. Its electric software attempt was interrupted; the fresh headless flight closed cleanly before the guard interrupted its analytic export. A separately admitted, single-CPU native replay subsequently completed without AppRoot/World loading. Two completed Megatron impacts satisfy the requested two-or-three-aircraft coverage; no third flight was admitted after the host-health limit.

Uranio's initial GP Extra attempt stayed on the runway with zero RPM because its finite-glow engine requires the normal **F7** starter. That failed mission and complete recording/replay remain separate. One corrected attempt started at zero throttle, verified a running engine and completed takeoff/impact. Inspected crash captures show structural breakup and accident/repair UI; GP Extra shows destroyed state. Real crash mechanics and repair-price accuracy are not validated here.

## Findings and limits

Cars complete the movement/braking contract but run far below real time on both hosts. Bisonte's complete drive phase spans 8.4 simulated seconds in 37.53 wall seconds on Megatron and 28.57 on Uranio; Monster Car spans 8.85 in 52.95 and 35.74 seconds. These phase totals include the maneuver's settling/braking portion. Native fixed-wing success does not qualify the reference ground-vehicle performance gate.

Full-session loading stalls and missed loading targets remain in the raw samples. For example Megatron's accepted Stik startup takes 19.33 s and loading 7.66 s against 5/2 s targets. Flight percentiles exclude those phases; preparation warmed caches, so this is not an OS-cold or repeat-qualified benchmark.

On Megatron, camera-health trips ended several owned groups despite reduced graphics and later software/headless operation. Some refusals/trips occurred with no application active, so their cause is unresolved; they cannot all be attributed to simulator GPU load. Original interrupted attempts remain retained. On Uranio, startup-only shutdown hangs and a Weston kiosk-shell general-protection fault are unresolved; recovery with a temporary desktop-shell compositor completed the final campaign. Eight bare `OpVectorExtractDynamic is not supported yet.` notices are retained separately from the formal ERROR count. Actual drawing was observed.

This campaign establishes the stated software scenarios, drawing observations and exact replay scope. It does not establish full CI, physical flight/crash realism, radio/calibration behavior, physical display presentation or target-hardware performance qualification.

## Host closure and retained evidence

Physical guards retained temperature, memory pressure, kernel/GPU faults and existing Frigate camera checks; only owned cgroups were stopped. Observed maximum Megatron CPU temperature was 78°C; Uranio recovery maxima were 69.5°C CPU / 73.97°C GPU. No other guest or service was stopped or reconfigured.

Final independent receipts show no Godot/Weston processes, released host and guest pool locks, absent owned cgroups and both containers running as found. Megatron's final light-replay owner closed with `tripped=false`; earlier trips and the empty-group cleanup after a failed guard startup remain explicit. At closure Megatron's eight camera feeds/processors measured 5.0–5.1 FPS with zero skipped FPS; Uranio's camera measured 5.1 FPS.

Large raw artifacts stay outside Git. Local collections are `tmp/meg-baseline-20261211b/collected-final/files`, its `host-final/files`, and `tmp/uranio-baseline-20261211b/evidence/{campaign-final,host-final}`. Megatron's 768 campaign payload files and 165 host payload files were verified against their archive manifests, and Uranio's 950/40 members against its sealed archives. The summary records original report/recording hashes, not rebuilt reports.

| Sealed archive | SHA-256 |
| --- | --- |
| Megatron `completed-evidence.tar.gz` | `2ae3b0377324567dd8378ef3dc6f2a195ce126c756505a11486fab3b1470e3a6` |
| Megatron `host-final.tar.gz` | `925ea3588be3af2c7a3621bb6b93a98936399e0a6c5a01f3c1320311034bd6c1` |
| Uranio `campaign-final.tar.gz` | `728cadedb5e2c87fb33a4d2ec27c5c8f027fb62c37fa26ca7604cacc7391d855` |
| Uranio `host-final.tar.gz` | `a38a93780162c5d0189d350be904566be59c248baf4f3b1997c9bc14c5d2a3ef` |

For reacquisition, retrieve `sealed-20261211-broad/` inside each retained campaign: `megatron-pve` CT206 at `/opt/openrc/baseline-d73405fcd-20261211b` and `uranio-pve` CT603 at `/srv/openrc/baseline-d73405fcd-20261211b`. These directories retain the exact archives above, final report/JSON, reducer, final teardown receipt and checked `SHA256SUMS`. Original host owners are `/var/tmp/openrc-baseline-20261211{b..j}` and `/var/tmp/openrc-uranio-baseline-20261211b{,-r2}`. Preserve frozen snapshots, manifests, scripts and failed attempts; omit generated caches/profile bulk. To regenerate the summary, restore the extracted directories to the local paths above and run the `build-summary.py` named and hashed in the JSON. Follow [God Test admission and execution](../../../tools/godtest/README.md#commands) before any rerun and the [flight-log contract](../../FLIGHT-LOGGING.md) for replay scope. No rerun against a newer checkout reproduces this frozen baseline identity.
