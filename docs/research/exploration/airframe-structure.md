# Mega Stick airframe structure against the RHB Ultra Stick plan

Date: 2026-12-17. Scope: the high-wing master (`Ultra_Stick_Lite_V249_Ala_Alta.blend`) and its exploration pack, read against the owner-supplied RHB Designs Ultra Stick 120 Light plan package that the Mega Stick is drawn from. The package stays local only; its inventory and CAD audit are in [new-files CAD inspection](../ugly-stik-new-files-cad.md). This note owns the structural comparison and the repairs it led to; the explorer itself is in the [exploration plan](../../plans/aircraft-exploration-mode.md).

## The plan's construction

Text and leaders extracted from the two plan DXFs (`DXF Plans/`, inches, all on layer 0) with ezdxf 1.4.4:

| Area | Plan |
| --- | --- |
| Wing ribs | 1/8 in balsa ribs 1-A (12) and 1-B (8), 1/8 in ply centre ribs 1-C (2); 1/16 x 3/8 in cap strip on every rib |
| Wing spars | 1/4 x 1/2 in spruce main spar with a spar doubler, 1/4 x 1/4 in spruce secondary spars; 1/16 in vertical-grain shear webs, 1/8 in ply web at the centre |
| Wing skin | 1/16 in sheeting from the leading edge back to the spar ("D Tube Sheeting Extends"); solid sheet centre section, top and bottom; geodetic bracing held short of the rib line |
| Wing edges and fittings | 1/2 in balsa leading edge, 1/2 x 1/2 in trailing edge; 3/8 in balsa tips; hardwood servo rails; hardwood dowel at the leading edge; 1/8 in ply wing-bolt plate |
| Fuselage | Lite-ply sides with 1/8 in lite-ply doublers and balsa stringers; formers F1 to F6 (F1 1/4 in ply); balsa triangle stock on four sides of the firewall; ply gussets |
| Wing mount and tail | 1/4 in ply wing mount with T-nuts and 1/4 in bolts; 1/8 in ply stab saddle; fin slotted through the fuselage top; balsa tail post |
| Gear | 1/8 or 3/16 in hard aluminium strap (or glass or carbon) |

## The master against the plan

| Area | Master | Verdict |
| --- | --- | --- |
| Ribs and caps | 3.7 mm lite-ply ribs, 286 mm fixed chord, constant section (no taper, washout or dihedral); 2.4 mm balsa cap strips, as wide as the rib, flush with the covering | Matches in kind; the caps are narrower than the plan's 3/8 in strip. Kept. |
| Spars | Main spar at 81 mm chord and rear spar at 250 mm, each with spruce caps, vertical-grain webs in every bay and a capping strip | Matches; two webbed spars where the plan has one main spar and light secondaries. |
| D-tube | Every bay open from the leading-edge strip to the spar | **Missing.** Added (below). |
| Centre sheeting | Root bay holds the receiver doublers and hatches | Not added: sheeting would cover the hatches. |
| Firewall | Named "sin perforaciones" (no holes), but rays along each M6 bolt, the fuel bulkhead fitting and the throttle sleeve pass through clean holes; through-bolts, backing plate, washers and nuts behind it | Matches a bolted mount; only the name is stale. Triangle stock was added earlier. |
| Wing mount, tail, gear | Ply mount plate and doubler, two centre bolts, front and anchor dowels; built-up stab with diagonals; fin tongue in a fuselage slot; strap gear on a ply plate with blind nuts | Matches. |

Two orientation checks while reading the source names. The master's `Der`/`Izq` and `Estribor`/`Babor` names sit on the pilot's left/right respectively, the opposite of their meaning; the geometry is not mirrored. All three propeller blades advance toward the nose when turned clockwise seen from behind (correlation 0.83 to 0.95), so the propeller is a normal right-hand tractor propeller and the explorer turns it that way. Pack labels take their side from geometry and stay correct.

## Repair: D-tube sheeting

[airframe_additions.py](../../../research/exploration/airframe_additions.py) adds one balsa sheet per wing panel and face, lofted through the measured cap profile of each fixed rib (14 stations), from the leading-edge strip's rear face to the main spar's front face and from the root face to the terminal rib. The sheet is as thick as the caps less 0.15 mm (2.28 mm on the high wing). Each rib's cap strip is trimmed back to the spar, as under real sheeting. The master's covering is drawn sagging up to 1 mm between ribs; over the sheet it is laid on the sheet instead, fading back to the drawn sag over 8 mm behind the spar. A test on the master found only face contacts with the ribs, the leading-edge strip, the spar caps and the trimmed caps; renders with the covering show no sheet through the film.

## Naming

The P24 `Apoyo` parts are covering capping strips, not supports, and `Larguero1`/`Larguero2` are the main and rear spars; the F05 `Larguero` pair are fuselage longerons. [glossary.py](../../../research/exploration/glossary.py) `SOURCE_RULES` now names them (for example "Rib 2 cap strip, bottom", "Rear spar web, bay 3", "Fuselage longeron, top").
