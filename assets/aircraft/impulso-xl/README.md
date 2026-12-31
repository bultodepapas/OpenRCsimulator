# Impulso XL

In OpenRC, select **Impulso XL** after **Extra 300 EP** on Home. The three wheels rest on the pit table in the interactive showcase. Choose **Fly** for a runway or airborne start. The aircraft is experimental. The [flight and impact report](../../../docs/research/impulso-xl-2026-12-29.md) records the handling estimates and known limits.

## In the simulator

The 1.50 m airframe weighs an estimated 2.08 kg with the battery installed. The balance point lies 150 mm aft of the wing root leading edge and 5 mm below the thrust axis. The wing carries 30.6 g/dm². The [generator](physics/build_aircraft.py) uses the fixed-wing v2 contract, local wing and tail flow, inboard propeller wash, three rolling wheels, a steerable tailwheel and separate airframe contact probes. The [game mesh](../../../app/assets/aircraft/impulso-xl/impulso-xl.glb) keeps the wood structure and moving servo linkages. Wing panels, control surfaces, wheels, tail and powertrain have separate [damage bindings](crash_sections.py).

The default [finite installation](../../../app/data/aircraft/battery/impulso_xl_pack.json) includes a 6S 2600 mAh, 372 g pack, voltage sag, heat, 0.35 A auxiliary draw and an estimated soft cutoff at 3.2 V per cell. The [ideal supply](../../../app/data/aircraft/impulso_xl.json) holds 22.2 V on the same airframe. The ESC rating identifies the modeled equipment. It supplies no measured current-limiting curve.

| Simulated travel | Ailerons | Elevator | Rudder |
| --- | ---: | ---: | ---: |
| Normal | ±14° | ±12° | ±24° |
| Full | ±45° | ±55° | ±50° |

Use Normal for initial circuits and Full for maximum 3D authority. If the transmitter owns rates, configure travel and expo on the transmitter. The estimated centre-to-stop servo time is 0.12 s.

## In Blender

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

The GLB contains the assemblies and neutral pivots with basic PBR materials and the original print sheets. Use the Blender file for the linkage drivers, procedural finishes and lighting. The simulator reads its own physics records. The meshes are unsuitable as construction drawings.

## Sources and design choices

- [Precision Aerobatics Addiction XL V3 LEDs](https://www.precisionaerobatics.com/product/addiction-xl/) and [equipment sheet](https://www.precisionaerobatics.com/wp-content/uploads/2021/12/ADXL-iPAs-set-up.pdf) give the 1,500 mm span, 1,585 mm length, 16 × 7 propeller, 2.17 in spinner and 6S installation. The reported 1,055 square inches informs the planform estimate. See [dimensions](blender/dimensions.json) for section and station estimates.
- The [Thrust 60 Revo bench](https://precisionaerobatics.com/thrustwp/product/thrust-60-revo-24-poles-motor-with-rotorkool-technology/) gives the VOX 16×7 static point. The [PA Gen2 pack](https://www.precisionaerobatics.com/product/pa-v4-lipo-2600mah-6s-22-2v-25-50c/) gives mass, label and dimensions. The electrical response uses the fleet LiPo cell template and resistance estimate.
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

### Game assets and flight data

From the repository root, with the GLB from the preceding build and Python with NumPy, run the following commands. The physics generator also uses the repository's fixed-wing aerodynamic tools.

```sh
python3 assets/aircraft/impulso-xl/build_visual.py --source "$out/Impulso-XL.glb"
python3 research/battery/bat-05/build_batteries.py
python3 assets/aircraft/impulso-xl/physics/build_aircraft.py
python3 research/aircraft-standardization/build_models.py
python3 research/aircraft-standardization/build_customization.py
python3 research/aircraft-editor/build_descriptors.py
```

Each generator accepts `--check`. When changing a source, review [visual manifest and FPV pins](../../../docs/aircraft/model-packages.md), [damage dossier identities](../../../docs/aircraft/damage-cost-dossiers.md) and the [fleet ledger](../../../research/fixed-wing-unification/fleet_ledger.py). The [wheel registry](../../../app/data/ground/impulso_xl/wheel_profiles.json) uses the outer tread radii in [gear.py](blender/gear.py). Import the project with the pinned editor after changing the GLB. The [player paint kit](../../../tools/skins/README.md#generate) and the [parked Club model](../../../tools/scenery/parked/README.md) are also built from it, so rebuild both. The [native kernel](../../../research/native-kernel/README.md) requires its own matching build and qualification.

Run the [checked Godot scripts](../../../docs/tools/shared.md#one-godot-script) `test_impulso_xl_physics.gd`, `test_impulso_xl_visual.gd` and `test_impulso_xl_crash.gd` under `app/tests/`. The [native comparison](physics/check_native.gd) extends the electric stage oracle. It takes an explicit research library, a new JSON output path, `--states=256` and `--ticks=96`.
