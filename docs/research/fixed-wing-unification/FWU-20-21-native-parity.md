# FWU-20/21 native stage parity for electric propeller terms (2026-12-16)

Do the electric `normal_force`, `pfactor_moment` and segmented `slipstream` evaluate byte-identically in the native kernel? On the stage, yes. The interim refusal `NativeStage.electric_propeller_refusal` was retired with the next rebuild (see Admission).

## Library

- Installed Linux library `app/native/kernel/libopenrc_native_kernel.so`: binary `4368d932…96ee2d`, kernel sources `cc679273…aded0`, ABI 2, `openrc-native-kernel-stage-v2`, Godot 4.8-beta2 `34d0599a…b564`. The receipt's `repository_head` is `d98957a1`, which is not in this clone. It was built at 20:58 and installed at 21:07 UTC today.
- Before the run, all 148 receipt `mirrored_sources` matched the tree at `bbf27e171`, as did the binary hash. Neither the library, its receipt nor any C++ source was changed.

## Oracle

`research/native-kernel/electric_propeller_terms_oracle.gd` extends `electric_stage_oracle.gd`. It writes specimen files beside `--output`, loads them with `AircraftData.load_file` and prepares the stage through `ElectricAdapter.config_for` and `prepare_stage`. Because it does not go through `NativeStage.prepare()`, it does not use or bypass the refusal. The comparison is the parent's: `var_to_bytes` equality of `loads`, `derivative`, `rotor_momentum` and the whole stage dictionary.

The specimens add only the named keys to stock files. The tables come from the F4U.

| Specimen | Base | Terms |
| --- | --- | --- |
| `extra-ep-all` (ideal and pack) | Extra 300 EP, `thrust_angles` [0.5, 2.0]° | All three. GP Extra 300S 60 wake (2 fins, 2 stabiliser halves, Ribner sidewash 1.0) moved to the electric hub and scaled by the span ratio 0.633 |
| `stik-el-nf`, `-pf`, `-ss`, `-all` | Electric Stik 6S, axial | Each term alone, then all three. Wake from `test_electric_propeller_laws.gd` (no sidewash) |
| `moonrunner-nf-pf` | MoonRunner X99 pusher | Normal force and P-factor |
| Controls | Extra 300 EP with the same angles (ideal and pack), stock Electric Stik, stock MoonRunner | None |

The deterministic calm grid has 720 points per specimen: V ∈ {0, 5, 15, 30} m/s × α ∈ {−10, 0, 10, 20, 30}° × β ∈ {−20, 0, 20}° × body rates (p, q, r) ∈ {0, (0.6, 1.2, −0.9)} rad/s × power (RPM/max, engine, throttle) ∈ {(0, off, 0), (0.35, on, 0.4), (1, on, 1)} × servos ∈ {0, (−0.5, 0.4, 0.6)}, with a downwash lag of 0.4.

The parent's random sweep adds 200 states in each of five weathers per specimen: calm, gusty, turbulent, hot-high and spatial-gusty-v1. About 8 % of these states are malformed. Every keyed specimen also flies a 64-tick coupled tape in turbulence and a rotor stop and restart. The pack specimen adds battery exhaustion and the ESC soft cut.

## Run

```sh
nice python3 tools/godot/run_checked.py --out-dir <scratch>/runs --label fwu20-full --timeout 900 \
  --require-text "NK3_ORACLE verdict=pass" -- "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/native-kernel/electric_propeller_terms_oracle.gd" -- \
  --extension=res://native/kernel/openrc_native_kernel.gdextension --output=<scratch>/full.json --seed=20261027 \
  --states=200 --variant-states=1500 --timing-rounds=15 --experimental-native-macos=false --ticks=64
```

`run.py` cannot select this script, because its `HARNESS_OPTIONS` whitelist does not list it. The command above passes `run.py`'s `--app-library` arguments. The receipt checks were done by hand, as described under Library. The checked run reported `ok`, exit code 0 and 38.7 s.

## Result

**Pass: 93,215 of 93,215 comparisons identical, 0 failures.**

- **Grid:** 11 specimen and battery rows × 720 points = 7,920 points, every component identical. In each of the four Extra rows, the reference refused 3 points (30 m/s, α 20°, prop stopped, servos deflected). It refuses them in the controls too, and native returned the same empty stage.
- **Random sweep:** 11,000 states; 10,322 finite stages and the rest refused identically.
- **Tapes:** 455 trajectory and 585 event tick tapes identical. All 9 tapes completed, with at least 4 native stage calls per tick. There were also 90 identical snapshot refusals.
- **Activity:** on the grid, the keyed reference loads differ from the control at 408–480 of 720 points, and at 60–120 of the 240 zero-speed points. So the grid exercises the terms, including static wash and rate-induced hub crossflow.
- **Controls:** the key-free specimens match exactly, as they did before.

## Admission

`app/sim/native_stage.gd` is one of the receipt's `mirrored_sources`. Editing it makes every native flight on the host refuse with a source error, and `run.py` refuses too, until `build.py`, the oracle roster and `--install-app` run again. So the refusal had to wait for a rebuild.

Done with the FWU-25 rebuild ([record](FWU-25-crossflow-position.md#native-status)): the refusal and its call site are deleted; the test checks that no term refusal remains; the oracle is in `run.py` `HARNESS_OPTIONS` and in `build.py` `VERIFICATIONS`, `ORACLE_SCRIPTS` and `ORACLE_ARGUMENTS` (`--states 200 --option ticks=64`), with its own promotion rule. Its report format is now `openrc-nk3-electric-propeller-terms-oracle v1`.

## Limits

This is stage and short-tape parity on synthetic specimens, on Linux x86_64 with this one library. It is not a qualified fleet row and not a complete-tick native integration claim. It says nothing about Windows or macOS receipts, and it is not physical validation of the terms or the scaled wake.
