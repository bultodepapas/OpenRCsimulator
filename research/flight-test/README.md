# Standard flight-test battery (FT)

2026-10-16 · **Status: research tool, card `ft-card-v7`** (v3, 2026-10-18: adds `aero_sweep`; v4, 2026-10-19: FT-04 adds aerobatic, inverted, power-off, stall and runway tests; v5, 2026-10-19: D6e-R3 adds the hands-off `power_step`; v6, 2026-12-25: FT-06 adds twelve character tests with parameters, benchmark plans and a report; v7, 2026-12-25: FT-07 adds six practical tests, the battery choice and a fuller report). Flies one standard test card through the real session loop for every fixed-wing catalog aircraft. It writes a profile per aircraft and compares two runs case by case. Baseline profiles and findings: [FT-01](../../docs/research/flight-test/FT-01/README.md) (card v2), [FT-03](../../docs/research/flight-test/FT-03/README.md) (card v3 on the D10-R2 tree, with measured-RC comparisons), [FT-04](../../docs/research/flight-test/FT-04/README.md) (card v4) and [FT-05](../../docs/research/flight-test/FT-05/README.md) (card v5, after the NITRO-06 glow throttle law), [FT-06](../../docs/research/flight-test/FT-06/README.md) (card v6 character tests) and [FT-07](../../docs/research/flight-test/FT-07/README.md) (card v7, whole fleet with the player's battery).

The card measures what a test pilot would measure on a real model:

- speeds: stall with and without power, maximum level speed, the throttle needed for each speed;
- vertical performance: climb and glide;
- control responses: roll, pitch and yaw;
- maneuvers: loop, turns, knife-edge, inverted flight at three speeds and in a turn, spins upright and inverted;
- aerobatic figures as the FAI F3 execution guide defines them: Immelmann, Split-S, outside loop, slow and four-point rolls, snap rolls, stall turns;
- engine failure: in the climb, the turn back and the dead-stick landing;
- stalls: wings level with and without power, in a turn, skidded, held with the stick back, and inverted;
- stability: the linear modes and a hands-off flight;
- the aerodynamic model itself: which model (coefficient oracle or local surfaces) carries the loads, and what each gives, without flying;
- the takeoff, the landing and the go-around;
- hands-off throttle steps from the trimmed start: what a fixed trim does with the power at idle, 25, 50, 75 and 100 %.

Each test starts from the session's own trimmed airborne start or its qualified runway start. A closed-loop pilot (`pilot.gd`) flies it through the same loop as the game: servos, aerodynamics, propulsion, slipstream, gear, field surfaces and crash checks.

The results are what the model predicts. They are not physical validation, and the battery has no pass/fail bands for the airplane. It reports whether its pilot did what the card asks, and how the airplane responded. Real-model data, pilot reports or [flight logs](../../docs/FLIGHT-LOGGING.md) judge realism.

## Benchmarks: understand an aircraft

`bench.py` flies a named plan and writes a report a pilot can read: speeds, vertical, turns, stick feel, stall, knife-edge with and without rudder, inverted flight, dive, energy, flaps, wind, endurance and engine failure. It groups the sentences by what the pilot is doing, explains the numbers with plain physics, and draws the loop and the tightest turn to scale against the fleet.

```bash
python3 research/flight-test/bench.py --list                                          # plans, tests and parameters
python3 research/flight-test/bench.py --lang es                                       # the character plan, whole fleet
python3 research/flight-test/bench.py --plan quick --aircraft p51d-mustang-120,f4u-corsair-250
python3 research/flight-test/bench.py --plan speeds --set dive.altitude_m=2000 --set dive.throttles=0,0.5,1
python3 research/flight-test/bench.py --tests roll_feel --set roll_feel.sticks=0.1,0.3,1 --aircraft gp-extra-300s-60
python3 research/flight-test/bench.py --plan quick --baseline tmp/bench/earlier-run   # also show what changed
python3 research/flight-test/bench.py --report tmp/bench/earlier-run --lang es        # report again, no flying
```

- **Plans** are the JSON files in [`benchmarks/`](benchmarks/): `quick`, `character` (default), `speeds`, `stall`, `aerobatics`, `handling`, `energy`, `field` (runway and wind), `safety` (when things go wrong) and `full`. Copy one to make your own and pass its path to `--plan`. The keys are `aircraft`, `tests`, `params`, `flaps` and `battery`; the command line wins over the file.
- **Placing tests** (`trim_sweep`, `stall_power_off`, `vmax`) are always added, because they set the speeds of the others.
- **Battery.** An electric aircraft flies the source a player gets, normally its finite pack, which sags and runs down. `--battery ideal` flies the constant source and `--battery pack` insists on the pack. `run.py` keeps `ideal` as its default, so its baselines stay comparable.
- **Baseline.** With `--baseline`, each aircraft gets a "What changed" list of report numbers that moved by 1 % or more, and says what else differs between the runs (card, commit, battery, flaps, parameters). `changes.md` lists every value. `--report` finds the baseline again.
- **Parameters** belong to the card v6 and v7 tests. `--list` shows each default, range and unit. The card refuses an unknown name or a value out of range before anything flies.
- **Backend** is native when the kernel is installed, else the reference. `--backend` forces one.
- **Output** goes to `tmp/bench/<plan>-<time>/`: everything `run.py` writes, plus `plan.json`, `report.html`, `report.md` and `report.json`. The HTML page is one file and works offline, except for its web font.

**On a faster machine.** The flights are deterministic: eight aircraft flown with the whole card on an Intel and on an AMD computer gave the same 14,580 values. Copy `app/`, `research/flight-test/` and the engine, with the installed native library and `app/.godot`, and pass `--source-commit`, because a copy has no Git history. Use one job per processor thread at most, at low priority. The whole card on the whole fleet took 6 min 42 s with 11 jobs on a Ryzen 5 5500. [Choose the host](../../docs/tools/test-hosts.md) first.

The report uses valid results only and lists the tests that gave none. Its sentences come from fixed rules in [`phrases.py`](phrases.py); the limits behind words such as "gentle" or "quick" are in `LIMITS` there and are reading aids for models of 1.3 to 3 m. The numbers are model predictions, not measurements of a real aircraft.

`python3 research/flight-test/test_bench.py` checks the plans, choices and report without Godot.

## Standard workflow

From the repository root, with the [pinned Godot](../../docs/TOOLS.md#developer-setup). `run.py` finds `.tools/` or `GODOT`.

```bash
python research/flight-test/run.py --out tmp/ft-baseline                       # every fixed-wing aircraft
python research/flight-test/run.py --out tmp/ft-native --physics-backend native
python research/flight-test/run.py --out tmp/ft-candidate --aircraft p51d-mustang-120 --app tmp/candidate/app
python research/flight-test/compare.py tmp/ft-baseline tmp/ft-candidate --out tmp/ft-compare.md
```

1. **Baseline.** Run the battery on the unchanged tree. `--aircraft all` (the default) asks the catalog for every aircraft a flight session accepts; the helicopter is left out. Card v3 took about 10 minutes with four parallel jobs on the owner's desktop (each glow Stik 6–7). Card v4 takes 3–5 times as long: 51 minutes with four jobs on the shared dev VM, each glow Stik 33–38. `--only` runs a subset; tests that place themselves by Vs and Vmax should then include `trim_sweep,stall_power_off,vmax`.
2. **Candidate.** Freeze the sources and make one explicit change through the owning pipeline, following the [comparison workflow](../../docs/tools/physics.md#flight-test-battery). Use `--app` for a changed runtime. For an aircraft-data-only candidate, use the same frozen app in both arms and add `--data /absolute/path/to/generated.json` for one explicit `--aircraft`; the loaded data ID must match that catalog aircraft. Adjacent installations and assets still come from `--app`.
   A non-catalog record, such as a compiled Creator aircraft, is flown directly with `flight_test.gd -- --aircraft=<label> --record=<file.json> --out=<dir>`, where the file holds `{aircraft_id, record}` (the record's exact JSON text). It loads through the Creator record loader, exactly as a Workshop trial; `--aircraft` is then only the output label, and runway tests run when the record has landing gear. The [Phoenix corpus tools](../aircraft-creator/phoenix/README.md#creator-corpus-and-flight-cards-iaq-00) write such files. `--flaps=F` (0–1) commands the flaps to F and sets them there from the start of every test, on aircraft that have flaps; the start trim stays clean.
3. **Compare.** The comparator lists, per aircraft:
   - every test whose validity changed;
   - every value that moved by more than max(`--abs`, `--rel` × |baseline|), 0.01 and 1 % by default;
   - added or removed cases, and whether the aircraft data changed.

   `--fail-on-change` makes it exit 1. Every listed change needs an explanation; none is a verdict.

The default catalog session uses `gdscript_reference`. Select it explicitly with `--physics-backend gdscript_reference` when a candidate requires that choice. For native flights, [install the qualified kernel](../native-kernel/README.md#normal-flight-backend-selection) and use `--physics-backend native`. The Creator record path keeps its trial backend. Use matching backends for aircraft comparisons.

The runner rejects a failed catalog listing, unknown test names, incomplete profiles and backend mismatches. Each profile records the requested and observed stage backend, the native build identities when selected, and accepted tick counts. Every accepted native tick requires stage ownership, at least one context call and four stage calls. The three static tests (`trim_sweep`, `modes`, `aero_sweep`) use reference calculations and contribute zero ticks. Coverage measures stage execution only. Use the [native campaign](../native-kernel/README.md) for parity and cost.

Inspect `results` for invalid or skipped maneuvers even on a successful run. A rejected step appears in `step_faults` and invalidates its test. The card keeps the results of other tests.

`run.py` writes these files:

- `<out>/<aircraft>/profile.json`: every metric, table and note.
- `profile.md`: the readable report.
- `run.log` and one CSV trace per flight, in the `openrc-trace` columns with session metadata, at 20 Hz (`--full-traces` writes every tick).
- with `--diagnostics`, one `<test>.aero.csv` per flight at the same 20 Hz: α, β, airspeed, the production local-flow and sideslip weights, and body-axis CX…Cn from the coefficient oracle, the local model and the blended production loads. They are recomputed read-only from the session's own state, servo deflections, density, wind, downwash lag and ground height; `lerp_residual` checks that the blend equals oracle + w·(local − oracle) (exact without flaps). Profiles are identical with and without it.
- `<out>/run.json`: card version, runner Git commit and dirty paths, Godot version, `--app`, `--data`, and each aircraft's loaded input-file SHA-256, exit status and valid count. `profile.json` also carries `aircraft_input_sha256`; its older `data_sha256` field is the semantic model hash. The runner checks the loaded byte hash against the file after the run and fails a mismatch.
- `<out>/summary.md`: the comparison table across aircraft.

`python research/flight-test/spin_state.py <out> [aircraft ...]` reads the spin traces offline. It prints each aircraft's state averaged over the card's steady window (4.0–6.25 s): α, |β|, airspeed, body rates, Ωb/2V, pitch angle, pitch-rate swing and sink. Beside each aircraft it prints two spins measured in flight with the same entry: NASA FASER (Ultra Stick 120) and the UIUC Aero Testbed (35 % Extra 260). Their speeds are scaled to that aircraft's wing loading. These rows compare other airframes; they are not acceptance bands ([sources](../../docs/research/flight-dynamics/rc-aero-data-sources.md), [current findings](../../docs/research/flight-test/FT-03/README.md#against-measured-rc-class-data)).

`python research/flight-test/polar_fit.py <out> [aircraft ...]` works the same way for lift and drag (card v3 or later). It fits each airframe polar from `aero_sweep`: CL at α 0, CLα, and CD = CDmin + K(CL − CL_md)² with e. It then compares the idle glides with that polar, so the excess shows the idle propeller and trim drag. It also prints the NASA FASER and Southampton FliTePlat wind-tunnel references.

Use a new or empty `--out` directory and distinct aircraft IDs. The runner refuses reused evidence folders and duplicate jobs. It exits 1 when a run fails, Godot reports a script error or the loaded input identity disagrees with the reported file. A test that is not valid is a result, not a run failure. Runs are deterministic: two runs of the full battery compare with no change.

You can also run one aircraft directly: `<godot> --headless --path app --audio-driver Dummy --script "$PWD/research/flight-test/flight_test.gd" -- --aircraft=<id> --out=<dir> [--only=a,b]`, or list the aircraft with `-- --list`.

**Card versions.** A change to a test, its cases or its pilot changes what is measured, so it bumps `VERSION` in `flight_test.gd` and needs a new baseline. `compare.py` refuses to compare different card versions unless given `--allow-card-change`, and a test flown with other parameters unless given `--allow-parameter-change`. Add `--shared-tests` to compare only the tests both profiles contain: a card that appends tests then shows its earlier tests unchanged (`--rel 0 --abs 0 --fail-on-change`). `--shared-aircraft` compares only the aircraft both runs flew. New tests go after the existing ones for this reason.

### Offline multicore batch trial

The standard four-job `--only rudder_step` run groups the stock catalog into pairs when it lists at least eight aircraft. This default uses the ordinary trace rate and timeout. An explicit aircraft list, disposable app, custom timeout, diagnostics, full traces or a different job count starts one process per aircraft. Other cards also use individual processes. Force either mode with `--batch-size 1` or `--batch-size N`.

`--jobs J` limits concurrent processes. Each aircraft gets a fresh flight session and runs its selected tests in card order. Later tests can read the stall speed or trim table measured earlier in the same card.

```bash
python3 research/flight-test/run.py --out tmp/ft-batch-trial --jobs 2 --batch-size 2 \
  --aircraft jensen-das-ugly-stik-60,stik-electric-6s,p51d-mustang-120,gp-extra-300s-60 \
  --only rudder_step --full-traces
```

`--timeout` covers one entire Godot process. Each aircraft’s `run.log` points to the shared process log. The runner checks for ordered completion markers, engine errors and matching aircraft input hashes before publishing a profile from that process. A timeout or engine error rejects the shared process. Partial outputs stay under `.batch-<first aircraft>/` for inspection. A retry uses a fresh output directory.

An individual profile with malformed data or a mismatched input hash stays rejected. If an automatically grouped process fails, the runner also runs its aircraft individually, retains the original process and diagnostics in the report, and exits with failure. Successfully recovered individual profiles are available in the summary. Explicit batches keep the failed artifacts for manual investigation.

For throughput, time the complete command through summary creation. In `run.json`, `processes[].wall_s` includes Godot startup and exit. A shared aircraft's `in_process_s` covers session setup through teardown. To reproduce the four-aircraft comparison, use fresh output directories and repeat the command with `(--jobs, --batch-size)` of `(1,1)`, `(1,4)`, `(2,1)` and `(2,2)`. Verify the profiles, merged summary and every trace tick with the same aircraft order.

```bash
python3 research/flight-test/verify_batch_screen.py FRESH_SERIAL WARM_SERIAL FRESH_PARALLEL WARM_PARALLEL
```

## Reference speeds

Tests are placed with speeds taken from each aircraft, never fixed numbers:

- `V_start` is the catalog start speed.
- `Vs` is the measured power-off stall speed. Until it is measured, or when it cannot be measured, `sqrt(2W/(ρ S CL_max))` stands in.
- `Vmax` is the measured full-throttle level speed; the trim sweep's limit stands in until it is measured.
- `a1` and `n1` are the solved positive and negative stall-start angles of attack.

The card runs in the order below, so later tests use the measured values. Table rows carry a stable `case` ID (for example `start_right` or `1.3Vs`) so they compare across versions of the same aircraft.

## The card

| Test | Start and pilot | Reports (cases) |
| --- | --- | --- |
| `trim_sweep` | Level trims on a fixed grid of start-speed multiples (`x0.50` … `x4.00`), from just above the stall estimate to more than full throttle; no flight | throttle, elevator, α, rpm per case; slowest trim; cruise throttle |
| `stall_power_off` | 1.4 Vs, idle; height held with the elevator, wings level, ball centred | stall speed and α; break kind (drop/sink, or elevator limit for a wing that only mushes); wing drop; height and time to recover (unload, level, full power) |
| `vmax` | Start speed, full throttle; height, wings and ball held until the speed changes < 0.15 m/s over 3 s | maximum level speed, rpm, times to +5/+10 m/s and to 90 %, initial acceleration, end and run height error |
| `modes` | Linearized modes of the real equations; no flight (`1.3Vs`, `start`, `0.8Vmax`) | short period and phugoid frequency/period and damping, dutch roll, roll time constant, spiral time to double or half |
| `aero_sweep` | No flight; start speed, every control neutral (in flight a deflected rudder lowers the fin's angle and the weight; use `--diagnostics` for the flown regime). Sideslip sweep at the level-trim α and α sweep at zero sideslip through the pure loads functions | per case CY/Cn/Cl (sideslip) or CL/CD/Cm (α) from the oracle, the local model and the blended production loads, and the production local-flow weight; the sideslip and α where the local model takes all loads; CY at 20° against the oracle; the knife-edge side-force margin (best \|CY\| up to 30° over W/qS at 0.8 Vmax) |
| `stall_power_on` | 1.4 Vs, 50 % throttle; nose raised 2°/s from trim | as the power-off stall |
| `throttle_response` | Start speed, height held; trim → full at 1 s, full → idle at 7 s | rpm 10–90 % spool-up and spool-down, speed gained |
| `hands_off` | Start speed at 400 m; 0.2 up elevator for 0.5 s at 1 s and 0.2 right aileron for 0.5 s at 2 s, then no input for 30 s | height, speed, bank and heading change at 10 and 30 s; flown phugoid period; time to reach the 60 m floor |
| `climb` / `glide` | Full throttle or idle, speed held with the elevator for 25 s (`1.3Vs`, `1.6Vs`, `2.0Vs`) | vertical speed, path and pitch angle, glide ratio; when thrust exceeds the climb need near vertical, says so |
| `roll_rate` | Full aileron each way, other controls at trim (`1.3Vs`, `start`, `0.8Vmax` × `right`/`left`) | peak rate, time to 360°, height change, adverse sideslip |
| `pitch_pull` | Full up elevator for 1 s (`start`, `0.8Vmax`) | peak load factor, α and pitch rate; whether it stalls |
| `loop` | 0.8 Vmax, full throttle; α held 2° below the stall start, roll rate stopped, feet off | time, height, minimum speed, load factor, sideslip, heading change |
| `turn_60` | Start speed, full throttle; 60° bank, height and ball held (`right`, `left`) | sustained speed, turn rate from the ground track, radius, load factor |
| `rudder_step` | Full rudder, other controls at trim (`right`, `left`) | yaw rate, sideslip, induced roll, pitch change |
| `knife_edge` | 0.8 Vmax; 90° bank (PI), height with top rudder, heading with elevator (`right`/`left` × `100pct`/`50pct`) | rudder, aileron and elevator needed; vertical speed; sideslip; sustained or not |
| `knife_edge_full_rudder` | As above with full top rudder held | vertical speed and couplings at the rudder stop |
| `inverted` | Inverted pass at 0.6 Vmax: roll over, then height through an α bounded by the negative stall start, speed with the throttle | elevator, α, throttle |
| `spin` | 1.2 Vs at 400 m, idle; full up and full rudder for 6 s, then opposite rudder and half forward stick until yaw stops (`right`, `left`) | spin or spiral, time and height per turn, recovery turns and time |
| `takeoff` | Qualified runway start (glow engines started); throttle over 2 s, rudder heading hold, PI rotation at 1.25 Vs to min(8°, a1 − 3°); also 3 s rudder-free | lift-off speed and Vs ratio, ground roll, rudder used, heading error, rudder-free swing |
| `landing` | Qualified runway aircraft; gear down; 4° final from 30 m at 1.3 Vs aimed 10 m past the threshold; elevator flies the path and throttle the speed; flare at one second of approach sink above the wheels | touchdown speed, sink, pitch and distance past the threshold; bounce; rollout distance and time without brakes |

### Card v4 additions (FT-04)

These tests run after the v3 tests, which run exactly as before. They live in four files: `card_aerobatics.gd` (aerobatic and inverted), `card_power.gd` (engine failure), `card_stalls.gd` (stall and spin variants) and `card_field.gd` (runway). Figure geometry and the qualities reported follow the FAI F3 aerobatic manoeuvre execution guide (Sporting Code Volume F3, Annex 5B, 2026 edition; [source manifest](../../docs/research/flight-test/FT-04/sources.json)). The battery reports what a judge would look at, never a score.

| Test | Start and pilot | Reports (cases) |
| --- | --- | --- |
| `inverted_speeds` | The `inverted` pass at three speeds (`start`, `0.6Vmax`, `0.8Vmax`) | elevator, α and throttle against speed |
| `inverted_turn` | Inverted-pass speed; roll 135° (45° from inverted), height through the bounded α, speed with the throttle, ball centred (`right`, `left`) | sustained speed, turn rate, radius, load factor, elevator, α |
| `immelmann` | 0.8 Vmax, full throttle; half loop at α 2° below the stall start, then a full-aileron half roll with the line held | height gained; speed over the top in m/s and in Vs; exit speed; heading error from the reversal; load factor |
| `split_s` | Start speed, idle; a full-aileron half roll with the line held, then a half loop down at α 2° below the stall start | height lost, exit and peak speed, load factor, heading error |
| `outside_loop` | 0.6 Vmax at 300 m; pushed loop at α 2° inside the negative stall start; idle on the way down, full throttle on the way up | depth, time, least speed, least load factor, sideslip, heading change |
| `slow_roll` | 0.8 Vmax, full throttle; one roll at 90°/s, the line held at every bank with elevator and rudder, knife-edge and inverted feedforward (`right`, `left`) | roll time, height and heading change, roll-rate constancy, peak rudder and push, aileron saturation |
| `point_roll` | As `slow_roll`, with 90° part rolls at 180°/s and a 1 s point after each (`right`, `left`) | over-rotation at each point; elevator and rudder at each point; height and heading change |
| `snap_roll` | 1.6 Vs, level-trim throttle; full up elevator, rudder and aileron the same way. Released 0.2 s of roll rate before 360°, when the autorotation dies, or after 4 s; then sticks centred, opposite rudder, level and pull out (`right`, `left`) | snap or aileron roll (α before 45° of roll); yaw-to-roll ratio; how far short of 360° the autorotation ended (FAI zeroes > 90°); where the rotation stopped; height lost |
| `stall_turn` | 0.8 Vmax, full throttle; vertical up-line, then idle; full rudder with a half-throttle blip at 0.35 Vs and, early, at 0.6 Vs; then down-line and pull-out (`right`/`left` × `0.35Vs`/`0.6Vs`) | outcome (pivot, wing-over, flop, tail slide or no pivot); pivot radius in wingspans; torque-off and pitch during the pivot; height lost |
| `engine_cut_climb` | Full-throttle climb at 1.6 Vs from 250 m; engine cut at 6 s; the climb attitude held for a 1 s or 2 s reaction, then a glide at 1.4 Vs (`delay_1s`, `delay_2s`) | least speed in m/s and in Vs, α margin, stall, height gained and lost, windmill rpm, how the engine was cut |
| `glide_turn` | Engine cut at the start; speed 1.3 Vs × √n; 4 s straight, then a full circle (`30deg`, `45deg`, `60deg`) | height per 180° and 360°, sink straight and in the turn, radius; the bank that loses least |
| `stall_turning` | 1.4 Vs × √n, idle; 30° or 45° of bank held, height with the elevator until the break (`30_right`, `30_left`, `45_right`, `45_left`) | stall speed against Vs × √n, α, roll-off inside or outside and how far in 1 s, height and time to recover |
| `stall_cross_controlled` | 20° of bank held with the ailerons against half bottom rudder, height with the elevator, idle (`right`, `left`) | as `stall_turning`: whether it rolls under |
| `stall_held` | From 400 m, the power-off stall, then full up elevator for 5 s with ailerons and rudder neutral, or used for wings level and the ball (`controls_neutral`, `wings_level`) | mush, wing drop or spin entry; bank, rotation rate and heading change while held; height lost |
| `stall_inverted` | 1.6 Vs; roll inverted, idle; height held through a push that may pass the negative stall start | inverted stall speed against the upright Vs, α, roll-off, height and time to recover |
| `spin_inverted` | 1.6 Vs at 400 m, inverted, idle; full down elevator and full rudder for 6 s; then opposite rudder, neutral elevator, roll upright, pull out (`right`, `left` rudder) | spin or spiral, time and height per turn, least α, recovery turns and time |
| `dead_stick_landing` | Qualified runway aircraft. An engine-off glide at 1.4 Vs measures the glide path; then a final from 30 m on that path, aimed 10 m past the threshold, with the engine cut, the elevator flying the path and the landing flare | glide ratio and path, touchdown against the aim, speed, sink, bounce, rollout |
| `go_around` | The `landing` approach; at 3 m the throttle goes to full in 0.3 s or 2 s; wings level, runway heading with the rudder, 1.3 Vs with the elevator (`fast`, `slow`) | least wheel height and whether it touched, bank and heading excursions, peak aileron and rudder, time to 15 m |

### Card v5 addition (D6e-R3)

| Test | Start and pilot | Reports (cases) |
| --- | --- | --- |
| `power_step` | Trimmed start at 400 m; at 1 s the throttle goes to idle, 25, 50, 75 or 100 % and stays there 30 s; no pilot pitch input (the elevator stays at its trim); wings held level and the ball centred so a spiral does not mask the longitudinal answer (`idle`, `25pct`, `50pct`, `75pct`, `100pct`) | height change at 5/10/20/30 s; speed; path angle, pitch and rpm over the last 5 s; extreme pitch, α and speed; whether and when it went past inverted; the level speed that throttle trims at (from `trim_sweep`); the constant-speed climb angle the thrust excess at the trim speed predicts (`predicted_path_angle_deg`) |

It lives in `card_power.gd`. A departure is the airplane's answer, not a pilot failure; the test is valid when every flight completed without a crash. Baseline: [FT-05](../../docs/research/flight-test/FT-05/README.md).

### Card v6 additions (FT-06)

These tests live in `card_character.gd` and run after the v5 tests, which are unchanged. Values in *italics* are parameters.

| Test | Start and pilot | Reports (cases) |
| --- | --- | --- |
| `dive` | Trimmed start at *1200 m*; push-over at −0.5 g to *90°* below the horizon, velocity held on the line, *idle and full throttle*; pull-out at half the stall-start α from *350 m* | speed reached; terminal speed, measured or fitted (dV/dt = A − BV²) when the height runs out; rpm; pull-out height and load factor |
| `vertical_climb` | *0.9 Vmax*, *full throttle*; pull to vertical, velocity held on the line for up to *25 s* | height, time, whether it climbs without limit, final speed, lean, time at full rudder, static thrust to weight |
| `slow_flight` | *1.5 Vs* slowing at *0.25 m/s²*; elevator holds height, throttle holds speed | slowest level speed, attitude, sticks, and how it ends |
| `turn_gentle` | Start speed, cruise throttle fixed; *15, 30, 45°* of bank, level | radius, time for a circle, speed lost, extra elevator, rudder |
| `turn_envelope` | *0.9 Vmax*, *full throttle*; *45 to 80°* of bank for *20 s*, level | whether each bank is held; tightest radius, best turn rate and its load factor |
| `roll_feel` | Aileron steps of *25, 50, 100 %* from level flight, released at 90° | rate, time to 63 %, times to 30° and 90°, roll after release, adverse sideslip |
| `pitch_feel` | Elevator steps of *10, 25, 50 %* held 1.5 s | load gained, load per stick, times to half and peak load, whether the wing stalls |
| `knife_edge_no_rudder` | 0.8 Vmax, *full throttle*; 90° of bank held for *5 s* with ailerons only | time to lose 10 m, height lost, nose drop, heading change |
| `trim_lines` | Vertical up-line at *75 %* throttle and idle down-line from the *0.75 Vmax* trim, then sticks released for *2 s* | pitch, yaw and roll drift: what a pattern pilot reads in the trimming chart |
| `decel` | *0.95 Vmax*, throttle closed, height held to 1.3 Vs | time to half the energy, time and distance to 1.3 Vs |
| `loop_entry` | *Full throttle* loops from *1.3 to 3 Vs*, plane held with aileron and rudder | the slowest entry that closes a clean loop: inverted at the top, upright at the end, no height given away |
| `flaps_effect` | Power-off stall and take-off at flaps *0, 50, 100 %*; then full flap lowered hands off at *1.6 Vs* | stall and lift-off speed, ground roll; balloon, pitch and speed change. Skipped without flaps |

### Card v7 additions (FT-07)

These tests live in `card_practical.gd` and run after the v6 tests, which are unchanged. Values in *italics* are parameters.

| Test | Start and pilot | Reports (cases) |
| --- | --- | --- |
| `hover` | Pull from level flight to the vertical and stop there; throttle holds height, elevator and rudder hold the nose, ailerons stop the roll for *12 s*, then the ailerons are released for *2 s*. Skipped when static thrust is below 1.05 times the weight or the model has no propeller wake on the tail | whether it holds, throttle, stick shares, lean, drift, torque-roll rate, whether the wake covers the wing |
| `harrier` | Level passes with the nose held at *30 and 45°* for *14 s*; throttle holds height | attitude and speed held, wing rock, sticks, how it ends |
| `sideslip` | *1.4 Vs* with *25, 50, 100 %* rudder; the ailerons stop the turn | sideslip, crosswind it cancels, bank, aileron, sink |
| `bank_release` | Level turns at *20 and 40°*; at 5 s every stick is released at cruise throttle (`right_20`, `left_20`, …) | bank after 5 and 10 s, height, whether it levels, keeps or tightens |
| `gust` | One *3 m/s*, *1 s* 1-cos gust with the sticks released, from below and from the right; the air is calm again for the next test | load added, bank, heading and height change |
| `endurance` | Level at *1.3 to 3 Vs* and at full throttle for 10 s, the last 5 s measured | fuel or charge per minute, minutes and range with *20 %* in reserve, electric power |

`endurance` divides the usable tank or battery by the measured use. It leaves out take-off and climbs, and for a battery the change of current as the voltage falls. It is skipped when the aircraft has no fuel model (the Ugly Stick reference).

## Pilot rules

The rules in `pilot.gd` come from the failures met while building the card ([FT-01](../../docs/research/flight-test/FT-01/README.md)).

- **Scheduled gains.** Gains are stick per radian at `V_start`, scaled by `(V_start/V)²` and bounded to 0.25–4.
- **Integrators in stick units.** They reach the full ±1, so a hold never stops short of a stop the airplane could still use.
- **Coordination centres the ball.** A slow integral moves the sideslip target until the lateral specific force is zero. A pilot judges coordination by the ball, and under power β = 0 is not coordinated.
- **Bounded α near limits.** Inverted flight and the loop hold α inside the stall limits. The approach is coupled: elevator for the path, throttle for the speed, which suits engines with spool lag. The flare is a PI on sink from the approach attitude.
- **Attitude-free laws (v4).** `point_nose` turns the nose toward an earth direction through whichever of elevator and rudder points that way at the current bank. One law holds a line upright, in knife-edge, inverted and on a vertical line. `roll_rate` holds a body roll rate.
- **Feedforward from earlier tests (v4).** A competent pilot puts the control in before the airplane needs it. The slow and four-point rolls use this run's knife-edge results (top rudder, aileron, nose elevation) and its inverted 0.8 Vmax result (push, α). The line PI corrects the rest. A missing result leaves that term at zero, and the report says so.
- **Figures end in a recovery (v4).** Every figure phase has a time limit that leads into the recovery. The report classifies the outcome (the stall turn's pivot, wing-over, flop or tail slide; the snap's release reason) instead of ending the flight at the failure.
- **α-limited pull-outs (v4).** After a snap, a stall or a dive the pilot levels the wings and pulls out at half the stall-start α before holding height; a full height-hold pull stalls again.
- **Engine failure is the session's own cut (v4).** A glow engine is cut with `glow_cut()` and other sources are disabled, as SF-04 does; the propulsion model decides whether the propeller windmills or stops. A running continuous turbine has no hot cutoff yet (AV-05b), so it stays at idle and the report says so.
- **Honest validity.** A test is valid only when its pilot did what the card asks: target reached, hold converged, no crash.
  - A trim that fails at the requested speed starts at the next faster trimmable speed, and the report says so.
  - Airborne tests stop at 60 m.
  - Saturation is read from the pilot's own commands, because the recorded command columns include trims.
  - Some results are the airplane's own limit, not a pilot failure: thrust above weight, a mushing wing, a spiral instead of a spin, no trim at a slow speed, the floor reached in a spiral dive. The report states them as such.

## Limits

- Calm, standard air only, except in `gust` (the runner refuses turbulence). Flaps up, except in `flaps_effect` and with `--flaps`. Retractable gear up in the air and down for the landing, the dead-stick landing and the go-around.
- No crosswind or flapped landing yet; `sideslip` gives the crosswind it could cancel, not a landing in it.
- **Hover and harrier depend on this pilot and on the wake model.** A figure that does not hold is reported as "this pilot could not": it does not separate the model from the pilot. Most aircraft model the propeller wake on the tail but not on the wing, so nothing slows the torque roll and its rate comes out too high; the report leaves that rate out for them.
- `Vs` estimates and the knife-edge margin of `aero_sweep` use the reference mass, which leaves out the fuel of the Avanti, P-51 and Corsair. Load factors use the mass flown since card v6.
- Results depend on the pilot. Recovery heights, maneuver times, loop size and landing distances describe this pilot's technique, not the best the airplane can do.
- `modes` uses the 4×4 block projections of `physics/flight_modes.gd`; an unusual root structure is reported, not forced.
