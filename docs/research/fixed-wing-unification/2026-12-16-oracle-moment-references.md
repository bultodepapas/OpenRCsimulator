# Oracle moment references across the generators

16 December 2026 · FWU-39 · [Unification plan](../../plans/fixed-wing-physics-unification.md) · [Fleet audit](2026-12-16-fleet-audit.md)

**Four generators author some oracle moment derivatives about the CG, and four leave the fin out of the roll-rate and yaw-rate cross terms.** The runtime treats every authored moment derivative as taken about the aerodynamic reference point and then adds the moment of the force. A derivative authored with CG arms is therefore partly counted twice. Source analysis only: nothing was run, and the numbers are hand-computed from the working-tree aircraft files by a read-only helper (requested Opus, high effort; unverified).

## Convention

The attached oracle evaluates moments about the reference point and transfers them: `M_cg = M_arp + r × F`, with `r` from the CG to the reference point ([aero.gd:236-245](../../../app/physics/aero.gd)). With `rx = x_cg − x_arp` (aft) and `Δz = z_arp − z_cg` (up), the transfer adds:

| Axis | Added by the runtime |
| --- | --- |
| Roll | `ΔCl = CY·Δz / b` |
| Yaw | `ΔCn = CY·rx / b` |
| Pitch | `ΔCm = CL·(rx·cos α + (z_cg − z_arp)·sin α) / c` |

So a fin side force must enter `Clb`, `Clp`, `Clr`, `Cnp`, `Cnr` with arms from the reference point, and tail lift must enter `Cmq` the same way. Force derivatives (`CLq`, `CYp`, `CYr`) keep CG arms: they describe the incidence a surface sees when the airplane rotates about its CG ([rate_moments.py](../../../research/aero/rate_moments.py)). The local law measures its arms from the CG directly, and both consistency tests compare the two laws about the CG.

## Findings per generator

"Error" is the spurious or missing amount at runtime about the CG, and its share of the runtime value.

| Aircraft · generator | Derivative | Defect | Error |
| --- | --- | --- | --- |
| **P-51D** · [p51-05](../../../research/p51/p51-05/derive_physics.py) (`:454`, `:477-488`) | `Clb` | Fin roll arm from the CG | +0.0097: dihedral effect 13 % weak |
| | `Cmq` | Tail arm from the CG | +0.70: pitch damping 8.4 % low |
| | `Clr` | Fin arm from the CG | −0.0091 (7.3 %) |
| | `Cnr`, `Cnp`, `Clp` | Fin arm from the CG | +0.0061 (4 % less yaw damping), −0.0012, +0.0019 |
| **Turbo Lumber** · [tt07](../../../research/timber/tt07/derive_physics.py) (`:154-164`) | `Clb` | Fin roll arm from the CG | −0.0075: dihedral effect about 10 % strong. The local law inherits it through the FWU-30 residual |
| | `Clr`, `Cmq`, `Cnr` | CG arms | +0.0064 (3.8 %), +0.143 (1.1 %), +0.0004 |
| | `Cnp`, `Clp` | Fin omitted | `Cnp` about 9 % too adverse; `Clp` negligible |
| **Jet** · [av06](../../../research/avanti-s/av06/derive_physics.py) (`:534`, `:557-559`) | `Clb`, `Clr`, `Clp` | Fin arm from the CG | +0.0032 (2.3 %), −0.0019 (1.5 %), +0.0008. `Cnp`, `Cnr`, `Cmq` were repaired by AV-17-R3/R4 |
| **Big Gasser** · [build_aircraft.py](../../../research/big-gasser/build_aircraft.py) | `Cnp` | Fin omitted | +0.033: adverse yaw in a roll about four times too large |
| | `Clr` | Fin omitted | −0.038: 32 % low |
| **Extra 300 EP** · [build_aircraft.py](../../../research/extra-300-electric/build_aircraft.py) | `Cnp`, `Clr` | Fin omitted | +0.033; −0.037 (32 % low) |
| **Twin Porter** · [build_aircraft.py](../../../research/guaro3d-twin-porter/build_aircraft.py) | `Cnp`, `Clr` | Fin omitted | +0.014 (26 %); −0.0070 (4.9 %). Listed as open in the GTP-08/09 record |
| **Ugly Stik** · hand-authored | `Clb`, `Clr`, `Clp`, `Cnp`, `Cmde` | Borrowed Ultra Stick 25e values used unchanged; the Stik's reference point sits 36 mm ahead of and 70 mm above its CG | If the donor values are about the donor's CG, the runtime adds −0.0225 to `Clb` (41 % of the authored value) and +0.0069 to `Clr`. The donor's reference point is not verified |

Correct as coded: the Extra 300S ([ex05](../../../research/extra-300/ex05/derive_physics.py) builds about the CG and transfers with the runtime's signs, `:380-400`), the F4U ([F4U-07](../../../research/f4u-corsair/F4U-07/derive_physics.py) `:559-589`), and the MoonRunner, whose reference point is the flight CG of the published identification. `Cmq` and `Cnr` on the Big Gasser, Extra 300 EP and Twin Porter were repaired the same day by BG-05e ([test_tail_rate_moments.gd](../../../app/tests/test_tail_rate_moments.gd)); their generators were being edited while this was read.

Fin positions for the Turbo Lumber, Big Gasser, Extra 300 EP and Twin Porter were back-solved from the authored `CYp` and `CYr`. The size of the fin's `Cnp` term depends on the sidewash model; the inconsistency between generators does not.

## Largest effects in attached flight

1. Big Gasser and Extra 300 EP `Cnp`: too much adverse yaw while rolling.
2. Big Gasser and Extra 300 EP `Clr`: a third too little roll from yaw rate, so less roll from rudder and a different Dutch-roll shape.
3. Ugly Stik `Clb`, if the donor values are about its CG: rudder rolls the airplane too much.
4. Twin Porter `Cnp`.
5. P-51 `Clb` and, through it, the body yaw term calibrated against rudder per sideslip.
6. Turbo Lumber `Clb`.
7. P-51 `Cmq`: more pitch overshoot than intended.

## Repair and guard

Each repair changes the oracle, so attached flight changes and the aircraft needs its own adoption step with renewed identities.

- **Pattern.** Build each derivative about the CG and transfer it once with the runtime's signs, as ex05 does, or extend `rate_moments.py` to the roll terms and call it from every generator.
- **P-51.** Use the reference-point arm in `Clb`; transfer `Clp`, `Clr`, `Cnp`, `Cnr`, `Cmq`. Its rudder-per-sideslip solve re-derives the body yaw term from the corrected `Clb`.
- **Turbo Lumber.** Use reference-point arms for the fin parts of `Clb` and `Clr`; transfer `Cmq` and `Cnr`; add the fin to `Cnp` and `Clp`. The FWU-30 residual then closes on the corrected value.
- **Jet.** Transfer `Clb`, `Clp`, `Clr`; replace the hard-coded zero reference height in `Cldr`.
- **Big Gasser, Extra 300 EP, Twin Porter.** Add the fin to `Clp`, `Clr`, `Cnp` with reference-point arms.
- **Stik.** Establish the donor's moment reference first.
- **Guard.** Extend `test_tail_rate_moments.gd` to every airplane and to roll rate and sideslip: the oracle's about-CG increment must equal fin or tail force times its CG arm plus a declared wing-body residual. Requiring `wing_body_cl_beta` on every generated airplane makes the loader check `Clb`.
