# FWU-01 · Linux fleet campaign

21–22 December 2026 · [Plan](../../plans/fixed-wing-physics-unification.md#phase-g--native-first) · [Native guide](../../../research/native-kernel/README.md#linux-release-packages) · [Flight card v5](FWU-01-card-v5.md)

Later aircraft data were flown in the [25 December campaign](2026-12-24-native-renewal.md#fleet-campaign).

## Result

**The fresh Linux campaign passed all 2,564 declared rows on one frozen installation.** The [per-input ledger](FWU-01-linux-campaign.csv) records the counts and report hashes. Each aircraft report covers all its supply modes. The Ugly Stik completed all 102 flights.

| Start | Declared | Completed flights | Reset refusals | Runtime refusals | Physical stops |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fixed-wing trim | 850 | 850 | 0 | 0 | 0 |
| Fixed-wing airborne half power | 850 | 844 | 6 | 0 | 0 |
| Runway | 782 | 772 | 4 | 6 | 0 |
| Hand launch | 68 | 60 | 0 | 0 | 8 |
| XCell ground and airborne | 14 | 12 | 2 | 0 | 0 |
| Total | 2,564 | 2,538 | 12 | 6 | 8 |

All 2,526 fixed-wing and 12 helicopter flights selected the native stage and matched the reference fingerprint over 3,001 boundaries each. The 600 warmup and 2,400 sample ticks per flight total 7,614,000 accepted ticks per backend. Each completed helicopter case also replayed eight ticks from a checkpoint.

The hot-high half-power resets on MoonRunner with ideal supply and Twin Porter with either supply retained typed reset proofs. Forward-sweep Mega Stick runway starts in turbulent and cool-dense weather and both hot-high XCell starts retained paired refusal reasons only. The six gusty runway runs stopped after 873, 801 and 805 ticks on the 61FX, 55AX and FS64V respectively, with both contact settings. The rejected reverse-drive trials rolled back on both backends.

The 21 downloaded aircraft reports passed a second check against the manifest, input bindings and engine logs. The before and after inventories matched. Comparing the two runs by row key found exactly four changed result objects, all previously failed MoonRunner cases. Every completed flight kept its original fingerprint.

## What the first run found

The first campaign failed. Of 2,564 declared rows, 2,538 completed as flights, 12 refused reset, six refused a trial at runtime and four reached known physical stops. The remaining four were MoonRunner hand launches in ordinary `crosswind`. The [fleet harness](../../../research/native-kernel/fleet.gd) stops an ordinary comparison when native cannot finish, so those four failures had no reference result. The failed MoonRunner report has SHA-256 `63e3b922986ce2b27222b22646304fdf39e9b1c924eddd8d97e43dde2e49cec9`.

Paired runs with the same aircraft, weather, commands and collision world reproduced the stops. The frame and contact histories agreed across backends. The behavior depends on both the supply and the contact setting.

| Supply | Soft hull | Last accepted tick | Observed stop |
| --- | --- | ---: | --- |
| Pack | Off | 1,761 | Right wing tip trailing edge, `probe_wing_right_tip_te`. The crossing witness and the selected impact probe differ. |
| Pack | On | 1,769 | Belly, `probe_belly`. The session upgrades one of eight ground contacts to a terminal event before the next kernel step. |
| Ideal | Both | 2,047 | Left wing tip trailing edge, `probe_wing_left_tip_te`, hits tree crown 08. |

The [session guard](../../../app/sim/flight_session.gd) samples the command for attempt 1,770 in the soft pack case. It publishes a crash without advancing the kernel. A run ending at 1,769 must still complete as a healthy flight. A longer run must show the additional input read, the unchanged frame, 1,769 native contexts and 7,076 stages. This distinguishes a session stop from an accepted impact or a rejected integration trial.

The [verifier](../../../research/native-kernel/fleet_campaign.py) retains the separate [spatial-crosswind observations](FWU-01-native-baseline.md). It checks the observed configuration, typed frame and event bytes, complete paired histories, backend ownership and two further stopped attempts. No stop receives completed-flight credit. Both GDScripts parsed, 870 policy checks passed with the native impact and rejection proofs enabled, and 109 Python tests passed. No flight law, aircraft data, weather preset or control tape changed.

## Matching conformance

The [aircraft conformance runner](../../../research/aircraft-standardization/conformance.py) passed all 57 commands on Primis. The separate reference project matched all 2,723 shared project, script and JSON inputs. The native build receipt belongs only to the installed campaign. Both probes reported stable sources and matched the [20 December baseline](FWU-01-native-baseline.md) byte for byte.

| Result | Scope | SHA-256 |
| --- | --- | --- |
| Flight | 50 cases, 240 ticks and 120 replayed ticks per case | `7add70e3a503d01c574be6e5e2d3c56b70c42385c62732b824cf50cf0de610a5` |
| Contacts | Seven cases | `f743a9314cc15bfc1887b715374c34291afd2c38ae4fc183bfaec51f5a25da8f` |
| Verification report | All command log hashes checked | `39f8d3da36dc78d53e980259bf143b18b11f3a3b87bb4357e3569dd8b2244d26` |

## Frozen campaign

The fresh run used the application from `6b1de005d` and the four fleet scripts and tests from `db4e6bc48`. The first run used the verifier from `3cef616db`. The new manifest declared 2,550 fixed-wing and 14 research helicopter rows. All 25 fixed-wing input hashes matched the [v5 ledger](FWU-01-card-v5.csv). No shard was reused.

Primis CT405 ran headless Linux x86-64, Godot 4.8 beta 2 and stage ABI 2 at 240 Hz. The source archive included the project's scripts and data and the assets required for these headless runs. It was isolated from subsequent checkout changes.

| Input | SHA-256 |
| --- | --- |
| Engine | `34d0599a1f17acc76583610969878065d1b1701615af77271e32201351b9c564` |
| Native library | `831cd8dfb2dc0f90608dd581e1e6bc4a2a3a398ea7fd9c01ccc2a95d1d235dcc` |
| Receipt | `7e49d09ed00f31fe9d4519b7aaeb2cb6628c73aec49b3052f585da50f2966241` |
| Collision world | `f6b5825b0d10416d78981bcf2d4e8a1a26b3d905114fbdff4617f6a692aa3664` |
| Fleet harness | `77c55d27177aba2de3fc31acce96fbd8e997da3cd34968ff25f0ba7a329497a1` |
| Campaign verifier | `5486c93eea33a9fcaceae9a05c7b769d52f9ea56cf7a392b249d63d90fbcf983` |
| Manifest | `832d9bf4f4949b0ca800e14d7544974e4c2616422e6a90acc40d1ee8fcde0988` |
| Flight input inventory, 2,724 files | `73a03646a39b4371d0a68a4e264318682ec94557c88cd2100473fa82ce17a5d9` |
| Aggregate report | `42ee34a857a3ea72ab3943960564ca743441c5c9021fbb452c5fdeee7d90b234` |

Run from the frozen tree with the qualified native library installed and a fresh output path.

```bash
python3 research/native-kernel/fleet_campaign.py --out tmp/verified \
  --jobs 4 --keep-going --warmup 600 --samples 2400 --timeout 14400
```

Concurrent runs test software equivalence. Per-regime cost, hosted platform checks, physical calibration and pilot acceptance remain separate.
