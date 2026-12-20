# FWU-01 · Fixed-wing baseline on Linux · 20 December 2026

This is a partial [Phase A baseline](../../plans/fixed-wing-physics-unification.md#phase-a--baseline-and-visibility). The application and flight card come from `7f739d2c4`. The changes here concern recording and campaign qualification. The flight laws, trim limits, aircraft files and native library are unchanged.

## Reproduction inputs

Linux x86-64 on Uranio CT603, headless Godot `4.8.beta2.official.cafc17a19`, 240 Hz. The [installed kernel](../../../research/native-kernel/README.md#normal-flight-backend-selection) uses `openrc-native-kernel-stage-v2`, ABI 2. SHA-256 identities follow.

| Input | SHA-256 |
| --- | --- |
| Godot | `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564` |
| Native source | `f3e6256ebf8cd0dd8fde3a69d7177f1097d373699e44fbd50fcde826a8204e6a` |
| Dependency lock | `f84581d9b037165b91794f87b7a663094469607e198fe843c88fdd4635ebef45` |
| Installed library | `6f694a8ee1a35e0dd64f78d763d7e4e648c9ec01d3eaa53c861763d64a5b39c9` |
| Collision world | `f6b5825b0d10416d78981bcf2d4e8a1a26b3d905114fbdff4617f6a692aa3664` |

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

## Repeat the focused checks

From the repository root on a host with the recorded binary, use fresh output directories for the [kernel runner](../../../research/native-kernel/README.md) and [checked scripts](../../tools/shared.md#one-godot-script).

```bash
engine="$(app/get-godot.sh)"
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
