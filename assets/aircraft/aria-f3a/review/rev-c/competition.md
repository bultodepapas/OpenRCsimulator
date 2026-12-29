# Aria 27 field assembly and competition review

29 December 2026 · Second inspection for revision C · Findings apply to revision B

**Decision.** Keep the basic aircraft and its attitude markings. I would release B as an appearance study only. The first stop in a pre-event build is fitting the panels. The root tubes line up, but intact fuselage walls run through the incidence keys. Even with the wings on, the pilot cannot check a positive hood lock or trace a solid reaction path from the six horizontal servos to the airframe. These faults are discoverable in the native geometry. A pilot endorsement, flight test and structural qualification remain outside this review.

## Record and method

I opened `Aria-27.blend` in Blender 5.2.2 LTS, build `d13f752e3b9c`, SHA-256 `f13cb6a34b2bf3df09d565221b10f82ad5cf6f1b40f168cefd2e2b84d7d1da2a`. The Complete layer had 1,936 aircraft meshes. Line numbers below refer to the frozen B generator in `tmp/aria3/baseline/blender/`. Numbers are millimetres in design axes, X starboard, S aft of the spinner tip and Z up. My priorities describe the credibility of this editable model. **P1** blocks a convincing assembly or control demonstration. **P2** affects service or adjustment. Suggested tolerances are visual acceptance targets.

I ran this independent local inspection on the working copy. It leaves the file unchanged and restores the hinge rotations in memory. The script and its console log are scratch evidence.

```sh
flock tmp/aria3/probe.lock .tools/blender-5.2.2-linux-x64/blender -b -t 1 \
  --factory-startup --disable-autoexec tmp/aria2/Aria-27.blend \
  --python-exit-code 1 -P tmp/aria3/pilot/probe.py
```

For reproduction on the B file, read evaluated vertices through each world matrix, multiply XYZ by (1000, −1000, 1000), triangulate and build a BVH per mesh. Test contacts after the translations below. For containment, count crossings to infinity in direction (0.842, 0.221, 0.713), advancing 0.002 after each hit. Odd counts put a point inside. Distances from sampled vertices to surfaces are estimates. For tool access, cast the centreline and 12 equally spaced parallel rays around each shaft, starting 1 mm off the head and extending 100 mm. Service-opening checks use 24 rays and 270 mm reach. These are sampled envelopes. Contact can represent a bond, compression or a seated fitting. Moving interfaces need their own test.

I examined all 24 views in the four supplied sheets, including port, starboard, nose-on, aft, plan, belly, both quarters, the exposed structure and the displaced root. I also opened the individual **Radio**, **Service**, **Exchange**, **Sockets**, **Servo**, **Servo bay**, **Gear**, **Deflection** and **Register** views, the four attitude PNGs and all seven reference grids. The [photo index](../../photos.csv) gives the source IDs. Glacial 02, 32–39, 41–44 and 49–56 show the difference between an exposed fitting, its backing, and a removable assembly. The segmented panels and contrasting underside on 08–10, 13–14, 30–31, and the silhouettes on 57–62 support the overall design direction. I used those as visual comparisons only.

## Findings in assembly order

### F01 · P1 · Wing and tail roots cannot slide home

**Register**, **Sockets**, **Exchange**. See `body.py` 147–158, 184–186, `wings.py` 9–12, 119–174 and `register.py` 15–33. Cast from X = 0 at the three incidence-key centres. The first shell hit on each side is at |X| = 77.322 for S619 Z164, 73.175 for S763 Z−107 and 28.418 for S1662 Z30. Root spines cross these axes at 61.191, 61.191 and 24.191. All six `Root key` and `Incidence collar` objects pierce the shell. Translating each starboard D-box and collar outboard by 0, 5, 15, 25 and 35 still hits the shell at 15. All three D-boxes clear it at 25. The illustration omits the obstructing skins.

At S685 and S1598 I found 20 and 7 vertices per side of `Longitudinal carbon tape` inside the respective `Floating joiner`. The upper shaft centre path clears. The main and incidence axes share the same Z for each panel, giving a nominal zero decalage in these datums. The collar ID is 5.98 against a 6.00 key. The 3.2-diameter lock enters a solid key. There is no register hole or capture feature there.

**Accept when** the root has a fixed saddle, separate fitted panels, continuous bored supports and a visible locking feature with a release state. Move complete panels through at least 124 mm in both directions, including connectors, ribs and trim, with locks released. Require zero fixed-part crossings away from documented seating surfaces. Verify incidence at two chord stations after refitting and retain a witness mark on each joint.

### F02 · P1 · Both interplane struts occupy the spar

**Open**, **Wing**, **Sockets**. See `wings.py` 338–368. Both `Swept interplane blade` meshes intersect both D-boxes, shear webs and pultruded spar caps. On the right these include `Shear web.016`, `.021` and `Pultruded spar cap.032`, `.043`. The blade ends reach within 4 and 3 mm of the section centres. The lower and upper ends are at Z−103 and +161 against centres −107 and +164. Opposed dowels project 16 mm onto each gap face from those centres. Hex-head access from outside is clear, but removing the bolts does not release a solid blade through two skins.

**Accept when** a sectional view shows each load pad, dowel seat and fastener clear of the spar caps. Demonstrate a feasible sequence. One option is to join a complete upper and lower side pair around the strut off the aircraft, then slide that pair onto parallel roots together. Check the simultaneous slide with all four pins and both plugs fitted.

### F03 · P1 · The root sockets need support and a true separation plane

**Register**, **Radio**, **Sockets**. See `systems.py` 233–283 and `wings.py` 283–287. The six fuselage sleeves continue to the panel connector centre, 4.5 mm past each mating face. All ten vertices of the final cross-section on each starboard sleeve are inside its removable `Panel connector`. On separation the wire itself would emerge through the sockets. Neither upper nor elevator socket has a structural mounting contact. The lower sockets and lower and elevator sleeves intersect longitudinal reinforcement. Tail plug centres lie at |X| = 59, outside the fuselage and inaccessible after mounting. The receiver end is much better. All eight three-wire groups reach their own radio plugs and strain reliefs. Both switched supply leads reach plug 9. The two 30 mm active elements are perpendicular.

**Accept when** each fixed socket has a structural seat, each cable ends in its own half, and no signal cable crosses a reinforcement or the release plane. Verify six complete separation and remating strokes. Retain the identifiable channel map, separate receiver supply, clear signal leads and antenna orientation. No receiver range or power margin follows from those checks.

### F04 · P1 · The servo covers are fastened, the cases are loose

**Servo bay**, **Servo**, **Wing**. See `wings.py` 155–173, 266–335 and `studio.py` 275–303. The six `digital servo` cases and their gearcases have no contact with bearers or covers. Each case is 0.75 from its nearest bearer. All six PWM leads cross that bearer. The four upper and lower `Servo entry` cutter cylinders remain in the model and also cross their cases and bearers. The cover screw axes are clear. A 3 mm diameter shaft clips the pushrod and locknut at the aft outboard screw on every cover, slots .001, .005, .009, .015, .019 and .023.

**Accept when** each case has removable ears or a fixed cradle reacting into the bearers, a bored wire route and a reachable disconnect or service loop. Remove unused cutters. Offset the screw or explicitly release the ball link first. Demonstrate withdrawal including gearcase, lead, ears and arm, then recentre and replace the cover with a finite driver.

### F05 · P1 · Hinge barrels and rigid links disagree with the moving surfaces

**Servo**, **Deflection**, **Tail**. See `wings.py` 251–263, 315–335, `markings.py` 70–81 and `studio.py` 311–329. All 48 barrels contact a moving skin. All 24 checked on the right also intersect the fixed D-box and their dowel. The 1.62-radius dowel exceeds the 1.60 barrel bore. Five rudder spools cross the rudder and fixed fin or post. The hinge skins can clear one another while the fittings cross.

I set the seven hinge channels to 0°, ±10°, ±20°, ±30° and back to zero. Subtract each track constraint's rest length from the measured world-space ball-centre separation. Both sides agree to the displayed precision.

| Pushrod | Neutral | −30° change | −20° | +20° | +30° |
| --- | ---: | ---: | ---: | ---: | ---: |
| Upper | 66.715 | +0.593 | +0.137 | −0.333 | −1.006 |
| Lower | 66.676 | +0.582 | +0.134 | −0.332 | −1.000 |
| Elevator | 45.989 | +0.365 | +0.033 | −0.150 | −0.606 |

**Accept when** the knuckles clear the opposite skins, each dowel fits and all six crank angles solve the rigid linkage through the illustrated travel. Target under 0.01 mm rod-length change, repeatable neutral and clear boots, pins, nuts and covers. Test opposing ailerons and both signs of elevator with either rudder extreme. The actual useful throws, torque and servo resolution remain unknown.

### F06 · P2 · Rudder tracking masks unequal cable demand

**Radio**, **Service**, **Deflection**. See `systems.py` 339–374 and `markings.py` 75–81. The two neutral free spans measure 559.188 and 293.099 with a fixed guide section between. At +30° the port changes are −20.713 and +21.021, net +0.308. Starboard changes by +20.837 and −20.961, net −0.124. At −30° they swap. At +20° the net changes are +0.085 and −0.046. The 38 mm servo arm is driven linearly against a 42 mm horn. The adjusters and swages also stretch with the tracked geometry. Both adjusters have open access from above at X ±38 S955. I found no sampled foul with the structure or elevator leads.

**Accept when** servo motion balances both complete cable lengths through the sweep, residuals are reported per side and rigid adjusters retain their length. Target less than 0.10 mm geometric change per side through ±30°. A real rig still needs a preload and free-play check at neutral and both extremes.

### F07 · P1 · The hatch locates correctly but has no positive hold-down

**Service**, **Exchange**, **Nose**. See `body.py` 166–230. Four 2.54 diameter locating pins enter bored guides with about 0.169 radial clearance. Six `Latch washer` heads touch only fixed sill, shell and socket. Their closest sampled gaps to the moving canopy trim at S338, 842 and 990 are 1.454, 2.944 and 2.437 per side. No shaft, tongue or catch joins them. The six `Cowl lock` heads also lack a mating bracket and lie at least 5.185 from F00. The hatch hits its end returns and aft bush lands at +0.12 lift. The reveal still touches shell and cover at +0.5. All tested offsets from +1 through +259 clear.

**Accept when** a section shows positive retention at both ends and a distinct released state. Retain the guides and add backing for the cowl fasteners. Verify the first millimetre of lift in small increments and document any intended gasket compression.

### F08 · P2 · Give the pilot something to pull on during a battery change

**Service**, **Exchange**, **Radio**. See `systems.py` 43–133, 154–168. The two 5S packs have a coherent series path, correctly separated taps, positive stops and two under-sled straps. The three motor leads reach the correct phase wires and controller. After hiding the straps and removing the lid, each complete pack clears with its neighbour installed at 0.5, 1, 3, 7, 20, 45, 93, 109, 121, 126, 128, 133, 149, 170, 189 and 259 mm. At +0.12 the upper connector still crosses the fixed seam. Two jumper vertices lie inside each `Socket keeper`. The grip starts at S528.75 against the tube's aft bound of S528. An 8 mm radius straight approach to X18 S535 strikes that tube. This is a reach concern, independent of whether the pack itself fits.

**Accept when** the plug body or a pull tab is reachable without loading the leads. Keep the keyed halves, captive lower socket and parked balance leads. Show the plug separated before the pack rises. Clear the jumper and grip keeper, then repeat with each neighbour and all hardware present.

## Checks to preserve

**Gear, belly and tail.** The clean leg-to-spat transition and accessible outer cap read well against photo 34. On the right main and both tail axle ends, the sampled tool approaches cleared. After removing the axle hardware and spacers, the right tyre, rim and bearing descend through the pant without contact from 0 to 74 mm in 2 mm steps. The seat heads are open from below. The pant sidewall and leg still overlap the axle solid in this illustration (`gear.py` 107–114, 170–183). Add bores if depicting shaft extraction. The linked caster and ground stance do not establish steering, wheel loads or grass clearance.

**Pilot view.** I would retain the wide navy underside blocks, light upper panels, contrasting fin and long red top line. These cues survive reduction better than the gold number. At 1,920 horizontal pixels and 60° horizontal field, the projection is 1,663 pixels times size divided by distance. At 150 and 300 m the 1.76 m wing spans about 19.5 and 9.8 pixels, the 271 mm gap 3.0 and 1.5, and the outer 214 mm block 2.4 and 1.2 face-on. My preference is to preserve broad contrast through oblique banks. Check upright, inverted, top and belly in random moving passes against light and dark backgrounds before changing paint. No timed human recognition, real pilot handling, flight trim, RF performance, centre of gravity, structural strength or contest eligibility was tested.
