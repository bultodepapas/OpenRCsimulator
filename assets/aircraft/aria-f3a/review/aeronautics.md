# Aria 27 • Aeronautical review of the original model

29 December 2026 · Revision A before redesign

**Keep the biplane proportions and propeller spacing. Rework the drive, moving joints and service openings before treating the cutaway as an assembly.** Several faults remain invisible in a clean exterior render. In particular, a rudder horn passes through the fuselage at 10°, the motor shaft ends inside the stator, and both gear braces end in free space.

## Evidence and method

I inspected `Aria-27.blend` in Blender 5.2.2 LTS, layer `01   Complete`, SHA-256 `c05763b6846fb4f66c53727933a5093596230089e2ef934f142e57c069102a16`. File and line numbers refer to the original generator snapshot in `tmp/aria2/baseline/blender/`. Coordinates below are millimetres, X to starboard, station aft of the spinner tip, Z up. The local read-only probe `tmp/aria2/aero/probe.py` transforms evaluated mesh triangles into that frame. It tests named surface pairs directly with Blender's BVH, rotates copies around the saved local hinge axes, and samples straight extraction paths. A hit count measures triangle pairs, never penetration depth. A missed pair can still mean complete containment. Pose samples bracket collisions without certifying continuous clearance.

I examined the supplied `profile`, `right`, `front`, `aft`, `plan`, `belly`, `portrait`, `rear`, `open`, `drive`, `transmission`, `radio`, `gear`, `installation`, `servo`, `wing`, `tail` and `nose` views. The underside view is oblique. The side and end views show a deep fuselage, positive stagger, uncanted tailplane and wide gear track. The exposed views reveal plausible equipment placement but hide some interference by excluding entire collections. The [Glacial gallery](https://rc-composit.com/product/glacial-f3a-biplan/) and [photo index](../photos.csv) show separate wing and tail parts, large service openings and reinforced attachment points. See grid thumbnails 32–41 and 43–61, numbered from zero in the contact sheets. I used these as construction references only.

## Dimensions worth retaining

I integrated the full chords in `design.json` lines 8–12 and `wings.py` lines 11–29 with 24,000 midpoint strips per half-span. This includes centre sections and rounded tips. Moving area runs from hinge to trailing edge over each actual moving span, ignoring bevels and gaps. The mean aerodynamic chord (MAC) is the integral of chord squared divided by area. Quarter-chord stations are area weighted.

| Surface | Span | Root chord | Area, dm² | MAC | Quarter chord station | Moving area, dm² | Moving fraction |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Upper | 1,760 | 306 | 43.25 | 251.0 | 550.2 | 10.90 | 25.2% |
| Lower | 1,696 | 296 | 40.63 | 244.4 | 700.4 | 9.88 | 24.3% |
| Horizontal tail | 852 | 296 | 20.49 | 245.5 | 1,629.1 | 7.41 | 36.2% |

- The two wings total **83.87 dm²** before rounding. The 157 mm upper leading-edge advance and 271 mm centre-plane gap equal 0.634 and 1.094 times the combined 247.8 mm MAC. The straight leading edges sweep back 8.75° and 8.31°. The symmetric sections share zero geometric incidence, twist and dihedral. The upper and lower aspect ratios calculated separately are 7.16 and 7.08.
- Tail area is 24.4% of wing area. From the combined quarter chord at station 622.9 to the tail quarter chord, the arm is 1,006.2 mm. The geometric horizontal tail volume proxy is 0.99 using that arm and the combined MAC. Vertical projected mesh areas are about 4.98 dm² for the fixed fin and 5.59 dm² for the rudder, including the portion buried in the body. The word “balanced” in `markings.py` line 1 lacks a visible aerodynamic balance ahead of the station 1,830 hinge. The rudder starts at 1,830.4. No mass balance is documented.
- The [Glacial LT manufacturer](https://rc-composit.com/product/glacial-f3a-biplan/) gives a 1,740 mm span and 2,000 mm length. Aria measures 1,760 by 1,994. The [Proteus WC supplier](https://mach44aero.co.uk/product/hui-yang-proteus-wc-f3a/) lists 87 dm² of wing and 16.8 dm² of horizontal tail. Aria has a larger nominal tail fraction. Published area conventions may differ. Neither aircraft supplies Aria's CG or control settings.
- The root hinge lines fall at 71.6%, 72.0% and 62.2% chord. Local X follows each swept hinge. The nominal 17.5 mm servo lever acts on about 26.82, 26.74 and 26.10 mm of vertical horn offset. At neutral, projecting motion along the pushrod gives approximately 0.65, 0.66 and 0.68 radians of surface motion per servo radian. The rudder's 38 and 42 mm levers give about 0.90 by the same first-order argument. These are leverage estimates. At a 20° pose the horn pins would travel about 9.1–9.3 mm while the neutral links stay still. The saved rig deliberately lacks a linkage solver.
- The two 279.4 mm rotor radii centre at stations 44 and 92 on the same Y axis. The blade envelopes end at 55.73 and start at 80.69, giving at least 24.96 mm axial separation under rigid rotation. The opposing blade twists and open belt versus external gear pair are coherent. Nominal reductions match at 62/16 = 21.7/5.6 = 3.875, assuming the model pulley radii represent pitch radii. The 4 mm inner shaft radius and 4.2 mm outer shaft bore radius give 0.2 mm nominal radial clearance. The [Adverrun drive manual, pages 2–3](https://www.adverrun.com/manual_v2.pdf) documents the architecture and 22×20 / 22×22 examples. Aria's exact transmission is an estimate.
- The 600 mm track and 1,400 mm wheelbase use main centres at station 450, Z −364 and a tail centre at 1,850, Z −139.5. Radii 33 and 14.5 give a common tangent at 9.858° nose up, consistent with `build.py` lines 78–80. At each blade vertex I used its maximum downward rotation, then projected onto the ground normal about the main axle. Minimum front/rear gaps are **185.8/177.6 mm parked**, **117.6/117.6 mm level** and **45.8/54.1 mm at 10° nose down**. The last is a sensitivity check. The right pant clears by 16.7 mm parked and its tyre has no direct pant intersection. No allowance for deflection, grass, bumps, roll or compression is included.

## Findings and acceptance checks

P1 identifies contradictions in the depicted mechanism or assembly. P2 identifies installation, access or representation gaps. All tests below apply to the reopened replacement model. Retain documented bonding overlaps only at their intended interfaces.

### A01 · P1 · Motor torque path and phase leads

`drive.py` lines 180–196 and 260–288, `drive` and `transmission`. The `Input | layshaft` ends at station 241. The `Motor | rear cap` begins at 266.5 and the retainer at 269. There is no shaft across the 25.5 mm gap to the cap. The cap instead intersects the stator over 266.5–269 and cuts through phases A, B and C. A bell coupled to this cap cannot turn independently of the wiring. Carry the shaft into the rotor hub, shorten the stack and route phases from a stationary pedestal around the bell. Test axial engagement and positive running gaps to the stator, wires and bed throughout a revolution.

### A02 · P1 · Reduction clearance

`drive.py` lines 152–196. The two `flanged pulley` radii add to 31.3 mm across 31.2 mm shaft spacing. The evaluated flanges intersect in 36 triangle pairs. The illustrative helical teeth also give 14–26 pairs in nine coupled samples over one 22.5° input tooth pitch. Contact alone cannot establish correct gear meshing. Reduce flange overhang while preserving belt guidance, relieve and phase the teeth, then repeat a coupled sweep. Require separation at the flanges and inspect tooth sections for overlap and backlash. Keep timing, efficiency and load capacity unverified until pitch geometry and tension are specified.

### A03 · P1 · Useful throw is limited by the horns

`markings.py` lines 59–103 and `wings.py` lines 243–254, `tail` and `servo`. Outer horizontal control skins clear their adjacent fixed skins, closeouts, body and neutral rudder at 0° and ±10°, 15°, 20°, 25° and 30° on both sides. Yet `Control horn.002` and `.005` cross their respective `Tail • D-box` at +22° about local X, clear at +21°. The rudder skin clears ±23° and hits the shell and fin at ±24°. More critically, `Rudder horn.001` hits `Shell R` at +10° and its mate hits `Shell L` at −10°. Shift the swept inner horn edges aft, recess the fixed surfaces locally or revise the bevels. Preserve the intended lever arms. Declare a pose range and sweep both signs with horns, pins, adjacent controls and moving links represented, refining the first contact to below 1°.

### A04 · P1 · Fixed and moving structure share volume

`wings.py` lines 75–117 and 120–197, `markings.py` lines 59–61. Moving internals start at absolute X 46, 46 and 21 while the skins start at 92, 91 and 34. At neutral and +10°, +20° and +30°, `Shear web.018`, `.023` and `.028` intersect `Inboard closeout.003`, `.004` and `.005` respectively. A vertex of `upper • core rib.059` is inside the fixed closeout with zero surface hits and one ray exit. The paired 9 mm hinge leaves have centres only 8 mm apart. Each rigid `Rudder hinge` crosses both shear webs. Start moving trusses inside their own spans, separate the leaves around real pins and divide the rudder fittings by parent. Check both intersection and containment across the declared sweep, allowing only the intended pin interfaces.

### A05 · P1 · The upper wing traps the hatch and blocks a straight battery lift

`body.py` lines 103–131 and 138–152, `wings.py` lines 189–190, `systems.py` lines 42–119. In `installation` the upper joiner appears suspended because skins and wings are hidden. In the complete file, `Root socket.003` intersects the removable `Petrol blue canopy R` but no fixed shell or former directly. The solid socket and solid `Joiner sleeve.003` occupy the same axis over X 46–93.8. The canopy crosses `Upper • D-box.001` at every sampled lift from 0 through 40 mm. With the hatch and straps ignored, raising the right pack 150 mm crosses the socket, sleeve and D-box. This rules out that straight path only. Give the carry-through a fixed saddle tied to the frames, bore the sockets and provide a separate lid or sliding extraction route. Demonstrate a complete removal sequence with the wing retention state defined and both packs, plugs and clearances included.

### A06 · P1 · Solid structure blocks several cable routes

`systems.py` lines 146–151, 219–229 and 243–305, `body.py` lines 119–131, `wings.py` lines 214–215. All three `Motor phase` leads pierce the solid `Motor mount plate` and `Firewall web`. The upper and lower right aileron sleeves pierce their root sockets and joiners. The upper PWM lead starts on the joiner centreline. Each `Braided rudder cable` intersects the shell under its apparent fairlead, with 62 triangle pairs per side. Carry wiring clear of spars and through lined openings. Cut through the underlying shells at both fairleads. Retest direct cable versus structure pairs, including fairlead alignment through rudder motion.

### A07 · P2 · Servo covers conceal occupied bays

`wings.py` lines 127–178 and 200–245, `wing` and `servo`. Upper and lower right servo cases span X 390.5–421.5 across ribs at 412. The right tail servo spans 102.5–133.5 across the rib at 109 and intersects `Shear web.026`. All three cases intersect the continuous D-box skins. Preserve the main spar, place the cases between ribs, frame the openings and provide a genuine arm slot. Test case removal, full arm sweep, horn clearance and the continuity of the adjacent spar.

### A08 · P2 · Cooling is represented at the mouth only

`body.py` lines 56–100 and 153–162, `nose` and `drive`. The grilles are solid capped lofts. At X 53, Z −29, a ray aft meets `Cooling grille.001` at station 173 and the continuous `Engine cover R` at 188.3. No dedicated discharge route is shown. Open the throat through the cowl and identify a discharge path past the motor and controller, or identify the scoops as cosmetic. Retest open cross-sections along the path. Airflow and component temperatures require separate evidence.

### A09 · P1 · Gear braces end in space and bearing bores conflict

`body.py` lines 115–118 and 132–136, `gear.py` lines 30–54, 94–100 and 192–222. Each `Gear compression post` contacts only its lower attachment angle. The closest sampled upper rim vertices are about 5.52 mm below their `Sled tenon` targets. The gear pad itself connects to F01 and shell, so the defect is local to the brace path. Main and tail axle radii of 2.50 and 1.15 exceed the modeled bearing bores of 2.40 and 1.055. Land each post in a gusset tied to a frame. Separate captive stationary axle support from rotating wheel geometry. Require both end contacts for each post, a section through the retention stack and free rotation with positive running clearance.

### A10 · P2 · The fin and rudder are solid around internal ribs

`markings.py` lines 33–55 and 68–103. The closed outer lofts enclose approximately 1,420 and 1,006 cm³ respectively. `Fixed fin rib.001` and `Rudder rib.003` have zero direct triangle hits with their own outer lofts but each sampled vertex ray exits once. The `open` view hides these solids. Add a returned inner skin and local attachment lands, or explicitly classify the outer volumes as visual envelopes. Verify by sections through ribs and hinge post. These enclosed volumes give no material mass.

## Limits on interpretation

The original `audit.py` lines 79–113 merges intersecting components and skips pairs already connected indirectly. Its one component across 1,725 meshes and zero flagged mesh defects can coexist with every fault above. Retain those mesh checks and add named required contacts, forbidden intersections, containment checks and motion tests. A bearing with a running clearance can legitimately form a separate component.

The two 131 × 45 × 43 mm pack bodies at station 608 agree with the [Gens ace reference](https://gensace.de/products/gea50005s30). The series jumper, two restraints, isolated radio supply and perpendicular aerials are legible in `radio` and `installation`. Series arithmetic gives 37 V nominal, 5 Ah and 185 Wh. The reference packs alone would weigh about 1.024 kg. The [JETI reference](https://shop.jetiusa.com/Jeti-Spin-Pro-99-Opto-Brushless-ESC-with-Telemetry-p/jetispin-99o.htm) lists 99/109 A continuous/maximum. The [Adverrun manual, page 2](https://www.adverrun.com/manual_v2.pdf) reports 105 and 120 A with different motors using that nominal propeller pairing. Those comparison points leave electrical margin unresolved. Aria has no measured motor, current trace, propeller map or cooling data.

An area-weighted quarter chord cannot establish the neutral point. [NACA Report 445](https://ntrs.nasa.gov/citations/19930091519) identifies stagger, gap, decalage and other influences on biplane load sharing. Before drawing handling conclusions, obtain a complete mass and inertia inventory, CG range, lift sharing, tail downwash, section and control data, servo loads and measured propeller thrust and torque versus operating point. The review establishes geometry only. It provides no flight, structural, competition, fabrication or safety approval.
