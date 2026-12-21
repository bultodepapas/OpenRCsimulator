# FWU-01 · Flight card v5 on 25 Linux inputs

21 December 2026 · [Plan](../../plans/fixed-wing-physics-unification.md#phase-a--baseline-and-visibility) · [Flight card](../../../research/flight-test/README.md) · [Per-input results](FWU-01-card-v5.csv) · [Invalid and skipped tests](FWU-01-card-v5-exceptions.csv)

The reference and native-stage runs returned all 40 tests for each of the 20 catalog airplanes and five separate battery packs. The automatic list matched the [previous roster](FWU-01-linux-inputs.csv), including the hidden glow Stiks. All 25 loaded input hashes matched the files after flight and the earlier ledger. The CSV retains its `ideal` label for base files, including combustion aircraft.

**All 1,000 test results matched across backends.** The comparator found zero metric or validity differences at zero tolerance. Removing only per-test elapsed time also gave matching result objects, including notes, tables and accepted tick counts. Step fault lists matched separately. The table gives counts per backend. These comparisons cover recorded card outputs, which include rounded measurements. They do not establish byte equality of simulation states.

| Inputs | Trim points | Accepted ticks | Valid | Invalid | Skipped |
| --- | ---: | ---: | ---: | ---: | ---: |
| 20 base | 622 | 5,691,432 | 736 | 60 | 4 |
| 5 packs | 159 | 1,350,049 | 182 | 14 | 4 |
| All | 781 | 7,041,481 | 918 | 74 | 8 |

The Ugly Stik, base electric Stik and GP Extra 300S each returned 40 valid tests. The Ugly Stik predicted a power-off stall at 9.67 m/s, maximum level speed of 32.68 m/s and a takeoff ground roll of 12.4 m. The CSV leaves a measurement blank when its test was invalid or skipped. These are card predictions. Pilot acceptance and physical calibration remain open.

## Exceptions

- MoonRunner has no qualified runway start. Both supplies skipped takeoff, landing, dead-stick landing and go-around.
- The Extra 300 Electric rejected two inverted-spin steps on each supply, after 2,019 and 2,109 accepted ticks. Both attempts count against one invalid test per supply. See the [FWU-35 diagnosis](FWU-35-extra-post-stall.md#inverted-ep-recovery) for the ideal-supply reverse-breakaway limit. The pack observation establishes the same rejection boundaries. No other card reported a step fault.
- The other 72 invalid results follow the card's individual criteria. Read the pilot notes before interpreting a missing maneuver. The validity count uses v5's existing rules. In particular, roll rate, pitch pull and rudder step count returned rows and do not independently exclude every physical crash. A rejected simulation step invalidates the test regardless of row count.

## Trim and control checks

The earlier reference sweep had 749 successful points. The [FWU-36 low-power retry](FWU-36-installed-checks.md#trim-recovery) raised that to 781. To isolate it, replace only `app/physics/trim.gd` in a disposable app with the file from `b38d13ba6^`. Compare the reference card with `--only trim_sweep,rudder_step` on the eight affected aircraft and the Ugly Stik. The previous solver reproduced the earlier counts, slowest speeds and start-speed throttles on all nine. Every previously successful table row and every rudder-step result stayed unchanged.

| Aircraft | Added trim points |
| --- | ---: |
| Mega Stick biplane | 9 |
| Forward sweep and glider | 5 each |
| High and low wing | 4 each |
| Aft sweep | 3 |
| F4U and P-51D | 1 each |
| Ugly Stik control | 0 |

The same two-test selection on both backends matched for all 25 inputs after removing elapsed times, including 36,000 accepted rudder-step ticks per backend. The full native card returned the same results for those two tests. The lowest successful trim grid point does not measure stall speed.

On the Ugly Stik, implicit and explicit reference rudder-step measurements matched at zero tolerance. A missing library prevented native publication. In a disposable copy, reporting three stage calls on tick 18 instead of four stopped the card without a profile. Suppressing that step in a second copy left 17 accepted ticks per direction, two reported faults and an invalid rudder test. All 13 [runner tests](../../../research/flight-test/test_run.py) passed.

## Inputs and method

Frozen application `55a319452`, Linux x86-64, headless Godot `4.8.beta2.official.cafc17a19`, calm standard air, 240 Hz, ordinary 20 Hz traces. Primis used the [same engine and installation as FWU-36](FWU-36-installed-checks.md#scope). The native identity was `openrc-native-kernel-stage-v2`, ABI 2, with the [earlier source and lock hashes](FWU-01-native-baseline.md#reproduction-inputs) and build receipt SHA-256 `7e49d09ed00f31fe9d4519b7aaeb2cb6628c73aec49b3052f585da50f2966241`.

The archived projects lacked Git metadata. All baseline results use the [runner](../../../research/flight-test/run.py) from `9c5f1eb58`, SHA-256 `0c7537f5cda6908cb21856be20e27d6dc41c9729c4e00c60966591994e7eed51` for `run.py` and `19cb62880566dd1ab1d99cf227689faca94e88ca7a6c4c0e2718248c9804ee1d` for `flight_test.gd`. Primis ran the native cards, the paired controls, the reference packs and five reference base cases (the Ugly Stik, electric Stik, high-wing and low-wing Mega Sticks and Mega Stick glider). Uranio ran the remaining 15 reference base cases with the same engine and scripts. The reference run split the catalog IDs across hosts. The native run used automatic discovery.

The card observed the same actual stage identity at each reset and required ownership plus at least one context and four stage calls per accepted native tick. The static trim, modes and aerodynamic sweeps use reference calculations. The tick count excludes rejected attempts. This measures stage execution. It supplies no whole-tick parity, benchmark, Gate P or [complete campaign](../../plans/fixed-wing-physics-unification.md#phase-g--native-first) credit.

## Reproduce

Use a fresh output root with the pinned engine and a qualified native installation. Run from the repository root.

```bash
engine="$(app/get-godot.sh)"
root="$(mktemp -d "$PWD/tmp/fwu01.XXXXXXXX")"
run_card() {
    python3 research/flight-test/run.py --godot "$engine" --jobs 5 --timeout 7200 "$@"
}
for backend in native gdscript_reference; do
    run_card --physics-backend "$backend" --aircraft all --out "$root/$backend/base" || exit 1
    while IFS=, read -r id supply path rest; do
        [ "$supply" = pack ] || continue
        run_card --physics-backend "$backend" --aircraft "$id" --data "$PWD/$path" \
            --out "$root/$backend/packs/$id" || exit 1
    done < docs/research/fixed-wing-unification/FWU-01-linux-inputs.csv
done
```

Check every requested ID, the input hashes, zero process and script errors, actual stage identity, per-test accepted ticks, step faults and all 40 test names. Compare matching directories with [compare.py](../../../research/flight-test/compare.py) using `--rel 0 --abs 0 --fail-on-change`. For the stronger result digest, read each JSON profile in Python and hash every result including its notes and tick count.

```python
import hashlib, json

def results_sha256(profile):
    results = {name: {k: v for k, v in test.items() if k != "wall_s"}
               for name, test in profile["results"].items()}
    data = json.dumps(results, sort_keys=True, separators=(",", ":"), allow_nan=False)
    return hashlib.sha256(data.encode()).hexdigest()
```
