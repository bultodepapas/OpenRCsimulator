# Aria 27 · Competition and pit review of Rev A

**29 December 2026 · Decision.** Keep the compact biplane, deep side area, light upper surfaces, dark belly, short links and exposed adjustment hardware. I would send the installation back to the bench before accepting it as a credible competition build. With the wings on, the hood cannot lift clear of the joiner. The rudder horn cuts into the fuselage after only a small movement. These are visible geometry problems even in an unpowered display model.

## Evidence and limits

I inspected the original `Aria-27.blend` in Blender 5.2.2 LTS, SHA-256 `c05763b6846fb4f66c53727933a5093596230089e2ef934f142e57c069102a16`. All line numbers refer to the frozen Rev A generator, before changes. Measurements use evaluated meshes in millimetres, X to starboard, S aft from the spinner and Z up. I compared mirrored vertices, tested intersections of mesh surfaces and cast rays through selected joints. Rotation and lift tests transformed copies of the vertices. The named images are the original studio views. In particular, `open`, `installation` and `radio` hide collections in `build.py` lines 16–36. They cannot demonstrate access with the aircraft assembled.

This is a pilot's and mechanic's design critique. No flight, pilot trial, structural assessment, radio test or competition inspection took place. Neutral links are an explicit design limit. The angles below are probes, with no recommended control throws implied. **High** means a demonstrated interference affecting the advertised assembly or a pose. **Medium** means field assembly or inspection is incomplete. **Low** identifies finish and visibility improvements. Each acceptance check applies to a future revision.

## What I would retain

- In `profile`, `right`, `portrait` and `rear`, the long white flank, dark keel, canopy crown and tall fin distinguish nose, back and underside. `front` and `aft` give two horizontal roll references. All six pairs of outer fixed and moving foil meshes matched exactly when reflected in X at neutral. The wing section centres are 271 mm apart. The 1,760 mm span and 1,994 mm overall length leave 240 and 6 mm respectively inside the 2,000 mm limits in [FAI 2026, §5.1.2](https://www.fai.org/sites/default/files/document/file/SC4_volume_CIAM%20F3A%202026.pdf#page=10). Preserve that small length margin. Mass with packs, actual off-load voltage, failsafe and noise remain unverified.
- The [Glacial LT](https://rc-composit.com/product/glacial-f3a-biplan/) and [Proteus WC](https://mach44aero.co.uk/product/hui-yang-proteus-wc-f3a/) give useful scale checks at 1,740 and 1,750 mm span. The latter's four aileron, two elevator and one rudder servos support the architecture here. The 65 mm wing and 60 mm tail ball-centre spacings in `servo` and `wing` make inspection straightforward. Both sides agree. The photographed [Sensation](https://www.gb-models.com/modelle/f3a/sensation-f3a/) and [Evolaris](https://www.gb-models.com/modelle/f3a/evolaris/) use bold panel shapes that remain distinct without lettering. See [photo index](../photos.csv) 57, 58 and 60.
- In `nose`, `gear`, `belly` and `tail`, keep the contrasting blade tips, individual wheel hardware and exposed tail spring. The left main tyre intersects its rim only in the neutral mesh check. The tail assembly in `gear.py` lines 172–207 shows a caster. I see no steering link to the rudder. Describe it as a caster unless a coupling is shown. The two perpendicular 30 mm antenna elements, separate receiver supply and pack labels in `radio` are useful inspection details. They establish no reception or electrical performance.

## Corrections and acceptance checks

### P01 · High · Free the canopy with the upper wing installed

In `profile`, `rear` and `open`, the upper wing enters the blue cap. At S555 Z164 the right cap occupies X77.32–78.77, inside the path of the solid `Root socket.003` ending at X93.80. Both `Petrol blue canopy` halves intersect the upper D-box, socket, joiner and aileron loom. At +10 and +30 mm lift the socket and wing still intersect the cap. See `body.py` functions `hatch_line`, `frames`, `build` lines 40–42, 129–131, 139–152. This blocks access to everything beneath the hood.

Leave fixed shoulders around the wing and wiring. Take the release seam over the upper skin, whose maximum Z is 180.81, and show locating tabs and a reachable release. Compare the open sill and paired locating hardware in [Glacial photo 37](https://rc-composit.com/wp-content/uploads/2021/02/IMG_1824.jpg) and [photo 44](https://rc-composit.com/wp-content/uploads/2021/02/IMG_2072.jpg). **Check** the actual cap and reveal through release, lift and refit at small increments with wings, frames and cables visible. Check that closing the latches leaves no harness trapped.

### P02 · High · Provide a practical pack change

In `installation` and `radio`, each pack extends from S542.5 to 673.5 and out to |X|46.5. A vertical ray over X24 S555 strikes the upper socket at Z154. Wing roots begin at |X|42. Sliding aft alone still catches the D-box. Both balance docks intersect the forward sled washers and screw heads. The webbing runs under both fixed bearers. See `systems.py` functions `_tray`, `_strap`, `_pack` lines 42–85, 88–119.

A bare right pack cleared the sampled fixed geometry after lifting 7–60 mm, shifting 24 mm inboard and 32 mm aft at that height, then lifting to +280 mm. This deliberately excluded the hood and collection 41, including leads, straps and the other pack. It is a route to develop. Free the fasteners, provide accessible strap returns and keep the leads with the removable pack. **Check** both removal orders with the adjacent pack in place, connectors unplugged, balance taps released, straps open and wing panels installed. Include the protruding plugs in the moving envelope. Require repeatable pack positions against the stops.

### P03 · High · Make the six servo covers open into real bays

`servo` shows a clean plate and slot. Under it each `Servo arm` crosses uncut wing or tail skin and each servo case intersects a rib spine. At X418 S602.33 the arm spans Z135.18–156.18, through the D-box skin at 151.04–151.73 and the gearcase starting at 150.68. The tail cases also cross a shear web. The four sampled upper left cover screws contact only the plate and their socket detail. See `wings.py` functions `skin`, `truss`, `servo` lines 75–111, 127–178, 200–255.

Cut actual access openings, trim ribs around a supported bay, place the output arm outside the case and provide screw lands. Keep the straight link and visible locknut. **Check** all six cases, arms and pins in section, remove a plate and withdraw the servo. Sweep the required arm travel through the opening and compare left and right neutral and endpoint geometry. A rotating foil alone cannot prove the linkage works.

### P04 · High · Give power and signal wires their own passages

In `nose`, `open`, `installation` and `radio`, all three `Motor phase` leads intersect the motor plate and firewall web. The centre wire runs through solid material from S308 to 312 at X0 Z−20. Both `DC input` leads cross cooling vanes and a capacitor. The upper signal lead starts on the joiner axis at |X|83 S555 Z164. Both lower sleeves touch the lower socket and joiner. Both elevator sleeves cross former F07. The wing plugs at |X|60 S686 contain continuous upper looms. The lower wing and tail have no equivalent visible disconnects. See `systems.py` functions `_controller`, `_harness` lines 123–151, 206–240, `body.py` function `frames` lines 103–131 and `wings.py` function `servo` lines 214–215.

Provide lined passages, separate the signal path from the solid joiner, route DC to a terminal clear of the heat sink and split the looms at keyed connectors. **Check** each lead end to end in section. Each panel should unplug and withdraw without pulling a wire through the spar. Keep the series jumper and polarity marks identifiable.

### P05 · High · Separate the pull-pull eye from its horn

At X42 S1830 the `Ball eye` occupies Z−31.30 to −27.00 and the entire horn plate occupies −31 to −28. The swage and cable cross the plate on both sides. The eye has no free bearing face. In `tail` the parts merge at the pivot. In `radio` the 38 mm servo arms and 42 mm rudder horns look sensibly paired, but the adjusters at S945–961 lie partly under fixed skin. A ray above X38 S955 strikes `Shell R` at Z162.17 even with the cap off. See `markings.py` function `empennage` lines 62–67 and `systems.py` function `_rudder` lines 278–305.

Offset the plate from the eye, expose the stud and nut, and show tool access to the adjusters from the opening. **Check** a section through both pins for bearing space and an uninterrupted cable path. Verify access from an oblique direction or move the adjustment forward. Check paired cable lengths and tension with a working linkage before claiming usable travel.

### P06 · High · Clear the rudder horn before increasing rudder travel

I rotated the rudder skin and each horn about `rudder_hinge` at X0 S1830. Both horns clear their respective shells at 6° and hit at 8° in the closing direction. The rudder skin itself clears the fin and shell at +23° and intersects both at +24° and ±25°. The neutral `tail` shot conceals that distinction. See `markings.py` function `empennage` lines 33–37, 62–67, 89–103.

Move the inboard horn land aft and relieve its leading edge near the shell. Shape the rudder nose around the actual pivot. **Check** both signs at 1° increments over the intended pose range, including horns, fin, shell, pins and both elevators. Publish only the range checked. No inference about required flight throw follows from these angles.

### P07 · Medium · Show how the wings, struts and stabilisers lock and repeat incidence

The `open` and `wing` views show tubes but no readable secondary register or locking point. Centreline rays find solid `Root socket` and solid `Joiner sleeve` occupying the same 47.8 mm upper, 44.8 mm lower and 28.2 mm tail lengths on each side. At X612 S760 the lower retention pin starts at Z−107 inside an outer surface at −118.91. At X647 S610 the upper pin starts at 164 beneath the skin at 175.91. Neither shows an accessible outer head. See `body.py` function `frames` lines 129–131, `wings.py` functions `truss`, `strut` lines 189–190, 258–280 and `studio.py` functions `loft`, `tube` lines 167–169, 190–192.

Show a bored sleeve and distinct mating tube, an incidence pin or keyed seat, a reachable retainer and an alignment mark. Compare [Glacial photo 56](https://rc-composit.com/wp-content/uploads/2021/02/IMG_2092.jpg). **Check** a disassembled view and refit one wing pair, one blade and both stabiliser halves. Verify each register seats, tool axes are open and the same left/right chord references return after refitting. Fixed bonded joints should be identified as such.

### P08 · Low · Centre the trailing edge of each interplane blade

In `front` and `aft` the blades look symmetric. The maximum nearest-vertex discrepancy after reflection is 0.444 mm. At S813 Z−103 the trailing vertices are X−612.22 and +611.78. `wings.py` function `strut` lines 269–274 assigns the same negative offset to the single trailing sample on both sides. This is a drafting blemish. Centre that sample or mirror the complete section. **Check** reflected vertex sets to within 0.01 mm while retaining the root flares. No aerodynamic effect was assessed.

### P09 · Low · Keep large attitude cues when the lettering disappears

[FAI 2026, §5.1.8(e)](https://www.fai.org/sites/default/files/document/file/SC4_volume_CIAM%20F3A%202026.pdf#page=14) puts the manoeuvring plane about 150 m away. [F-27.15](https://www.fai.org/sites/default/files/document/file/SC4_volume_CIAM%20F3A%202026.pdf#page=29) is a useful visual test for sustained knife-edge and inverted entry and exit. At image centre with a chosen 1,920-pixel width, 60° horizontal field and 150 m range, the model spans about 19.5 pixels and measures 22.1 pixels long. At 300 m both halve. I box-filtered the original views to those scales and compared a vertically flipped profile as an inverted silhouette. `plan` and the oblique `belly` approximate the opposing knife-edge faces. The white deck and dark keel survive. Side lettering vanishes, the fin and wheel positions help with inversion, and `front` and `aft` are faint. This studio proxy does not reproduce sunlight, motion or human vision.

My preference is fewer, wider dark underside blocks, preserving the white upper panel. The two thinner upper-wing underside bars in `wings.py` function `skin` lines 81–93 are 74.8 and 60.7 mm wide, about 0.83 and 0.67 pixels at 150 m. Compare [Glacial photo 31](https://rc-composit.com/wp-content/uploads/2021/02/20231208_164527.jpg). **Check** randomized upright, inverted and both knife-edge views against bright and dark skies at both ranges. Record attitude identification and hesitation before choosing the change. This is a preference pending that comparison.

## How I would inspect the next build

1. Fit each root, connect the corresponding servo, check incidence references and verify all four strut ends. Look along both trailing edges from behind.
2. Remove only the hood. Check reach to the controller, receiver switch, bind control, link lamp and rudder adjusters. In Rev A, vertical rays above the controller centre, its two starboard screws, the switch and the bind button met only the canopy. That is promising once P01 is addressed. A ray gives no hand clearance guarantee.
3. Rehearse the pack exchange in P02 with the working harness. Check polarity markings, balance plugs, strap returns and that closing the hood does not move a lead.
4. Inspect all seven outputs at neutral and through the intended paired movements, tracing the two pull-pull exits and checking the six pushrod locknuts. Check wheel retention, spat clearance, spinner gaps and that both propeller paths are free. Leave actual trim, balance and competition sign-off to instrumented setup and flight testing.
