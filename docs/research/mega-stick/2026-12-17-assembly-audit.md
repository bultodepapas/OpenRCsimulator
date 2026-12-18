# Mega Stick assembly, mechanism and visual audit

Date: 2026-12-17. Step: MGS-17. Scope: the six delivered airframe masters, with the shared repairs of `derive_low.apply_repairs` applied, read against the HAN2365 Ultra Stick 30cc ARF manual ([Horizon PDF](https://www.horizonhobby.com/on/demandware.static/Sites-horizon-us-Site/Sites-horizon-master/default/Manuals/HAN2365-Manual-MULTI.pdf), English pp. 2–29), the [Model Aviation review](https://www.modelaviation.com/node/1287) and the RHB plan comparison in [airframe structure](../exploration/airframe-structure.md). Software checks on the Blender masters; no physical part was measured.

## Method

| Tool | What it checks |
| --- | --- |
| [assembly_audit.py](../../../research/exploration/assembly_audit.py) | Solid parts buried more than 1 mm in another solid part (at 25 % of sampled vertices, nearest-normal test confirmed by ray parity; films excluded). Every rig driven to both ends (ailerons ±30°, elevator ±42°, rudder ±35°, flaps 0–40°), reporting parts that touch at rest and separate at full throw, and moving parts newly buried in static ones. The GP123 crank at 8 angles. Propeller ground clearance. Overall dimensions. About 2–4 min per master on the Windows workstation. |
| [design_audit.py](../../../research/exploration/design_audit.py) | Parts that touch nothing (earlier pass, MGS-16). |
| [visual_audit.py](../../../research/exploration/visual_audit.py) | Cycles close-ups (GPU) of the engine installation, exhaust, bays, wing root, aileron and flap linkages from below, tail linkages, tail wheel and main gear, aircraft only. |

## The master against the manual

| Area | HAN2365 manual | High-wing master | Verdict |
| --- | --- | --- | --- |
| Hinges | CA hinges, 4 per aileron, 3 per flap | 4 per aileron, 3 per flap, 3 per elevator half, 3 on the rudder | Matches |
| Horns | Aileron horns on the bottom face, M2 screws through a backplate; elevator horns on top; rudder horn on the left | Aileron and flap horns with three screws and an insert, below; one central elevator horn on top; rudder horn on the right | Matches, except the rudder side (design choice) |
| Wing pushrods | 100 mm M3 rod, metal clevis and retainer at the horn, ball link at the arm | Rigid rods with clevis, seal and lock at the horn | Matches |
| Elevator and rudder | Two elevator servos, rods in tubes, clevises | One elevator servo on a joined elevator, continuous rods in guides, clevises | Design difference; the rods did not move (repaired) |
| Wing fixing | Two panels on a 1.25 in aluminium tube; leading-edge dowels, wing-bolt plate and 1/4-20 nylon bolts | One-piece wing with two centre bolts and front and anchor dowels (the RHB plan's way); the master also carries a "Unión tubular" scene | Different, both valid |
| Main gear | Aluminium strap, four M4 screws into blind nuts | Strap on a ply plate with three blind nuts | Close |
| Tail wheel | Wire in the rudder, bracket under the stabiliser | Wire tail wheel steered by the rudder | Matches |
| Hatch | Top hatch on magnets, optional M3 screw | Removable front cover with magnet seats and magnets | Matches |
| Fuel | 450 cc tank, fill and overflow fittings in the fuselage side, filter in the feed | Larger tank for the GP123 (owner decision MGS-D3), fill and vent lines, filter, bulkhead fitting | Matches in kind |
| Engine and exhaust | No cowl; Pitts-style muffler | No cowl; the GP123 carries its own compact mufflers (V266 "123MF" L/R) with downpipes | Matches in kind |
| CG and throws | CG 115 mm behind the leading edge; throws in mm at the trailing edge | Flight data uses both ([evidence](2026-12-17-evidence.md)) | — |

## Findings and repairs

| # | Finding | Masters | Repair |
| --- | --- | --- | --- |
| 1 | The rigs turn the elevator and rudder servo arms, horns and clevises but leave the long continuous pushrods still: at full throw the clevises leave the rod by 6–12 mm and the elevator horn passes through it. The linkage geometry itself is sound (end distance changes under 0.5 mm). | All six (12 findings each) | [linkage_followers.py](../../../research/exploration/linkage_followers.py) drives each rod from its clevis tracks; the exporter applies it, and the shipped pack carries it. |
| 2 | The receiver battery, platform, strap and socket were raised 64 mm, but the socket's pins and sleeves were left behind inside the low wing's root rib (100 % and 94 % buried). | Low wing, both sweeps | `apply_repairs` (interior) sets each to its socket's height. |
| 3 | The upper-wing copy left 74 boolean cutters and drilling helpers ("Útil", "UTIL") visible, exported as solid boxes. | Biplane | Added to the biplane's drop list. |
| 4 | The wing covering (`Ala_fija`) was filed as structure because those masters' film materials lack the covering keywords. | Low wing, sweeps, biplane | The exporter files it by name; [relabel_pack.py](../../../research/exploration/relabel_pack.py) fixes exported packs. |
| 6 | The upper wing's four-channel module is a placeholder box with its four connector sets (housing, plug, lock) drawn inside it (100 % buried for the flap connectors). | Biplane | `apply_repairs` (interior `move`) puts them 21 mm aft, plugged in at the module's rear face; the re-audit finds no new contact. |
| 5 | Names: the GP123 mufflers read "123MFL chamber compact formed"; upper-wing parts read "BIP …"; the wing covering read "Wing panel". | All | Glossary rules: "Muffler chamber (right)", "…, upper wing (left)", "Wing covering". |

Checked and left as designed: control-surface films modelled as closed skins around their ribs; fuel inside the tank and lines; contacts, pins and screws seated in their housings; the low wings' retract spindles inside their actuators. No crank-sweep collision in any master. An earlier reading of the parts list suggested the airframe's GP123 had no mufflers; the exhaust close-up shows its own compact mufflers, so nothing was transplanted from the engine file.

## Visual pass with three reviewers

About 100 Cycles renders on the Windows workstation ([visual_audit.py](../../../research/exploration/visual_audit.py): eight covered and four bare orbit views of each version, close-ups of every assembly, isolated internal views; bare views turn the film transparent) were reviewed from three perspectives (structure and woodwork, mechanics and systems, visual consistency across versions) against the plan drawings, the plan package's build photos and the original manual. Every finding was checked against the renders and the part geometry before acting.

| Finding | Verdict |
| --- | --- |
| Ailerons, flaps and elevator halves are ladders of ribs; the plan and the wing photo brace them with a Warren truss of diagonals | **Repaired**: [airframe_additions.py](../../../research/exploration/airframe_additions.py) `control_trusses` adds one 1/8 in diagonal per bay, flush with the ribs, following the taper, moving with the surface (28 on the high wing). The rudder is near-solid wood and stays as drawn. |
| The rear half formers were labelled "Former 1 · 2" to "· 5" | **Repaired**: "Former 6" and "Former 7", left and right. |
| Servo arms collinear with their pushrods (toggle) | Rejected: the arms hang from a spanwise output shaft, at 90° to the chordwise rod (part boxes). |
| No tail-wheel bracket | Rejected: the wire pivots in a nylon bushing at the tail post. |
| No stabiliser saddle | Rejected: "Stabilizer lower seat". |
| No D-tube on the outer panels | Rejected: the renders show the master; the sheeting is added at export. |
| Forward-sweep inner panel a wedge | Rejected: every rib keeps its 287 mm chord and the leading edge moves 73 mm forward over the half-span (4.7°); the wedge is where the red film ends. |
| Retract wheels may not fit the wing | Rejected: audited stowed (frame 100), no new contact. |
| Eight rings above the biplane's upper wing | A render-tool artefact: the copied receiver doublers the repairs drop keep a render-visibility driver; the exports never contain them. The tool now clears those drivers. |

Left as the designer's choices: the crystal-clear red film, square tips, the oval fuel window, the 11 mm wing-mount plate, the dense-rib wing in place of the plan's geodetic bracing, the decals, loose plug leads.

**Former owner questions, answered 18 December 2026** (design, not defects):

- **Biplane struts.** The question was whether a single sculpted interplane post per side is enough, when a full-size biplane uses strut pairs with flying wires.
  - Each interplane part is a streamlined I-strut bolted to both wings at two points, front and rear, so it ties both spars.
  - The cabane has front and rear legs per side and an aluminium diagonal.
  - Sport RC biplanes commonly fly I- or N-struts without load-carrying wires, and each Mega Stick wing is a complete cantilever wing in its own right. Kept as designed.
  - Repair: the English labels of the cabane, strut and fittings, which were half Spanish and wrongly marked "upper wing", now come from the glossary (`BETWEEN_WINGS`, 2026-12-18 vocabulary).
- **Glider spars.** The glider is not on standard spars.
  - Its V272 revision adds a carbon through-tube: 30.9 mm outside diameter, 1.65 mm wall, 1,018 mm long, at 130 mm chord between the main and rear spars, in 33.2 mm coaxial sleeves.
  - It also adds segmented spar webs on the extension.
  - Estimate: elliptic loading; spruce caps 11.4 × 3.2 mm at 35 MPa; carbon at 600 MPa; sheeting and skin ignored.

    | Section | Carries |
    | --- | --- |
    | Carbon tube, at the glider's root (31.8 N·m per g) | About 20 g |
    | Glider spars at the tube's end (12.1 N·m per g) | 6.9 g |
    | High wing's spars alone, at its root | 4.2 g |

    The glider wing is therefore at least as strong as the high wing's. The flight model has no structural-failure law, so this affects only realism and the explorer.
- **Glider tail.** This is the real compromise: the stock tail on a 3.07 m, 1.31 m² wing.

  | Tail volume | Glider | High wing | Usual range |
  | --- | --- | --- | --- |
  | Horizontal | 0.28 | 0.42 | 0.35–0.5 |
  | Vertical | 0.015 | 0.034 | 0.02–0.04 |

  - The flight model uses the real areas and arms. The glider stays statically stable: static margin about 14 % (Cmα −0.71, CLα 5.19 at the 20 m/s trim), and Cnβ positive but about half the high wing's.
  - It flies with weaker yaw tracking and more adverse yaw (Cnp −0.059, the measured exception in the [variant record](2026-12-18-variants.md)), as an under-tailed long-wing conversion does. Kept as designed.
  - A builder after crisper tracking would enlarge the fin about 1.6× (vertical tail volume 0.025).

## Propeller clearance

Propeller tips against the ground line, drawn 590 mm propeller and drawn gear:

| Master | Three-point | Datum level (tail up on the takeoff roll) | With MGS-D3 (+70 mm gear, 26 in propeller, about −35 mm radius) |
| --- | ---: | ---: | ---: |
| High wing, glider (strap gear) | +39 mm | −16 mm | about +18 mm |
| Low wing, both sweeps, biplane (wing-mounted retracts) | +40 mm | −39 mm | about −4 mm: still a strike |

The flying Low tier carries MGS-D3; the explorer shows the drawn geometry. **The retract variants (low wing, sweeps, biplane) need longer retract legs (or a smaller propeller) before they fly**: this is an input to their MGS-16 data, not a change to the high wing. Whether the flight model's contact set includes the propeller arc is checked with the next `mega_stick.json` regeneration.

## Open

- The rudder horn side, the single elevator servo, the one-piece wing and the three gear bolts differ from the ARF; they are the drawing's design choices, not defects.
- Re-audit after the repairs: on the low wing the battery connector no longer meets the root rib (110 → 108 pairs, the rest as designed); on the biplane no helper geometry is left and the module connectors are clear (956 → 750 pairs: 508 are parts inside the upper wing's covering skin, the rest are the low wing's designed nests and the strut screws in their struts and shoes).
