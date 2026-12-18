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
