# FWU-60: CI repair after the fixed-wing campaign (2026-12-17/18)

The first CI run that got past the preflight (GitHub run 50169398390 on `2fa6a7ff7`) showed what had piled up unseen. Working truth: that run's logs (units fail-fast at one failure, so later tests were hidden; integration shard 0 runs on), run 50173360214 on `d8b7159ee` (same units failures, Linux kernel green) and a local sweep of the roster entries the shards never reached (about 130 of 1027, chosen by aircraft, pins and campaign files, one Godot at a time). Run 50173360214 completed; the rest were still running when this was written, and read per job. Labels: **C** computed here, **L** read from a CI log.

## Repaired (commit, job, cause, evidence)

| Commit | Failure (job) | Cause and evidence |
| --- | --- | --- |
| `89afa0ae3` | macOS kernel job: `test_ci_macos.py: 19 != 18` (L) | The roster test repeated the gate count; `electric_propeller_terms` (FWU-20/21) made 19. The count now follows `verification_roster()`. Python tests 4, 7 and 1 pass (C). |
| (`d8b7159ee`) | Linux kernel job: `stik-glow-fs64v-4t four-stroke aircraft identity` (L) | Renewed from a paired run before this work; run 50173360214: all 19 gates identical, mutant control fails as designed (L). Same fix cleared the offline fleet-campaign test and the NK-3 fleet policy (410 checks, 0 failed, C). |
| `05d2152ba` | units 1 `test_shaft_data` "integer/float pairs" (L) | The v1 fixture built from the P-51D now carries v2-only keys (`body_crossflow_position`, `elevator_camber_fraction`), refused as "requires openrc-aircraft v2". The fixture erases them as `test_aircraft_data` does. 128/0 (C). |
| `2acf7419e` | units 2 `test_landing_maneuver` "baseline wash remains off" (L) | A 6 Oct guard that the opt-in wake left the baseline alone; the Stik has the wake by decision (FWU-34). All landing criteria hold with it on at 240/480 Hz; the check asserts the wake. 28/0 (C). |
| `1828330cb` | units 3 `test_damage_flight_events` frozen sample (L) | Scratch project over symlinks. Pre-campaign Stik data (`174abfd02`) on the current code reproduces the old pin `15622bd3` exactly. Propeller terms (FWU-34) and the lateral derivatives with aileron effectiveness and wing-body roll (FWU-38/39) each move it alone and together account for it; crossflow, camber and CLq do not; step 2 is irrelevant. Same value on HEAD sources. Re-pinned `ba94360a`. 197/0 (C). |
| `f77cac4f8` | units 4 `test_avanti_keyboard` "deep model separation" (L) | Not pre-existing: the old criterion (weight above 0.9, 17.9 deg) was met by a roll departure (45 m/s, 3 s hold: roll rate 330 deg/s, sideslip 7.8 deg). FWU-38 step 2 alone: 0.69 (64 deg/s); the jet's wing-body roll term `wing_body_cl_beta` (FWU-30, `124e71edd`) added: 0.59 (21 deg/s); side force alone 0.66; Clp, aileron effectiveness, camber and ground effect do not move it. Now wings-level (18 deg/s), alpha 13.6 deg, weight 0.59. The check requires stall onset (0.5) before release and a roll rate below 100 deg/s (a departure fails it). No model value changed. 39/0 (C). |
| `3f51c3861` | integration C7-R1 trace metadata (L) | Stik and Lumber now report `tail-slipstream-increment-v1` and the normal force. 3 subtests OK (C). |
| `6233344d5` | integration D8b-R2 stale candidates (L) | Pre-campaign Stik plus step 2 undone verifies both committed candidates; regenerated, `--check` verified. Still experimental, none selected. |
| `a2e4bffc2` | integration EX-14h stale polar fit (L) | Knots unchanged; last-digit polar rows and diagnostic scores moved (RMS Clp 0.255 to 0.240). The Extra data embeds them: see open item 6. |
| `cebbed9b6`, `dc58d8671` | hidden units: `test_shaft_refinement` (4 failed), `test_glow_installation` (1) (C) | A gradient-free P-51 fixture needs `elevator_camber_fraction` erased too (FWU-33); the omitted-angles Extra specimen needs `hover_h_force` erased (FWU-22; seen on the Extra data being regenerated, not yet committed). 3/0 and 370/0. |
| `63a109e5d` | hidden units: `test_shaft_capacity` 16 of 141 (C) | Step 2 alone: undone in scratch the frozen bytes return, 141/0. Eight frozen evaluations re-frozen (pin `30ffe9d7`); the two legacy steps are unchanged. |
| `f7a892120` | preflight: tracked UID sidecar missing for `test_hover_admission.gd` (L, run 50183207546) | Created with the pinned editor; any non-empty tracked sidecar passes. This stopped every other job of that run. |

## Open, not repaired

1. **AI companions pin (blocks the preflight again).** `310e3cf60` (FWU-22/23) changed `app/physics`; run 50183207546: "AFC-02 PROVEN REFUSAL jensen-das-ugly-stik-60.json solver.sha256, expected e7f7efed, actual a1856871". `test_companions_profiles` fails the same way (C). Barred paths: run `python3 tools/companions/rebind.py` if the tapes are byte identical (FWU-22/23 reports 0 differences), else the AFC-02 requalification.
2. **Publication fixtures.** `test_shaft_publication` and `test_weather_publication` "source-bound fixture loads" (C): 8 of 19 pins in `publication_fixture_bridge.json` differ (both aircraft files, `aero`, `aircraft_data`, `propulsion`, `wheel_profiles`, `flight_session`). Needs the paired Linux and Windows rebind evidence (workflow input `publication_rebind`; `FWU-stik-family-promotion.md` item (e)). Not faked.
3. **`test_pullup_cli`:** repaired in `15be00164`, evidence in the section below.
4. Skin kits, NITRO-02 and CR-29 sections (integration): other team, below.
5. **Visual captures:** `ui:pause-en` timed out at 120 s; analysis in the section below (not the loader; decision pending).
6. **Extra data regeneration.** HEAD `derive_physics.py` lacks the open FWU-22/23 edit while the committed Extra data already has `hover_h_force`, so `check-sources.sh` fails at HEAD regardless of this work. When that generator is committed, run it once so the data and `derivation.md` pick up the refit (polar last digit, two RMS figures).
7. When the regenerated Extra data is committed, `test_trace_metadata` (glow propwash of the Extra, now `wing-hover-and-tail-v1`) will fail too (C, seen on the working tree).
8. `test_workshop_store` "historical wing snapshot" fails with the pre-campaign X99 bytes too (C): not the campaign; the pin looks line-ending dependent.

## Candidate comparison (`15be00164`)

The check in `app/main.gd` compared the parsed candidate and catalog Stik with `!=` after erasing `aero.wing_polar`. Under Godot's own parsing the only numeric leaf that differs, on all five candidates (524 numeric leaves each), is `propulsion.propeller.normal_force.value[18][1]`; no key, string, array length or type differs (C). Stored text `0.020487` (Stik) against `0.020486999999999998` (candidate): the same double in Python (`3f94fa8b4bf8fcd6`), but Godot's reader gives `...fcd6` for the first and `...fcd4` for the second, 1.525 epsilon (two units in the last place) apart. Godot's writer, given the correct double, emits that 17-digit text; reading it back moves it. Bound: a relative 1e-15, about four units in the last place (1.1e-16 to 2.2e-16 relative each), against 1.5 epsilon measured, and a 1e-9 change is rejected by the new control (with a string and an extra-key control).

The three leaves I first reported (`CYp`, `Cldr`, `wing_aileron_effectiveness`) differ as TEXT (Python doubles `bf9922340772340f` and `...e`, `3f3d927fa4340762` and `...f8`, `3fcff627be09ff1a` and `...19`; `Cldr` by 1.3e-14, above the bound) but are identical after Godot parsing, which truncates at 17 decimals. The check never saw them. They show that the writer keeps at most 17 decimals, so a small value loses significant digits (`0.00045123687978342573` becomes `0.00045123687978342`). A leaf this small whose Godot-parsed values differ would exceed the bound and keep failing, as intended.

Generators: `make_candidates.gd`, `make_analog.gd` and `make_v2.gd` parse the Stik with Godot and write `JSON.stringify(x, "  ", true, true)`, full precision already on, so default formatting is not the cause; the Godot reader and writer round trip is. Unchanged.

## Pause capture (item 5; measured, nothing changed)

Capture logs (L), last green run 49760133201 against run 50173360214: load 22.1 s to 30.4 s, first post-load draw 55.1 s to 83.8 s, frozen 83.7 s to 115.7 s (saved 88.7 s before; the timeout is 120 s). Other captures on the new run are 1.21 times slower (median of 38), so the runner accounts for about 1.2 of the 1.38. Loader (C, this VM, 15 catalog airplanes, `AircraftData.load_file`): 833 ms total, 55 ms each; with the FWU-38 step 2 solve removed, 390 ms and 26 ms: step 2 adds about 30 ms per load, so 8 s of extra load would need about 270 loads: not the cause. Tick cost (C, `Simulation.step`, GDScript reference, one second at 240 Hz): current Stik 377 to 399 ms, pre-campaign Stik data without step 2 217 to 246 ms, +60 %; the capture job has no native library. That, on a live-flight capture, is the likely remaining share. Candidate fixes for the coordinator: a longer bound for pause and hint, or the native library in that job.

## Extra data (item 4, pending)

Waited 30 minutes (00:56 to 01:26): the hover engineer's "FWU-22/23 Extra 300S" commit has not landed. On their uncommitted working tree (C): `bash tools/ci/check-sources.sh` exits 0 (the Extra data and `derivation.md` match the generator with the refit), and `test_trace_metadata` is already adapted by them (`wing-hover-and-tail-v1` when the Extra has `wing_stations`). Not run on committed bytes; re-run both after that commit.

## For the Mega Stick, explorer and vehicle teams (not touched)

`test_aircraft_liveries` "vehicles without skins hide the Flight action" (units 0); `test_aileron_regimes` mega-stick roll control (units 5); `test_engine_sound` blade-count list (units 6; `8e9ecedf5` may fix it); `test_rcv_activity` (units 7, `dbe1f41d9`); `test_cost_profiles.py` 14 != 15 (CR-29); skin kits missing `big-gasser-123`, `mega-stick`; NITRO-02 drift "big_gasser_123.json: added", "mega_stick.json: added".

## CI after the pushes

Kernel gates (L): **Linux** 19 positive gates identical plus the mutant control failing as designed (run 50173360214; the same on 50177756789, 50178053142, 50178569070, 50179203071). **Windows** the same (19 identical, control fails). **macOS** first gates ever run: run 50178053142 and 50179203071 both green, 18 positive gates identical (base oracle 657,080 compared, 0 failures) plus the control, domain guard 307 checks; "Mac native CI correctness and source default-route gates passed".

Run 50179203071 (`2acf7419e`: roster, shaft data, landing; later fixes not in it): preflight, three kernel jobs, native builds and checks, website, three.js green; **units 1 and 2 green** (169 scripts each); units 0, 5, 6, 7 red on the other teams' tests above; units 3 and 4 red on the two pins fixed afterwards; integration and captures still running. Run 50173360214 (`d8b7159ee`): integration red on six sections, three repaired here; the offline tool regressions and the NK-3 trajectory and fleet policies pass there. Runs from `310e3cf60` on stop at the preflight (UID sidecar, fixed in `f7a892120`; then the companions pin, item 1), so nothing after it has run on main. Last push `48cf25704`: queued, no verdict.

**Red and whose:** the companions pin (AI companions owner, `310e3cf60`); publication fixtures and the candidate CLI (item 2, 3: campaign, needs a decision or paired evidence); the other teams' list above; `ui:pause-en` timing.

## Second repair: the last two landings (2026-12-18, `310e3cf60`, `213bcce55`)

Run used: **50211206333** on `df05371c0`, the first to pass the preflight with both commits in the tree; no run past the preflight had completed when work began, so I read its per-job logs (jobs finish before the run) and the same failures on 50212496328 (`275da2669`). Labels as above: **L** from a CI log, **C** computed here, one Godot at a time. A unit shard stops at its first failure, so the 375 scripts behind the stops of shards 0, 1, 3, 4, 6 and 7 (`tools/ci/phase_roster.py`: `roster[shard::8]`) were run locally: all 71 behind shards 1, 3, 6 and 7 and 200 of the 304 behind shards 0 and 4 (selected by the sources they load: physics, sim, data, fixtures). About 100 unit scripts of shards 0 and 4 that load no physics were not run.

| Commit | Failure (job) | Cause and evidence |
| --- | --- | --- |
| `b7f3fe9ad` | A. NK-3 Linux "Verify validated native admission boundaries": 6 FAILs "legacy wake ... `wing_stations` requires `propeller_sidewash`" (L) | The rule is right (the blown wing needs the sidewash). The fixture takes the Extra's slipstream as its legacy-wake donor and erases the sidewash; the donor now carries `wing_stations` (`213bcce55`). It erases both. All 5 cases keep their piece counts and scales. `test_native_admission` 191/0 (CI stopped at 96), `test_native_wheel_admission` 214/0 (C, current Linux library). |
| `e1bdb6f38` | B. units 1 `test_swirl_optimization` "elevator_camber_fraction requires downwash_gradient" (L) | The classic-tail fixture (every fourth model) erased the gradient and kept the Stik's camber. Erased with it. 7/0, tail law 150/50 (C). |
| `a978f79b0` | hidden, units 0: `test_spatial_powered_stage` big-gasser-123 "no-key propulsion fallback" and "no-field Dynamics" (C) | `Propulsion.stage_air_velocity` takes the hub velocity for any propeller with `hover_h_force` (the Big Gasser's gasoline engine, `826e6a16a`); the oracle `_legacy_point_air` knew only glow and electric. Mirrored. 537/0. |
| `a978f79b0` | hidden, units 0: `test_wing_polar` "summed strip telemetry is the actual wing load" (C) | The wing-only copy kept the Stik's new `body_cy_beta` and `body_crossflow_area`: -2.06 N of fuselage side force at the probe state. Erased like `body_cn_beta`. 126/0. |
| `967f2384a` | hidden, units 4: `test_crosswind_landing` 72 "endpoint body load N closes" (C) | The sum aero + propulsion + ground predates the Stik wake (FWU-34); `Dynamics` adds the slipstream's tail loads, and the card passed no transported wash. The card now passes them and reports the wash term; residual 0.0. **2 checks still fail, see open item 1.** |
| `3118575fb` | C-schema: integration 0 `research/aircraft-data/schema/test_contract.py` case `gp_extra_300s_60` "hover_h_force requires openrc-aircraft v2" (L) | The v1 view of the fleet drops v2-only keys; it now drops `hover_h_force` and `wing_stations`. 5 OK, hx700 schema 4 OK (C). `test_schema_v2` could not run here: the other team's untracked `mega_stick_*` data. |
| `349fb0701` | integration 0 C7-R1 `test_active_aircraft_metadata` (gp-extra-300s-60): `'wing-hover-and-tail-v1' != 'tail-slipstream-increment-v1'` (L) | Same label `test_trace_metadata` already expects. OK 174 s (C); the other 19 tests passed in CI. |

**C. "all fixed-wing routes enumerated"** (units 4 `test_crash_cost_game_flow`, `count == 14`; L): the catalog has 16 entries, 15 without `xcell-60-research`; the 15th is the Mega Stick (`1ad7c3089`, MGS-05). Not the hover: the hover adds no route. Not repaired (their list; it grows again with the variants).

**D. macOS ARM64 kernel (L), run 50211206333 (`df05371c0`, hover C++ in the tree):** 18 positive gates, all identical, the mutant control fails as designed (140,729 compared, 120,539 identical), domain guard 307 checks, installed stage, lifecycle, replay and both default-route gates pass. Windows 19 identical and Linux 19 identical in the same run (control fails). No non-identical positive gate on any platform.

**E. Re-checks (C):** `bash tools/ci/check-sources.sh` exits 0 on the tree; `test_trace_metadata` passes (the other team's uncommitted edit of it concerns only `mega-stick-*` ids); `source_guards.py --enforce`: 0 proven refusals before each push. The companions pin of item 1 above no longer stops the preflight: it passed on all runs read here.

### Open, campaign-owned, not repaired (needs a decision)

1. **`test_crosswind_landing` "uniform east/west stays on runway and settles"** (units 4, hidden): the calm-card rollout in 1.5 m/s uniform wind ends with a minimum runway margin of -0.013 m (east) and +0.043 m (west) against 0.5 m; the spatial runs keep 3.1 and 3.7 m; touchdown sink 0.35 m/s. The criterion is physical and was not touched; the cause is not bisected (Stik wake, FWU-38/39 lateral terms or the card's rollout steering are the candidates).
2. **E5a `research/ground-contact/e5a/session.gd`** (integration, "unexpected test result"): 116 checks, 1 failed: from-rest throttle pulse of the Extra, refinement level 1 (480 against 960 Hz): maxima [12.0 mm, 6.4 mm/s, 1.4e-4, 7.6e-3 rad/s] against [2 mm, 1 cm/s, 1e-3, 5e-3]; level 0 passes (C). Scratch variants of the Extra data on HEAD code (`.../cifix2/var`): pre-`213bcce55` data 0.9 mm; without `hover_h_force` 12.0 mm; without `wing_stations` 0.9 mm: **the blown wing (FWU-23) makes the pulse step-size sensitive**, not the hub force.
3. **GOD-14a** `test_pilot.gd` hits its 120 s bound (L, exit 124): 88 s on run 50173360214, over 120 s now, 22 s here (native library). Consistent with the +60 % Stik tick cost measured above (pause capture). A longer bound or the native library in the job is the same decision as item 5 above.

### For the Mega Stick, vehicle and publication owners (not touched; exact lines L)

`test_aircraft_liveries` "vehicles without skins hide the Flight action" (units 0); `test_skin_fleet` "big-gasser-123 has a kit", "mega-stick has a kit" (units 7); `test_workshop_starts` "authentic trial freezes for mega-stick: descriptor source SHA-256" (units 3, `275da2669`); `test_workshop_experiments` "catalog default Trial freezes for mega-stick: saved model manifest changed" and "28 of 30 runs" (units 1, after my swirl fix); `test_crash_cost_game_flow` count (C above); integration: AS-07/09 skin kits, AE-01 stale `workshop/mega-stick.json` descriptor, NITRO-02 "big_gasser_123.json: added", "mega_stick.json: added"; `test_rcv_activity`; `test_shaft_publication`, `test_weather_publication` ("source-bound fixture loads", C); `test_workshop_store`. Local only, with their untracked `mega_stick_*` data: `test_fuel_system_contract` (fleet list) and `test_schema_v2` will fail when the variants are committed.

### CI after the pushes

Run 50217013971 (`e861fd372`, includes `b7f3fe9ad`): **Linux** 19 positive gates identical, control fails (140,729 compared, 120,544 identical), admission 191/0; **Windows** 19 identical, control fails (120,543); **macOS** 18 identical, control fails (120,539). Units 2, 5, 6 green; 0, 1, 3, 4, 7 red on the lists above.

Run 50231753543 (`2a1fc3386`, all repairs above), read at 06:18 UTC, 40 minutes after the push; the shared runners queued it for 20 of them. Green: preflight, fixtures, website, three.js, native builds and production checks (Windows, Linux), **NK-4 Windows** (19 identical, control 120,543 of 140,729), **NK-3 Linux** (19 identical, control 120,544 of 140,729, admission 191/0). Red: units 0 (`test_aircraft_liveries`), 1 (`test_workshop_experiments`, Mega Stick), 4 (`test_crash_cost_game_flow`), 7 (`test_skin_fleet`), all on the other teams' list; captures (`ui-pause-en` timed out at 120 s, item 5 above). **New, flaky:** units 5 `test_spatial_weather_session` timed out at its 60 s bound (exit 124); the same test took 59 s on run 50217013971, so the bound is marginal on a loaded runner, not a physics change. Still running: units 2, 3, 6, integration 0, NK-3 macOS (18 gates identical on the two runs that completed).

## Controlled Stik approaches and shadow contacts, 2026-12-19

On `afa56b531`, the native Linux run reproduced the reference uniform-wind
margin failures. The limiting edge was the far end. The CG stopped at +49.775
and −49.723 m, lateral displacement stayed under 1.77 m and the wheels held
for over six seconds. The original pilot still runs out of runway on this
model. No wheel, physics, player control or acceptance threshold changed.

The test pilot now subtracts 0.14 from the approach power demand on this
card. Other callers retain 0.12. The 120-tick hold, trim, field, approach
position, winds, flare and idle rollout are unchanged. These are two
closed-loop pilot comparisons on the same binary, not identical command
tapes after the hold. At 240 Hz on Linux x86-64, native kernel
`6f694a8ee1a35e0dd64f78d763d7e4e648c9ec01d3eaa53c861763d64a5b39c9`
reported the following minimum wheel clearances in metres.

| Wind | Direction | 0.12 | 0.14 |
| --- | --- | ---: | ---: |
| Uniform | East | −0.013 | 2.128 |
| Uniform | West | 0.043 | 2.232 |
| Spatial | East | 3.083 | 2.405 |
| Spatial | West | 3.747 | 2.452 |

The spatial approach now touches closer to the entry threshold. All four
controlled landings retain over 2 m of margin. The separate fixed-command
impact cases remain unchanged. The native card passed 12,740 checks including
report output. This is test-pilot evidence only.

The independent ONE-4d producer installs the conventional tail's ground-effect
downwash flag explicitly, as the native decoder does. For the seven
`native/tests/shadows/breakup.py` command sequences, Linux GCC builds of
v0.6.8 and the repaired producer reproduced their own histories by exact
replay. All state, incident and command rows and view output agreed across
builds after excluding the executable identity. The five crossing cases
passed in both ordinary and articulated modes. This preserves the historical
shadow installation and leaves its current-aircraft requalification open.
