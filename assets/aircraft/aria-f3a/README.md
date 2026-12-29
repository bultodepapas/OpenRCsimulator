# Aria 27

An original 10S electric F3A biplane study for Blender 5.2.2 LTS. Open the generated `Aria-27.blend` and use the View Layer menu to switch between **Complete**, **Airframe**, **Power and radio** and **Exterior**. F12 renders the complete aircraft. The studio is hidden in the viewport.

The [revision B verification record](review/resolution.md) reconciles the [aeronautical](review/aeronautics.md), [competition](review/competition.md) and [visual](review/visual.md) reviews of revision A. The original review line references point to the earlier generator.

## Build and inspect

Run from this directory with Blender on the path. Choose a fresh output directory outside the source tree.

```sh
blender -b -t 10 --factory-startup --disable-autoexec --python-exit-code 1 \
  -P blender/build.py -- --out /tmp/aria-review --audit --width 2880 --samples 15 portrait open
blender -b -t 10 --factory-startup --disable-autoexec --python-exit-code 1 \
  -P blender/build.py -- --out /tmp/aria-review --reuse --width 1920 --samples 10 \
  rear nose transmission drive installation radio servo gear wing tail profile right front aft plan belly \
  service exchange servobay sockets deflection
blender -b -t 2 --factory-startup --disable-autoexec /tmp/aria-review/Aria-27.blend \
  --python-exit-code 1 -P blender/fit.py
blender -b -t 2 --factory-startup --disable-autoexec /tmp/aria-review/Aria-27.blend \
  --python-exit-code 1 -P blender/sections.py
blender -b -t 8 --factory-startup --disable-autoexec /tmp/aria-review/Aria-27.blend \
  --python-exit-code 1 -P blender/register.py
```

The generator reopens the compressed file before inspection and photography. `--audit` evaluates mesh modifiers, checks normals, edge incidence, triangle areas, volume signs, mirror transforms, overall dimensions and both propeller origins. It also requires one connected set of mesh surfaces under triangle intersection. Decorative text curves, lights, the camera and the studio floor are outside the mesh audit. Overlaps can be deliberate bonding allowances. Connectivity alone cannot detect every unintended interference. The two subsequent inspections write `fit.json` and `sections.json` alongside the model. They test selected contacts, extraction paths, evaluated poses and openings. Neither saves over the master.

Coordinates in [design.json](blender/design.json) are millimetres, X to starboard, station aft of the spinner tip, Z up. Blender uses metres with Y pointing forward. The wing rows give semispan, root leading edge, hinge station, trailing edge, height, three sweep slopes and thickness ratio. Integrating the leading-to-trailing chord across both full spans, including the parts inside the fuselage and subtracting the rounded tips, gives approximately 83.9 dm² of projected wing area. The profile and control throws have no flight calibration.

| Assembly | Nominal design | Where to inspect |
| --- | --- | --- |
| Envelope | 1,994 mm overall, 1,760 mm upper span, 1,696 mm lower span, 852 mm tail span | [Body sections](blender/body.py) and [symmetric foils](blender/wings.py) |
| Wings | 157 mm root stagger, 271 mm gap at the section centre, hollow outer skins, sandwich webs, open ribs and carbon caps | Collections 06–08 and 10–12, interplane blades in 18 |
| Controls | Four aileron servos, two elevator servos, one pull-pull rudder servo | [Linkages](blender/wings.py), [rudder](blender/markings.py) and [equipment](blender/systems.py) |
| Power | Front 22×20, rear 22×22 inches, 48 mm hub separation, 2 × 5S 5,000 mAh packs in series, separate radio supply | [Drive](blender/drive.py) in 30–34, electrical installation in 40–45 |
| Undercarriage | 600 mm track, 66 mm main tyres and 29 mm tailwheel | [Legs, hollow spats, rims and fork](blender/gear.py) in 50 and 52 |

## Inspect the mechanism

- In **Complete**, rotate `propeller` around Y. The rear rotor counter-rotates and `motor_rotor` follows the nominal 3.875 ratio. The timing belt remains a fixed path.
- Change the local X rotation field on the six horizontal hinge empties, or Z on `rudder_hinge`. Keep the original Z alignment of horizontal hinges. Their servo cranks, tracked pushrods and cable runs follow using native drivers and constraints. These controls illustrate poses. The links can change length, so this is a visual rig without a rigid-body or cable-tension solver.
- Raise `canopy_hatch` along Z. Hide collection 46 for released straps, then raise `pack_left` or `pack_right` along Z. Restore the original transforms when finished. The painted blue hatch represents a moulded RC canopy.
- In **Exterior**, hidden internal structure reduces viewport work. Use **Airframe** for internal construction and **Power and radio** for wiring. Only **Complete** is enabled for rendering by default.

The gear profiles, vent geometry, wire paths, laminate thicknesses, socket interfaces and fasteners are visual design estimates.

This is an editable visual master. It has no OpenRC catalogue entry, flight model, verified mass balance, structural analysis, competition approval or manufacturing tolerances.

## Reference study

The [62-photo index](photos.csv) links to the publishers. Photos 01–56 show the Glacial family, including moulded shells, attachment hardware and assembly steps. Photos 57–62 cover Proteus WC, Sensation and Evolaris. No photographs, third-party mesh, logos or textures are embedded. All paint boundaries, letterforms, hard parts and aircraft surfaces were drawn for Aria.

| F3A individual title | Design evidence and interpretation |
| --- | --- |
| [Lassi Nurila, European 2022 and 2024, World 2023](https://www.f3a.fi/en/) | The [Warwick aircraft was a modified Glacial V2](https://precisionaeroproducts.com.au/blogs/news/glacial-v5-built-in-australia). The [Glacial LT](https://rc-composit.com/product/glacial-f3a-biplan/) illustrates the deep shell, carbon fittings, 85 mm spinner and pull-pull routing. |
| [Andrew Jesky, World 2025](https://amablog.modelaircraft.org/blog/team-usa-takes-individual-and-team-gold-in-f3a-world-championship/) | His [Proteus WC](https://mach44aero.co.uk/product/hui-yang-proteus-wc-f3a/) informs the stagger, seven-servo layout and compact span. The listed £5,250 airframe is a premium reference. Prices depend on equipment and finish. |
| [Gernot Bruckmann, European 2026](https://www.hepf.at/gernot-bruckmann-f3a-europameister-2026/) | The [Sensation](https://www.gb-models.com/modelle/f3a/sensation-f3a/) documents swept panels and vacuum sandwich construction. The [Evolaris](https://www.gb-models.com/modelle/f3a/evolaris/) connects Bruckmann and Jesky's design work. |

The Jesky and Bruckmann designs are documented examples of their work. Their exact contest configurations remain unconfirmed here. For hardware, see the [Adverrun combined reduction](https://adverrun.com/?page_id=21), [PT Model spat](https://www.gator-rc.com/products/pt-model-wheel-pants-carbon-fiber-185mm-black), [light tailwheel](https://www.gator-rc.com/products/gator-rc-tail-wheel-set-ultra-light-weight-f3a) and the component data sheets in [systems.py](blender/systems.py).

The OpenRC reviews covered the Mega Stick exposed structure and covering, Big Gasser hardware and axle hierarchy, and Corsair articulated controls and material separation. Aria follows those inspection practices and uses its own geometry.
