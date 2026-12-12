# Ángela M1 standard graphics baseline, December 12, 2026

The target is the fanless MacBookAir10,1 with a seven-core M1 GPU and 8 GiB unified memory. The measured game is commit `2de1aefe540f34bc204805b5e0d4dd53d00c2de1`. The official ARM64 Godot 4.8 beta 2 editor has SHA-256 `2051c48febe532a5b156ffd8dd0c9381f74e40fde9177faff07a713851baba80`. Each launch uses a fresh private player profile and the same verified source and imported resources. The import passed the checked runner. Independent workloads have a 12-second cooldown.

Automatic chose Standard (Mobile/Metal), Medium scene detail, borderless mode, VSync enabled and no explicit FPS cap. System Profiler identifies a 2560 × 1600 Retina panel. On the active display configuration, Godot reports a 2880 × 1800 window, a 1920 × 1200 logical viewport and 2× display scale. MetalFX Spatial is available. Those coordinates do not establish the internal 3D render target or the timing of physical presentation.

## Vehicle movement

All 15 selectable vehicles completed both a daytime and a nighttime workload. The original 29 God Test attempts retained 96,059 frame intervals, including loading and menus. The table uses movement phases only. Means and 1% lows pool the actual intervals within each run. Longer phases contribute more frames. Each cell is a single device observation. [Vehicle metrics, including p99 and counts over 50 ms](vehicles.csv) · [All phases, counters, backend and resource summaries](fleet.json.gz) · [Original per-frame intervals and phase indices](frames.csv.gz)

| Vehicle | Day FPS / 1% low | Night FPS / 1% low | Longest movement interval, day / night (ms) |
| --- | ---: | ---: | ---: |
| Ugly Stik 60 | 34.3 / 27.0 | 36.8 / 30.3 | 55.6 / 46.8 |
| Stik Electric 6S | 47.4 / 35.9 | 36.4 / 29.8 | 32.4 / 34.7 |
| GP Extra 300S | 43.8 / 32.2 | 35.1 / 28.9 | 54.6 / 36.1 |
| Extra 300 Electric | 50.7 / 37.7 | 37.7 / 30.2 | 30.4 / 40.0 |
| Twin Porter | 46.1 / 35.8 | 36.2 / 29.3 | 32.2 / 46.3 |
| P-51D Mustang | 39.6 / 28.6 | 34.1 / 28.5 | 42.9 / 43.8 |
| F4U Corsair | 38.7 / 27.6 | 34.2 / 26.3 | 42.2 / 52.2 |
| Avanti S | 38.1 / 28.0 | 34.6 / 29.0 | 37.8 / 41.0 |
| Turbo Lumber | 46.7 / 36.2 | 36.1 / 29.6 | 33.0 / 35.0 |
| Moonrunner X99 | 49.9 / 37.1 | 37.4 / 30.5 | 39.6 / 35.5 |
| FPV5 | 60.0 / 41.6 | 59.9 / 48.3 | 33.4 / 61.9 |
| X-Cell 60 | 40.0 / 29.6 | 57.8 / 46.0 | 44.4 / 32.5 |
| RC Blimp | 28.7 / 20.8 | 27.5 / 19.1 | 55.1 / 56.9 |
| Bisonte MT8 | 29.4 / 9.9 | 30.2 / 18.7 | 125.3 / 54.4 |
| Nitro Monster | 24.8 / 14.7 | 24.5 / 15.4 | 70.9 / 66.3 |

The regular workloads use God Test process intervals. The supplementary FPV5 and X-Cell night workloads measure post-draw intervals and verify takeoff, hover and 98% lunar illumination. This difference limits comparisons across clocks. The three additional glow-engine Stik installations each completed a day and night circuit via their research launch route. [Supplementary phases and device setup](supplement.json) · [UI, lake, departure and supplementary samples](extra-observations.zip)

The two cars selected the native ground backend. The fixed-wing aircraft requested native physics, then selected the GDScript reference because the stock collision-world fingerprint differed from the screened Mac identity. The headless guard found 6,139 proxies and failed both fingerprint checks. The X-Cell also used the reference backend in this lake terrain. These measurements characterize the game as launched on this revision. [Verified capture identities](capture-audit.json)

On the Bisonte, the daytime 125.27 ms interval ended 0.127 s into the drive. Five driving intervals exceeded 50 ms by day and two by night. The Nitro recorded three such intervals in each drive. The Bisonte and Nitro drives each requested eight seconds of sampling. Their 1% tails therefore cover only a few frames. Loading, return to Home and startup have separate rows in the phase report.

The original Moonrunner night circuit paused after loss of focus. A retry found the desktop locked. After unlock, the same manifest completed with zero engine errors and 3,464 verified frame intervals. Together with the original matrix this gives 99,523 retained intervals. [First retry diagnostics](focus-retry.json.gz) · [Recovered night circuit](focus-unlocked.json.gz) · [Recovered frame intervals](focus-unlocked-frames.csv.gz)

## Ground departures

An independent keyboard pilot exercised the normal Home flight entry. The electric Stik, Corsair, Twin Porter, electric Extra and Turbo Lumber confirmed sustained climb from the runway. The GP Extra succeeded after an F7 engine start verified by combustion, RPM and fuel. Its original full-throttle run had remained stationary. A separate launcher attempt failed before delivering F7. The P-51 initially hit a paddock fence at 45.3 m/s. With its model-specific rotation procedure it unloaded the wheels inside the runway and climbed. The Moonrunner used its supported hand launch. [Departure verdicts, settings and raw-frame hashes](departures.json)

The Avanti reached 38.85 m/s airspeed in the first runway trial, stayed at wheel height and hit a cow beyond the runway at 36.7 m/s ground speed. Its daytime and night airborne circuits both completed. With 20° START flaps and the dedicated rotation pilot, the Avanti unloaded the wheels at 22.71 m/s airspeed inside the runway and climbed to 11.24 m above ground.

## Home, settings and paint

Times run from dispatch of the input through the verified action and a subsequent Godot draw. The maximum frame interval comes from the bridge process sampler in the same action window. Skin selection waits for the replacement preview and reads the livery on the rendered airplane. One sample per action includes bridge and observer overhead. [All 21 actions, frame statistics and original capture hashes](ui.json)

| Action | Ready and next draw | Longest process interval |
| --- | ---: | ---: |
| Open settings | 0.348 s | 225.48 ms |
| Open controls | 0.270 s | 163.40 ms |
| Open help | 0.164 s | 67.53 ms |
| Open Workshop | 2.853 s | 1396.51 ms |
| Hide birds | 0.150 s | 55.47 ms |
| Restore birds | 0.181 s | 81.31 ms |
| Disable tree detail | 0.149 s | 56.43 ms |
| Restore tree detail | 0.170 s | 72.22 ms |
| Select Corsair and rebuild preview | 6.213 s | 282.11 ms |
| Open skins | 0.122 s | 37.95 ms |
| Apply Carbon 12 | 5.555 s | 288.17 ms |
| Apply Coastal Three Tone | 5.220 s | 284.95 ms |

The two bird groups changed from 1 and 14 visible instances to zero, then returned to their original counts. The scene registered six trees. The launcher verified the tree visibility change and restoration of Full detail. Aircraft, livery, language and display settings matched the pre-test state at shutdown.

## Runway, lake crossing and impact

The Stik started on the ground. Separate initial states place the same live aircraft outside the shoreline for the crossing and above the lake for a reproducible vertical impact. Both runs verified entry and exit using the actual shore polygon. The crash trigger and material both reported water. Night had 98.27% lunar illumination, with the Moon 19.07° above the horizon and the Sun 22.79° below it. [Phase measurements, instrumentation hashes, lighting and collision witnesses](lake.json)

| Phase | Day FPS | Day 1% low | Day max ms | Night FPS | Night 1% low | Night max ms |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Ground takeoff | 45.23 | 31.93 | 37.76 | 54.70 | 44.75 | 24.28 |
| Directly over water | 60.00 | 58.87 | 16.99 | 59.99 | 57.27 | 17.46 |
| Water impact and crash presentation | 55.37 | 8.97 | 111.44 | 55.55 | 8.99 | 111.25 |

Each first crash draw took about 111 ms. Both draws coincided with increases of three in the draw pipeline counter and three in the specialization counter. These counters can describe overlapping work. The samples establish temporal coincidence only. The independent observer measures Godot post-draw intervals and drops the first interval of each segment. The 1% low is the reciprocal of the mean of the slowest 1% of intervals (rounded down, minimum one).

## Reproduce the measurements

1. Check out the measured revision on the admitted Mac. Install the qualified runtime libraries, use the named ARM64 editor, import the project with the checked runner, and freeze the source and imported resources using God Test. The exact source and engine receipts accompany every original case.
2. Extract the [workload manifests, observers and reducers](inputs.zip). From the checkout, use its pinned Python and run `python "$inputs/matrix/campaign.py" run --source "$checkout" --out "$inputs/matrix" --snapshot "$snapshot" --godot "$engine"` with the script path resolved from the extracted inputs. Run the supplied plan directly to preserve its configured workloads. The extra daytime Stik clear-sky run is a control for the Classic sky baseline. Daytime rotor workloads require a clear sky. Vehicle activity workloads require calm weather. The seed for all scheduled God Test flights is 1253.
3. For Home, run `python "$inputs/ui/ui_baseline.py" --snapshot "$snapshot" --godot "$engine" --out "$results/ui" --pause 12` from the checkout. For the lake, run `python "$inputs/lake/lake_baseline.py" --time day --snapshot "$snapshot" --godot "$engine" --out "$results/lake-day"`. Repeat with `night` and its own output path. Use `matrix/supplement.py` for rotor nights and the separately identified research aircraft. Provide `--source`, `--snapshot`, `--godot`, `--out`, `--vehicle` and `--clock`. Leave 12 seconds between independent launches.
4. The device archive is `~/OpenRC-m1-work/standard-20261212-2de1aefe/` on Ángela. It contains the frozen source, snapshot and import receipts, per-case reports, frame streams, trajectories, launch profiles, GPU/resource samples and engine logs. The per-case retention receipts and stream trailers carry byte counts and SHA-256 digests. To verify a copied matrix, run `python "$inputs/reduce_fleet.py" --source "$checkout" --matrix "$results/matrix" --out "$results/fleet.json"`.

Each supplemental departure uses `runway/runway_baseline.py` with the measured snapshot, engine, aircraft ID and a fresh output directory. The GP Extra engine-start and P-51 rotation pilots are under `runway/retry` and `runway/rotation` in the input archive. The Avanti START-flap pilot is under `runway/jet`. All observers and pilots were installed only in private launch copies.

The same compact baseline is retained in `baseline-report/` under the device archive. Its file checksums were verified on Ángela. [SHA-256 manifest](SHA256SUMS)
