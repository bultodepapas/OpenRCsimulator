# Minuet 42 · MX-42E

A 4.2 m experimental RC sailplane with a folding electric sustainer. The high gull break, round rudder and sprung skid come from vintage sailplane practice. The vented nose, lift-off motor cover, radio shelf and under-seat battery are specific to this model. The cream, petrol, poppy and saffron paint is original OpenRC artwork.

This directory builds an editable presentation model. It has no registered OpenRC aircraft, simulation parameters or flight controls. The dimensions are design estimates. They are unsuitable for fabrication or selecting a power system.

## Inspect the mechanism

Open `Minuet-42.blend` in Blender 5.2 LTS. The seven texture maps are packed. Use Material Preview and play the timeline from frame 1 at 30 fps. The saved frame is 48. The sequence slows down the shaft deliberately.

| Frame | What to inspect |
| --- | --- |
| 1–16 | Both blades lie alongside the nose at the horizontal parking index. |
| 16–48 | The blades open on separate pins. The spinner stays still. |
| 48–92 | The shaft, yoke and outer bell turn twice. The windings and motor mount stay fixed. |
| 92–134 | After a short pause the blades fold aft. |
| 163 | Spoilers rise, the tail moves and the aileron pushrods follow their horns. |
| 180 | Control surfaces return to neutral. |
| 211–219 | The forward canopy opens to 66°. The aft window stays with the wing saddle. |
| 240 | The canopy closes and the aircraft returns to the soaring pose. |

Select `airplane` for the keyed properties in degrees. For manual posing, mute its action first. Keep the shaft indexed at zero or a whole number of revolutions when folding. Hide collection 30 to see the motor. Also hide 31, 32, 40, 41, 10, 14 and 20 to isolate the electrical installation. Groups 60 through 63 separate the motor mount, rotor, spinner and blades. The five dial faces are static scale details.

To inspect the wing, hide only `Inner_right` and `Outer_right` in the Outliner. The tip and aileron stay in place. Collection 11 holds the structure, with 34 cut-out plywood ribs per side at nominal 60 mm spacing, a capped spar, leading rail, aileron sill, gull doublers, servo and three leads. The rib holes are open geometry. The spar passes through the rib profiles and the bay joints are schematic. The lamp lenses use fixed emission. The cowl louvers have recessed throats over a continuous shell.

The GLB captures the neutral, extended pose with named pivots and section IDs. Blender constraints and the timeline stay in the blend file. The GLB uses metres with +X right, +Y up and the nose toward −Z. Rotate `propeller` about local −Z. The two child pivots `blade_left_hinge` and `blade_right_hinge` fold about local +Y and −Y respectively. Rotate `canopy_hinge` about local −X to open the forward hood. The Blender source uses +Y forward and +Z up. In the dimension tables, distances are in mm, stations increase aft, and thickness fractions are dimensionless.

## Geometry and physical limits

| Design quantity | Value |
| --- | --- |
| Span × overall length | 4,200 × 1,903 mm |
| Gull break | 730 mm outboard on each side, 138 mm above the inner datum |
| Horizontal tail span | 932 mm |
| Motor envelope | 38 mm diameter × 46 mm body length |
| Propeller | 394 mm diameter, 203 mm nominal pitch reference |
| Hinge | 38 mm either side of the shaft, 8 mm root, 79° aft fold |
| Wheel | 104 mm diameter, axle 81 mm below shaft |

The twisted blade uses a local helix angle of `atan(pitch / (2πr))`, capped near the root. Ignoring sweep and section thickness, projected tip span at fold angle θ is `2 × (38 + 159 cos θ)` mm. It falls from 394 mm to about 137 mm. The fold puts the tips about 156 mm aft of the pins.

With a level fuselage, the shaft sits 133 mm above the wheel tangent. The 197 mm prop radius would reach **64 mm below that plane**. This is an airborne sustainer concept. The indexed folded pose matters for landing. An off-index stop and the ground envelope at different attitudes remain unverified.

The rig prescribes angles. A dynamic version would need motor torque and braking, rotor inertia, aerodynamic opening or closing moments, centrifugal loading, hinge friction, physical stops and an indexing or retention mechanism. The motor internals show the arrangement schematically. There is no validated magnet geometry, thermal model, measured mass, balance point, thrust curve or structural analysis.

## Rebuild

Use Python with NumPy and Pillow, plus Blender 5.2 LTS with its bundled glTF add-on. The [IBM Plex](https://github.com/IBM/plex) Sans Bold Italic and Mono Bold fonts are used for raster lettering under the SIL Open Font License. Supply the directory containing `IBMPlexSans-BoldItalic.ttf` and `IBMPlexMono-Bold.ttf` if your font path differs. Run in this directory with a fresh output path outside the repository.

```sh
out="$(mktemp -d)"
python3 art.py "$out/maps" --fonts /usr/share/fonts/truetype/ibm-plex
blender -b --factory-startup --python-exit-code 1 -P build.py -- "$out"
blender -b --factory-startup --python-exit-code 1 -P verify.py -- "$out"
blender -b "$out/Minuet-42.blend" --python-exit-code 1 -P studio.py -- \
  "$out/gallery" 1920 6 hero bank top front side below nose fold engine service cabin panel tail approach link \
  structure truss servo wingtip open seat skid stator
```

The studio script adds a temporary Cycles camera and lights without saving them over the asset. The verification script reopens the packed file and checks the timeline, then reimports the GLB. It samples each blade at one-degree intervals at the parked shaft index, the moving skins at 21 poses and each spoiler at 11 poses. It also checks the ribs for open edges, the structure against the upper and lower covering, the canopy against selected fixed parts at each degree and the radial separation of stator and magnets. It reports selected mesh overlaps and the nearest folded blade vertex to the cowling in `inspection.json`. This does not bound continuous clearance, shell flex, bearing loads or every part pair.

## Reference photographs and drawings

The geometry, rig and maps are original. These sources informed different parts of the design. No reference photos, drawings, vendor meshes or fonts are redistributed.

- [Sportfliegerclub Stuttgart · Minimoas at Hahnweide](https://sportfliegerclub-stuttgart.de/2026/09/sensation-auf-der-hahnweide-drei-minimoas-in-der-luft/) — flight and ground photos for the gull break, wing saddle and cockpit proportions.
- [Modellstudio · 4.25 m Minimoa kit](https://modellstudio.de/Minimoa-425m-Spannweite-14) — large RC proportions, rib construction and span class.
- [Vintage Glider Club · Winter 2007, pp. 16–17](https://vintagegliderclub.org/wp-content/uploads/2025/01/No-122-Winter-2007.pdf#page=16) — side, frontal and underside views of the wheel and skid.
- [Vintage Glider Club · Summer 2015, pp. 30–31](https://vintagegliderclub.org/wp-content/uploads/2025/01/No-144-Summer-2015.pdf#page=30) — restoration photographs of the fuselage and canopy structure.
- [MinimumRC · Minimoa assembly, pp. 4, 7, 10–11](https://minimumrc.oss-us-west-1.aliyuncs.com/Minimoa%20Assembly%20Instruction.pdf#page=4) — small RC layout, control horns and wire routing. The dimensions do not transfer to this span.
- [Hacker · FES Ex-Uni8 two-blade system](https://hackermotors.us/product/fes-ex-uni8-system-2-blade-31mm/) — detail photographs of hub, hinge hardware and shaft connection.
- [aero-naut · aircraft drives, pp. 12–13 and 25](https://aero-naut.de/downloads/kataloge/Antriebssysteme-Flugmodelle.pdf#page=13) — folding blade silhouettes, root width and spinner packaging.
- [FES · full-size propeller manual, pp. 4 and 7–8](https://front-electric-sustainer.com/wp-content/uploads/2022/01/FES-DIS-P1-102-PROPELLER-manual-v1.23.pdf#page=7) — hub hardware and centrifugal loading context only. No full-size rating was scaled into the RC concept.
