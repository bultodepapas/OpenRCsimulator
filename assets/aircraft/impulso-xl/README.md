# Impulso XL

Open the generated `Impulso-XL.blend` with Blender 5.2.2 LTS. Select a scene in the top bar. The five scenes share the same editable assemblies. Use **F12** for the studio lights, translucent film, wood grain, carbon weave and night lighting. The file opens in a lighter textured solid view with overlays hidden. Toggle overlays with **Shift Alt Z** to see the pivots.

| Scene | What to inspect |
| --- | --- |
| Impulso XL | Complete airframe with the electric installation and bolt graphics |
| Bare frame | Laser-cut ribs, shear webs, longerons, formers and control linkages |
| Cutaway | Open left wing and fuselage next to the covered right wing and tail |
| Electronics | Battery sled, receiver, power leads and rudder servo with their covers lifted |
| Internal LEDs | Light through the film from the wing and fuselage bays |

Use the **00 • Controls** collection to select the pivots. Rotate `propeller` around Y, `aileron_L_hinge`, `aileron_R_hinge`, `elevator_hinge` and the wheels around X, and `rudder_hinge` around Z. Move `hatch`, `service_lid` or `cowling` to lift a cover. The battery slides upward between two U-shaped formers once its ties and plugs are released. The model shows the ties fastened.

The Blender rig drives the four servo cranks and `tail_steer` from the surface pivots. Three rigid pushrods track their studs. The rudder cables have fixed guides, short swaged ends and variable free spans. This last adjustment is a visual approximation. It does not solve cable tension, compliance or servo load. The ±55° inspection range is a geometric stress pose. Use **Alt R** on the four surface pivots to return to neutral.

Select **Plan** for the overhead graphics, **Parked** for the three-point stance, **Cooling** for the open cowl or **Servo** in the Electronics scene to inspect the aft bay. The **08 • Propeller projections** collection is off by default. Enable it in the viewport and show overlays to compare cylinders of radius 203.2 and 150 mm at the wing and tail. These are geometric guides only. The smaller cylinder illustrates sensitivity to the chosen radius.

The GLB contains the assemblies and neutral pivots with basic PBR materials and the original print sheets. Use the Blender file for the linkage drivers, procedural finishes and lighting. The visual study has no flight data, control calibration, construction drawings or catalog entry.

## Sources and design choices

- [Precision Aerobatics Addiction XL V3 LEDs](https://www.precisionaerobatics.com/product/addiction-xl/) and [equipment sheet](https://www.precisionaerobatics.com/wp-content/uploads/2021/12/ADXL-iPAs-set-up.pdf) give the 1,500 mm span, 1,585 mm length, 16 × 7 propeller, 2.17 in spinner and 6S installation. The reported 1,055 square inches informs the planform estimate. See [dimensions](blender/dimensions.json) for section and station estimates.
- The [motor](https://www.precisionaerobatics.com/product/thrust-60r-motor-with-rotorkool-technology/) and [servos](https://www.precisionaerobatics.com/product/nexatec-nxt-200hv/) inform the envelopes. The V3 gallery, XL spare parts and older [XL assembly photos](https://www.precisionaerobatics.com/wp-content/uploads/2016/07/20140514125401_adxlairbone.pdf) inform the canopy, counterbalances, mounts and trays. Earlier XL reviews illustrate construction techniques. The internal layout, component detail, airfoils and dimensions beyond the cited data are design estimates.
- The [Mega Stick](../mega-stick/README.md#stock-covering-and-structure) informed the separate film, timber and pivot groups. Impulso has its own geometry, graphics, slotted trays, laminated propeller and hardware. No third-party pictures or donor mesh data are embedded. The print generator uses Inter Display and Inter, available under the [SIL Open Font License](https://github.com/rsms/inter/blob/master/LICENSE.txt).
- Generators use mm with X right, Y aft from the spinner tip and Z up from the thrust axis. [Workshop](blender/workshop.py) converts to metres with +Y forward in Blender and −Z forward after glTF export.

## Rebuild

Use a [free build host](../../../docs/tools/test-hosts.md) with Blender 5.2.2 LTS. The print step uses Python 3, Pillow and the Inter OTF files in the directory specified by [graphics.py](blender/graphics.py). No reference photos are required. Run from the repository root with a new output directory.

```sh
src=assets/aircraft/impulso-xl/blender
out=output/impulso-xl-build
python3 "$src/graphics.py" "$out/print"
blender -b --factory-startup --python-exit-code 1 -P "$src/build.py" -- "$out" --glb
blender -b "$out/Impulso-XL.blend" --python-exit-code 1 -P "$src/inspect_model.py" -- "$out/Impulso-XL.blend"
blender -b "$out/Impulso-XL.blend" --disable-autoexec --python-exit-code 1 -P "$src/inspect_poses.py"
blender -b --factory-startup --python-exit-code 1 -P "$src/inspect_model.py" -- "$out/Impulso-XL.glb"
blender -b "$out/Impulso-XL.blend" --python-exit-code 1 -P "$src/review.py" -- "$out/views" 1920 16 Flight Frame Cutaway Bay Drive Tail Hinge LED LED_Belly LED_Side Cooling Prop Servo Parked Profile Starboard Port Plan Belly Front Aft
```

The inspection checks dimensions, positive transforms, manifold edges, signed volume, packed images and pivots. Its contact graph looks for detached assemblies in the Blender master with a 0.025 mm BVH tolerance. For the exchange check, the GLB inspection welds a temporary copy at UV and normal splits. The pose check measures linkage endpoints and tailwheel steering every degree from −55° through +55°. Neither test establishes structural strength, continuous clearance or flying qualities.
