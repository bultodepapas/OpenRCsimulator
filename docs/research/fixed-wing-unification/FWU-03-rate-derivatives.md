# FWU-03 for the rate derivatives: two flight laws, every airplane (2026-12-17)

[Plan](../../plans/fixed-wing-physics-unification.md) · [`test_rate_regime_consistency.gd`](../../../app/tests/test_rate_regime_consistency.gd) · static half [`test_lateral_regime_consistency.gd`](../../../app/tests/test_lateral_regime_consistency.gd)

**The strips and the oracle agree on roll and yaw damping everywhere but on the MoonRunner; they disagree on the cross terms and on `CLq`, and the test now pins all 31 gaps as named exceptions.** Measurement only: no physics or data changed. Sign: positive `Cnp` is proverse yaw in a right roll, positive `Clr` rolls right in a right yaw. 15 airplanes, 330 checks, deterministic (two processes, identical logs).

## Already measured elsewhere

- `test_regime_consistency`: `Cmq` fleet-wide (12 %, X99 15 %), `CLq` printed only. Here `Cmq` is reproduced within 0.3 % (EXE −11.55 against −11.57: its step is 0.02 rad/s) and `CLq` is checked.
- `test_lateral_regime_consistency`: statics and the roll helix, `Clp` printed. Here `Clp` equals its printed pair on all 15 rows (−0.451/−0.422 … −0.421/−0.418).
- `test_tail_rate_moments` (tail rate force, 4 airplanes) and `test_damping_regimes` (Stik, 15 m/s): not repeated; everything else here is new.

## Method

| Item | Choice |
| --- | --- |
| State, laws | `start_speed`, level trim α and elevator (`Trim.solve`), β 0, controls neutral, ρ 1.225, aerodynamic loads only; `Aero._global_loads` (oracle) and `Aero._local_loads` (strips, tails, body keys) each alone, no blend |
| Point, axes | Both about the CG, body axes (the oracle's reference-point moments are transferred by its own `r × F`). Moments ÷ `q S b` (`c` in pitch), forces ÷ `q S`; `CLq` is the wind-axis lift |
| Step | Central, one rate at a time: p̂ = r̂ = 0.02 (tip angle 1.15°), q̂ = 0.01 (tail incidence about 3°). Halved step: largest relative change (to max(\|D\|, 0.02)) oracle 0.000, local 0.004 |
| Contributors (local) | Wing = strip diagnostics, fin = `tail_surface_load`, horizontal tail the same with the wing's lift velocity, body = total − no-body. They sum to the law exactly (residual 0.0). The horizontal tail sits on the centreline and the body keys carry no rate term, so both are exactly 0 for p and r. Theory (wing alone): `Clr` = CL/4, `Cnp` = −CL/8, `Cnr` = −CD0/3 (profile only); "+fin" adds the local fin's share |

## Fleet: damping, side force and `CLq` (oracle / local, ratio)

| Airplane | V m/s, α°, CL | `Clp` | `Cnr` | `Cnr` wing / fin | `Cmq` | `CYp` | `CYr` | `CLq` (local tail / wing) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Stik 60 | 15, 4.17, 0.435 | -0.451 / -0.422 (0.93) | -0.1335 / -0.1336 (1.00) | -0.0116 / -0.1219 | -7.93 / -7.86 (0.99) | -0.0375 / -0.0246 (0.66) | 0.150 / 0.247 (1.65) | 2.36 / 2.33 (0.99) (3.27 / -0.94) |
| Stik 61FX | 20, 1.94, 0.258 | -0.451 / -0.419 (0.93) | -0.1346 / -0.1389 (1.03) | -0.0133 / -0.1256 | -7.99 / -8.00 (1.00) | -0.0375 / -0.0246 (0.66) | 0.150 / 0.251 (1.68) | 2.36 / 2.72 (1.15) (3.28 / -0.57) |
| Stik 55AX | 20, 1.66, 0.236 | -0.451 / -0.419 (0.93) | -0.1348 / -0.1398 (1.04) | -0.0135 / -0.1263 | -8.00 / -8.03 (1.00) | -0.0375 / -0.0240 (0.64) | 0.150 / 0.252 (1.68) | 2.36 / 2.79 (1.19) (3.29 / -0.49) |
| Stik FS64 | 20, 1.50, 0.224 | -0.451 / -0.419 (0.93) | -0.1340 / -0.1373 (1.02) | -0.0136 / -0.1236 | -7.94 / -7.93 (1.00) | -0.0375 / -0.0239 (0.64) | 0.150 / 0.249 (1.66) | 2.36 / 2.56 (1.08) (3.27 / -0.71) |
| Stik E6S | 15, 3.61, 0.392 | -0.451 / -0.421 (0.93) | -0.1324 / -0.1304 (0.98) | -0.0121 / -0.1183 | -7.83 / -7.76 (0.99) | -0.0375 / -0.0231 (0.62) | 0.150 / 0.244 (1.62) | 2.36 / 2.02 (0.86) (3.25 / -1.23) |
| EXG | 22, 3.62, 0.261 | -0.418 / -0.409 (0.98) | -0.1809 / -0.1603 (0.89) | -0.0079 / -0.1524 | -9.33 / -8.67 (0.93) | -0.0653 / -0.0654 (1.00) | 0.329 / 0.329 (1.00) | 5.62 / 3.20 (0.57) (3.44 / -0.25) |
| EXE | 14, 4.54, 0.338 | -0.427 / -0.416 (0.97) | -0.1877 / -0.1698 (0.91) | -0.0118 / -0.1580 | -11.05 / -11.57 (1.05) | -0.0639 / -0.0641 (1.00) | 0.317 / 0.317 (1.00) | 4.26 / 3.50 (0.82) (4.38 / -0.88) |
| BG | 22, 4.62, 0.336 | -0.427 / -0.416 (0.97) | -0.1945 / -0.1766 (0.91) | -0.0118 / -0.1648 | -11.56 / -11.89 (1.03) | -0.0636 / -0.0637 (1.00) | 0.324 / 0.324 (1.00) | 4.35 / 4.06 (0.93) (4.44 / -0.38) |
| Mega Stick | 20, 3.98, 0.417 | -0.450 / -0.415 (0.92) | -0.1018 / -0.0838 (0.82) | -0.0118 / -0.0720 | -5.55 / -5.53 (1.00) | -0.0189 / -0.0189 (1.00) | 0.165 / 0.166 (1.00) | 2.72 / 2.82 (1.04) (2.72 / 0.10) |
| GTP | 13, 5.75, 0.604 | -0.529 / -0.523 (0.99) | -0.0849 / -0.0672 (0.79) | -0.0122 / -0.0549 | -10.73 / -10.98 (1.02) | -0.0404 / -0.0404 (1.00) | 0.171 / 0.171 (1.00) | 3.64 / 2.15 (0.59) (3.74 / -1.59) |
| P51 | 25, 4.11, 0.398 | -0.414 / -0.405 (0.98) | -0.1530 / -0.1323 (0.86) | -0.0066 / -0.1257 | -8.33 / -8.06 (0.97) | -0.0541 / -0.0542 (1.00) | 0.267 / 0.268 (1.00) | 5.36 / 2.36 (0.44) (3.14 / -0.78) |
| F4U | 23, 3.56, 0.448 | -0.394 / -0.376 (0.96) | -0.0938 / -0.0730 (0.78) | -0.0066 / -0.0665 | -10.17 / -9.71 (0.95) | -0.0485 / -0.0486 (1.00) | 0.153 / 0.153 (1.00) | 5.33 / 2.53 (0.47) (3.53 / -1.00) |
| Jet | 29, 4.01, 0.306 | -0.444 / -0.439 (0.99) | -0.1394 / -0.1239 (0.89) | -0.0092 / -0.1147 | -7.75 / -7.29 (0.94) | -0.1576 / -0.1579 (1.00) | 0.389 / 0.390 (1.00) | 6.06 / 2.86 (0.47) (3.44 / -0.58) |
| TL | 13, 4.30, 0.622 | -0.510 / -0.500 (0.98) | -0.0573 / -0.0529 (0.92) | -0.0099 / -0.0430 | -12.82 / -12.72 (0.99) | -0.0152 / -0.0153 (1.00) | 0.101 / 0.102 (1.00) | 4.44 / 3.36 (0.76) (4.50 / -1.14) |
| X99 | 13, 3.34, 0.407 | -0.421 / -0.418 (0.99) | -0.1064 / -0.0154 (0.14) | -0.0090 / -0.0065 | -0.80 / -0.88 (1.09) | -0.1920 / -0.0107 (0.06) | 0.108 / 0.039 (0.36) | 0.45 / 0.56 (1.26) (0.00 / 0.56) |

## Fleet: cross terms (oracle / local, ratio; theory; wing / fin of the local value)

| Airplane | `Clr` | theory, +fin | wing / fin | `Cnp` | theory, +fin | wing / fin |
| --- | --- | --- | --- | --- | --- | --- |
| Stik 60 | 0.1155 / 0.1033 (0.90) | 0.1088, 0.1209 | 0.0912 / 0.0121 | 0.1174 / -0.0674 (-0.57) | -0.0544, -0.0423 | -0.0796 / 0.0121 |
| Stik 61FX | 0.1155 / 0.0703 (0.61) | 0.0646, 0.0769 | 0.0580 / 0.0123 | 0.1176 / -0.0374 (-0.32) | -0.0323, -0.0200 | -0.0497 / 0.0123 |
| Stik 55AX | 0.1153 / 0.0659 (0.57) | 0.0590, 0.0711 | 0.0538 / 0.0120 | 0.1177 / -0.0339 (-0.29) | -0.0295, -0.0175 | -0.0460 / 0.0120 |
| Stik FS64 | 0.1152 / 0.0632 (0.55) | 0.0560, 0.0678 | 0.0514 / 0.0119 | 0.1175 / -0.0319 (-0.27) | -0.0280, -0.0161 | -0.0438 / 0.0119 |
| Stik E6S | 0.1150 / 0.0941 (0.82) | 0.0981, 0.1093 | 0.0828 / 0.0112 | 0.1171 / -0.0608 (-0.52) | -0.0490, -0.0378 | -0.0720 / 0.0112 |
| EXG | 0.0960 / 0.0776 (0.81) | 0.0653, 0.0956 | 0.0473 / 0.0303 | -0.0027 / -0.0148 (5.57) | -0.0326, -0.0024 | -0.0451 / 0.0303 |
| EXE | 0.1178 / 0.0915 (0.78) | 0.0844, 0.1163 | 0.0596 / 0.0319 | -0.0112 / -0.0250 (2.25) | -0.0422, -0.0103 | -0.0569 / 0.0319 |
| BG | 0.1178 / 0.0930 (0.79) | 0.0840, 0.1164 | 0.0606 / 0.0324 | -0.0104 / -0.0255 (2.46) | -0.0420, -0.0096 | -0.0579 / 0.0324 |
| Mega Stick | 0.1141 / 0.0965 (0.85) | 0.1041, 0.1124 | 0.0883 / 0.0082 | 0.1181 / -0.0683 (-0.58) | -0.0521, -0.0439 | -0.0765 / 0.0082 |
| GTP | 0.1437 / 0.1449 (1.01) | 0.1510, 0.1640 | 0.1319 / 0.0130 | -0.0524 / -0.1081 (2.06) | -0.0755, -0.0625 | -0.1211 / 0.0130 |
| P51 | 0.1257 / 0.1048 (0.83) | 0.0996, 0.1250 | 0.0794 / 0.0255 | -0.0247 / -0.0356 (1.44) | -0.0498, -0.0243 | -0.0610 / 0.0255 |
| F4U | 0.1339 / 0.1057 (0.79) | 0.1121, 0.1331 | 0.0846 / 0.0211 | -0.0355 / -0.0374 (1.05) | -0.0560, -0.0350 | -0.0585 / 0.0211 |
| Jet | 0.1239 / 0.1112 (0.90) | 0.0766, 0.1231 | 0.0647 / 0.0465 | 0.0076 / -0.0075 (-0.98) | -0.0383, 0.0082 | -0.0540 / 0.0465 |
| TL | 0.1627 / 0.1607 (0.99) | 0.1555, 0.1619 | 0.1542 / 0.0065 | -0.0717 / -0.1092 (1.52) | -0.0777, -0.0713 | -0.1157 / 0.0065 |
| X99 | 0.1136 / 0.0739 (0.65) | 0.1017, 0.1035 | 0.0721 / 0.0018 | -0.0213 / -0.0485 (2.27) | -0.0509, -0.0491 | -0.0503 / 0.0018 |

Rows measured on the working tree at `24aa3b965`; data hashes (sha256 prefix): Stik 60 9a8c92ae, Stik 61FX d70f1a95, Stik 55AX 0b1434c4, Stik FS64 f9b42116, Stik E6S 48e7ea3c, EXG 0fd49750, EXE b17dd156*, BG 089de693, Mega Stick 1477524b, GTP 5af60648*, P51 2f6673d8, F4U fc951898, Jet 1096be89, TL 14c2c438, X99 98d7a0d0. \* uncommitted files (other engineers' landing; re-measure if they change).

## Which law is nearer first principles

The oracle's `Clr` and `Cnp` are CL/4 and −CL/8 plus the fin by construction (generator formula, `FWU-38-39` record): theory+fin is within 0.002 of the oracle on EXG, EXE, BG, P51, F4U, jet and TL (`Clr` also Mega Stick), 0.010–0.020 on GTP (its cross terms freeze CL at 14 m/s) and 0.010–0.028 on the flight-identified X99. The strips' wing is not: `Clr` is 0.71–0.99 of CL/4 (0.71–0.72 on EXG, EXE, BG, X99; 0.76–0.92 elsewhere; TL 0.99) and `Cnp` is 0.99–1.60 of −CL/8 (1.35–1.60 on 12 of 15). The Stik's oracle is a donor constant: `Clr` 0.115 at every speed, `Cnp` +0.117 (theory −0.03…−0.05). `Cnr`: the strips' wing is −0.007…−0.014 against −CD0/3 = −0.010…−0.015, so the fin carries it.

## Bands and exceptions

| Derivative | Default band on the oracle | Floor | Exceptions (count) |
| --- | --- | --- | --- |
| `Clp` | 0.20 | 0.01 | none (fleet 0.92–0.99) |
| `Cnr` | 0.25 | 0.01 | X99 (1) |
| `Cnp` | 0.20 | 0.02 | five Stiks, Mega Stick, GTP, TL, X99 (9) |
| `Clr` | 0.28 | 0.015 | glow Stiks ×3, X99 (4) |
| `CYp`, `CYr` | 0.20 | 0.01, 0.04 | five Stiks, X99 (6 each) |
| `CLq` | 0.30 | 0.5 | EXG, GTP, P51, F4U, jet (5) |

A band is `max(rel·|oracle|, floor)` on |local − oracle|; each lies in a gap of the measured distribution (about a quarter of margin both sides). An exception is an allowed |difference| (measured +15 %) and fails when the value returns inside the default band. Causes are in the test header: the Stik family keeps donor `Cnp`/`Clr`/`CYp`/`CYr` (D11g re-derived only `Cmq`, `CLq`, `Cnr`); the X99 is the flight identification; GTP/TL `Cnp` and the `CLq` gaps: cause not established. A mutation run (exception removed, spurious one added, one tightened) failed exactly those three checks.

## Ranked findings

| # | Gap | Airplane: oracle / local | Carried by | Manoeuvre | Owner |
| --- | --- | --- | --- | --- | --- |
| 1 | `Cnp` sign | Stik 60 +0.117 / −0.067; 61FX, 55AX, FS64 +0.118 / −0.032…−0.037; E6S +0.117 / −0.061; Mega +0.118 / −0.068 | Strips' wing (−0.044…−0.080, 1.46–1.56 × theory) against the donor constant | Roll entry: oracle yaws into the roll, strips against it, ΔCn 0.019–0.024 at the helix p̂ 0.13 | Stik oracle data (donor value, moment reference unverified); wing excess: no owner yet |
| 2 | `Cnr`, `CYp`, `CYr` | X99 −0.106 / −0.015 (×0.14); −0.192 / −0.011; 0.108 / 0.039 | Wing −0.009 (theory −0.013), winglet fin −0.0065 | Dutch-roll and spin yaw damping 7 times weaker in the local law | No owner yet (plan: yaw damping) |
| 3 | `Clr` low | EXE 0.118 / 0.092, BG 0.118 / 0.093, F4U 0.134 / 0.106, P51 0.126 / 0.105, EXG 0.096 / 0.078; glow Stiks 0.115 / 0.063–0.070 | Strips' wing 0.71–0.80 of CL/4 on these five; on the glow Stiks the oracle constant against CL | Spiral, rudder-induced roll, turn entry: 20 % weak in the local regime (inside the 0.28 band, so only the Stiks and X99 are excepted) | Strip law (FWU-40 if it carries the yaw-rate response); Stik oracle value |
| 4 | `Cnp` excess | GTP −0.052 / −0.108 (×2.1); TL −0.072 / −0.109 (×1.5); X99 −0.021 / −0.049 | Wing 1.5–1.6 × theory at CL 0.60–0.62 | Adverse yaw in a roll entry doubled on the Porter | No owner yet (strip wing law; GTP's frozen 14 m/s CL is its own track) |
| 5 | `CYr`, `CYp` | Stik family 0.150 / 0.244–0.252 (×1.6–1.7); −0.0375 / −0.023…−0.025 | Fin | Side force in a yawing turn and the Dutch-roll sideslip phase, while the oracle's `Cnr` (D11g) already equals the strips' | Stik oracle data: re-derive from the strips as D11g did |
| 6 | `CLq` | P51 5.36 / 2.36, F4U 5.33 / 2.53, jet 6.06 / 2.86, EXG, GTP 0.57–0.59 | Tail 3.1–3.7, wing −0.25…−1.6 | Lift lag in a pull-up | Generator oracle value (`research/aero/rate_moments.py`) |

## Runs

Final tree `24aa3b965` plus the working-tree data above: `test_rate_regime_consistency` 330 checks, 0 failed, two processes with byte-identical logs (report `ok` true both); `test_lateral_regime_consistency` 114 checks, 0 failed; `test_regime_consistency` 153 checks, 0 failed. Tests are found by glob (`app/test.sh` full mode, `tools/ci/phase_roster.py`): nothing to register.

## Limits

- One operating point per airplane (start speed, trim α, β 0), linear rates: no α or CL sweep (CL dependence only from the 15 and 20 m/s Stiks), nothing in the stall blend. Aerodynamic loads only; native kernel, ground effect, slipstream and the non-catalog files (APC glow, synthetic, X-Cell, HX700) not measured.
- Theory columns are wing-alone lifting-line values, not a validated reference. Thin rows: `Cnr` F4U and GTP are 11–17 % inside their band, `Clr` EXE 20 % inside, `Clr` X99 25 % outside: a landing on EXE, BG, GTP, P51 or the jet may move a row and must update the test in the same commit.
