# OpenRC GOD TEST

GOD TEST runs repeatable app sessions without a person at the controls: normal startup, Home selection, a flight or drive,
and the return to Home. It covers fixed-wing aircraft, the helicopter, the FPV quad, the RC cars, the airship and the Club boats, and writes a
report with outcome, frame pacing, loading, memory and errors.

The automatic pilots are experimental. A completed command is not physical validation, and exit 0 does not mean that a
performance target or a machine is qualified.

- Remaining work, step status and evidence: [implementation plan](../../docs/plans/god-test.md). The
  [scenic and crash tour, GOD-12-R2](../../docs/plans/god-test.md#4a-planned-scenic-and-crash-tour), is planned, not
  implemented.
- Ugly Stik → Avanti → Corsair campaign, hardware requirements and limits:
  [three-aircraft performance tour](PERFORMANCE_TOUR.md).
- Agents: use the `openrc-godtest` [skill](../../.agents/skills/openrc-godtest/SKILL.md).

## Quick start

Add the launcher to the current shell, from the repository root. It finds the checkout itself, so it then works from any
folder. It uses `python3` (`py -3` or `python` on Windows); set `OPENRC_PYTHON` to choose another interpreter.

```sh
export PATH="$PWD/tools/godtest:$PATH"
godtest list --brief                 # every scenario
godtest run smoke --headless         # a short functional check
godtest run stik-club --dry-run      # print the resolved case without running it
godtest run stik-club
godtest report --latest --brief      # one-screen result
godtest fps --latest                 # FPS, stutters and what to investigate next
```

```powershell
$env:Path = "$(Resolve-Path tools/godtest);$env:Path"
```

`python tools/godtest/godtest.py …` is equivalent. A headless run checks behavior only; use a rendered run at 1920×1080 on a
machine with no competing GPU work for performance. Rendered campaigns run one at a time.

## Commands

| Command | Use |
| --- | --- |
| `list [--brief] [--family plane\|helicopter\|drone\|car\|airship\|boat\|glider\|floatplane]` | List scenarios. |
| `run SCENARIO` | Run one scenario. |
| `campaign SCENARIO…` | Run up to 32 named scenarios in order, sharing one project snapshot. |
| `quick` | `smoke`, `helicopter-hover` and `drone-hover`. |
| `graphics-standard` | Stik and Avanti runway circuits, then eight seconds of FPV hover and airship cruise. For shared graphics changes. |
| `performance-tour` | The three-aircraft [tour](PERFORMANCE_TOUR.md). |
| `all` | The fixed `all-v1` list: `ugly-standard`, `ugly-night`, `jet-circuit`, `transitions`, `green-paradise`, `memory`. |
| `fleet` | A circuit for each base airplane. Select individual variants with `run --vehicle`. |
| `vehicles [VEHICLE…] [--vary]` | [Every vehicle one by one](#every-vehicle-one-by-one), newest first. |
| `matrix` | Five risk-based combinations of light, weather and detail; not full coverage. |
| `memory [--cycles 50]`, `soak [--minutes 30]` | Repeated Home and flight cycles (default 10); a long circuit (default 30 minutes). |
| `report [DIR\|--latest] [--brief\|--json] [--rebuild]` | Read a saved run or suite. Only `--rebuild` rewrites its report files. |
| `diagnose` or `fps [DIR\|--latest] [--fps 60] [--json] [--out DIR]` | [Investigate a saved run](#diagnose-a-saved-run). |
| `compare --baseline A --candidate B [--phase P] [--vary-shadows] [--out FILE]` | Compare two matched cases. |
| `shadows DIR --stats EXE` | [Recheck native shadow pairs](#inspect-standalone-native-shadow-pairs). |
| `resume SUITE --out DIR` | Retry the failed cases of a suite against its original snapshot. |
| `runs [--root DIR] [--limit 20]` | List recent runs with their verdicts. |
| `clean [--keep-snapshots 1] [--runs-older-than DAYS] [--root DIR] [--dry-run]` | Delete cached snapshots and, on request, old runs. |

```sh
godtest run helicopter-hover
godtest run bisonte-drive --sample-s 6
godtest run ugly-standard --time night
godtest run jet-circuit --weather gusty --time sunset
godtest run ugly-standard --phase landing --entry isolated --start airborne
godtest campaign porter-pass mustang-pass bisonte-drive nitro-drive blimp-cruise
godtest campaign bisonte-drive nitro-drive sendero-drive neve-drive --start track --headless
godtest run soak --vehicle big-gasser-123 --paint diamond_gp123 --camera chase --sample-s 30
godtest performance-tour --repeats 3 --out tmp/performance-tour/baseline-01
```

### Every vehicle one by one

`godtest vehicles` runs each vehicle a player can choose on its own route, newest first. Name vehicles to run only those, in
your order. Airplanes fly the `vehicle-workout` scenario, which requires native physics:

| Phase | What it does |
| --- | --- |
| `full_throttle` | A full-power pass over the field near 40 m. |
| `high_climb` | A full-power climb to 250 m above the ground. |
| `stunts` | Right roll, left roll, loop, inverted flight, snap roll, spin and dive. Each ends in level flight before the next. |

The other families keep their existing maneuvers, including both boat surfaces, the Bisonte ramp and the blimp turn. By default
every airplane flies the same calm, clear day, so their frame times can be compared. `--vary` gives each airplane another time,
weather, sky and camera. Explicit options such as `--time night` win over both.

The stick positions are not calibrated per airplane. A stunt that an airplane cannot complete is reported and does not fail the
run. A phase fails when the airplane crashes, drops below 35 m or does not fly level within 25 seconds of a stunt. With
adaptive resolution on, one long frame can leave too few clean frames to judge the controller. The flight still passes and the
report adds `PERF not qualified`; any other controller fault fails the run. Check the
maneuvers without a display first, with any airplane ids after the last `--`:

```sh
python3 tools/godot/run_checked.py --timeout 290 -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy --script ../research/performance/godtest/test_workout.gd -- a10-thunderbolt
```

### Options for runs and suites

Campaign options apply to every case. `--help` lists all values. `quick`, `graphics-standard` and `performance-tour` have
fixed rosters and phases, so they refuse `--phase` or `--vehicle` overrides; `campaign` refuses `--vehicle`.

| Group | Options |
| --- | --- |
| Conditions | `--vehicle` (or `--aircraft`), `--start runway\|airborne\|hand_launch\|track\|lake`, `--landscape club_field\|green_paradise`, `--rc-track auto\|on\|off`, `--time`, `--weather`, `--sky`, `--seed`; `--paint ID` (`run` only) |
| Display | `--headless`, `--resolution` (1920x1080), `--window-mode windowed\|borderless`, `--camera`, `--max-fps` (0 is uncapped), `--vsync-mode` |
| Rendering | `--rendering-method`, `--rendering-driver`, `--render-thread`, `--scene-detail`, `--render-scale 100\|85\|75\|67\|50`, `--dynamic-resolution-fps`, `--dynamic-resolution-source`, [shadow options](#compare-in-game-shadows) |
| Graphics policy | `--graphics fixed` (default) keeps the comparison workload; `automatic` uses the product's own choice for this GPU |
| Duration | `--phase`, `--entry continuous\|isolated`, `--sample-s`, `--pause-s` (5–60), `--cycles` (1–50), `--repeats` (1–20), `--timeout-s`, `--phase-timeout-s` |
| Evidence | `--resources`, `--fail-fast`, `--captures`, `--no-captures` |
| Files | `--out` (a new folder), `--snapshot FILE`, `--fresh-snapshot`, `--godot EXE`, `--manifest FILE` (`run` only), `--dry-run` |

- `--dry-run` prints the resolved cases, time limits and the managed admission budget. It also shows a complete manifest
  example. Unknown fields and unsupported combinations are refused.
- A continuous `--phase` includes the phases before it. `--entry isolated` starts that phase from a new flight; an isolated
  approach or landing needs an airborne stock Stik at calm Club Field.
- `--resources` needs the [pinned psutil environment](../godot/README.md#process-ram-io-and-storage-pt1h-r4).
- `--paint` selects a stock finish for an airplane or a [paintable boat](#boat-paints). A different loaded finish invalidates the measurement.
- `--repeats` repeats runs. It does not give an alternating A/B comparison or statistical confidence.

### Scenarios

| Scenario | Activity |
| --- | --- |
| `startup`, `loading`, `smoke` | Startup only; selection and loading; a short flight with a pause. |
| `ugly-standard`, `ugly-night` | The full Stik route: takeoff, circuit, roll, loop, approach, landing and stop, with pause and lighting changes. |
| `ugly-club-short` | Stik takeoff, climb, flag, pause and right circuit. |
| `stik-club` | Take off, turn right, cross the pavilion westbound and stabilize. |
| `jet-circuit`, `runway-menus` | Avanti right circuit; one tour case with a runway circuit and menus. |
| `club-circuit` | The flight a player gets by default: the Stik flies around the runway with the [RC car circuit](#rc-car-circuit) installed. |
| `transitions`, `green-paradise`, `kyoto` | Settings and environment changes; a flight at the second and third landscapes. |
| `porter-pass`, `mustang-pass`, `a10-pass` | Short airborne flights. The A-10 is experimental. |
| [`corsair-fireworks`](#corsair-fireworks) | Check toy releases, sounds, trails, impacts and cleanup on any airplane, the helicopter or the blimp. The Corsair is the default. |
| `big-gasser-pass`, `mega-stick-pass` | Short airborne flights of **experimental** aircraft. See [Big Gasser flight limits](../../docs/research/big-gasser/2026-12-16-flight.md). |
| `helicopter-hover`, `drone-hover` | Arm, climb to 1.2 m or 1.5 m, and hold for five simulation seconds. |
| `bisonte-drive`, `sendero-drive`, `neve-drive`, `nitro-drive` | Drive straight, brake and hold a stop. MONSTER CAR 2 starts on the runway and the other vehicles start on the dirt track. All accept `--start track` or `runway`. |
| `bisonte-ramp`, `bisonte-ramp-full` | Jump the tabletop at about 4.55 m/s, or at full throttle, then turn and brake. |
| `blimp-cruise`, `blimp-turn` | Cruise forward; or fly out, turn right and return to the pilot. |
| `sprint-oval`, `sprint-waves` | Sprint 460 on the Club lake in calm water or waves. |
| `manta-electric-oval`, `manta-electric-waves` | Manta 720 Electric with the default 5 Ah pack. |
| `manta-nitro-oval`, `manta-nitro-waves` | Manta 720 Nitro with a full 300 mL tank. |
| `glider-glide` | The Soaring Trainer glides straight over its own training field. |
| `heron-taxi` | A Heron 110 taxis straight on the calm Club lake. `--vehicle` selects the G30 (default), N120 or E6S. |
| `memory`, `soak` | See the commands above. |

Only the stock Stik has takeoff, aerobatic and landing profiles. Pass criteria for the short activities:

- **Hover:** within 0.6 m of the target height and 3 m of the start, at 1.5 m/s or less, for the whole hold. Rotor flights need
  a calm, clear day at Club Field. The helicopter allows only `--camera pilot`; the quad allows `fpv` and `pilot`.
- **Drives and cruise:** at least 0.5 m forward at 0.35 m/s or more for `--sample-s` (2–8, default 4) simulation seconds, at
  calm Club Field. Cameras are `chase`, `pilot` and `orbit`. Cars must then stay at 0.30 m/s or less for 60 intervals, upright
  and on their tires. Compare entry speed and surface before comparing braking distances. The cruise needs 1 m of clearance.
- **`glider-glide`:** the same distance and speed as the cruise, 1 m clear of the ground. Cameras are `pilot` and `closeup`.
- **`heron-taxi`:** the same distance and speed, rising no more than 0.3 m from rest. Cameras are `pilot` and `chase`. It does not
  test takeoff or landing. The glider and the Heron need a calm, clear day and run in scenes with their own light and sky.
- **Ramps:** takeoff, supported landing and at least 0.25 s stopped. A disabled car fails. Check the final damage even when the
  full-throttle run completes.
- **`blimp-turn`:** within 50 m of the pilot, above 3 m, finishing within 12 m. Event ticks are in `pilot.maneuver`.
- **`stik-club`:** within 220 m of the pilot, crossing at 30–60 m, within 60 simulation seconds. The report checks the gates
  against `trajectory.csv`.

<a id="sprint-460"></a>

### Club boats

Compare the lake conditions in each boat's own scenario pair.

```sh
godtest campaign sprint-oval sprint-waves --camera chase
godtest campaign manta-electric-oval manta-electric-waves manta-nitro-oval manta-nitro-waves --camera chase
```

The other views are `pilot` (shore) and `fpv` (onboard). Runs select the boat at Home, set Calm or Waves through the launch controls, press Launch, arm at neutral and apply
88% throttle through the ordinary scene tick. The first three gates must register in order, with at least
`--sample-s` seconds of continuous motion (2–8, default 6). A short sample still runs through the east bend.
The report checks the sampled trajectory against the opening straight and bend. Longer samples can
end west of the launch point after the fourth gate. The forward displacement then has a negative sign.
The pilot reports electric charge as a fraction or remaining nitro fuel in mL. Use the separate
[three-lap driver](../../research/rc-speedboat/oval.gd) for course completion.

Check `runtime.json` under `identity.physics` for the installed `hull` (native or reference), lake digest,
`waves` and `effects` (wake enabled). Low scene detail omits the airborne spray quads. Set `OPENRC_BOAT_REFERENCE=1` for the reference hull
or `OPENRC_BOAT_EFFECTS=0` to disable wake and spray for a comparison.
A native hull accelerates the strip loads. The rest of the boat session still runs in Godot.
Use `--headless` for functional checks only. Compare FPS at the same view, renderer, display size and effects setting.

#### Boat paints

Use `run --paint` with a stock ID. Each command selects a finish at Home, launches the boat, rounds the first bend and returns to Home.

```sh
godtest run manta-electric-oval --paint caoba_nautica --headless
godtest run manta-electric-waves --paint arrecife --headless
godtest run manta-electric-oval --paint pulso_boreal --headless
godtest run sprint-waves --paint laton_remachado --headless
```

Sprint also accepts `marea_electrica`. Manta Nitro shares the Electric mesh but only offers Factory. Omit `--paint` for the ordinary scenario. Use `--dry-run` to check an ID against the selected boat before launching.

For an explicit paint, compare `paint` in `manifest.requested.json` with `identity.flight_aircraft.paint` and `identity.returned_paint` in `runtime.json`. The driver checks the loaded visual for texture fallbacks and verifies the selection on return. Inspect the [artwork and tier checks](../boat/README.md#stock-paint) separately. A matching ID cannot establish that the artwork is aligned or legible.

### RC car circuit

Flights from Home have the RC car circuit at Club Field by default, and scenarios follow that default. Native fixed-wing physics
flies it on Linux and Windows with a current native library. On macOS such a flight runs on the GDScript reference
([NK-15](../../docs/plans/native-kernel-roadmap.md#nk-15--club-circuit-terrain)).

- Comparable baselines keep `rc_track: off`: `runway-menus`, `performance-tour`, the two airplane cases of
  `graphics-standard`, and airplane `--cadence-pair` runs. Their frame rates do not describe a default Club flight. `run
  runway-menus --rc-track on` measures that flight and still requires native physics, so it fails on macOS.
- `club-circuit` measures the default flight. `--rc-track` selects the circuit for other airplane and FPV scenarios.
- `SETUP` in the summary shows the backend and circuit that were flown; `identity.rc_track` has the course identity. A flight that
  differs from the request fails.

### Compare fixed and adaptive resolution

On a [supported Compatibility/OpenGL device](PERFORMANCE_TOUR.md#dynamic-resolution-flight-comparisons), this runs each case
first at a fixed scale and then with dynamic resolution:

```sh
godtest campaign bisonte-drive nitro-drive blimp-cruise --cadence-pair 30 --sample-s 6
godtest fps --latest --fps 30
```

`--cadence-pair` takes 30, 60, 90 or 120. By default both runs use automatic graphics, low detail, the classic sky and a 75%
scale (85 or 100 are also allowed); the adaptive run may go down to 67%. Leave the frame rate uncapped and VSync off. Rotor
flights, headless runs and captures are not supported. The target guides the controller; `fps --fps` sets only the offline budget.

Read `frame_pacing.cadence` in the JSON, or the DRS line:

- `fixed`: dynamic resolution was off and the scale was right at both ends.
- `verified`: controller, draw and decision evidence agree. Check the minimum and final scale. Zero changes can be valid.
- `observed_unverified` or `unverified`: incomplete evidence. Leave it out of comparisons.

One pair cannot establish a speedup or qualify hardware.

### Corsair fireworks

```sh
godtest run corsair-fireworks --headless
godtest run corsair-fireworks --vehicle jensen-das-ugly-stik-60 --salvo --headless
godtest run corsair-fireworks --vehicle mega-stick-biplane --captures
godtest run corsair-fireworks --vehicle xcell-60-research --salvo --headless
godtest run corsair-fireworks --vehicle rc-blimp-5m --captures
godtest run corsair-fireworks --fireworks bombs --captures
godtest run corsair-fireworks --fireworks rockets --time night --captures
godtest run corsair-fireworks --salvo --firework-vfx high --captures
godtest run corsair-fireworks --firework-vfx reduced --headless
godtest report --latest --brief
```

The scenario defaults to the F4U Corsair. Use `--vehicle` with any ID in the `vehicles` list from `godtest list --family plane`,
including Mega Stick variants. The scenario saves the load for the selected vehicle in an isolated profile and verifies the Home
selection. God Test sends X and M presses and releases through the flight viewport during the listed phase.

| Vehicle | Start | Release phase |
| --- | --- | --- |
| Any airplane | Airborne | `recover` |
| X-Cell helicopter (`xcell-60-research`) | Club Field pad, then takeoff | `rotor_hover` after settling above 1 m |
| Blimp (`rc-blimp-5m`) | Airborne at Club Field | `airship_cruise` |

The helicopter uses the daytime, calm, clear pilot view from `helicopter-hover`. The blimp uses the calm `blimp-cruise`
route and its GDScript physics backend.

The default `--fireworks both` drops one bomb and fires one rocket about 0.7 simulation seconds later.
Choose `bombs` or `rockets` to isolate a toy. Add `--salvo` to release every mounted toy together, up to two bombs
and four rockets. The three firework options apply to `run corsair-fireworks`. Campaigns use the scenario defaults.

| `--firework-vfx` | Exhaust instances per toy | Confetti per impact |
| --- | ---: | ---: |
| `standard` (default) | 60 | 128 |
| `high` | 108 | 256 |
| `reduced` (Reduce aircraft flashes) | 0 | 0 |
| `off` (Aircraft show effects disabled) | 0 | 0 |

The brief result includes launch and impact counts, surfaces and the last cleanup tick. Each entry in
`runtime.json` under `phases[].fireworks.launches` identifies the rack, toy size factor, launch position and velocity, impact point
and surface, observed ticks, instance counts and audio streams. Positions use render axes in metres with Y up.
The observer compares the mounted and airborne sizes, samples terrain and waves independently and checks any
obstacle against the installed scenery. The `drag_v1` records include generation, shot ID, rail axes, motion backend,
launch wind, motor acceleration, burn duration, drag, an airborne sample, contact offset and radius, and a single terminal event.
The report reconstructs the powered and coast segments independently. The contact spheres have radii of 24 mm for rockets
and 43 mm for bombs before scaling. Their centres run along the body axis. The surface check uses the nose, middle and tail.
The scenery check uses seven overlapping spheres. Older unversioned receipts retain their parabolic path and 40 mm scaled radius.

Launch and impact observations include the pilot camera and conservative frustum bounds before any photo override.
A scenery ray reports possible obstruction. It cannot determine which pixels were visible. Headless observations leave visibility unknown.
The observer must see each display, its meshes and its voice freed when the 2.8-second burst ends, within one frame
of simulation time. Earlier runs without these observations cannot certify contacts or cleanup.

The bomb whistle or rocket whoosh must play on the
flight bus (Master on the blimp) and change to a pop on contact. God Test mutes Master. Listen in a normal flight to assess the mix.
The [focused test](../../app/tests/test_toy_fireworks.gd) also exercises narrow terrain at five update rates, a wave, a bank, the circuit, a thin obstacle, radio switches, live quality changes, pause, crash and restart.

Add `--dry-run` to preview the launch sequence and filenames. With `--captures`, a temporary camera follows one
launch and one impact per selected kind, including in a salvo. Review the two or four `firework-*.jpg` images in
`report.html` for flame alignment, smoke visibility and confetti spread. The report checks the rack, frame order, timing, resolution
and hashes. Each required photo reserves its rack and stage. The observer allows one camera override per draw and
up to four pending encodes within the 64 MiB raw-image limit. If the queue fills, it retries within that stage and
records a missed window as a failure. Captures require a rendered Standard or High run and exclude timing comparisons. Use `--no-captures`
to skip the close-ups on a saved manifest. Headless runs check the launch and impact data, effect nodes and audio streams.

### Club cameras and captures

A rendered `stik-club` run switches between pilot, chase, FPV, a fixed elevated view, flyby and pilot again. **JPEG captures
are off by default.** `--captures` saves ten images for visual review. `--no-captures` keeps the same camera changes without
the draw callback, pixel readback or image jobs. Camera changes still affect timing.

- Review the `club-*.jpg` images in `report.html`. The tool checks draw order, framing and hashes; occlusion, livery and
  surface motion need a person (`club.visual=review_required`). `club.captures` records the mode.
- A fixed `--camera`, a headless run or `--phase loading` has no camera sequence and refuses `--captures`. In a campaign
  `--captures` applies to automatic club views and [Corsair fireworks](#corsair-fireworks). Preview the club photos
  under `club_pass.captures` with `--dry-run`.
- Old manifests with `views: "club"` and no `captures` field still require photos; override them with `--no-captures`.
- Images keep the full output resolution at JPEG quality 0.90. A full queue, missing callback or failed write fails the phase.
  Per-shot timing and the readback method are in `runtime.json` → `phases[].club_views.samples[].capture`.
- Capture runs are **not eligible** for performance comparisons, even with asynchronous readback.

### Compare in-game shadows

```sh
godtest campaign mustang-pass porter-pass drone-hover nitro-drive blimp-cruise \
  --shadow-pair auto shadowcore --scene-detail high --render-scale 100 \
  --max-fps 0 --vsync-mode disabled --sample-s 8 --out shadow-screen
godtest compare --vary-shadows --phase loading \
  --baseline shadow-screen/001-mustang-pass --candidate shadow-screen/002-mustang-pass
```

`--shadow-pair A B` runs two techniques in the given order. It cannot be combined with `--shadow-technique`, `--cadence-pair` or
captures. Reverse the order in a repeat to check for warm-up effects.

| Option | Values |
| --- | --- |
| `--shadow-technique` | `auto`, `shadowcore`, `native` (Godot directional shadows), `projected`, `off` |
| `--shadow-quality` | `current`, `low`, `medium`, `high`, `ultra` |
| `--shadow-distance` | `auto`, `near`, `field`, `far` |
| `--shadow-softness` | `auto`, `hard`, `soft` |
| `--shadow-aircraft-cue` | `auto`, `sun`, `vertical`, `off` (the last two disable the aircraft depth map) |
| `--shadow-cloud` | `on`, `off` |

- Every run command accepts these options. Omitted ones follow the graphics policy, and explicit ones override it. To remove all
  shadows use `--shadow-technique off --shadow-cloud off`. Manifests use underscores, such as `"shadow_technique"`.
- `shadows.samples` in the report shows the policy, light states, atlas and installation. Projector counts are not pixels, draw
  calls or visual coverage.
- `--vary-shadows` allows only the declared shadow differences. Loading phases can be eligible. A maneuver such as
  `--phase recover` returns `exploratory_observations` with `eligible=false` and exit 1, because the flight paths differ. Check
  `host_check` for the host and boot identity.

### Inspect standalone native shadow pairs

The [native pair workflow](../shadows/README.md#native-pair-admission) produces `plan.json`, `runs.json` and the trusted
`shadow_pair_stats` program:

```sh
godtest shadows /path/to/pair-directory --stats /path/to/shadow_pair_stats
```

It rechecks the original observations without changing the folder. Read `status`, `exclusions`, and each metric's `median_delta`
(B minus A) and `unresolved`. A rejected pair exits 1. The result covers standalone timing, not shadow selection in Godot or
visual correctness.

## Results and exit codes

Every case prints a one-screen summary and writes `summary.json`: verdict, root cause (the earliest decisive failure) and where
to look, backend and renderer, phases, slowest frames, loading, memory growth and engine errors.

| Exit | Meaning |
| --- | --- |
| 0 | All cases passed. |
| 1 | A failed or partial case, ineligible data, or `NOT_QUALIFIED`: valid, complete, rendered data that lacks only the required hardware monitoring. |
| 2 | Configuration or tool failure, or a lost display server. |
| 130 | Cancelled. The owned process is cleaned up and no later case starts. |

- A **lost display server** is an infrastructure fault, not a benchmark result. The suite stops, `suite.json` records
  `stopped: {reason: "display_lost"}`, and the summary shows `CAUSE    [infrastructure]`. Check the compositor log and retry.
- An accident, a missed deadline or a pilot leaving its area fails only that phase; the Home return and later cycles still run. A
  lost session, simulation fault or lost input ownership ends the run. `failure_snapshot` records the state at the first failure.
- An engine error makes the data ineligible but does not stop the scenario unless `--fail-fast` is set.
- A run ends early when the driver sends no progress within 90 s of bridge readiness, or its progress stops for three minutes.
- A completed stop does not prove a good runway landing. Check the reported wheel margin.

## Identity and isolation

- **Output.** Runs go to `tmp/godtest`, or to `OPENRC_GODTEST_OUTPUT_ROOT`. For a checkout on the Windows system drive, the tool
  uses an existing `OpenRC` folder on `F:`, `U:` or `D:`, in that order, and refuses to run when there is none.
- **Snapshot.** Each run uses a verified copy of the current tracked, changed and untracked inputs, so later edits to the tree do
  not affect it (`working_tree_changed` only reports them). Copies are cached in `snapshots/` under the output root, and an
  unchanged checkout reuses its copy. `--fresh-snapshot` forces a new one; `--snapshot <run>/snapshot.json` reuses an old one.
- **Disk space.** Before copying, the runner deletes snapshots that are neither among the newest two nor used in the last hour,
  then older ones if the copy plus 512 MB does not fit. It never deletes one in use. A saved run needs its snapshot for `resume` and `--snapshot`.
- **Imports.** On Windows and Linux a missing import cache is built in an isolated profile (`import-check/`). macOS needs a
  prepared cache. On managed hosts the queue worker prepares it.
- **Profile.** Each run has its own user profile: windowed by default, factory Stik paint, default sky, no update check, keyboard
  input, and no automatic restart after a crash. `identity.profile_overrides` lists the changes. macOS uses a private launch copy
  and a unique profile, described in the [tour guide](PERFORMANCE_TOUR.md#target-machines-and-display-contract).
- **Managed hosts.** `--godot`, `--out`, `--snapshot`, `--manifest` and `resume` are refused on an enrolled host. See the
  [managed route](PERFORMANCE_TOUR.md#managed-host-admission).
- **`resume`** keeps valid cases and retries failed ones. Keep the source suite, its ancestors and its snapshot at their recorded
  paths. A changed host or boot, or a missing execution receipt, can require a new campaign.
- Runs are new processes, but the operating system's file cache is warm or unknown. They are not cold-start measurements.
- The tool needs a source or debug build. Exported release builds are not supported.

## Measurements and reports

| File | Content |
| --- | --- |
| `summary.json` | The one-screen result. |
| `report.json`, `report.html` | Full verdict, phases, pacing, and the reasons why data is ineligible. |
| `runtime.json`, `events.jsonl` | Execution, identity, phase boundaries and engine errors by phase. |
| `trajectory.csv` | Accepted state, at most 10 samples per second. |
| `frametimes.json` | The frame stream (`openrc-godtest-frames-v1`). |
| `execution.json`, `bridge/engine.log` | Supervisor record and engine log. |
| `suite.json` | The cases of a suite. |

- Data, coverage, flight outcome and performance are separate verdicts. Missing data never counts as a pass. A software renderer
  keeps the data valid but gives `performance: not_qualified`.
- Phase tables assign a frame to the phase in which it **ends**, and use fixed limits of 16.667, 33.333, 50 and 100 ms. Very
  short phases have weak percentiles. Whole-session figures include loading and pauses.
- Simulation pace is checked over the whole phase and over one-second windows, so a slowdown followed by a catch-up stays
  visible. The rules are in the [tour metrics contract](PERFORMANCE_TOUR.md#metrics-evidence-and-verdicts).
- Engine memory is not process RSS. GPU sensors cover the whole device. Resource sampling starts after the bridge is ready, so it
  cannot show the startup peak.
- GOD TEST measures engine callback intervals, not what the monitor shows.
- The frame stream cannot be passed to native frame diagnosis, incident bundles or Perfetto export. Debug bridge snapshots have
  [another report](../debug/README.md#offline-slowdown-analysis-pt1h-r15-s3a).
- `compare` accepts matched, complete transition phases. An eligible pair is still exploratory. Matching of flight paths, replayed
  inputs and repeated-pair statistics are not implemented.
- If slow frames coincide with progress writes, repeat with `--out` on fast local storage and compare the phases.
- To test whether Home previews cause a difference, repeat the command with `OPENRC_HOME_PREVIEW_STREAM=off`, and keep that result
  apart from normal measurements. After a run, `identity.preview_retirement` and `identity.audio_retirement` show jobs or
  sounds that were still pending at exit.

Current limits are listed in the [tour guide](PERFORMANCE_TOUR.md#current-verification-limits), the
[plan audit](../../docs/research/god-test/2026-11-20-plan-audit.md) and its
[measurement follow-up](../../docs/research/god-test/2026-11-21-measurement-hardening.md).

### Compact tour summaries

A completed tour writes `tour-compact.json` with verdicts, FPS, percentiles, pace, loading, CPU and RSS per case.

```sh
python3 tools/godtest/tour_compact.py summarize <suite> [--out file.json] [--host H] [--label L] [--source S]
python3 tools/godtest/tour_compact.py compare old.json new.json [--phase runway_circuit]
```

The first command creates the file for an older suite; the second prints Markdown tables.

### Callback FPS and stutters

`godtest fps` shows active figures, which pool the frames inside requested, completed pilot phases. Loading, menus and frames that
cross a phase start are excluded. `transitions` lists the crossing intervals. Headless and ineligible runs have no active figures. The same
data is in `report.json` → `frame_pacing`.

`pilot_transition` records the longest interval crossing into a completed pilot phase. The brief prints a
`PILOT IN` line when it exceeds 33.333 ms. `after_start_ms` is the portion after the phase began. The optional
physics, tick and rendering figures cover the whole interval, including time before that phase.

| Field | Meaning |
| --- | --- |
| `fps_min`, `fps_mean`, `fps_max` | Longest and shortest intervals as rates; the mean is frames divided by time. |
| `fps_99_floor` | 1000 / P99 frame time. At least 99% of frames reach this rate. |
| `fps_p99` | P99 of instantaneous FPS, at the **fast** end. |
| `fps_1pct_low`, `fps_01pct_low` | Rate of the mean slowest 1% and 0.1%. An asterisk marks fewer than 100 or 1,000 frames. |
| `stutter_frames`, `stall_frames`, `episodes` | Relative spikes, frames over 50 ms, and runs of adjacent flagged frames. |

A stutter exceeds both 1.5 times the median of the preceding 8–60 frames and that median plus 4 ms. The `--fps` budget is separate,
so a steady low rate can miss the budget without any stutter. Before blaming a screenshot for a hitch, repeat the maneuver without
captures. The percentile and slow-tail terms follow the
[FrameView guide](https://images.nvidia.com/content/geforce/technologies/frameview/frameview-1-8-user-guide-web-version.pdf#page=15);
[PresentMon](https://github.com/GameTechDev/PresentMon/blob/main/README-CaptureApplication.md) explains presentation timing.

### Diagnose a saved run

`godtest diagnose <run-or-suite> [--fps 60] [--json] [--out <new folder>]` (alias `fps`) needs no engine and never changes the saved
files. For each requested phase it ranks budget overruns with their frame-phase split, slow simulation pace, loading misses, memory
growth, the first fault and incomplete coverage. Each finding names its source file and a next experiment.

- `--out` writes `diagnosis.json` and `diagnosis.html`; the folder must be outside the input.
- Exit 0 nothing needs attention, 1 a case does, 2 invalid input or options.
- Phases whose frames fall outside their event bounds are reported as `phase.unbound` and not attributed.
- The result is exploratory callback timing. A
  [worked example](../../docs/research/god-test/2026-12-10-developer-diagnostics.md) shows a periodic hitch.

## Verification

```sh
python3 -m unittest discover -s tools/godtest -p 'test_*.py'
python3 tools/godot/run_checked.py --timeout 60 -- "$(app/get-godot.sh)" --headless --path app --check-only --script res://debug/godtest_driver.gd
python3 tools/godot/run_checked.py --timeout 60 --require-text 'GOD_FRAME_TESTS: 0 failed' -- "$(app/get-godot.sh)" --headless --path app \
  --script "$PWD/research/performance/godtest/test_frames.gd" -- --test-output=<new absolute folder>
```

`app/test.sh` runs the engine fixtures in `research/performance/godtest/` in its integration-runtime part, with disposable profiles.
They check configuration and outcomes, not rendered effects. Runtime changes also need the affected startup, frame and controller
checks. Performance claims need the rendered tour on a named machine at 1920×1080 first; Apple Retina displays follow the
[resolution policy](../../AGENTS.md#display-resolution-priorities).
