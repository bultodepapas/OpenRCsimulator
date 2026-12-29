# Aria 27 · Second mechanical and flight-geometry review

29 December 2026 · Delivered revision B · Blender 5.2.2 LTS

SHA-256 `f13cb6a34b2bf3df09d565221b10f82ad5cf6f1b40f168cefd2e2b84d7d1da2a`

**Keep the external proportions and stance. Correct the thrust bearing, servo mounting, root penetrations, control joints and blind air inlets before presenting the cutaway as a working installation.** The B repairs to the shaft length, phase routing, battery access and moving surfaces are worthwhile. Several selected pairs now clear while surrounding hardware occupies the same space.

## Basis and limits

The independent probe opened the hash-checked B file with auto-execution disabled and evaluated 1,936 aircraft meshes and 1,057,282 triangles. Measurements below use world matrices, X right, S aft of the spinner tip and Z up, all in mm. Line numbers identify the **frozen B generator** in `tmp/aria3/baseline/blender`. The local probe was `tmp/aria3/aero/probe.py`. I compared triangle intersections, section intervals and transformed pivots at neutral and both signs of 10°, 20°, 25° and 30°. A section lists the alternating entry and exit coordinates of a line through the closed mesh. This catches parts buried completely inside another part. I treated intended bonds, compressed seals, bearing lands and screw seats separately from hard interference across moving interfaces.

I inspected all 24 B images. The overall views were `portrait`, `open`, `rear`, `profile`, `right`, `plan`, `belly`, `front` and `aft`. I opened the detail views `nose`, `drive`, `transmission`, `gear`, `installation`, `radio`, `service`, `exchange`, `servo`, `servobay`, `wing`, `sockets`, `register`, `tail` and `deflection`. I compared seven reference sheets with the [photo index](../../photos.csv). Glacial 02, 30–31, 34–39 and 49–56 show separate components, attachment plates, the gear seat, equipment access and attachment work. Glacial 08–10, Proteus 57, Sensation 58–59 and Evolaris 60–62 support the planform, deep shell and pronounced stagger as credible visual choices. Their photographs cannot establish Aria's tolerances or trim.

## P1 · Correct first

### E01 · Separate the rotating thrust parts from the gearbox

`drive.py` 202–220, 258–266, 285–308 · `transmission`, `drive`

At X12.03 Z0.002 the **rotating** `Outer | thrust race` occupies S124.30–126.70. The **fixed** `Forward | Output race` occupies S125–133. That is 1.70 of hard overlap. The fixed dust seal at S124.70–125.30 is **entirely inside** the rotating race, including all its vertices between radii 10.10 and 13.00. A surface-pair test alone misses the buried seal. At X5.62 Z−31.11 the fixed pedestal also occupies S187–216 against the aft input bearing at S181–189. This second conflict is between fixed proxies, but leaves no distinct bearing pocket.

All four nominal shaft radii equal their race bore radii. At a 48-sided bore the flat is inside its nominal radius by 0.020 at R9.5, 0.009 at R4 and 0.007 at R3.5. These small intersections differ materially from the 1.70 thrust overlap. The two concentric outputs each have one visible housing bearing and an 87.1-long common run without a depicted intershaft bearing. The R4 front shaft clears the outer spindle's R4.2 bore by at least 0.191 radially. The model leaves the second support and axial restraint ambiguous.

Give each moving journal its own land, relieve the pedestal and place thrust and retaining shoulders beside the bearing. Show how the concentric outputs support one another. **Accept** positive radial and axial hard clearances throughout a coupled turn, including shaft shoulders, inner sleeves, dust covers, collars, plate and nose former. Explicitly name soft sliding contacts. Check axial sections at several radii and containment in both directions.

### E02 · Mount the six panel servos and give their leads a passage

`wings.py` 154–173, 266–320 · `servobay`, `servo`, `wing`

Every 24-wide case misses its two bearers by 0.75 inboard and 6.75 outboard. The hatch screws meet inserts, but there are no lugs bridging these gaps. The four aileron bays even retain solid `Servo entry` cutter objects. No rib uses those cutters at their stations, so `studio.py` 293–310 never removes them. Every `PWM lead` crosses its inboard bearer. At X−363.46 S578.97 the upper left lead occupies Z158.923–161.654, bearer Z151.548–160.548 and stray cutter Z157.519–163.063. The cable disappears inside the cutter. All six output splines also touch the cover seals. Treat a small rubber wipe separately from a rigid obstruction.

Add releasable ears or a cradle with a reaction path into the framed opening, bore the bearers and discard unused cutters. **Accept** six cases retained after removing the wires, arms and cosmetic covers from the connectivity test. Require no lead-to-bearer hits or leftover cutters. Recheck the disconnected case and its mounting hardware through extraction.

### E03 · Repair the carry-through and the paths through the carbon tapes

`body.py` 116–158, 183–186 · `wings.py` 134–173, 206–223 · `systems.py` 249–273 · `open`, `sockets`, `register`

All six `Joiner sleeve` surfaces intersect only their short `Joiner landing`. The cutter exceeds the sleeve radius by 0.05. A bond line could bridge that, but no bond or saddle connects the sleeve to the web in the depicted load path. Conversely the root socket is larger than that same clearance cutter and cuts through ribs and webs. At S517.53 Z175.20 the right root rib occupies X60.90–63.10 and former F01 X61.08–71.83. The fixed shoulder needs to be distinct from the removable panel. The register illustration hides the shell and translates selected parts. It cannot demonstrate removal.

On both sides, fixed carbon tapes pass straight through lower and tail joiners and signal routes. On the right, X69.66–73.80 of tape lies inside the solid lower rod at S684.99 Z−107.947. At S1597.972 Z27.920 the tape occupies X28.84–32.98 inside the tail rod. At S720 Z−107.77 and S1625 Z29.17 the tape also crosses the lower and elevator sleeves. All six incidence collars intersect the shell. A bonded collar there is plausible if it stays with the body.

Route tapes around the entire group of ports. Give each sleeve a bonded support and distinguish fixed receivers from sliding parts. **Accept** a path from each sleeve into its own structure with the through-rod hidden, clear bores including the tapes, and a staged release and refit with connectors, shear keys, root ribs and shell present. Exclude declared bonds only where the parts remain together.

### E04 · Cut working hinge pockets

`wings.py` 57–82, 251–263 · `markings.py` 70–74 · `wing`, `tail`, `deflection`

Every one of 48 horizontal barrels intersected **both** its D-box and moving skin at all nine poses. All 24 stationary dowels intersect the moving noses at neutral. At X−179.25 Z164.12 the pin spans S652.260–655.457 and contains the moving nose wall at S654.236–654.999. The R1.62 dowel also exceeds the R1.60 barrel bore. Each of five fixed rudder spools intersects the moving rudder and leaf. At X0.11 Z−36.15 the spool spans S1828.014–1831.986 through nose skin S1830.475–1831.578.

Relieve skins around the swept hinge envelope, use through-bores and allow each leaf to bond only on its own side. **Accept** a sweep of all hardware and skins against opposite owners in both directions. Include independent elevator and rudder combinations. Keep pin and web support after cutting.

### E05 · Open the inside of the cheek ducts

`body.py` 101–114, 187–192 · `sections.py` opening rays · `nose`, `service`, `belly`

Both visible mouths lead to blind pockets. At S220 Z−29 the right cover has a clear port, but the duct still occupies X58.808–59.688 and X66.517–70.018. Its return wall closes the inboard route and both skins meet at S283. The existing ray tests only the cover. All six exhaust centre rays clear the belly shell.

Cut a matched throat in the inboard wall while preserving the outer fairing. **Accept** a connected open passage from each lip past the vanes into the installed bay, including the return wall, plus open discharge paths. Cross-sections establish geometry only. Cooling capacity and motor or controller temperatures remain unknown.

## P2 · Resolve or label the approximation

### E06 · Close the linkages without stretching steel

`wings.py` 315–335 · `systems.py` 339–374 · `studio.py` 313–329 · `servo`, `radio`, `deflection`

Measured distances between the ball and track pivots agree on both sides. Reaching the target with a stretched rod conceals the following changes.

| Link | Neutral | +30° | −30° | Effective horn arm at neutral | Crank angles for rigid length at +30° and −30° |
| --- | ---: | ---: | ---: | ---: | ---: |
| Upper | 66.715 | 65.709 | 67.308 | 26.91 | +50.93°, −49.15° |
| Lower | 66.676 | 65.676 | 67.258 | 26.84 | +50.75°, −48.94° |
| Elevator | 45.989 | 45.383 | 46.354 | 25.21 | +46.39°, −45.43° |

For a unit axial link force, the moment arm is the projection of the cross product of the hinge-to-ball vector and link direction onto the hinge axis. The 17.50 crank gives ideal neutral output-to-input torque ratios 1.54, 1.53 and 1.44. I solved for the crank angle that preserves each neutral distance in its rotation plane. The current upper driver reaches only ±46.20°. The 38/42 rudder levers keep the two cable paths closer. The sum of front and rear distances on each side, excluding the constant guide, changes by +0.308 and −0.124 at +30°, then swaps at −30°. The split guide is a useful improvement. Those numbers alone cannot determine tension.

**Accept** fixed rod lengths through the intended display range, monotonic rotation and clear boots, sleeves, pivots and locknuts after changing crank motion. Preserve the sliding guide path. Keep cable compliance explicit. No hinge moments, servo ratings under load, backlash, preload or usable flight throws have been demonstrated.

### E07 · Show a seat under the gear and a real caster pivot

`gear.py` 76–115, 186–235 · `body.py` 159–163 · `gear`, `installation`, `tail`

The bolts reach the pads and each brace connects an angle to a tenon. But at X−24.12 S525.17 the **whole** saddle thickness Z−160.50 to −153.50 lies inside the carbon leaf Z−160.89 to −153.37. The shell, isolator and pad also overlap that leaf. In the tail at X1.1 S1826.4 the moving crown reaches Z−110.5 inside the fixed collar ending at −111.5. Both are solid at the swivel axis. This is distinct from the small deliberate wheel thrust-seal compressions.

Separate the root stack into shaped seat, spring and clamp. Give the caster a pin and bored support. **Accept** sections through bolt and off-bolt positions, support to the fuselage without relying on incidental shell crossings, and full wheel and caster rotation against the fixed spats, fork and spring. Recheck tyre tangency and stance.

## Measurements to preserve

- **Drive.** At +30° front the evaluated rear and motor turns are −30° and +116.25°. The open belt and external 62/16 gear pair give the expected signs. At radius 208, chord angles of 21.24° and 23.15° recover 20 and 22 inches of helical pitch with opposite hands. The two blade station envelopes leave at least 24.96 axial space. The upper spacers clear the full wheel tip cylinder by at least 0.72. Pulley flanges clear by 0.30. Nine transverse slices across S138–151 at 37 coupled phases over one pinion pitch gave nearest profile distances of 0.127–0.170. This is unloaded profile space. The fixed belt, nominal pitch radii and ideal drivers do not establish loaded tooth engagement, belt tension or equal reaction torque. The repaired input shaft reaches the cap and retainer. The winding vertices remain inside R20.88 against a bell bore with minimum flat radius 21.23. Keep the fixed phase leads below the bell.
- **Ground.** Solving for a common supporting plane of the evaluated tyre vertices gives 9.857° nose up. At every blade vertex replace Z with the negative swept radius and project onto that plane. Front and rear minima are 185.75 and 177.52, then 117.60 each at level attitude and 45.74 and 54.07 at 10° nose down about the mains. The parked left pant clears by 16.65. These are rigid, level-ground cases without compression, roll, roughness or bending.
- **Planform.** Integrating 32,000 strips per half-span from `design.json` and `wings.py` 21–29 including centre sections gives 43.25 and 40.63 dm², 83.87 combined before rounding. Gap and stagger are 271 and 157 against a combined mean aerodynamic chord of 247.79. The two area-weighted quarter chords combine at S622.94. The horizontal tail has 20.49 dm² and a geometric quarter-chord arm of 1,006.19. Ailerons occupy roughly 25.2% and 24.3% of their respective panels, elevators 36.2% of the tail using the hinge line. The deep shell, side area, biplane interference and propeller wake prevent inferring trim or stability from these proportions alone.

I did not test a full teardown, every collision pair, continuous multiaxis motion, structural strength, mass balance, electrical loading, aerodynamic response, pilot acceptance or competition compliance. The checks above apply only to B. Repeat them on the actual replacement file and report its own hash.
