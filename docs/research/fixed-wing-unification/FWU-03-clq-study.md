# FWU-03 `CLq`: why the two flight laws differ by a factor of two (2026-12-17)

[Plan](../../plans/fixed-wing-physics-unification.md) · [rate-derivative record](FWU-03-rate-derivatives.md) · [`test_rate_regime_consistency.gd`](../../../app/tests/test_rate_regime_consistency.gd) · [D11g](../aero-consistency/D11g/README.md)

**The tails agree; the whole gap is the wing term, and it has three causes: four generators add a constant `+½·CLα,w` that the strips do not have, the five tail-only generators omit the wing's rigid-body arm term that the strips do have, and the P-51 generator takes the tail arm from the ARP. No normalisation factor, double count or lag term is involved. Neither total is validated. Recommendation: author one kinematic formula in all generators (option a); a flight identification decides whether the strips need a camber term.** Analysis and measurement only: no physics, data or generator changed. Labels: F file, C computed, M measured, L literature.

## What each law computes

Conventions: `q̂ = q·c̄/(2V)`, `c̄ = S/b` (`reference.c`), positions aft-positive, ARP = wing-body aerodynamic centre, `l_t = x_tail − x_cg`.

| Law | `CLq` | Evidence |
| --- | --- | --- |
| Runtime oracle | one stored number, applied as a pure lift at the ARP, `k·c·CLq·q` (F); `r × F` moves it to the CG | `aero.gd:244`, `:272` |
| Tail-only generators | `T = 2·a_t·η·(S_t/S)·(l_t/c̄)`, CG arm. Twin Porter, Extra 300E, Big Gasser, Mega Stick, Timber. Their stored value equals `T` to 0.005 (C) | `guaro3d-twin-porter/build_aircraft.py:273`, `extra-300-electric/build_aircraft.py:370`, `big-gasser/build_aircraft.py:137`, `mega-stick/build_aircraft.py:283`, `timber/tt07/derive_physics.py:259` |
| DATCOM-type generators | `T + CLα,w·(mac/c̄)·(½ + 2(x_cg − x_ac,w)/mac)`; P-51 takes the tail arm from the ARP (`l_h = x_h − x_arp`, 1.277 m against 1.219 m, tail term 3.19 against 3.05) | `p51/p51-05/derive_physics.py:253,530`; `f4u-corsair/F4U-07/…:623`; `avanti-s/av06/…:602`; `extra-300/ex05/…:421` |
| Stik | re-derived from the strips (D11g), so equal by construction | D11g README |
| Local tail | flow `v + ω×arm`, incidence `atan2(w, u)`: `Δα_t = q·l_t/V`, so exactly `T` with the data's free slope (η inside it). The downwash comes from the wing lift of the same instant | `aero.gd:696`, `:687` |
| Local wing | each strip at the ARP: `f2 = v2 + (p·y − q·ax)`, `f0 = v0 + q·az`. No camber, no apparent mass | `aero.gd:531`, `:351-364`; mirror `nk_aero.hpp:817-819`, `wing_flow` `:339` |

Lag: the test passes a `NAN` downwash source, so the local tail sees the wing's q-induced lift at once (quasi-static, `test_downwash_lag.gd:161`). With the lag settled, as in a steady pull, `CLq` is 0.7–2.8 % lower (M): P-51 2.362 → 2.301, F4U 2.532 → 2.460, jet 2.855 → 2.800, EXG 3.195 → 3.172, GTP 2.152 → 2.091. The lag's own term is `CLα̇`/`Cmα̇`, a separate derivative. It explains at most 0.07 of a gap of 1.9–3.2.

## First principles in this code's conventions

- Tail (C, derived from the kinematics above; Nelson `CLq = 2·η·a_t·V_H`, L from memory): `T`. The local law reproduces it within 3 % (local tail 3.138 against `T` 3.049 on the P-51, M).
- Wing, rigid-body arm: `W_arm = 2·CLα,w·(x_arp − x_cg)/c̄`. A nose-up rate lowers the incidence of a wing ahead of the CG (C). Zeroing the ARP's height in an in-memory copy leaves the strips' wing term within 4 % of it on all five (P-51 −0.976 against −0.956, F4U −1.076/−1.052, jet −0.590/−0.582, EXG −0.297/−0.291, GTP −1.173/−1.136, M). The height itself changes the wing's forward speed by `q·Δz`: +0.20 (P-51) to −0.86 (Timber) (M); a closed form `4·CL,w·Δz/c̄` over-predicts about 1.7 times and is not reconciled.
- Wing, camber: a thin wing pitching about the CG sees the flow at its 3/4-chord point, so the circulatory lift is `CLα,w·q·(x_34 − x_cg)/V = CLα,w·(1 + 2(x_ac − x_cg)/c̄)·q̂` (C, lattice/thin-airfoil argument; Theodorsen adds a non-circulatory `½CLα` in 2-D, not counted). Selig's strip model, the lineage of these strips, adds exactly this per strip, `Δcl = 12·q·c/(8V)` (F: Selig, J. Aircraft 2014, eqs. 13–16, `references/rc-aero-data/`). DATCOM's `½ + 2x̄` (L, from memory, sign convention of `x̄` not verified) is this expression with `x̄` measured from the mid-chord.
- The generators' term is that expression with the wrong reference: it takes `x_ac` for the mid-chord and flips the sign of the arm term, so it is neither theory nor kinematics. Most of it is the `½` constant (P-51: 2.09 of 2.31, C).

## Seven airplanes (and the Stik)

`A = T + W_arm` (tail plus rigid-body wing, C). `B = A + CLα,w` (thin-airfoil upper bound, 3-D, thickness and Reynolds effects would lower it, C). Oracle and local are stored and measured (F, M).

| Airplane | `T` | `W_arm` | A | B | Oracle | Oracle − `T` | Local | Local wing | Local / oracle |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| P-51D | 3.05 | −0.96 | 2.09 | 6.09 | 5.36 | +2.31 | 2.36 | −0.78 | 0.44 |
| F4U | 3.44 | −1.05 | 2.39 | 6.06 | 5.33 | +1.89 | 2.53 | −1.00 | 0.47 |
| Avanti S | 3.36 | −0.58 | 2.77 | 7.01 | 6.06 | +2.70 | 2.86 | −0.58 | 0.47 |
| Extra 300S | 3.39 | −0.29 | 3.10 | 7.19 | 5.62 | +2.23 | 3.20 | −0.25 | 0.57 |
| Twin Porter | 3.64 | −1.14 | 2.51 | 6.92 | 3.64 | 0.00 | 2.15 | −1.59 | 0.59 |
| Extra 300E (agrees) | 4.25 | −0.92 | 3.33 | 7.44 | 4.26 | 0.00 | 3.50 | −0.88 | 0.82 |
| Timber (agrees) | 4.44 | −0.28 | 4.16 | 8.49 | 4.44 | 0.00 | 3.36 | −1.14 | 0.76 |
| Stik 60 (D11g) | 3.18 | −0.69 | 2.49 | 6.71 | 2.36 | −0.83 | 2.33 | −0.94 | 0.99 |

Which law is nearer theory depends on which wing term is true. Against A the local law is nearer on six of seven (|difference| 0.1–0.8; the oracle 0.9–3.3 on them); the oracle is nearer only on Timber (0.28 against 0.81). Against B the oracle is nearer on all seven (0.7–4.1 against 3.5–5.1) but only within 1 on P-51, F4U and jet. The oracle's wing term is theory in neither reading. The "agreeing" airplanes agree because the 0.30 band absorbs their `W_arm`.

## Tail-arm check

`R = −Cmq/(CLq·l_t/c̄)` is 1 for a tail alone (1.1 on the four generators that apply the ×1.1 wing/fuselage factor to `Cmq`). Both `Cmq` are about the CG (M). "Implied tail" = `−Cmq/(k·l_t/c̄)`.

| Airplane | `l_t/c̄` | `k` | Oracle `CLq`, `Cmq`, R | Implied tail, remainder | Local `CLq`, `Cmq`, R | Local tail alone R |
| --- | --- | --- | --- | --- | --- | --- |
| P-51D | 2.505 | 1.1 | 5.357, −8.33, 0.62 | 3.02, +2.34 | 2.362, −8.06, 1.36 | 1.007 |
| F4U | 2.697 | 1.1 | 5.328, −10.17, 0.71 | 3.43, +1.90 | 2.532, −9.71, 1.42 | 1.005 |
| Avanti S | 2.101 | 1.1 | 6.060, −7.75, 0.61 | 3.35, +2.71 | 2.855, −7.29, 1.22 | 1.003 |
| Extra 300S | 2.507 | 1.1 | 5.618, −9.33, 0.66 | 3.38, +2.24 | 3.195, −8.67, 1.08 | 1.002 |
| Twin Porter | 2.918 | 1.0 | 3.642, −10.73, 1.01 | 3.68, −0.03 | 2.152, −10.98, 1.75 | 0.996 |
| Extra 300E | 2.604 | 1.0 | 4.256, −11.05, 1.00 | 4.25, +0.01 | 3.499, −11.57, 1.27 | 1.004 |
| Timber | 2.852 | 1.0 | 4.442, −12.82, 1.01 | 4.50, −0.05 | 3.355, −12.73, 1.33 | 0.993 |

Both laws' tail pairs obey the relation (implied tail within 1–3 % of `T`; local tail R 0.993–1.007). The totals leave it only through the wing: the oracle by a positive remainder (+1.9 to +2.7) on four airplanes, the local law by a negative one on all. So the relation does not pick a side; it shows that `Cmq` agreement (12–15 %) says nothing about `CLq`, because a wing term near the CG carries lift but almost no moment (`−2CLα,w·((x_arp − x_cg)/c̄)²` = −0.01 to −0.15 of `Cmq`, M −0.012 to −0.152).

## Does it matter in flight

M, `FlightModes.analyze` (9-state linearisation of the blended law, oracle-dominated at trim), stored `CLq` against the strips' value with the about-CG `Cmq` held, in-memory copies:

| Airplane | `CLq` | Short period f, ζ | Phugoid ζ |
| --- | --- | --- | --- |
| P-51D | 5.357 → 2.36 | 0.8218 → 0.8297 Hz (+1.0 %), 0.9321 → 0.9318 | 0.2015 → 0.2046 |
| Avanti S | 6.060 → 2.86 | 1.0574 → 1.0659 Hz (+0.8 %), 0.7248 → 0.7223 | 0.0949 → 0.0965 |
| F4U, EXG, GTP | 5.33 → 2.53, 5.62 → 3.2, 3.64 → 2.15 | +1.3 %, +1.6 %, +0.5 %; ζ −0.1, −0.4, −0.3 % | within 1.5 % |

A steady 2 g pull (1 g increment) changes by `ΔCLq·q̂/CL`: 0.03 g (P-51, F4U, EXG), 0.02 g (jet), 0.01 g (Twin Porter) (C). A pilot would notice nothing. The gap matters for consistency across the blend, not for feel.

## Options

| Option | Values | Removes | Cost and risk |
| --- | --- | --- | --- |
| (a) One formula in every generator: `CLq = T + 2·CLα,w·(x_arp − x_cg)/c̄`, CG tail arm; add `Cmq,wing = −2·CLα,w·((x_arp − x_cg)/c̄)²` to `Cmq` about the CG | P-51 2.09, F4U 2.39, jet 2.77, EXG 3.10, Twin Porter 2.51 (Extra 300E 3.33, Timber 4.16, Big Gasser 3.92, Mega 2.98). Local/new: 1.13, 1.06, 1.03, 1.03, 0.86 (C) | the 5 `CLq` exceptions (EXG, GTP, P-51, F4U, jet); the Twin Porter keeps its `Cnp` one | One helper beside `research/aero/rate_moments.py` replaces nine copies; regenerate nine aircraft files and rebuild checkpoints/hashes; lines in the first table. Stik unchanged |
| (b) Derive from the strips as D11g | frozen-lag local value: 2.30, 2.46, 2.80, 3.17, 2.09 | the same 5, ratio 1.00 | Python generators would need a Godot step on every geometry change; stores the strips' omissions as data; gains at most 13 % over (a) |
| (c) Add the camber term to the strips | `Δα_i = κ·q·c_i/(2V)` per strip, κ = 1 (3/4-chord point) to ½ (Selig, mid-chord reference); local `CLq` → B-like, +CLα,w·κ (+4.0 on the P-51 at κ = 1) | the gap towards B | Law change in `Aero._wing_flow` (`aero.gd:351-364`, angle per strip) and the C++ first, `wing_flow` (`nk_aero.hpp:339`); GDScript stays the gate. Existing parity samples rates (`research/native-kernel/oracle.gd:764,905,929`, stage oracle) so both sides must carry it. Changes `Cmq`, every airplane, goldens and receipts |

**Recommendation: (a)** now. It needs no law change, matches the strips' kinematics to 3–19 % (largest on Timber, 19 %, and Twin Porter, 14 %, from the ARP-height term; all inside the 0.30 band), keeps the tail-arm pairs exact and moves the modes by under 2 %. Then identify total `CLq` in flight (a pull-up and a short-period kick on the Stik or the P-51 with the flight logger) before touching the strips. **What changes my mind:** a measured total above about 1.5 `A` (for the P-51 above 3.1) means the strips lack the camber term: do (c) in C++ first, then author the generators with the B form `T + CLα,w·(1 + 2(x_arp − x_cg)/c̄)` and (b) becomes sound. A total at or below `A` keeps (a).

## Limits

- No measured `CLq` for an RC airplane exists in `references/`: Dorobantu, Ritchie and FASER texts hold no tabulated value (searched, M). Fischer 2022 (ICAS 0873) lists `CLq` 2.19, `Cmq` −5.41 for a subscale C182, but its `CLα` prints 0.48 and the geometry is missing: not used.
- B is a thin-airfoil bound; the non-circulatory term, 3-D, thickness and Reynolds effects are not quantified. Textbook values are from memory (L).
- One operating point per airplane, `q̂` 0.01, attached flow; the strips' wing, tail and height terms are measured in the quasi-static and frozen-lag forms above, native kernel not run.
- Baseline run of `test_rate_regime_consistency` on this tree: 330 checks, 10 failed. All `CLq` rows pass and reproduce the record; the 10 are the five Stiks' stale `CYp`/`CYr` exceptions (another engineer's Stik work), not touched here. Scratch probes are not committed.
