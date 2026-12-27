# SG-03 sailplane calibration

Read the [design assumptions and results](2026-12-27-soaring.md) before tuning. Rebuild both v2 aircraft from the repository root by omitting `--check` below.

```sh
python3 -B research/glider-soaring/build_trainer.py --check
python3 -B research/glider-soaring/build_minuet.py --check
python3 tools/godot/run_checked.py --timeout 360 -- "$(app/get-godot.sh)" --headless --path app \
  --audio-driver Dummy --script "$PWD/research/glider-soaring/calibration/flight_card.gd" -- --climb
```

The [card](flight_card.gd) runs both aircraft by default. Use `--fleet` for the comparison with powered aircraft. Use `--trainer` or `--minuet` for one aircraft, `--trim-only` for steady calculations, and `--climb` for the extended powered run. Add `--native` to require the installed stage for dynamic tests. Steady trim and operating points use the reference solver in either case. Use the same checked runner with [test_thermal.gd](../test_thermal.gd) and `--turn` for the trainer lesson, `--turn --cruise` for the original 10 m/s entry, or `--minuet` for the motor-off entry.

## Audit trainer measurements

Run from the repository root after [Godot setup](../../../docs/TOOLS.md). The first command audits the [trainer](../../../app/data/aircraft/glider/glider_trainer.json) and prints JSON. It invokes the checked runner with telemetry disabled. The second exercises the comparisons with synthetic inputs.

```sh
python3 research/glider-soaring/calibration/compare.py
python3 -B -m unittest discover -s research/glider-soaring/calibration
```

The audit integrates each equivalent box at eight Gauss points and compares total mass, CG and all six inertia entries with the aircraft loader to an absolute tolerance of 1e-12 in SI units. The CG uses the leading-edge frame (aft, right, up). Inertia uses body axes (forward, right, down) in xx, yy, zz, xy, xz, yz order. The calculation checks implementation agreement. The [generator](../build_trainer.py) places the pack to achieve an assumed CG, so an independent weighing is still needed. Check the tail mass and station first when investigating the pitch inertia warning. The comparison to a scaled powered aircraft supplies no target inertia for this glider.

The GDScript reference trim solver samples steady, straight, unpowered glide from 6 to 16 m/s in 0.5 m/s steps at 1.225 kg/m³ and 9.80665 m/s². Keep every failure. Neither solver convergence nor the best sampled glide ratio establishes stall speed, stability, native integration or physical fidelity.

## Compare a specimen

Use any combination of the optional inputs. All documents must have the same `evidence` (`measured` or `synthetic`) and `configuration` (`engineering-trainer-v1 / <specimen and installed equipment ID>`). Keep originals immutable outside the repository. The script only reports differences and retains the aircraft and input hashes.

```sh
python3 research/glider-soaring/calibration/compare.py \
  --weighing "$SESSION/weighing.json" --swing "$SESSION/swing.json" \
  --glides "$SESSION/glides.json" > "$SESSION/comparison.json"
```

- Use the [weighing input](../../validation/weighing/README.md) with `aircraft` set to `glider_trainer` and `datum` set to `wing root LE, x forward, y right, m`. The script reverses the model's longitudinal coordinate before comparison. A level weighing cannot recover vertical CG.
- Follow the [swing test](../../validation/inertia/README.md). Qualify the rig with a plank separately. Map Ixx, Iyy and Izz to body roll, pitch and yaw. The reported differences compare rigid-body estimates with effective swing inertia in air. Resolve added-air effects before revising the inventory.
- Before collection, complete the [experiment and exclusion receipt](../../../docs/plans/glider-soaring/08-data-and-evidence-kit.md). Record the candidate commit, engine, input hashes, instruments, predeclared steady window and exclusion rules. Assign entire flights and correlated groups to calibration, development or validation. Freeze the model and comparison procedure before opening the final holdout. Preserve rejected flights in the receipt.

Use the following glide document structure. These values are invented to exercise the signs and units. For measured data, supply the actual receipt, source identifiers and measured or derived quantities with positive standard uncertainties. Use one synchronized straight steady window per flight. Group related flights together so they stay in one split. Verify identities and separation across files in the receipt.

```json
{
  "format": "openrc-trainer-glides v1",
  "evidence": "synthetic",
  "configuration": "engineering-trainer-v1 / synthetic",
  "receipt": "invented example",
  "runs": [{
    "flight": "A", "group": "day1", "split": "calibration",
    "tas": {"value": 10, "u": 0.1, "unit": "m/s", "kind": "synthetic", "source": "example"},
    "density": {"value": 1.225, "u": 0.01, "unit": "kg/m3", "kind": "synthetic", "source": "example"},
    "ground_down": {"value": 0.4, "u": 0.03, "unit": "m/s", "kind": "synthetic", "source": "example"},
    "air_down": {"value": -0.2, "u": 0.04, "unit": "m/s", "kind": "synthetic", "source": "example"}
  }]
}
```

`tas` is true airspeed. Both vertical speeds are positive down. Subtract independently observed local vertical air velocity from ground-relative descent to recover air-relative sink. The example gives 0.6 m/s. Never assume zero vertical wind from reciprocal headings alone.

Each flight gets a nominal solve and four probes, first TAS then density, each at minus and plus one standard uncertainty. A positive residual means the model sinks faster. The reported `input_u_m_s` combines half-differences from each probe pair and both vertical-speed uncertainties in quadrature. It assumes independent errors and local linearity. A failed probe leaves this field absent. Treat correlated errors, nonlinear response, unbounded wind bias, model discrepancy and numerical errors separately. No fit, acceptance threshold or physical qualification is inferred.
