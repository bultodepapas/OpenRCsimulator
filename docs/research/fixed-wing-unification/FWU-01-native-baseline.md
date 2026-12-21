# FWU-01 · Fixed-wing baseline on Linux · 20 December 2026

This is a partial [Phase A baseline](../../plans/fixed-wing-physics-unification.md#phase-a--baseline-and-visibility). The original recordings and reports use the application and flight card from `7f739d2c4` with the research harness from `39525a25f`. The archived project had no Git metadata. The tracked application and card sources were checked against the Git tree, accounting for checkout line endings. The flight laws, trim limits, aircraft files and native library are unchanged.

## Reproduction inputs

Linux x86-64 on Uranio CT603, headless Godot `4.8.beta2.official.cafc17a19`, 240 Hz. The [installed kernel](../../../research/native-kernel/README.md#normal-flight-backend-selection) uses `openrc-native-kernel-stage-v2`, ABI 2. SHA-256 identities follow.

| Input | SHA-256 |
| --- | --- |
| Godot | `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564` |
| Native source | `f3e6256ebf8cd0dd8fde3a69d7177f1097d373699e44fbd50fcde826a8204e6a` |
| Dependency lock | `f84581d9b037165b91794f87b7a663094469607e198fe843c88fdd4635ebef45` |
| Installed library | `6f694a8ee1a35e0dd64f78d763d7e4e648c9ec01d3eaa53c861763d64a5b39c9` |
| Build receipt | `93f9cabf6b18b6adc25d6d26f36ab5063e9e61adb31a7510f8cd62f571755d91` |
| Replay solver | `7e6098a4da540b9ca1e9d9632fa07a3db2bd305a488a4ce0cd56c9fa658ed2a5` |
| Collision world | `f6b5825b0d10416d78981bcf2d4e8a1a26b3d905114fbdff4617f6a692aa3664` |
| Fleet harness | `bce4554f5e3689e8c41b84cac312599bf6881dae53c7e1b3ace09e6959e8efeb` |
| Campaign verifier | `17c2110c5f7824eb1e35aefee9ca63bf93c9b9febf7df89ebbbe3ce14afdb926` |

## Roster and replay

The [input and recording ledger](FWU-01-linux-inputs.csv) covers 20 catalog base files and five explicit pack files. The automatic [v5 card](../../../research/flight-test/README.md) list matched all 20 airplane IDs, including the hidden glow Stiks. Each pack selected one matching ID with `--data`. The loaded SHA-256 matched the checkout bytes in every case. Aircraft files use CRLF as specified by [the repository](../../../.gitattributes).

- **Reference.** The static `trim_sweep` passed its validity test on 25 of 25 files with 749 successful points. The Ugly Stik had 29 points, with 10.5 m/s the slowest trim and 0.285 throttle at the start speed. The slowest successful point on the grid does not measure stall speed. The [fleet ledger](../../../research/fixed-wing-unification/README.md) separately checked 26 top-level airplane files with zero open gaps, 39 waivers and one inapplicable entry.
- **Native.** The [recording check](../../../research/fixed-wing-unification/README.md#native-recording-and-exact-replay-fwu-01) selected the installed C++ stage on every input. Each calm airborne trim recording contained the initial sample and 240 accepted ticks. Exact replay matched all 241 samples in each of 25 complete recordings with `solver_changed=false`. Recording hashes identify the original tapes. A fresh capture includes a new timestamp.

The application at `39525a25f` includes subsequent scenery and presentation changes. A second frozen run matched all 25 trim profiles after excluding elapsed time and all 25 replay CSVs byte for byte. Each recording also passed exact replay independently. The 7,889 tracked application and card source files matched the revision before and after these checks.

Run the following from the repository root, then run the linked recording check. The pack loop reads the five pack rows of the dated ledger.

```bash
engine="$(app/get-godot.sh)"
python3 research/flight-test/run.py --godot "$engine" --aircraft all --jobs 3 \
  --only trim_sweep --out tmp/fwu01-base
while IFS=, read -r aircraft battery file rest; do
  [ "$battery" = pack ] || continue
  python3 research/flight-test/run.py --godot "$engine" --aircraft "$aircraft" --data "$file" \
    --only trim_sweep --out "tmp/fwu01-pack-$aircraft"
done < docs/research/fixed-wing-unification/FWU-01-linux-inputs.csv
```

## Aircraft conformance

The initial [conformance run](../../../research/aircraft-standardization/conformance.py) passed 56 of 57 commands. All 50 reference trajectories and the contact report exactly matched the earlier probe outputs. Each aircraft and battery combination ran with soft hull on and off for 240 ticks, then repeated the last 120 from a checkpoint.

[Preflight](../../../research/aircraft-standardization/preflight.gd) reported 52 sign discrepancies across the Extra 300 Electric, Big Gasser and six Mega Sticks. It had applied the Euler hinge direction to every imported hinge. The [imported model](../../../app/aircraft/imported_model.gd) rotates about each authored local axis, which can point either way. Preflight now expresses the measured rotation relative to rest about the aircraft's positive X axis, or positive Y for yaw. This avoids relying on the sign used by the animator. The tolerance remains 10⁻⁶ rad. Opposed roll and pitch now exercise the left elevon's full travel on MoonRunner.

With the corrected preflight and the application at `39525a25f`, all 20 airplanes passed. A disposable copy reversed both the bound and authored upper-left aileron sign on the Mega Stick biplane and limited MoonRunner's left elevon to 4°. Preflight rejected both modified controls at both extremes. The imported-model and render-contract tests passed 68 and 829 checks respectively. These checks measure hinges and their bindings. They do not establish aerodynamic effectiveness.

The [flight probe](../../../research/aircraft-standardization/fleet_probe.gd) and [contact probe](../../../research/aircraft-standardization/contact_probe.gd) reproduced the original reports exactly on the updated application. The corrected `--models-only` suite passed all 18 commands. The full 57-command suite was run on the original inputs only.

| Checked output | SHA-256 |
| --- | --- |
| Corrected preflight report | `e75c5fb46a31b2abfd9a9c9813c087294e98b6f988388b1b89d4c1a0b84c0103` |
| Flight trajectories | `7add70e3a503d01c574be6e5e2d3c56b70c42385c62732b824cf50cf0de610a5` |
| Contact report | `f743a9314cc15bfc1887b715374c34291afd2c38ae4fc183bfaec51f5a25da8f` |

## MoonRunner and Twin Porter

The [fleet harness](../../../research/native-kernel/fleet.gd) and [campaign verifier](../../../research/native-kernel/fleet_campaign.py) identify each observation by aircraft, supply, start, weather and contact setting. They check the expected default supply separately. A changed label or shorter horizon cannot transfer a historical Skywalker X8 observation to MoonRunner.

Each row below applies with soft-hull contacts both on and off. The requested flight is 600 warm-up and 2,400 sample ticks using the fleet's reference trim profile.

| Aircraft | Supply | Weather and start | Result on both backends |
| --- | --- | --- | --- |
| MoonRunner X99 | Ideal | Hot-high, half power | Reference-speed trim needs more than half throttle. |
| Twin Porter | Ideal and pack | Hot-high, half power | Level trim exceeds the attached-flow angle limit at 13 m/s. |
| MoonRunner X99 | Pack | Spatial crosswind v1, hand launch | Tick 1,582, tree 06 crown, right wing root leading edge (probe 11), 30.8252 m/s normal speed. |
| MoonRunner X99 | Ideal | Spatial crosswind v1, hand launch | Tick 2,015, tree 08 crown, left wing tip leading edge (probe 20), 39.2981 m/s normal speed. |

[Cruise trim](../../../app/physics/cruise_trim.gd) checks the 8° attached-flow bound before comparing the required throttle to the requested value. The six rejected resets retain the previous frame, configuration, callbacks and reference ownership, including when native was requested. They provide no native-flight credit.

The four collisions are accepted terminal ticks. The complete history through impact matches between reference and native, including the last healthy frame, impact, probe and contact event. Each pack run records 1,582 native contexts and 6,328 stages. Each ideal run records 2,015 contexts and 8,060 stages. Two further attempts to step preserve the stopped state. The campaign requires a healthy complete flight for horizons ending before contact.

The checked harness and Python verifier agreed on 36 pairs across three scopes on both application revisions. They produced 26 complete matching flights, six reset refusals and four physical terminals. The generated manifest declares 2,564 rows across 21 vehicles including the helicopter. Only the 36 selected rows were flown or attempted in these three runs.

| Checked report | SHA-256 |
| --- | --- |
| MoonRunner hot-high | `d1a79e5c3089d8a0cb95cea129c43856381966eed7d52a849b1ed59941b3d4b0` |
| MoonRunner spatial crosswind | `37ca8c2b577b38a6705bf3e0bb7291bd36b715d766cd03290fb0fba9e10265f4` |
| Twin Porter hot-high | `1f7439296a2a0c82f7672cda131a2e8b3953ba3aea794d59fea10b016a577b13` |

## Repeat the focused checks

The policy suite passed 542 checks without the library and 686 with both native proof options. The campaign and ledger Python suites passed 88 tests. Use fresh output directories for the [kernel runner](../../../research/native-kernel/README.md) and [checked scripts](../../tools/shared.md#one-godot-script).

```bash
engine="$(app/get-godot.sh)"
python3 research/aircraft-standardization/conformance.py --godot "$engine" --out tmp/fwu01-conformance
python3 -m unittest research/native-kernel/test_fleet_campaign.py research/fixed-wing-unification/test_fleet_ledger.py
python3 research/fixed-wing-unification/fleet_ledger.py --check
python3 tools/godot/run_checked.py --timeout 1200 \
  --require-text 'NK3_PHYSICAL_TERMINAL_NATIVE verdict=pass' \
  --require-text 'NK3_RUNTIME_DOMAIN_NATIVE verdict=pass' -- \
  "$engine" --headless --audio-driver Dummy --path app \
  --script "$PWD/research/native-kernel/test_fleet.gd" -- --require-runtime-domain --require-physical-terminal
for pair in 'moonrunner-x99 hot-high' 'moonrunner-x99 spatial-crosswind-v1' 'guaro3d-twin-porter hot-high'; do
  read -r aircraft weather <<<"$pair"
  OPENRC_NK_TOOL_ROOT="$PWD/tmp/fwu01-$aircraft-$weather" \
    python3 research/native-kernel/run.py --godot "$engine" --app-library --script fleet.gd \
    --option aircraft="$aircraft" --option weather="$weather" --option warmup=600 --option samples=2400
done
```

These observations are specific to the recorded inputs. A new installation needs [fresh oracle reports](../../../research/native-kernel/build.py) bound to the changed harness. Separate host qualification, the full campaign, the complete card and per-regime measurements remain open. No physical validation, pilot approval or performance conclusion follows from these runs.
