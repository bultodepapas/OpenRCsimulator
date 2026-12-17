# FWU-39 Ugly Stik lateral oracle by the fleet rule: qualification study (2026-12-17)

[Plan](../../plans/fixed-wing-physics-unification.md) · [FWU-03 rates](FWU-03-rate-derivatives.md) · [moment references](2026-12-16-oracle-moment-references.md) · [61FX witness](FWU-stik-61fx-witness.md) · [promotion](FWU-stik-family-promotion.md) · [FWU-41](FWU-41-slender-body-design.md) · [D10-R2](../flight-dynamics/stik-lateral-directional-2026-10-18/README.md) · [D10-R5](../flight-dynamics/stik-roll-sideslip-2026-10-19/README.md)

**Landed 2026-12-17: GD, by the lead's decision; H1 awaits the owner's flight judgement ([landing record](FWU-stik-round2-landing.md)).** The text below is the study as written.

**Study only, nothing landed.** The rule-derived set (B) fails the D10-R2 Dutch-roll criteria, because its physically supported adverse `Cnp` removes a proverse donor value that the accepted criterion was matched with. GD (§7) kept that donor. **Recommended now: H1 (§9)**, which is GD plus the rule's `Cnp` and a power-off oracle `Cnβ` whose powered value, with the propeller wake on the fin, equals the Ultra Stick 25e flight identification. It meets every D10-R2 criterion with both derivatives on their evidence. It adds one regime-band row (the electric Stik's `Cnβ`, 0.00013 over) and changes the roll entry a pilot feels, so landing needs pilot acceptance. Scratch candidates of `jensen_ugly_stik_60.json` (`9a8c92ae…`, verified) come from [`derive_lateral.py`](../../../research/fixed-wing-unification/stik-lateral/derive_lateral.py). They were loaded and flown on the GDScript reference backend (Godot 4.8-beta2, tree `4149ab67b`→`b1fdaaea1`, candidate H at `4bbdbe939`→`adf51167f`, with other engineers' uncommitted work; card runs by `--data`). Labels: **F** file, **C** computed (script named), **M** measured in a run, **L** literature, **E** estimate.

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

**(i) GD (superseded by H1, §9; H1 takes every GD leaf below and changes `Cnp`, `Cnb` and `body_cn_beta`).** Values are rule-derived (C, `derive_lateral.py`). Proposed `{value, unit, kind, source}`; the source names this record and the script:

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

## 9. Candidate H: the rule's Cnp with a power-off Cnβ

GD keeps `Cnp` +0.117 about the CG, a value that theory, the US120 flight and FASER all contradict, only to hold a criterion met through compensating errors. H tests the coherent alternative.
- **H** is GD, plus the rule's `Cnp` (−0.0426 at the ARP), plus an oracle `Cnβ` treated as a **power-off** value.
- `CYβ` keeps −0.489, for the reason in §7 (iii). `body_cy_beta` and `wing_body_cl_beta` stay as in GD.
- `Cnβ` moves through `body_cn_beta` (D10-R2's placement), so the loader identity `Cnb = fin × arm/b + body_cn_beta` stays closed.
- H1E is H1 with swirl 0.6.
- The script is [`derive_lateral.py`](../../../research/fixed-wing-unification/stik-lateral/derive_lateral.py), section `candidate_h_cnb`.

**The wake acts in attached flight (F, M).**
- `Dynamics._components_from_air` adds `Slipstream.stage_loads` after `Aero.loads`, whatever the regime (`app/physics/dynamics.gd:134-138`).
- The wake term is an increment of the local tail law with efficiency 1: F(washed flow) − F(free stream). So an oracle airplane carries it too.
- A scratch probe differentiates `Dynamics.evaluate`'s components over ±0.25° of sideslip at the current file's level trim for the 25e CL (18.82 m/s, 6397 rpm, 4.55 N of thrust). About the CG (M):

| Term | Cnβ |
| --- | --- |
| Oracle aero | 0.0655 |
| Propeller | −0.0033 |
| Wake on the tail | +0.0191 |
| **Powered total** | **0.0813** (1.24 × the aero term; 1.29 × at 15 m/s) |

D10-R2 chose its 0.074 by geometry before W4 put the fin in the wake, then checked it against a powered Dutch roll. With W4, the authored value therefore acts as a power-off value.

**The two H values (C, from that measurement).** The wake and propeller terms do not depend on the authored `Cnb`: d(aero)/d(Cnb) is 0.99998 (M).

| | Rule for the oracle `Cnβ` about the CG at the 25e trim | `Cnb` (ARP) | `body_cn_beta` | Powered total (M) |
| --- | --- | --- | --- | --- |
| H1 | 0.046 (25e flight) + 0.0033 − 0.0191 = 0.0302 | 0.0389239 | −0.088489 | 0.04598 |
| H2 | 0.033 (25e tunnel baseline, taken as is) | 0.0417465 | −0.085666 | 0.0488 |

**Fin efficiency η_v(1 + dσ/dβ) that each implies, against D10-R2's DATCOM 0.684:**
- **H1:** 0.41 with D10-R2's Raymer fuselage, 0.46 with Munk's.
- **H2:** 0.43 and 0.48.
- **Wake scaled by the same efficiency:** if the wake increment also carried that efficiency (it uses 1), H1's fixed point would be η 0.48 and `Cnb` ≈ 0.049.
- **Tension:** each is below every DATCOM estimate. It mirrors the 25e itself: its geometry-based OpenFlightSim value, 0.0723, is 1.6 × its own flight identification. Either a Stick's fin works below the handbook value or the identification is low. This is not established.

**D10-R2 criteria (M: `probe.gd` static modes and flights, `run_checked` `ok`):**

| | DR ratio (0.8–1.2) | DR ζ (0.264–0.396) | Spiral at 25e CL | Spiral λ at 10 / 15 / 25 m/s (1/s) | Small-bank bank at 41 s, +/− | Doublet decay R/L (≤ 10 %) |
| --- | --- | --- | --- | --- | --- | --- |
| A | 1.181 ✓ | 0.315 ✓ | stable, τ 46.0 s | +0.285 / −0.003 / −0.028 | 2.55 / −1.74° | 6.5 / 6.4 % |
| GD | 1.155 ✓ | 0.325 ✓ | stable, 20.6 s | +0.254 / −0.033 / −0.050 | 0.72 / −0.56° | 6.2 / 6.0 % |
| **H1** | **1.158 ✓** | **0.330 ✓** | **stable, 8.1 s** | +0.160 / −0.118 / −0.110 | 0.01 / −0.01° | 4.5 / 4.1 % |
| H2 | 1.182 ✓ | 0.325 ✓ | stable, 8.9 s | +0.169 / −0.106 / −0.101 | 0.01 / −0.01° | 4.8 / 4.5 % |
| H1E | 1.153 ✓ | 0.331 ✓ | stable, 7.7 s | +0.165 / −0.121 / −0.116 | 0.00 / −0.00° | 4.7 / 3.4 % |

- H's frequency stays put because two moves cancel. The adverse `Cnp` raises it by about 24 % (§2), and the halved `Cnβ` lowers it by about the same.
- Dutch-roll frequency and ζ at 10/15/25 m/s:
  - H1: 0.606/0.636/0.964 Hz, ζ 0.341/0.326/0.336.
  - A: 0.655/0.644/0.988 Hz, ζ 0.329/0.317/0.316.
- The US120's Froude-scaled spiral is stable with τ 4.3 s; H is nearest it.

**Power-off against power-on at the same speed (M).** Glide is the engine-stopped trim; level is trimmed cruise.

| | Cnβ powered / glide at 15 m/s | Dutch roll at 15 m/s, level / glide | At the 25e CL (18.82 m/s), level / glide |
| --- | --- | --- | --- |
| A | 0.0842 / 0.0654 (× 1.29) | 0.644 / 0.557 Hz (× 1.157) | 0.769 / 0.673 Hz, ratio 1.181 / 1.033 |
| GD | 0.0842 / 0.0654 | 0.634 / 0.546 Hz (× 1.162) | ratio 1.155 / 1.004 |
| H1 | 0.0489 / 0.0301 (× 1.62) | 0.636 / 0.543 Hz (× 1.172) | 0.754 / 0.650 Hz, ratio 1.158 / 0.998 |
| H2 | 0.0517 / 0.0329 (× 1.57) | 0.648 / 0.557 Hz (× 1.164) | ratio 1.182 / 1.027 |

- **The 25e pair.** Flight 0.046 against the tunnel baseline 0.033 is × 1.39.
- **It is not a clean power effect.** The baseline comes from Ultra Stick Mini tunnel data, and its CYβ (−0.89) and Cnr (−0.41) differ from flight by 2.5 × and 2.4 ×.
- **What it shows.** The model's wake effect (× 1.24–1.29 on A's stiffness) is the same size as the gap between the 25e's powered and unpowered values.

**Regime consistency (M, as §5; family files patched in scratch).**

| | Basic Stik Cnβ local/oracle | Lateral rows outside the 10 % band | Rate rows outside band (5 airframes) | Stik-family rows |
| --- | --- | --- | --- | --- |
| A | 1.039 | 0 | 18 | 18 |
| GD | 1.039 | 0 | 8 (Cnp × 5, Clr × 3) | 8 |
| **H1** | 1.088 | **1**: electric 1.105 (0.00274 against ±0.00261) | 4 (basic Cnp; Clr on 3 glow) | 5 |
| H2 | 1.080 | 0 (electric 1.094, margin 0.00016) | 4 | 4 |

- **`Cnp`.** H clears the four variant `Cnp` rows. The basic Stik's stays: oracle −0.043 against local −0.067 is 0.0244 apart, over the 0.020 floor, as in B. The local strips are further from the US120 (−0.038) and FASER (≈ 0) than the oracle is, so the cause is the strips.
- **`Cnβ` gap.** The local law's Cnβ exceeds the oracle's by a fixed absolute amount whatever the authored value:
  - +0.0014 at α 0, +0.0026 at the 15 m/s trim and +0.0032 at 6°, the same in A and H1;
  - it is the strips' wing yaw due to sideslip, a term the oracle lacks;
  - DATCOM's unswept-wing term CL²/(4πA) = 0.441²/(4π × 5.0) = +0.0031 at CL_ref has the same size.
- **Why the band now binds.** Halving the oracle doubles the relative gap. The 10 % band is not wrong; the oracle lacks a physical term.
- **What closes it:**
  - a wing term in the identity, `Cnb = fin + body_cn_beta + wing`, as `wing_body_cl_beta` did for roll. This is a loader and native-decoder contract change; its owner is FWU-41 §9 with the fin-efficiency move;
  - until then, a documented electric-Stik `Cnb` exception (band 0.12, cause named).

**Pilot-facing numbers (M: card `ft-card-v5` plus `spin`, `--data`; roll entry from `probe.gd`).**

| | A | GD | H1 | H2 | H1E |
| --- | --- | --- | --- | --- | --- |
| Roll entry at 15 m/s, rudder free: peak β; adverse heading swing R / L | 12.6°; −3.3 / +4.0° | 12.5°; −3.3 / +4.0° | **23.2°; −12.0 / +13.1°** | 22.8°; −11.6 / +12.7° | 23.1°; −11.1 / +13.9° |
| Card roll β at start / 1.3 Vs (R/L) | 12.6/14.0, 15.6/18.2° | 12.5/13.9, 15.3/17.7° | 23.2/23.8, 24.7/26.1° | 22.8/23.4, 24.3/25.8° | 23.1/23.8, 24.8/26.0° |
| Roll rate at start / 0.8 Vmax (R/L, °/s) | 185/180, 230/222 | 181/174, 231/221 | 176/168, 198/199 | 176/169, 198/200 | 179/167, 208/198 |
| Rudder step: bank at 2.75 s R/L, peak p | 136/−151°, 77 °/s | 210/−226°, 90 | 207/−223°, 82 | 208/−224°, 84 | 194/−234°, 82 |
| Knife-edge sink at 100 / 50 % power (m/s) | 0.3 / 13.5 | 0.3 / 13.5 | 0.05 / 12.8 | 0.05 / 12.8 | 0.07 / 12.3 |
| Hands-off bank at 30 s | 16.4° | 6.9° | 0.2° | 0.2° | 0.3° |
| Takeoff, rudder-free heading change in 3 s | 1.3° | 1.2° | 3.0° | 3.1° | **−26.1°** |
| Stall: bank in first second / height lost | −85.7° / 38.5 m | −82.1 / 33.6 | −81.8 / 34.6 | −81.8 / 34.6 | −78.9 / 33.9 |
| Upright spin R/L: time per turn; max α | 1.23/1.23 s; 27° | 2.18/2.04 s; 42–44° | 2.20/2.76 s; 47–48° | 2.18/2.79 s; 46–47° | 2.23/2.73 s; 47–48° |
| Spin recovery R/L: turns; height lost | 0.33/0.25; 121/115 m | 0.16/0.25; 100/101 m | 0.21/0.30; 100/98 m | 0.23/0.29; 101/98 m | 0.23/0.31; 101/98 m |

- **Spin.**
  - Every candidate entered the spin and recovered both ways.
  - G, which is GD without the camber, spins like A (1.23/1.19 s, 27°). The slower, flatter spin therefore comes from the camber.
  - H then slows the left spin further (2.76 against 2.04 s) and adds 3–4° of α. Recovery stays within a third of a turn.
  - The FASER and Extra 260 spins show the model's spin as roll-dominated and too steep: α 19–23° against about 30–35° ([sources](../flight-dynamics/rc-aero-data-sources.md)).
  - GD and H raise the peak α to 42–48° and halve the turn rate. A peak is not the steady α, so whether they reach the references needs `research/flight-test/spin_state.py`. No Stik spin has been measured.
- **Negative controls held**: trim, Cmα −0.4877, stall at 9.67 m/s and α 19.0°, pull-up 2.21 g and 95.3 °/s, Vmax 32.68 m/s, and knife-edge still sustained.
- **Takeoff lift-off.** The card's lift-off moves from 15.92 to 14.84 m/s and its ground roll from 14.3 to 12.4 m. This is a threshold artifact: the takeoff traces of GD and H1 agree within 1 mm of height and 0.01 m/s to 3.6 s, but the last wheel leaves contact 0.12 s earlier.
- **Goldens (H1).**
  - `roll_15`: bank at 1.25 s goes from 101.7 to 91.1°.
  - `pull_throttle`: end heading goes from −75.1 to −81.8°.
  - `rudder_doublet`: end bank goes from 20.3 to 5.4°.
  - `glide_15` is unchanged.
- **H1E (swirl).** The rudder-free takeoff swing becomes −26.1°, three times ME's −8.2°, because yaw stiffness is lower. Swirl stays out.

**What a real Stik does in an uncoordinated aileron roll.** No measured roll-entry time history exists for any Stik in this repository's sources. The two flight-identified sister airframes bracket the sign:

| Source | Cnp/Cnβ | Character |
| --- | --- | --- |
| US120 | −1.03 | adverse |
| H1, effective | −0.93 | matches the US120 |
| 25e | +1.04 | proverse; its Np was identified together with Lr, and the source warns its model is over-parametrised |
| A and GD | +1.44 | beyond the 25e |

- **Magnitude caution.** H's 23–26° peak sits at the 25° oracle-to-local blend end. Near that edge the model's predicted magnitude deserves little trust.
- **Roll rate.** H rolls 5 % slower at the start speed and 10–14 % slower at 0.8 Vmax. The adverse sideslip acts through the stronger `Clβ`.
- **What the pilot will notice:**
  - more adverse yaw in a fast aileron entry;
  - a clearly self-levelling spiral;
  - a slower roll at speed.

**Evidence scoreboard (about the CG; powered values where the source flew powered).**

| Derivative | A | GD | H1 | H2 | Closest source |
| --- | --- | --- | --- | --- | --- |
| Cnβ powered at the 25e CL | 0.081 | 0.081 | **0.046** | 0.049 | 25e flight 0.046 (H1); US120 0.037 |
| Cnβ power-off (oracle) | 0.065 | 0.065 | 0.030 | **0.033** | Mini tunnel 0.033 and FASER 0.034 (H2, then H1) |
| Cnp | +0.117 | +0.117 | **−0.043** | **−0.043** | US120 −0.038, theory −0.055, FASER ≈ 0 (H) |
| CYβ | −0.489 | −0.489 | −0.489 | −0.489 | tie, inside the −0.35…−0.59 flight span |
| Clβ | −0.077 | −0.083 | −0.083 | −0.083 | FASER corrected for dihedral −0.082 (GD/H); flights −0.039…−0.060 (A) |
| Clp, Clr, Cnr, CYp, CYr | current | rule | rule | rule | as §1 (GD = H) |
| Spiral | τ 46 s | 20.6 s | **8.1 s** | 8.9 s | US120 stable, τ 4.3 s (H) |

**Verdict: land H1 on the reference airplane, subject to pilot acceptance of its roll entry.**
- **Why H1.** It meets every D10-R2 criterion: ratio margin 0.042, ζ 0.066, spiral stable, decay margin 5.5 points. It does so with `Cnp` and the powered `Cnβ` both on their evidence, so it is right for the right reasons.
- **Exceptions.** Five Stik-family rows remain (18 today, 8 with GD).
- **The one criterion it fails.** The electric Stik's lateral `Cnβ` regime band, 1.105 against 1.10, i.e. 0.00013 in absolute terms.
  - That band is not contradicted by evidence. The oracle lacks the wing's yaw due to sideslip, so the replacement is a documented exception now and the wing term in the identity later. Do not drop the band.
- **H2 as the alternative.** It passes every band, but with a Dutch-roll ratio margin of 0.018. Its 0.033 also comes from another airframe's tunnel model, whose other derivatives miss flight by 2.5 ×. Choose H2 only if no new exception is acceptable.
- **Requirements before landing:**
  - pilot acceptance of the stronger adverse yaw and the 10–14 % slower roll at speed;
  - the §7 cascade, plus `Cnb`, `body_cn_beta` and `Cnp` in `stik_witness.py`, the five variants and the electric file;
  - `test_yaw_damping`'s fin/body split;
  - the D10-R2 acceptance probe.
- **Native kernel.** The three leaves are plain decoded data, as §8 says.
- **Re-closing.** If the fin-efficiency move (FWU-41 §9) later scales the wake, H1 re-closes on the same target, 0.046 powered, at a `Cnb` of about 0.049.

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
  - separate flown arms for D and E. Their static rows equal B (D) or differ only by swirl (E); the swirl effect was flown as ME and H1E;
  - F (`CLq` 2.358) was not flown at all; its static row equals D's to 1e-4.
- **Files:** the Stik-family files and `mega_stick.json` kept their sha256 from start to end (`9a8c92ae`, `48e7ea3c`, `0b1434c4`, `14aa5e03`, `d70f1a95`, `f9b42116`, `c67ba2e8`, `1477524b`).
