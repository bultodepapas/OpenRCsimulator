# Fixed-wing fleet ledger (FWU-00/02)

[`fleet_ledger.py`](fleet_ledger.py) compares the [aircraft](../../app/data/aircraft/) and [floatplane](../../app/data/floatplanes/) data with the [committed profile](fleet_profile.json). Each airplane path has its own entry, including [battery packs](../../app/data/aircraft/battery/), alternate propellers and synthetic fixtures. Rotorcraft are excluded. The [aircraft contract](../../docs/AIRCRAFT_CONTRACT.md#fixed-wing-fleet-baseline) defines the baseline. The [fleet inventory](../../docs/plans/fixed-wing-physics-unification.md#the-baseline) explains exceptions.

```sh
python3 research/fixed-wing-unification/fleet_ledger.py                      # Markdown tables (--json OUT also)
python3 research/fixed-wing-unification/fleet_ledger.py --check [--report-only]
python3 research/fixed-wing-unification/fleet_ledger.py --write-profile research/fixed-wing-unification/fleet_profile.json
```

`--check` exits 1 for roster, mechanism or policy drift, stale exceptions, missing decisions or any open `gap`. Unreadable inputs return 2. Use `--report-only` for local inspection only. Both preflights use the blocking command.

| Profile field | Meaning |
| --- | --- |
| `mechanisms` and `descriptive` | Tiers and applicability come from the script. Raw shaft, glow and consumption keys describe alternatives. FUEL checks tank and consumption or glow inputs. SPIN checks inertia and a motor or finite combustion drive. |
| `aircraft` | Paths relative to `app/data/aircraft/`, with forward slashes and no `.json` suffix. A floatplane path starts with `floatplanes/`. A shared aircraft ID does not share waivers. |
| `present` | Authored inputs. Zero force tables, wash gains, slopes and areas do not satisfy the corresponding tier-0 checks. An explicit zero thrust angle is valid. |
| `waivers` and `waiver_scope` | Missing mechanisms need a reviewed status and a specific reason. The scope identifies the installation and relevant propeller geometry. A tailless wake decision also records wing and elevon inputs. |

Refresh the profile after a data change. The writer drops resolved exceptions and marks new omissions or changed review inputs as `gap`. Adopt the missing mechanism or document a reviewed decision, then rerun the blocking check. Commit both files together. Inspect actual geometry, inventory CG, runtime selection and forces separately. The recorded inputs cannot establish physical exposure or calibration.

Run `python3 -m unittest research/fixed-wing-unification/test_fleet_ledger.py` for the roster, profile refresh, rejection and waiver tests.

## Native recording and exact replay (FWU-01)

Use a frozen project copy and a [verified native installation](../native-kernel/README.md#normal-flight-backend-selection). Record the source revision and engine and library hashes. The recorder and reader share one Godot process and its cached solver identity. Supply a new output directory.

```sh
python3 tools/godot/run_checked.py --timeout 360 --require-text 'FWU-01 native exact replay 25/25' -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/fixed-wing-unification/native_replay.gd" -- "$PWD/tmp/fwu01-native"
```

[`native_replay.gd`](native_replay.gd) uses the [fleet harness](../native-kernel/fleet.gd) for every catalog airplane and battery mode. It records ticks 0–240 in calm air from the reference-speed trim start with soft hull off. Each accepted tick requires native evaluation. The [log reader](../../app/tools/flight_log_cli.gd) replays the entire tape on a fresh session. A fallback, changed solver, prefix or divergence fails the run.

Keep the `.orfl` recordings and JSON reports together outside Git. The CSV files are disposable. Check the expected count when the roster changes. See the [dated scope and inputs](../../docs/research/fixed-wing-unification/FWU-01-native-baseline.md).

## Airframe response and launch wind (FWU-03)

The [fleet check](../../app/tests/test_fixed_wing_response.gd) compares unpowered accelerations and control authority. The [negative incidence probe](negative_incidence.gd) checks short free responses against integrated impulses and work. See [results and promotion gates](../../docs/research/fixed-wing-unification/FWU-03-signed-onset.md).

Run from the root of each imported copy with the [checked runner](../../docs/tools/shared.md#one-godot-script). Use the pinned engine. Keep the C++ executable outside the source tree.

```sh
engine="$(app/get-godot.sh)"
study=research/fixed-wing-unification
study_bin="$(mktemp)" || exit 1
for script in res://tests/test_fixed_wing_response.gd "$PWD/$study/negative_incidence.gd"; do
  python3 tools/godot/run_checked.py --timeout 90 --require-text '0 failed' -- \
    "$engine" --headless --path app --audio-driver Dummy --script "$script" || exit 1
done
c++ -std=c++17 -O0 -ffp-contract=off -fno-fast-math -Iresearch/native-kernel/src \
  "$study/signed_onset.cpp" -o "$study_bin" || exit 1
result=0
"$study_bin" || result=$?
rm -f "$study_bin"
test "$result" -eq 0
```

The [C++ selector check](signed_onset.cpp) reproduces seven failures on `a438862dc`. In a disposable candidate copy only, apply the [signed onset](signed-onset.patch) and [launch flow](hand-launch-wind.patch) trials separately or together. Repeat the checks above and run the affected tests. The launch test defaults to spatial weather. Pass `-- --legacy` for the uniform wind and turbulence case.

```sh
git apply --check --whitespace=error "$study/signed-onset.patch" "$study/hand-launch-wind.patch"
git apply --whitespace=error "$study/signed-onset.patch" "$study/hand-launch-wind.patch"
for test in strip_evaluators aero_flow tailless_spatial_session; do
  python3 tools/godot/run_checked.py --timeout 120 -- \
    "$engine" --headless --path app --audio-driver Dummy --script "res://tests/test_$test.gd" || exit 1
done
python3 tools/godot/run_checked.py --timeout 120 -- \
  "$engine" --headless --path app --audio-driver Dummy --script res://tests/test_tailless_spatial_session.gd -- --legacy
```

## Powered response and pack temperature (FWU-36)

Use the verified baseline native installation for the [powered Stik comparisons](powered_response.gd). Each case records and verifies both backends. Keep the logs and reports outside Git. Read the [measured responses and scope](../../docs/research/fixed-wing-unification/FWU-36-powered-response.md) before interpreting the numbers.

```sh
engine="$(app/get-godot.sh)"
study=research/fixed-wing-unification
mkdir -p tmp
out="$(mktemp -d "$PWD/tmp/fwu-power.XXXXXXXX")" || exit 1
for mode in power left right; do
  python3 tools/godot/run_checked.py --timeout 180 --require-text '5 conditions matched' -- \
    "$engine" --headless --path app --audio-driver Dummy \
    --script "$PWD/$study/powered_response.gd" -- "$out/$mode" "$mode" || exit 1
done
```

The [temperature trial](pack-start-temperature.patch) builds on the hand-launch wind change. In the disposable candidate after applying both [preceding patches](#airframe-response-and-launch-wind-fwu-03), run the following. The new test reads the accepted battery and propeller loads. Renew native and replay evidence before promotion.

```sh
git apply --check --whitespace=error "$study/pack-start-temperature.patch"
git apply --whitespace=error "$study/pack-start-temperature.patch"
python3 tools/godot/run_checked.py --timeout 120 --require-text '0 failed' -- \
  "$engine" --headless --path app --audio-driver Dummy --script res://tests/test_pack_start_torque.gd
```

### Glow throttle closure (FWU-36)

Use a disposable, imported copy of the baseline app with its verified native installation. Set `frozen_app` to its absolute path. Run from the source checkout. Keep both installation files beside the frozen app's stock glow data, since the aircraft records resolve them through `res://data/glow`. See the [results and identities](../../docs/research/fixed-wing-unification/FWU-36-powered-response.md#glow-throttle-closure-and-the-61fx-propeller).

```sh
set -eu
: "${frozen_app:?Set frozen_app to the disposable app directory}"
engine="$(app/get-godot.sh)"
mkdir -p tmp
out="$(mktemp -d "$PWD/tmp/fwu-glow.XXXXXXXX")"
id=stik-glow-61fx-2t
python3 research/glow-engines/test_stik_section.py
python3 research/glow-engines/stik_section.py "$out/section"
python3 research/glow-engines/stik_section.py "$out/control" --fixed-linkage
cp "$out/section/stik_61fx_2t_cambered.json" "$out/control/stik_61fx_2t_cambered_fixed.json" "$frozen_app/data/glow/"
trial="$out/section/stik_glow_61fx_2t_cambered.json"
control="$out/control/stik_glow_61fx_2t_cambered_fixed.json"
glow_pulse() {
  python3 tools/godot/run_checked.py --timeout 180 --require-text 'FWU-36 glow response matched' -- \
    "$engine" --headless --path "$frozen_app" --audio-driver Dummy \
    --script "$PWD/research/fixed-wing-unification/glow_response.gd" -- "$@"
}
for aircraft in "$id" stik-glow-55ax-2t stik-glow-fs64v-4t gp-extra-300s-60; do
  glow_pulse "$out/$aircraft" "$aircraft"
done
glow_pulse "$out/refit" "$id" "$trial"
glow_pulse "$out/fixed" "$id" "$control"
for backend in native gdscript_reference; do
  python3 tools/godot/run_checked.py --timeout 180 --require-text 'Flight log candidate: 541 rows verified' -- \
    "$engine" --headless --path "$frozen_app" --audio-driver Dummy --script res://tools/flight_log_cli.gd -- \
    --log="$out/$id/$backend.orfl" --replay --candidate="$trial" \
    --report="$out/compare-$backend.json" --csv="$out/compare-$backend.csv"
done
cmp "$out/compare-native.csv" "$out/compare-gdscript_reference.csv"
glow_card() {
  python3 research/flight-test/run.py --app "$frozen_app" --godot "$engine" --aircraft "$id" \
    --physics-backend native --jobs 1 --only throttle_response "$@"
}
glow_card --out "$out/card-stock"
glow_card --out "$out/card-section" --data "$trial"
glow_card --out "$out/card-fixed" --data "$control"
python3 research/flight-test/compare.py "$out/card-stock" "$out/card-section" --abs 0 --rel 0
python3 research/flight-test/compare.py "$out/card-section" "$out/card-fixed" --abs 0 --rel 0
```

The [pulse recorder](glow_response.gd) writes a shaft CSV from accepted states beside each exact log and replay CSV. Count peak delay from tick 60 at 240 Hz. Check the [candidate reports](../../docs/FLIGHT-LOGGING.md#compare-a-physics-change) for the aircraft hash, complete tick range and backend change. Keep those results separate from the fresh trims.

## Strip and tail evaluators (FWU-10/11)

The [structural candidate](evaluators.patch) applies to the four source files at `f6d681fe4`. Use two disposable copies with identical imports, data, tools and engine. Carry the [strip test](../../app/tests/test_strip_evaluators.gd) and both probes into each. In the candidate copy only, run the following from the repository root.

```sh
git apply --check --whitespace=error research/fixed-wing-unification/evaluators.patch
git apply --whitespace=error research/fixed-wing-unification/evaluators.patch
```

Run these checks in both copies. Compare the complete lines beginning with `FWU-10 ` from [evaluator_bytes.gd](evaluator_bytes.gd). Each row pairs the aircraft file hash with the hash of ordered float64 results from the loads, slipstream, wake and strip diagnostics. The synthetic states include zero speed, reverse flow, rotation, controls, flap camber, ground effect and held wake on conventional tails. They use supplied thrust and torque to exercise wake loads independently of engine performance.

```sh
engine="$(app/get-godot.sh)"
python3 tools/godot/run_checked.py --timeout 120 --require-text '0 failed' -- \
  "$engine" --headless --path app --audio-driver Dummy --script res://tests/test_strip_evaluators.gd
python3 tools/godot/run_checked.py --timeout 180 --require-text 'FWU-10 evaluated 25 inputs' -- \
  "$engine" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/fixed-wing-unification/evaluator_bytes.gd"
```

Rebuild and [qualify the native library](../native-kernel/README.md) in the candidate copy before measuring it. The baseline needs its own matching installation. Keep the [flight card](../flight-test/README.md) inputs identical and compare with `--abs 0 --rel 0 --fail-on-change`.

[structure_probe.gd](structure_probe.gd) extends the [session cost probe](../performance/session_probe.gd). It adds the accepted event array at every boundary to the fingerprint. Use the same probe on both sides. The optional `--stalled-start=true` rotates the initial trim velocity to 15° angle of attack using the [physics benchmark](../../app/tests/bench_physics.gd). This is an initial condition only. Allow the session to recover normally.

On an [exclusive turn](../../docs/tools/test-hosts.md#benchmark-turns), set `out` to a fresh absolute output path. Repeat for both aircraft, both backends and each case in the [qualification record](../../docs/research/fixed-wing-unification/FWU-10-evaluators.md).

```sh
python3 tools/godot/run_checked.py --timeout 180 --require-text '/ complete' -- \
  "$engine" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/fixed-wing-unification/structure_probe.gd" -- \
  --aircraft=jensen-das-ugly-stik-60 --case=trim --physics-backend=native \
  --warmup-ticks=120 --sample-ticks=600 --output="$out"
```

Compare actual backend, input hashes, completion, tick and input counts, and fingerprints before comparing tick times. A matched fingerprint covers only the sampled boundaries. Keep these results separate from exact flight-log replay.

## Tail camber scan (FWU-33)

`tail_camber_scan.gd` runs the Big Gasser record's isolated tail normal-force scan on one airplane's own free tail and prints, for each camber fraction 0…1, the least small-signal elevator authority past the tail stall and the peak normal-force gain at a given deflection. The rule is the first tenth with positive authority. It reproduces the Gasser table with `res://data/aircraft/big_gasser_123.json 30`.

```sh
"$(app/get-godot.sh)" --headless --path app --script "$PWD/research/fixed-wing-unification/tail_camber_scan.gd" -- res://data/aircraft/gp_extra_300s_60.json 23.921943
```

`stik-lateral/derive_lateral.py` derives the Ugly Stik's lateral-directional oracle by the ex05 rule and writes scratch candidates outside `app/` for the [Stik lateral oracle study](../../docs/research/fixed-wing-unification/FWU-stik-lateral-oracle-study.md) (`--out DIR`, `--modes`). It changes no shipped bytes and no `--check`.

`fwu41/` holds the prototypes of the [FWU-41 slender-body design study](../../docs/research/fixed-wing-unification/FWU-41-slender-body-design.md): `body_law.py` (the candidate law), `fleet.py`, `analysis.py`, `spiral.py` (needs numpy), `converge.py` and `letko_validate.py`. They are analysis tools, not generators; the record lists the commands. `fwu41/knife_edge.py` adds the reduced knife-edge model and law C of the [FWU-41b large-sideslip study](../../docs/research/fixed-wing-unification/FWU-41b-large-sideslip-side-force.md).

`fwu45/` holds the prototypes of the [FWU-45 spin and tail-wake study](../../docs/research/fixed-wing-unification/FWU-45-spin-and-tail-wake-study.md): `spin_model.py` (reduced loads with the candidate terms), `spin_balance.py` (steady-spin equilibria), `measured_state.py`, `reference_spins.py`, `fleet_tails.py`, `damping.py` and `rotary.py`; pure Python, run from the repository root as the record lists.

## Extra post-stall comparison (FWU-35)

Expect zero change at the card's start-speed level trim (0.01° angle of attack and 0.001 throttle and pitch resolution). The trials keep the attached line. A larger aft displacement should increase the nose-down moment at positive lift during separation. The stall break, entry and pullout depend on the pilot and the local flow.

Use a frozen project with a verified native installation and the checked runner. Run [extra_post_stall.gd](extra_post_stall.gd) with a fresh absolute directory per case. The full native set takes 37 cards.

```bash
engine="$(app/get-godot.sh)"
mkdir -p "$PWD/tmp"
out="$(mktemp -d "$PWD/tmp/fwu35.XXXXXX")"
run_extra_card() {
    python3 tools/godot/run_checked.py --timeout 480 --require-text 'FWU-35 complete' -- \
        "$engine" --headless --path app --audio-driver Dummy \
        --script "$PWD/research/fixed-wing-unification/extra_post_stall.gd" -- \
        "$1" "$2" "$3" "$4" "$out/$1-$2-$3-$4"
}
run_extra_card stik stock 0 native
for installation in 300s gasser ep pack; do
    for wing in blend uniform graded; do
        for offset in 0 125 250; do
            run_extra_card "$installation" "$wing" "$offset" native || exit 1
        done
    done
done
python3 research/fixed-wing-unification/test_extra_post_stall.py
python3 research/fixed-wing-unification/extra_post_stall.py "$out" "$out/matrix.csv"
```

For the reference comparison, use the same shell and output parent. Each case hashes the concatenated accepted body states in tick order, excluding the initial condition. The reducer compares the seven flights per case including entry ticks, floor stops and any rejected tick after the hold. It refuses incomplete holds.

```bash
run_extra_card 300s graded 250 gdscript_reference
run_extra_card gasser blend 125 gdscript_reference
run_extra_card gasser graded 125 gdscript_reference
run_extra_card ep blend 0 gdscript_reference
run_extra_card pack blend 0 gdscript_reference
run_extra_card stik stock 0 gdscript_reference
python3 research/fixed-wing-unification/extra_post_stall.py --check-reference "$out" "$out/compared.csv"
```

For each stock control, follow the [flight-log workflow](../../docs/FLIGHT-LOGGING.md) on both `spin_right.orfl` and `spin_left.orfl` under the card's aircraft directory. Require complete exact replay on the recorded backend. Compare one changed input at a time on the reference tape. For example, compare `gasser-blend-125-gdscript_reference` with `gasser-uniform-125-native/trial.json` to test the table alone. The candidate runs on the reference backend regardless of the directory name. Keep raw logs and reports outside Git.

See [FWU-35 results](../../docs/research/fixed-wing-unification/FWU-35-extra-post-stall.md) for the sampled criteria, rejected steps and limits of the comparison.

## Installed checks and shaft trials (FWU-30…39)

Use the frozen project and native installation described under [native recording](#native-recording-and-exact-replay-fwu-01). Use an [exclusive turn](../../docs/tools/test-hosts.md#benchmark-turns) for the warm loader sample. The [Phase D record](../../docs/research/fixed-wing-unification/FWU-36-installed-checks.md) gives the results and scope.

```sh
engine="$(app/get-godot.sh)"
mkdir -p "$PWD/tmp"
out="$(mktemp -d "$PWD/tmp/fwu-d.XXXXXXXX")"
fwu_check() {
  script=$1
  shift
  python3 tools/godot/run_checked.py --timeout 480 -- \
    "$engine" --headless --path app --audio-driver Dummy --script "$PWD/research/$script.gd" -- "$@"
}
extension=res://native/kernel/openrc_native_kernel.gdextension
fwu_check fixed-wing-unification/installed_tail
fwu_check fixed-wing-unification/shaft_routes
fwu_check native-kernel/prescribed_stage_oracle --extension="$extension" --states=128 --ticks=64 --output="$out/prescribed.json"
fwu_check fixed-wing-unification/combustion_hub --extension="$extension" --output="$out/hub.json"
fwu_check fixed-wing-unification/shaft_flights "$out/hub" hub
fwu_check fixed-wing-unification/shaft_flights "$out/stik" stik
fwu_check p51/p51-24/sideslip_probe --data=res://data/aircraft/p51d_mustang_120.json --speeds=25.7
```

[Installed tail](installed_tail.gd) tests full elevator travel and the rejected P-51 and jet control settings. [Shaft routes](shaft_routes.gd) inspects default sessions and times five subsequent data loads per input. [Combustion hub](combustion_hub.gd) checks point velocity and Ct/Cp component parity. Its seven rate vectors per installation are fixed, independent of the inherited random-state count.

[Shaft flights](shaft_flights.gd) uses separate output directories for each experiment. Keep the recordings, scratch input and reader reports together. Compare the same ticks and command columns. A zero-wind spatial flight also exercises spatial aerodynamic continuation. The Stik runs compare lagged, finite-glow, sampled and coupled installations at each build's own trim. Only the reader's candidate mode starts from the baseline checkpoint.

## FWU-40 strip loads

Run the [offline comparison](../../docs/research/fixed-wing-unification/FWU-40-spanwise-drag.md) from the root with the pinned engine and an imported project. Follow the [host rules](../../docs/tools/test-hosts.md). The sampler needs a new absolute output directory. The standalone C++17 checker can run on a separate little-endian host with the same sources and the unmodified binary.

```sh
set -eu
engine="$(app/get-godot.sh)"
src="$PWD/research/fixed-wing-unification/fwu40"
mkdir -p tmp
out="$(mktemp -d "$PWD/tmp/fwu40.XXXXXXXX")"
python3 tools/godot/run_checked.py --timeout 480 --require-text '0 failures' -- \
  "$engine" --headless --path app --audio-driver Dummy --script "$src/sample.gd" -- "$out/sample"
g++ -std=c++17 -Wall -Wextra -Werror -pedantic -O2 -fno-fast-math -ffp-contract=off \
  "$src/check.cpp" -o "$out/check"
"$out/check" "$out/sample/strips.bin"
sha256sum "$out/sample/derivatives.csv" "$out/sample/strips.bin"
```

[The sampler](fwu40/sample.gd) writes four rows per airplane and sideslip step in `derivatives.csv`. Its binary starts with two little-endian 32-bit words (magic `0x46575540`, strip count), then 37 binary64 values per strip. [The checker](fwu40/check.cpp) reconstructs the loads using [the C++ law](fwu40/strip.hpp) and rejects missing or extra bytes. Keep both outputs together in scratch.

## Wing yaw in body axes (FWU-48)

[`laws.gd`](fwu48/laws.gd) prints the roll and yaw derivatives of both flight laws in body and stability axes. [`roll_entry.gd`](fwu48/roll_entry.gd) flies an aileron step to both sides and prints yaw, sideslip and peak roll. Each file starts with its command. See the [rule and results](../../docs/research/fixed-wing-unification/FWU-48-wing-body-axes.md).
