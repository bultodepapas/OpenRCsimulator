# FWU-39 Ugly Stik lateral oracle by the fleet rule: qualification study (2026-12-17)

[Plan](../../plans/fixed-wing-physics-unification.md) · [FWU-03 rates](FWU-03-rate-derivatives.md) · [moment references](2026-12-16-oracle-moment-references.md) · [61FX witness](FWU-stik-61fx-witness.md) · [promotion](FWU-stik-family-promotion.md) · [FWU-41](FWU-41-slender-body-design.md) · [D10-R2](../flight-dynamics/stik-lateral-directional-2026-10-18/README.md) · [D10-R5](../flight-dynamics/stik-roll-sideslip-2026-10-19/README.md)

**Study only, nothing landed.** The rule-derived set (B) fails the D10-R2 Dutch-roll criteria, because its physically supported adverse `Cnp` removes a proverse donor value that the accepted criterion was matched with. **Recommended: GD**, the rule for `Clβ`, `Clp`, `Clr`, `Cnr`, `CYp`, `CYr` (and `wing_body_cl_beta`), with the current `CYβ` and `Cnp` kept for stated reasons, plus elevator camber 0.5. Scratch candidates of `jensen_ugly_stik_60.json` (`9a8c92ae…`, verified) come from [`derive_lateral.py`](../../../research/fixed-wing-unification/stik-lateral/derive_lateral.py). They were loaded and flown on the GDScript reference backend (Godot 4.8-beta2, tree `4149ab67b`→`b1fdaaea1` with other engineers' uncommitted work; card runs by `--data`). Labels: **F** file, **C** computed (script named), **M** measured in a run, **L** literature, **E** estimate.

## 1. The rule on the Stik (C: `derive_lateral.py`)

ex05's lateral build (`research/extra-300/ex05/derive_physics.py:354-453`) uses the loader's mass properties (2.879 kg; CG [0.1094, 0, 0.0002] m, F) and CL_ref 0.441, level flight at the 15 m/s start speed. Each term is built about the CG and transferred once to the ARP, which lies 25.0 mm ahead of and 69.8 mm above the CG.

| Term | Choice | Reason |
| --- | --- | --- |
| Fin | The local law's own fin: a_v 2.4, S_v 0.0484, efficiency 1 (CYβ_v −0.2501), CG arms l_v 0.7515 m and z_v 0.0748 m | Oracle and strips share one fin. D10-R2's η_v(1+dσ/dβ) 0.684 stays only in `Cnb`, through `body_cn_beta` (kept); FWU-41 §9 leaves moving it into the fin to its own step |
| Body CYβ | −0.069 (D10-R2 DATCOM-style; FWU-41 slender body −0.034 × 2 for the wing, Letko fig. 18) + DATCOM dihedral −0.0001/deg × 2.86° = −0.0164 | No Stik body side-force measurement exists |
| Wing-body Clβ | D10-R5 lifting-line dihedral −0.0382 + DATCOM high wing −0.0155 + the fleet's −0.03·CL_ref (P-51/F4U value) = −0.0669 | Strip-theory dihedral (P-51/jet rule) would give −0.0531, not −0.0382 |
| Clp | κ-Weissinger wing −0.4292 (`roll_damping.py`, CLa_w 4.2198, κ 0.9), stabiliser −0.0079, strip drag −0.0078, fin −0.0012 | FWU-38 rule and its Stik anchor |
| Clr, Cnp | +CL_ref/4 and −CL_ref/8, each + fin 0.0121 (CG), transferred with CYr and CYp | ex05 |
| Cnr | wing −CD0/4 −0.0109 + fin −0.1216 + body −0.0013 (FWU-41 table) | ex05's generic −0.02 fuselage is 15 × this body's slender-body value |

Derivatives, per rad. Each cell gives the ARP value and then the CG value, i.e. what the runtime applies at α 0.
- **25e flight** (L): Dorobantu 2013 eq. 3.26 = AIAA 2012 eq. 26, converted with its own inertias (C).
- **US120 flight** (L): Lie 2014 table D.2 (C), at CL ≈ 0.47.
- **FASER** (L): Owens 2006 fig. 2b and Hoe 2012 figs. 14 and 20; read from figures, ±0.01–0.03.
- **Local strips** (M): the FWU-03 measurement.

| | Current ARP / CG | Rule ARP / CG | 25e flight, CL 0.28 | US120 flight | FASER tunnel | Local strips | Theory |
| --- | --- | --- | --- | --- | --- | --- | --- |
| CYβ | −0.4889 / −0.489 | −0.3355 / −0.336 | −0.35 | −0.59 | – | fin + body key | – |
| Clβ | −0.0545 / −0.0769 | −0.0677 / −0.0831 | −0.039 | −0.060 | −0.06 at α 5° (Γ 0.7°) | 0.97 × oracle | – |
| Cnβ | 0.0742 / 0.0662 | kept / 0.0687 | 0.046 | 0.037 | 0.034 at α 5° | 1.04 × oracle | – |
| Clp | −0.4496 / −0.4513 | −0.4451 / −0.4462 | −0.381 | −0.398 | −0.38…−0.40 | −0.422 | wing −0.429 |
| Clr | 0.1086 / 0.1155 | 0.1111 / 0.1224 | 0.124 | 0.010 | not given | 0.1033 | CL/4 0.110 |
| Cnp | +0.118 / +0.1174 | −0.0426 / −0.0430 | **+0.048** (2CR 16 %) | −0.038 | ≈ 0 at α 2–4°, −0.05 at 8° | −0.0674 | −CL/8 −0.055 |
| Cnr | −0.136 / −0.1335 | −0.1378 / −0.1338 | −0.172 | −0.170 | −0.115…−0.125 | −0.1336 | – |
| CYp, CYr | −0.0375, 0.150 | −0.0245, 0.2466 | not identifiable | unresolved | – | −0.0246, 0.247 | – |
| `body_cy_beta`, `wing_body_cl_beta` | −0.2388, −0.0537 | −0.0854, −0.0669 | | | | | |

**Closest to the real airplane, per derivative:**
- **Cnp.** Rule −0.043. It sits between the US120 flight value (−0.038, 0.6 × theory) and the FASER forced oscillation (≈ 0 at the Stik's cruise α).
  - Only the 25e identification is proverse (+0.048). It was identified together with Lr, and the source warns that its model is over-parametrised.
  - The current +0.118 matches no source and is 2.5 × the one proverse value. **The rule is closest.**
- **Clβ.** The rule about the CG (−0.083) is 2.1 × the 25e and 1.4 × the US120 value. Both have less dihedral. FASER corrected to the Stik's 2.86° gives −0.082 (D10-R5), so **the rule is consistent with the tunnel**.
- **CYβ.** The family evidence spans −0.35 (25e) to −0.59 (US120); the Mini tunnel gives −0.97. The current −0.489 lies inside the flight span and the rule's −0.336 sits at its edge. **Not decided by evidence**; knife-edge decides (§4).
- **Clp.** Every Stick measurement is −0.38…−0.40. The rule (−0.446) and the current value are 15–17 % too strong; the strips (−0.422) are closest. Open with FWU-38.
- **Cnr.** Rule = strips = D11g. It lies inside the 0.12–0.17 spread (tunnel −0.12, flights −0.17).
- **Clr.** The two flights disagree, 0.124 against 0.010; the rule is CL/4 + fin.
- **Cnβ (not changed).** 1.5–2.0 × every Stick identification (0.034–0.046) about the CG.

## 2. Predictions (written before any flight, from the 4×4 model `derive_lateral.py --modes`, no wake)

- **B.** Cnp alone: Dutch-roll frequency +24 %, ζ −13 %, spiral less stable. CYβ alone: ζ −10 %. Together: ratio ≈ 1.48 ✗ and ζ ≈ 0.25 ✗; spiral stable at the 25e CL.
  - Roll entry: sideslip and heading become more adverse.
  - Knife-edge sink rises by several m/s. Rudder-step bank +5–10 %.
- **C.** Modes equal to B; knife-edge slightly better.
- **D and F.** No attached-flow change.
- **E.** Takeoff swings left with the rudder free.
- **G and M** were formed after B's static result, with the prediction written before flying them:
  - **G** (current CYβ and Cnp): ratio −2 %, ζ +4 %, spiral much more stable, rudder-step roll up through Clβ about the CG (−0.077 → −0.090).
  - **M** (current Cnp only): ratio unchanged, ζ −10 %.

## 3. D10-R2 criteria (static modes and flights by `probe.gd` in scratch; M: `run_checked` report `ok` for each flown candidate)

| Candidate | DR ω·b/2V ratio (0.8–1.2) | DR ζ (0.264–0.396) | Spiral at 25e CL | Doublet decay R/L (≤ 10 %) | Small-bank bank at 41 s, +/− |
| --- | --- | --- | --- | --- | --- |
| A current | 1.181 ✓ | 0.315 ✓ | stable, τ 46.0 s ✓ | 6.5/6.4 % ✓ | 2.55/−1.74° |
| B rule | **1.425 ✗** | **0.253 ✗** | stable, 98.7 s ✓ | 5.8/6.5 % ✓ | 2.42/−1.91° |
| C (CYβ −0.35) | **1.425 ✗** | **0.256 ✗** | stable, 86.1 s ✓ | 5.7/6.4 % ✓ | 2.22/−1.78° |
| D = B + camber; F = D + CLq | as B ✗ | as B ✗ | as B | not flown | – |
| E = D + swirl 0.6 | 1.415 ✗ | 0.255 ✗ | stable, 67.7 s | not flown | – |
| MD (B, current Cnp, camber) | 1.175 ✓ | 0.288 ✓ | stable, 42.9 s ✓ | 9.0/9.1 % ✓ (thin) | 2.54/−1.69° |
| ME (MD + swirl) | 1.161 ✓ | 0.291 ✓ | stable, 32.7 s ✓ | not flown | – |
| **GD** | **1.155 ✓** | **0.325 ✓** | **stable, 20.6 s ✓** | **6.2/6.0 % ✓** | **0.72/−0.56°** |

A reproduces the promotion record: 1.181, 0.315, 46 s, decay 6.5/6.4 %, `rudder_doublet` r +83.1/−87.8 °/s and β +22.6/−24.1°.

**Diagnosis (M, static):**
- Without the tail wake, A gives a ratio of 1.006 and B 1.282.
- B with the 25e Cnβ (0.046 about the CG) gives 1.258, and 1.092 without the wake (ζ 0.291, spiral stable).
- The rule's Cnp therefore meets the criterion only when two other terms fall to their evidence: Cnβ (1.5–2.0 × the identifications) and the fin's wake at trim thrust, applied on top of a power-off η_v (witness open item 2).

## 4. Pilot-facing numbers (M: card `ft-card-v5`, 9 tests, `--data`; roll entry from `probe.gd`, 15 m/s, rudder free, first second)

| | A | B | C | MD | ME | GD |
| --- | --- | --- | --- | --- | --- | --- |
| Roll entry: peak β / opposite heading swing (R) | 12.6° / −3.3° | 16.9° / −8.9° | 16.8° / −8.9° | 12.7° / −3.2° | – | 12.5° / −3.3° |
| Roll rate at start speed / 0.8 Vmax (R/L, °/s) | 185/180, 230/222 | 184/178, 208/210 | 184/177, 207/209 | 186/179, 236/222 | 188/178, 238/222 | 181/174, 231/221 |
| Rudder step: bank at 2.75 s (R/L), peak p | 136/−151°, 77 °/s | 151/−160°, 82 | 155/−164°, 83 | 143/−163°, 80 | 135/−177°, 78 | 210/−226°, 90 |
| Knife-edge sink at 100 / 50 % power (m/s) | 0.3 / 13.5 | 9.6 / 23.2 | 7.5 / 22.2 | 9.8 / 23.3 | 9.1 / 22.8 | 0.3 / 13.5 |
| Hands-off bank at 30 s | 16.4° | 11.2° | 10.5° | 16.7° | 17.8° | 6.9° |
| Takeoff, rudder-free heading change in 3 s | 1.3° | 1.7° | 1.7° | 1.7° | **−8.2°** | 1.2° |
| Stall: bank in first second / height lost | −85.7° / 38.5 m | −85.4 / 39.4 | −85.8 / 39.8 | −81.9 / 33.3 | −79.0 / 32.7 | −82.1 / 33.6 |

- **Negative controls hold** in every candidate:
  - trim α at 15 m/s 4.1691° (±4e-5) and δe −0.05075 rad (±2e-5);
  - Cmα about the CG −0.4877;
  - stall 9.67 m/s at α 19.0°;
  - pull-up 2.21 g, 95.3 °/s (6.7 g at 0.8 Vmax);
  - Vmax 32.7 m/s; takeoff roll 14.0–14.3 m.
- Camber is the only cause of the stall difference (MD/GD against B): 5 m less height lost.
- **Knife-edge:** a lower CYβ ends the sustained full-power knife-edge (sink 0.3 → 7.5–9.8 m/s) because no large-β side-force law exists yet (FWU-41 §9, risk 1).

## 5. Regime consistency (M: `probe.gd` reproduces both tests' formulas at each airplane's start trim; family files patched in scratch)

| | A | B / C | M, MD | G, GD |
| --- | --- | --- | --- | --- |
| Basic Stik ratios CYβ / Clβ / Cnβ / helix | 0.933 / 0.970 / 1.039 / 1.072 | 0.907 / 0.972 / 1.038 / 1.060 | as B | 0.933 / 0.974 / 1.039 / 1.060 |
| Basic Stik rate exceptions (`Cnp`, `CYp`, `CYr`) | 3 | 1 (Cnp −0.043 against −0.067, 0.024 > 0.02 floor) | 1 (Cnp) | 1 (Cnp) |
| Stik family (5 airframes) rate exceptions | 18 | 4 (Clr on 3 glow; basic Cnp) | 8 | **8** (Cnp ×5, Clr on 3 glow) |
| New lateral exceptions | 0 | **2**: CYβ 0.900 (55AX), 0.899 (FS64V) | 2 | 0 |
| `CLq` | 2.357/2.332 | same (F: 2.358) | same | same |

The glow Stiks' `Clr` exceptions stay under any set while variants inherit one constant at the basic Stik's CL_ref: they start at 20 m/s (CL 0.22–0.26).

## 6. Hits and misses

- **Hits:**
  - B's ratio (predicted 1.48, M 1.425) and ζ (0.25, M 0.253), both failing.
  - B's adverse roll entry (+4.3° β, −5.6° heading).
  - B's rudder step (+11/+6 %).
  - C ≈ B.
  - E's left takeoff swing.
  - G's ratio (−2 %), ζ (+3 %), more stable spiral and stronger rudder roll.
- **Misses:**
  - B's knife-edge got much worse than "several m/s": it lost the sustained full-power case.
  - B's hands-off bank fell (16.4 → 11.2°) although its 15 m/s spiral root turned divergent; the 30 s flight is not the linear root.
  - B's 0.8 Vmax roll rate fell 10 %; this was not predicted.
  - MD's doublet decay (9 %) was not predicted.
  - The camber's 5 m stall-recovery gain was not predicted.

## 7. Decision material

**(i) Recommended: GD.** Values are rule-derived (C, `derive_lateral.py`). Proposed `{value, unit, kind, source}`; the source names this record and the script:

| Leaf | Old → new | Kind |
| --- | --- | --- |
| `Clb` | −0.0545 → −0.06772095632773859 | estimated |
| `wing_body_cl_beta` | −0.05367956930948468 → −0.06690052563722326 | estimated |
| `Clp` | −0.4496 → −0.44508313438841857 | derived |
| `Clr` | 0.1086 → 0.11105518066262274 | derived |
| `CYp` / `CYr` | −0.0375 / 0.15 → −0.024544537500833793 / 0.24662394742032037 | derived |
| `Cnr` | −0.136 → −0.1376 (D11g `--write` with the new `CYr`; the rule gives −0.13781, same about the CG within 0.0003) | derived |
| `CLq` | 2.357 → 2.358 (D11g, same write; 0.04 %, no measured effect: F's static row equals D's to 1e-4) | derived |
| `horizontal.elevator_camber_fraction` | new, 0.5 (scan: f 0.4 −0.290, f 0.5 +0.091 /rad) | estimated |
| `CYb`, `body_cy_beta`, `Cnp`, `Cnb`, `body_cn_beta` | values kept; sources name this study | unchanged |

**(ii) What GD meets and moves.**
- **D10-R2 margins:** ratio 0.045, ζ 0.061, spiral stable (τ 20.6 s), decay 3.8 %.
- **Exceptions:** removes the `CYp` and `CYr` rows on all five Stiks (10 of 18).
- **Moves:**
  - `test_modes`: spiral λ at 10/15/25 m/s and the 25 m/s Dutch-roll ζ; the other centres stay within 3 %.
  - The `Clr` and `Cnp` exception bands (the 61FX `Clr` is 0.0520 against 0.052, so re-measure).
  - Goldens `roll_15` (bank at 1.25 s 101.7 → 97.9°), `rudder_doublet` and `pull_throttle` (end heading −75.1 → −77.1°); `glide_15` equal to printed precision (β 0, expected byte-identical).
  - `test_trace_metadata` gains the Stik in `split-camber-v1`.

**(iii) Against GD, plainly.**
- It keeps a `Cnp` whose sign theory, the US120 flight and FASER contradict. The reason is to hold a criterion that is met only through compensating errors.
- It keeps a borrowed `CYβ` only because knife-edge has no large-β law.
- Its `Clβ` about the CG (−0.092) is 2.4 × the 25e identification.
- Separating principle:
  - **Rule:** a derivative takes the rule when the strips reproduce it, the sister-airframe evidence does not contradict it, and adopting it alone keeps every accepted flight criterion.
  - **Kept:** `CYβ` (inside the flight span; lowering it breaks knife-edge) and `Cnp` (alone it breaks the Dutch-roll criterion) keep their values until their compensating terms have owners and land. Those terms are the Cnβ split with the power-on fin efficiency (D10/FWU-41) and a large-β body side force (FWU-41 §9).
- B is closer to the evidence on `Cnp`. GD is closer on nothing it keeps.

**(iv) Generator.**
- Move `fleet_rule()` into `research/glow-engines/stik_witness.py` as `lateral(raw)`, called by `basic()` before `body_side_force()`. That function needs no change while CYβ is kept, but its source text says "borrowed".
- `--check` then reproduces the bytes. The D11g write follows; its `--check` and `QUALIFIED_*` renewal are the promotion record's step (c).

**(v) Family.**
- The five glow variants inherit through `build_installations.py --check`. Per-variant CL_ref would clear their `Clr` rows but breaks inheritance; decide that separately.
- The electric Stik's aero block is regenerated by `research/propulsion/stik-6s/build_aircraft.py` (lineage guard in `test_regime_consistency.gd`).
- `mega_stick.json` (other team) copies `Cnp` +0.118. It needs its own rule from its own geometry, not a copy.
- **Swirl 0.6 (not recommended now).** It brings a −8.2° rudder-free takeoff swing (§4) and needs pilot acceptance. `test_glow_dive_support.gd` flies the 61FX, not the basic Stik, so it would bind only if the family adopts swirl.
  - What the test proves is windmill rpm inside the 32,000 rpm support at more than 45 m/s and steeper than 70°.
  - Repair (not flown): add a rudder sideslip and yaw-rate hold to its stick function, e.g. `out.yaw = clampf(-k_β·β - k_r·r, -1, 1)`, as its pitch and roll holds already do. The swirl roll-yaw then cannot flatten the dive (−59° instead of −79°).
  - Keep the 12 s duration and every threshold.

**(vi) Cascade at landing.**
- The promotion record's list: goldens; `test_modes`; FWU-03 rows; `fixed_brake_legacy.py` (`STIK_CURRENT` and a new edits block); `d8b-r2/make_candidates.gd --check`; Workshop descriptors; economy hashes; `native_macos_domain.gd`; native receipt and `fleet.gd` rows; the companion pin and publication fixture.
- Plus `stik_witness.py`, D11g and the five variants plus the electric files.

## 8. What the native kernel needs

Every GD leaf is plain data to the C++ kernel: no new key and no law change.
- **Coefficients.** They are decoded by name in `research/native-kernel/src/nk_kernel.cpp:263-292`. The rate terms are applied in `nk_aero.hpp:732-734`.
- **`wing_body_cl_beta`.** Decoded at `nk_kernel.cpp:439-440` and applied at `nk_aero.hpp:985-989`.
- **Camber.** Its gain is validated as τ × fraction (`nk_kernel.cpp:212-229`). The same decoder path already carries the F4U, P-51 and EXE camber data.
- **Landing.** A data change plus a native rebuild.
- **Gates:**
  - `research/native-kernel/run.py` `oracle.gd` and `stage_oracle.gd`, with the mutant control;
  - `fleet.gd` and `test_fleet.gd` Stik rows (`GLOW_REVERSE_CASES` ticks, `STIK_RUNWAY_REFUSAL`) and `fleet_campaign.py`;
  - the build receipt, and backend-pinned exact replay;
  - `research/one-engine/stik/prepare.gd` (already stale).

## Limits and identities

- **Not established:**
  - flight data on the Jensen airframe;
  - why the 25e Np is proverse;
  - a large-β side-force law;
  - a power-on fin efficiency.
- **Not run:**
  - the native backend;
  - the full test suites;
  - golden re-recording;
  - separate flown arms for D, E and F. Their static rows equal B (D, F) or differ only by swirl (E); the swirl effect was flown as ME.
- **Files:** the Stik-family files and `mega_stick.json` kept their sha256 from start to end (`9a8c92ae`, `48e7ea3c`, `0b1434c4`, `14aa5e03`, `d70f1a95`, `f9b42116`, `c67ba2e8`, `1477524b`).
