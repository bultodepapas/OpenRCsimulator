# Stock paint recipes

[Shared binding rules](README.md#stock-vehicle-paints) · [Studio views](README.md#inspection-and-previews) · [Quality contract](../../docs/plans/vehicle-skin-quality.md)

Use these notes with the owning generator. Preserve the source artwork, license notes, UVs and part names. Run the generator's check mode before importing new outputs.

## Helicopter and blimp

### HX-700 factory and Nácar Abisal

For the X-Cell helicopter, use cobalt and coral for **Original** and ivory, petrol and copper for **Nácar Abisal**. Run `build_hx700_canopies.py` and
`build_hx700_blades.py` in the pinned visual venv, then repeat both with
`--check`. The visor uses the canopy albedo alpha with a depth prepass.
The blades use their radial UVs for the paint and weave. Their `blur_albedo`
sets the analytic rotor disc colour independently of the texture multiplier.

**Prisma Iónico** exposes the drivetrain through a clear shell. The boom and
landing gear reuse the shared carbon twill. A mesh-local shader separates
joined control components on the flight model. Run `build_hx700_prisma.py`
and then `--check` for the shell and both fluorescent blade finishes.
The radial blur uses the glass core's lower opacity and each rotor's tip colour.

**Escualo Negro** pairs a great white shark face on the canopy with polished
chrome hardware, bronze bearings and black twill rotors. See the
[master artwork and bake instructions](sources/escualo-negro/README.md).

### RC blimp: Open Horizon (BL-09)

`build_airship_open_horizon.py` generates a 4096 × 2048 envelope, 2048-square
gondola and four 512-square door/fixed-fin maps for the existing Histórico GLB.
Run it with the pinned visual venv, then `--check` to verify all six maps.
`--only envelope` / `--only details` support focused authoring. Its metre-space
projection keeps the two flanks independently readable without changing UVs or
geometry. The catalog's `paint` field applies the stock registry finish before
Workshop bindings and lighting retain their material references. Home and the
flight pause menu offer **Open Horizon**; the Workshop UI still starts from its
default skin. Low retains the colour artwork and coated fabric; the fittings
use a restrained partial-metal finish. Rotor/node rules isolate graphite blade
coatings from structural aluminium. Blade and tip share a colour to suppress the
source's ragged tip boundary; ivory spinners contrast with the graphite blades.
Research, rights and pinned inputs are in [the source record](sources/open-horizon/README.md).

`airship_paint_preview.gd` extends the studio preview for airship poses. It accepts
the same view, focus, size and skin arguments, plus `--vector-deg=0..120`,
`--fin-deg=-20..20` and `--rotor-speed=0..1` (the stern vector stops at 90°).
It uses the production visual adapter
on detached preview state. These posed stills inspect paint, hinge clearance and
the speed disc; they do not run or validate the simulation. Use `--size=1920x1080`
for authoring, then review Home and flight at the actual display target.

### RC blimp: Lucid Leviathan (BL-09)

Run [build_airship_leviathan.py](build_airship_leviathan.py) with the pinned
visual environment. Its `--check` verifies the painted envelope and three
fixed-fin maps byte for byte. The two mirrored flanks meet along the lunar
calendar and belly eclipse. Check those joins with the airship preview above
using `--skin=lucid_leviathan --views=left,right,top,below`. The catalog
reuses the Histórico model and Workshop targets.

### RC blimp — Tidal Bloom (BL-09)

Choose **Tidal Bloom** in the blimp paint picker. For a repeatable still use
`airship_paint_preview.gd` with `--skin=tidal_bloom --paint-tick=240`.
The preview reports which driver ran. Ticks 0 and 1440 show the same pose.
Flight samples the accepted tick. Home uses a separate 240 Hz preview clock
and holds the paint still with reduced motion enabled.

On Linux x86_64, use the [pinned godot-cpp build](../../research/rc-monster-truck/native/README.md#pinned-build-tools)
to populate the local archive, then run `bash tools/skins/build_paint_motion.sh`.
Restart the simulator after rebuilding. This development extension loads on
demand and stays outside exports. Without it the reference driver supplies
the same channels. Run `test_airship_presentation.gd` to compare a full cycle.

[PaintMotion](../../app/render/paint_motion.gd) binds one instance-local
`spatial_shader` surface marked with `metadata/paint_motion = true`.
Another vehicle can retain this binding, call `seek(tick)` on the displayed
model and pass it to Home as `paint_motion`. Use a positive period in ticks.
The [C++ driver](paint_motion.cpp) writes one `vec4 motion` when the tick or
material changes. XY rotate once, Z oscillates twice and W advances from
zero to one at varying speed. Wrap W with whole cycles for seamless motion.
The [shader](../../app/assets/vehicle-paints/rc-blimp-5m/tidal_bloom.gdshader)
uses model coordinates and a Workshop `tint` parameter. Low drops the threads
and sparks. The effect needs no frame atlas, video decoder or texture uploads.

### RC blimp — Prism Flutter (VQ-02-SK3c)

Compare the [wing and halo batches](../../docs/plans/vehicle-skin-quality.md#player-controls-and-quality-contract)
at identical ticks. Run the studio preview from the repository root on a
[render host](../../docs/tools/test-hosts.md) with an absolute, fresh output directory per tier.

```sh
python3 tools/godot/run_checked.py --timeout 90 --require-text 'saved ' -- \
  "$(app/get-godot.sh)" --path app --audio-driver Dummy --windowed --resolution 320x200 \
  --script "$PWD/tools/skins/airship_paint_preview.gd" -- \
  --vehicle=rc-blimp-5m --skin=prism_flutter --skin-quality=medium \
  --size=1920x1080 --views=left,right,top,below --paint-tick=360 --out="<absolute directory>"
```

Repeat at High and Low. Compare the printed renderer, viewport, effective tier,
driver, instances and triangles. For the wing edges use `--views=front34 --zoom=2.3
--vector-deg=35 --fin-deg=-15 --rotor-speed=0.7` at ticks 1249, 1253 and 1257.
These poses are four 240 Hz ticks apart. Check the swallowtails, eye markings,
halos and glass while stepping between them. Use a different directory per
tick because the filename identifies only the vehicle, skin and view.
Run [the presentation check](../../app/tests/test_airship_presentation.gd)
with a renderer to read back each pair of instance seeds. The headless path
checks geometry and both motion drivers when the native extension is installed.

### RC blimp — Lotus Leap (BL-09)

The [frog shader](../../app/assets/vehicle-paints/rc-blimp-5m/lotus_leap.gdshader)
uses the same six-second paint clock as Tidal Bloom. In the airship preview,
use `--skin=lotus_leap --views=left,right` with `--paint-tick=720` for the
firefly catch or `--paint-tick=1253` for the hop. Low keeps the character
animation and omits the stars and fine ripples.

### RC blimp — Glasswater Garden (BL-09)

Use `--skin=glasswater_garden --paint-tick=720 --views=front34,left,right,top,below`
in the airship preview. The frog faces port. Tick 720 extends the tongue,
and tick 360 shows the leaf near its aft limit. The 3D interior uses the
same isolated motion clock as Lotus Leap. Godot builds five coloured meshes
for the leaf and flower, frog, eyes, throat and tongue. The original fins
remain opaque. The duck and leaf sample the water height and its two derivatives.

Rebuild the duck, koi, fly, wings and tail with Blender 5.2.2. From the
repository root, run `blender -b --factory-startup --python-exit-code 1 --python tools/skins/build_pond_life.py`.
The [generator](build_pond_life.py) exports `pond_life.glb` with five mesh
pivots and one vertex-colour material. It also saves an editable inspection
layout at `tmp/glasswater-garden/pond-life.blend`. Reimport with the pinned
Godot engine before testing. The three fish share the koi and fan geometry.
The fly approaches the tongue in leaf space, rides the tip back to the
mouth and returns after the gulp. Inspect ticks 120, 720 and 900 for the
approach, catch and disappearance.

The glass shader shades the wet wall and meniscus. A separate two-sided
surface clips to squared radii sampled at 33 evenly spaced stations on
Histórico surface 9. Recheck that profile if the source envelope changes.
Water draws before glass. Low keeps the waves and frog but reduces geometry
and drops the caustics and bubbles.

The C++ driver filters world velocity changes with a damped spring. The
render adapter combines the filtered acceleration with gravity in the
blimp frame. A portable implementation covers builds without the extension.
The accepted ticks determine the elapsed interval. Reversals and gaps over
60 ticks clear the spring. Slosh depends on the displayed velocity samples,
so different render cadences can differ. The fill is visual and approximate.
It adds no mass, forces or collisions. Run `test_airship_presentation.gd`
for bank, acceleration, damping, pause, seek and driver comparisons.

### RC blimp — Critical Mass (BL-09)

Use `--skin=critical_mass --views=left,front34` for the fluorescent tank.
In flight, accelerate and cut power to see the slower lengthwise surge
and rebound. Lateral acceleration excites a faster mode. Pitch changes
carry some coolant with the wall. The [tank adapter](../../app/vehicles/airship/liquid_tank.gd)
passes one surface frame, current and fill height to the glass and the
free surface. The moving gauge samples their shared wave function.
Only the displayed fluid moves. Its damping and wall coupling are visual
estimates and have no effect on airship handling.

If the envelope or fill changes, recompute `COOLANT_LEVELS` from the
[squared-radius profile](../../app/assets/vehicle-paints/rc-blimp-5m/pond_surface.gdshader).
Interpolate squared radii at 4096 slice midpoints along the 5 m hull.
For a unit surface normal with axial component `n`, the filled part of
the circle at station `z` lies below `(height - n*z)/sqrt(1 - n*n)`.
At vertical orientations use full or empty slices. Sum circular segment
areas and solve for the height by bisection at each `n = -1 + i/32`
for `i = 0…64`. Match the volume at `n = 0`, height 0.145 m. This
correction covers the mean plane. Small ripples can change the apparent
volume slightly.

Rebuild the fin and gondola maps with
[build_airship_critical_mass.py](build_airship_critical_mass.py) in the
visual venv. Use `--check` to verify the generated files.

## Fixed wing

### Mega Stick procedural collection

Map each [selector](../../assets/aircraft/mega-stick/README.md#procedural-collection) to the matching shader part. These finishes use original vector-like shader patterns guided by the [delivery descriptions](../../assets/source-deliveries/ultra-stick-delivery/skins-index.csv). They have no pigment textures or offline bake. Neutral markings replace brands and squadron lettering. Winter embroidery and an original star courier replace character artwork and franchise graphics on 13 and 32.

| Program | Design and review points |
| --- | --- |
| [panels](../../app/assets/vehicle-paints/mega-stick/panels.gdshaderinc) | Early wraps, festive trim and V77–82 metal studies. Compare panel joints, dorsal lip, bronze hubs, graphite weave and iron blades. Check chrome without sky reflections. |
| [glass](../../app/assets/vehicle-paints/mega-stick/glass.gdshaderinc) | Aquarium, ribbons, crystal and Anax. Fish are printed silhouettes. Frame color changes by mesh batch. Inspect [acrylic](../../app/assets/vehicle-paints/mega-stick/acrylic.gdshader) beside the opaque tire, axle and gear fittings. |
| [display](../../app/assets/vehicle-paints/mega-stick/display.gdshaderinc) | Icing, couriers, display teams and tigers. Compare smooth and pixelated camouflage, belly coverage, roundels and jaw alignment. |
| [plumes](../../app/assets/vehicle-paints/mega-stick/plumes.gdshaderinc) | Feather fans and orbital ceramic panels. Compare upper and lower feathers, head profiles, tile patina and leading-edge heat stains. |

Low keeps the main shapes. Medium enables fine trim where authored. High adds coat, polished seams and hardware highlights. Aircraft detail governs timber separately. Solid shells approximate the colored inserts without exposed ribs. Gloss and edge highlights approximate reflections and transmission. Artwork, numbered markings, internal structures and small hardware can differ from the Blender originals.

[Hardware](../../app/assets/vehicle-paints/mega-stick/parts.gdshader) uses style offsets of 30 for spinners, 50 for gear, 70 for main wheels and 90 for tailwheels. Unspecified wheels retain factory paint. Part 78 refines the main tire on selector 28. Blade parts 6–8 select iron, carbon and winter paint through [all blur phases](../../app/assets/vehicle-paints/mega-stick/prop.gdshaderinc).

### Mega Stick mapped film

Use the [adaptation guide](../../assets/aircraft/mega-stick/SKINS.md) for projection, assembly and review. Use Blender 5.2.2 and the pinned visual environment. Set `master` to `Ultra_Stick_Final_V142.blend` and `high_wing` to `Ultra_Stick_Lite_V249_Ala_Alta.blend`. The [generator](build_mega_stick_film.py) verifies the [delivery hash](../../assets/source-deliveries/ultra-stick-delivery/README.md) before loading images. Run the command for the selector you changed. Omit `--check` to regenerate.

```sh
python tools/skins/build_mega_stick_film.py "$master" --blender "$blender" --selector 7 --check
python tools/skins/build_mega_stick_film.py "$high_wing" --blender "$blender" --selector 8 --check
python tools/skins/build_mega_stick_film.py "$high_wing" --blender "$blender" --selector 9 --check
python tools/skins/build_mega_stick_film.py "$high_wing" --blender "$blender" --selector 10 --check
python tools/skins/build_mega_stick_film.py "$high_wing" --blender "$blender" --selector 11 --check
python tools/skins/build_mega_stick_film.py "$high_wing" --blender "$blender" --selector 12 --check
```

Each finish uses five pigment and five packed signal images. The [shared opaque](../../app/assets/vehicle-paints/mega-stick/mapped.tres), [Ojo](../../app/assets/vehicle-paints/mega-stick/ojo.tres) and [windowed](../../app/assets/vehicle-paints/mega-stick/armadura.tres) templates read `<id>_high.png` on High or `<id>_color.png` on Medium and Low. Bind `<id>_signals.png` as `detail_texture` for High and Medium. Pigment RGB is sRGB. Alpha and all signal channels are linear data. Disable alpha border repair and premultiplication.

For all mapped finishes, run [the assembled checks](../../app/tests/test_mega_stick_covering.gd). Inspect the paired markings (eyes, bows or crossed ribbons), both tail halves, the belly, blade tips through blur and [all six wings](../../assets/aircraft/mega-stick/README.md#stock-covering-and-structure).

#### Mega Stick Abisal

Abisal (`abisal`, part 7) uses V70 artwork. Abisal Orgánico (`abisal_organico`, part 8) uses the ten V71 images retained in the high wing. The shared `abisal_hardware` node layer follows the V71 delivery notes. Keep the slit pupils, curved gills, rooted fangs, wing membranes and dark firewall specific to part 8. The shader approximates the firewall's procedural noise with a gradient and ridge on the forward-facing film. Mask by position and neutral surface normal to exclude the engine and side panels.

The signal channels are height, cyan emission, violet emission and roughness. Low omits this map. Use mean roughness 0.34 for V70 and 0.375 for V71. Medium uses a 0.12 coat. High uses 0.18 for V70 and 0.193 for V71.

Low reads pigment alpha as data. V70 stores combined intensity and estimates hue from pigment. V71 resizes each signal independently and assigns the combined intensity to the stronger hue. It uses 72 as neutral, 255 for full cyan and 0 for full violet. Keep the one-code noise tolerance in the shader. Overlapping colors lose the weaker hue and can cancel in distant mips. Use this packing only where the two masks rarely coincide.

#### Lazos de Palacio

Selector 09 (`lazos_de_palacio`, part 9) uses the V72 `pigmento palacio` and `relieve y satén · sin emisión` charts. Verify G and B are empty. Resize R (height) and A (roughness) independently. Put roughness in pigment alpha at both sizes and store height as a grayscale image. Low keeps variable satin gloss without a second sample. Medium adds relief and a 0.12 coat. High uses the full pigment atlas, 0.192 coat and mapped coat roughness.

Check bows on both wing faces, both flanks, stabilizer and spine. The fin's blue jewel is paint. Mask the blush and rounded border to the forward firewall. Keep the engine unpainted.

#### Vuelo Rosa

Selector 10 (`vuelo_rosa`, part 10) uses the V73 `pigmento Vuelo Rosa` charts. The paired signal images use the same satin packing as [Palacio](#lazos-de-palacio). Verify both unused channels are empty in every chart before adding a revision to `SATIN_PIGMENTS`. Preserve the crossed ribbons on both wing faces and tail, the long fuchsia side stripe and the unbranded artwork.

The opaque pearl film uses 0.018 metallic. Medium and High add a rounded border and slanted coral stripe on the firewall, with ink relief at 0.00009 × 0.245. Coat weight is 0.12 on Medium and 0.166 on High. Check the pearl spinner, blush tip, fuchsia band and pink trim against Palacio.

#### Satin hardware

V72 and V73 share [scene-linear palette definitions](../../app/assets/vehicle-paints/mega-stick/satin.gdshaderinc) and [component roles](../../assets/aircraft/mega-stick/SKINS.md#finish-the-moving-parts). Keep the wood at the propeller root. Radial stripes follow the installed propeller through blur. This simplifies the curved stripe profile. The tire uses mean roughness in place of fine grain.

Keep separate clearcoat on the film. On small parts, High approximates the source coat with a single highlight, including on the swept disc. The [hardware shader](../../app/assets/vehicle-paints/mega-stick/parts.gdshader) uses precomputed specular values from the coat weight. This omits the secondary tinted highlight. Check under grazing light before changing the approximation.


#### Armadura Carmesí

Selector 11 (`armadura_carmesi`, part 11) uses V74 in the V249 high wing. Combine `pigmento Armadura Carmesí` with `relieve, señal fría y rugosidad`. Copy G into pigment alpha for the ice-blue marks at 0.34 strength. B is empty. Medium and High use R for relief and A for roughness. Low uses the source mean of 0.30542. Derive metal and coat from linear pigment green as in the source.

The [window shader](../../app/assets/vehicle-paints/mega-stick/armadura.gdshaderinc) reconstructs three clipped openings per half-wing from the unswept chart. Check both faces, graphite borders, fine gold lines, solid controls, ventral returns and upper-wing struts. Thin amber alpha and a grazing highlight approximate transmission. The depth prepass keeps metal solid. The projected shadow uses the whole wing silhouette. Low aircraft detail fills the windows with amber. Balanced fades to that fill before ribs disappear at 18 m.

Keep the three-lobed spinner tip, gold hubs, dark rubber, crimson gear and wooden blade roots. Normalize blade bands to the installed 26-inch propeller for continuity through blur. The stock engine is a single material surface. Keep its neutral finish because the source GP123 masks select individual exterior components.

#### Ojo del Tiempo

Selector 12 (`ojo_del_tiempo`, part 12) uses V75 in the V249 high wing. Pair `pigmento Ojo del Tiempo` with `relieve, esmeralda, ámbar y rugosidad`. The [opaque shader](../../app/assets/vehicle-paints/mega-stick/ojo.gdshaderinc) reads height, emerald, amber and roughness from RGBA. The Cian and Ultravioleta sockets drive emerald × 1.05 and amber × 0.38. On Low, resize each mask before combining intensities. Encode the dominant hue above 73 for emerald or below 71 for amber in pigment alpha. Keep 71–73 dark and use mean roughness 0.46491.

Exclude jade from the brass mask. High and Medium use 0.203 mm relief at 0.44 strength and a stronger coat on both accents. Medium uses 65% of the High coat. Inspect both wing seals, the aft burgundy band and the firewall border. The finish approximates sheen and directional highlights with roughness and coat. Emission adds no local lights. Small hardware uses a single highlight. Radial gold blade bands replace curved stripes for continuity through blur.

### Extra 300 EP: Radiolink T16D

"Signal Sweep": every surface shares one graphic logic. On the fuselage a bold red
wedge runs from the cowl under the cockpit and rises into the fin stripe on the
same curve, over a 0.177 m Radiolink wordmark in a calm white field. Each wing and
stabiliser face carries one bold diagonal red band (31 degrees from the span, from
the tip-cap leading edge back to the root trailing edge) and one thin parallel
band behind it, edged in charcoal on white tops and in white on charcoal
undersides. Large Radiolink logos sit on the clean field ahead of the bands: the
charcoal header logo on top, the official white-on-black logo underneath, both
reading correctly from their side. Red tip caps have charcoal (top) or white
(bottom) outlines. "T16D" is red on the white rudder. There is no radial geometry
and no free-standing hairline.

`build_extra300ep_radiolink.py` bakes this into the four stock covering atlases
(`Film_Ala`, `Film_Fuselaje`, `Film_Estabilizador`, `Film_Deriva_Timon`) at their
delivered sizes. Run it with the pinned visual venv, then `--check` (byte-exact
PNGs, pinned GLB, both logos and font; about 2.5 minutes and 2.5 GB). The design
is evaluated in the GLB's scene metres with 4x supersampling and rasterised through
the stock UVs; every face has its own island, so both flanks and both faces of each
surface read independently. The fuselage UV wraps around the body: U runs tail to
nose, V belly, right flank, top, left flank, belly. Logos keep their aspect, clear of
the right flank's pushrod exits (z 0.45–0.47 and 0.52–0.54 m), the aileron servo
hatches (|x| 0.21–0.25 m underneath) and every hinge. The dark logo is composited
with its brightest channel as coverage, so its black field becomes the charcoal.

Registry bindings change only albedo maps and the shared `Pintura_Roja` cowl
colour; node rules make the spinner, its ring and the wheel pants charcoal. The
cowl's own UV islands are too small for a cowl-side logo. The stock fuselage UVs
shear along the body, most where the turtle deck begins (z 0.24–0.27 m) and around
the pushrod exits, and Godot's simplified mesh LODs then bend flank lettering. The
wordmark sits between those areas, and `node_lod_bias` 32 on `Film_Fuselaje` keeps
it straight at Home framing in 1080p renders; at 16 and 24 the right flank's "k"
and "R" still bent, and staying at 16 would need a wordmark of about 0.155 m.
Finish, Low detail and player skins are otherwise unchanged. Logo provenance and
permission: [sources/radiolink-extra-300-ep](sources/radiolink-extra-300-ep/README.md).

#### Extra 300 EP trials (VQ-02-SK3a)

Run each [trial](../../docs/plans/vehicle-skin-quality.md#one-skin-with-separate-texture-files)
separately with the pinned visual Python. Set `SCRATCH` to an external scratch
directory. Each output directory must be new. Trial mode rejects `--only` and
`--check`. The stock generator and its byte check keep their original commands.

```sh
python tools/skins/build_extra300ep_radiolink.py --trial fin --trial-dir "${SCRATCH:?}/extra-fin"
python tools/skins/build_extra300ep_radiolink.py --trial satin --trial-dir "${SCRATCH:?}/extra-satin"
python -m unittest discover -s tools/skins -p test_extra300ep_trials.py
```

- **Fin** redraws the T16D glyphs at twice the source resolution and bakes
  `radiolink_fin_albedo_high.png` at 4096×2048 from the original geometry and
  curves. Only High uses it. Check both sides against the stock 2048×1024 map.
- **Satin** bakes the fuselage's red wedge into a 1024×512 grayscale
  `radiolink_fuselage_roughness.png`. High and Medium multiply samples by 0.36.
  Byte 85 retains the GLB's 0.12 gloss, and 255 gives the wedge 0.36 roughness.
  Low multiplies the full mask's normalized mean, including padding, by 0.36.

Each run writes one PNG, a complete candidate `vehicle_paints.json` and a
`trial.json` receipt with dimensions and SHA-256 hashes. In a separate disposable
project copy per trial, verify the four stock PNG hashes against `stock_sha256`.
Place the new PNG in `app/assets/vehicle-paints/extra-300-electric/` and the
candidate registry in `app/data/`. Import with mipmaps and verify the actual
bindings at all three tiers. Compare the fin with the stock import settings
and the finish against a lossless mask under moving light. Review matched Home
and flight views at 1080p before considering either asset for release. The small
unit tests use synthetic UV islands and cannot establish a visible improvement.

### P-51D: Radiolink Red Arc

All P-51D finishes share one skin. Read [P-51D finishes](README.md#p-51d-finishes) first; this
section covers only the "Signal" design.

A red nose cap with a white keyline sends red rings back over the charcoal cowl, thick to
thin. The rings lie on spheres centred on the spinner tip. The last one becomes a sweep with a
charcoal edge that climbs past the canopy, widens over the spine and ends in a red fin and
rudder. The aircraft is white above and charcoal below, so its attitude can be read from the
ground.

The official logo appears once on each flank and once on each face of both wings. On the flank
it follows the rising centreline and is drawn only where the skin faces sideways, so it never
shows as slivers from above or below. All parts are painted in the airplane's frame, so the
logo and the stripes cross hinges, joints and doors without a break.

`build_p51_radiolink.py` scales the logo into its atlas, smooths its stepped edges and checks
the shader's `LOGO_RECT`. Run it with the visual venv, then with `--check`. Provenance:
`app/assets/vehicle-paints/p51d-mustang-120/sources/`.

### Twin Porter: Noche de Marfil

The selectable `nuit_ivoire` scheme uses a midnight-blue lower fuselage, warm-ivory
upper surfaces and lacquered champagne pinlines. The waistline rises under the wing;
paired nacelle rings, symmetric wing cuffs, twin-stroke wing medallions and a diagonal
fin detail repeat that movement on the aircraft's actual forms. The molded cockpit
gets dark enamel-like glazing and slim frames; the source has no transparent windows
or modeled interior. Matched satin braces, alloy wheel hubs, small nacelle vents
and access-panel marks finish the close views. The three-blade props combine
graphite faces, contrasting ivory tips, a champagne shoulder and restrained edge
scuffs; their integral spinners wear warm satin-nickel paint with fine turned
colour grain. A render-only, cached vertex-colour mesh cuts the tip paint edges
cleanly despite the source UVs; the blur disc keeps the outer tip band at speed.
Hartzell's [propeller paint guidance](https://hartzellprop.com/taking-care-of-your-propellers-paint/)
informed the high-contrast tip treatment. Scuffs, fasteners, vents and
access-panel marks are omitted at Low skin quality. The model-aligned
shader avoids the source CAD UVs, which overlap and repeat; the original GLB,
articulation, physics and player skin kit are unchanged.
The composition takes its two-tone and restrained trim cues from Bugatti's
[Chiron Sport “110 ans Bugatti”](https://newsroom.bugatti.com/en/press-releases/bugatti-chiron-sport-110-ans-bugatti-a-tribute-to-france)
and [Type 41 Royale](https://newsroom.bugatti.com/en/press-releases/the-royales-influence-on-a-century-of-bugatti).
No logos, artwork or textures from those references are included.

### Twin Porter: Jumper RC · Jump Run

`jump_run` turns the Twin Porter into a drop-zone jump ship ("Freefall"): a
white airframe signed by one red swash that echoes the logo's J. It starts as a
chin under the nose, thins to a belly line under the wordmark and curls up over
the tail cone and across the rudder; a tapering dorsal streak from the windscreen
joins it at the fin. Above the curl sit a white fixed fin and a satin charcoal
rudder with a red trailing edge. Charcoal pinstripes follow the swash. The left side has a red-framed jump door with a
JUMPERS EXIT stencil; three canopies drift just aft of the wordmark; JR-15K is a
fictional nose marking; each nacelle carries a red cheat-line. The Jumper RC logo
appears large on both flanks, upward on both sides of the fixed fin (clear of the
rudder hinge), and across nearly the full fixed chord of both wing halves: above
for the chase camera and, outboard of the wing-brace attachment, below. Its `spatial_shader` binding names a
ShaderMaterial template (`jump_run.tres`) rather than a bare shader, so every
painted part copies the decal atlas with it. The shader projects each atlas cell
per face side in the rest frame: the right flank reads toward the nose, the left
toward the tail, the upper wing from above and the lower wing from the ground.
Atlas cells stay square to the projection plane, which keeps the logo's aspect
on the mesh. Across the logo field the molded round ports and the part seam take
the flank's flat normal and paint, so nothing crosses the wordmark. Build or
verify the atlas with `build_twin_porter_jumper.py` (`--check`); its RECT
constants must match the shader (the JUMP RUN cell is currently unused). Low
omits only the door handle and keeps every logo.

### Avanti artwork

The jet has a factory finish and nine registry finishes. All repaint the stock model and appear in Home after the delivered
paint. `tools/skins/build_vehicle_paints.py` owns every image. The [2026-12-26 audit](../../docs/research/avanti-blender/AV-32/README.md)
records what each finish got wrong before and how it was judged.

**Position first, artwork second.** Designs are drawn in the jet's scene space (metres, all node transforms applied) and baked
through the stock UVs. Do not re-unwrap the GLB, because player kits pin its UVs.

- Wings and tailplane: use `avanti_lifting_frame(atlas, size)`. It computes position and facing for every texel from the exact
  linear layout (U along the span; V < 0.5 above, V >= 0.5 below). Rasterising these parts instead mixes cove and edge faces into
  the skin and leaves wrong-colour lines at the hinges.
- Fuselage, wing doors and fin: use `bake_scene`. These UVs repeat outside 0..1, left and right doors share texels, and the face
  that best faces the skin owns each texel.
- Left and right wings, tailplane halves and doors share one image. Do not put lettering or asymmetric marks there.
- The wing doors reuse the wing image over its leading edge, so mapped finishes give them their own texture.
- **Known limit:** the leading-edge vertices sit at V = 0.5, so the first 3 mm below the edge samples the whole lower half of the
  image. It shows as a fine dotted line from very close in front. Fixing it needs a split seam in the GLB.
- Lettering uses Pillow's basic layout (`TEXT_LAYOUT`), so machines with and without libraqm bake the same letters.

**Hardware.** The registry `base` rules give every finish a one-sided canopy (`"cull": "back"`; the exported shell is closed and
its far wall otherwise shows through as dark shards), paint that does not light itself (the GLB adds 18 % emission; a finish
that glows brings its own emission map), a steel tail ring and dark plywood in the wheel wells. `base_nodes` darken
the tail hinges. `default_nodes` restore the lacquer that the GLB import drops from the factory paint. Match fences, fillets,
gear doors, canopy frame and cockpit to the artwork they touch.

**Reflections.** Metal and lacquer mirror the sky in flight and in Home by day. Judge them with `paint_preview.gd` in its
default `--env=sky`; `--env=flight` turns reflections off and shows both darker than the game.

| Finish | Design and build notes |
| --- | --- |
| Avanti Clásico | The red, blue, white and gold scheme of the delivered A200, traced from photographs with curves in fuselage station and height (`CLASSIC_*`). Gold is the only metal. Own lettering; no manufacturer logo |
| Verde Neón Carbono | Neon hull, twill carbon deck and black numbers. Lettering and sponsor plates sit on flat flank areas. The emission map keeps the neon alive at dusk |
| Sabre Plata | Natural-metal tribute to 1950s USAF fighters with fictional numbers. `build_metal_skin` adds a metal mask and a normal map from a height field. Neighbouring panels differ slightly in tone; wear stays at joints. Red tips below tell the pilot which side is up |
| Steampunk Cobre | Copper wings, blued-iron centre and brass bands on the same bake, plus an emission map for the firebox. The gears share one circular pitch and `mesh_phase` aligns the teeth. The underside carries verdigris |
| Camuflaje Selva | Fictional markings, matte dielectric paint, soft sprayed edges and a pale belly. Only chips expose metal. Roundels sit inboard of the fences (abs x 0.575 m) |
| Marquetería Real | Photographed CC0 veneers: fan inlay on the wings and fin, planked deck, satinwood flanks, stringing, and a compass rose. The builder fetches the photographs into `.tools/skin-sources/marquetry/` and checks each against [sources/marquetry](sources/marquetry/README.md) |
| REVOC Custom | White, REVOC red and graphite with a graphite canopy surround. The logo and emblem are the unmodified originals; never redraw them. The rudder is plain red. `check_revoc.py` compares pixels in CI |
| JETI Ruby | Ruby, graphite and silver lacquer after the DS-24 II Carbon Line. The JETI logo is the original file. Only the fuselage has a roughness map |
| Élan 35 | Racing blue over exposed carbon, with 8192-pixel art on High and half size otherwise. It alone has door liners, instrument faces and colored wheels |

`"albedo_texture": null` and `"emission_texture": null` remove a stock map, such as the tiled carbon trim or the stock glow.
`avanti_shell_lines` draws the real shell joint, hatch, screws and fuel cap on finishes without a normal map.
A full-size fuselage bake peaks near 4 GB and takes minutes: use `--only avanti-s-a200/<finish>_<part>` and run one at a time.

### Big Gasser finishes

Ten finishes on four delivered models. Base, Hot Rod, Delirio and Transparent each have their own GLB and take their finish from
`liveries`. The other six paint the Base model. The [2026-12-26 audit](../../docs/research/big-gasser/BG-15/README.md) has the
before and after captures.

**Drawing.** Never use the exported UVs of the fuselage, fin or cowl: they collapse on vertical sides and smear any image. Every
covering is projected from the airplane's rest pose:

- [surface.gdshaderinc](../../app/assets/vehicle-paints/big-gasser-123/surface.gdshaderinc) holds the shared parts: `rest` position,
  `inside()` for a decal cell, `plate()` for flat parts, `inner_wall()` for the hidden wall of cowl and pants, `upper_side()`.
- [film.gdshaderinc](../../app/assets/vehicle-paints/big-gasser-123/film.gdshaderinc) works in plan millimetres for ironed-on film.
- Choose top or bottom colour with `upper_side()`, which uses height. Vertex normals give a saw-tooth edge along the leading edge.
- `part` is 0 fuselage, 1 wing, 2 tailplane, 3 fin and rudder, 4 cowl, 5 wheel pants.
- Colours go through a `source_color` uniform or `lin()`. A plain number reads differently in Compatibility and in Forward+.
- Dyed clear film needs a higher alpha in Forward+, which blends light: see
  [sunburst_clear.gdshader](../../app/assets/vehicle-paints/big-gasser-123/sunburst_clear.gdshader).

**Hardware.** The `hardware` layer gives the painted skins one-sided glass, the propeller with white tips and dark nylon horns. The propeller
draws in its own axis (`paint_in_pivot`) and hands the spinning disc its colours through `rotor_fade`.

| Finish | Design and build notes |
| --- | --- |
| Base | Red sunburst on white with dark edging. Lettering and stars from `build_big_gasser_registration.py`. Large checks below tell the pilot which side is up |
| Hot Rod | Flames from `build_big_gasser_hot_rod.py`, continuous over cowl, wings and tail, over candy red below |
| Transparent | The Base drawing in blue and red dyed film over the modelled frame. The cowl and pants are painted fibreglass |
| Delirio | The owner's artwork in the GLB. Only canopy and propeller are added |
| Silver Mustang | Polished body and silver-lacquer wing, as on the real P-51. Marks from `build_big_gasser_mustang.py` |
| Blackbird | Corrugated inner wing bleached by heat, thin red lines, low-contrast stencils |
| Fauxrari, Monza 27 | Two different reds and two different undersides, so they are told apart in flight |
| Diamond, Diamond GP123 | Shared stone shader. Cuts let part of the sun through in the shadow pass. `gp123.gdshader` lifts the castings' baked colours |

Run the generators with `.tools/visual-venv/bin/python`; another Pillow version draws the lettering slightly differently.

### Procedural Stik atlas

The basic Stik, its three glow variants and electric 6S use generated covering,
not a paint GLB. Inspect `app/aircraft/ugly_stik_finish.gd` and the source
`assets/aircraft/ugly-stik-60/appearance.json` before authoring. The following
coordinates are in the 1024-unit design space of the 2048-square texture:

| Region | Atlas coordinates | Constraint |
| --- | --- | --- |
| Wing | x 0..1024, y 16..240 | Upper and lower faces share UVs; use geometric marks, not lettering. |
| Fuselage | x 8..1016, y 280..520 | Nose to tail; opposite flanks are separately mapped about y=400. |
| Fin | x 32..480, y 544..976 | Both sides share UVs; use symmetric insignia or chevrons. |
| Dorsal | x 544..1008, y 544..1008 | Overlaps the hatch and stabiliser underside. |
| Stabiliser underside / hatch | `stab_unwrap` / `hatch` in appearance.json | Keep all maps consistent when these regions overwrite the dorsal design. |
| Uniform faces | (512,10), fin edges near (41,553) | Stabiliser tops and some caps cannot carry independent panel detail. |

Mirror complete fuselage label boxes around y=400 (`y0,y1 -> 800-y1,800-y0`)
and rotate opposite-flank lettering 180 degrees. Mirroring only each text image
can reverse the vertical label order. Review both flanks without wing occlusion.
Letter heights refer to actual atlas pixels, not the 1024-unit design space.
Logos also need UV-density compensation to retain their proportions on the mesh.
The fin has 448/0.31 U units per metre and 432/0.215 V units per metre: an emblem
with its original raster aspect appears about 1.39 times too wide. Compress its
atlas width by their ratio (about 0.719) relative to height. Keep a whole emblem
clear of the relieved fin/rudder hinge near x=318; sharing a texture does not make
the two moving surfaces one decal surface.

Wing U/V densities are 1024/1.524 and 224/0.3048 units per metre; the fuselage
uses 1008/1.082294 and 240/0.3. Compensate these ratios too. Check the tapered
flat-side outline before placing flank labels: an upright atlas label can still
wrap under the belly. Keep wing access plates clear of the aileron hinge near y=215.

Bind the main artwork to `classic-covering-v4`, the matching dark gap atlas to
`classic-covering-gap-v1`, and recolour the solid ventral fin `skin:b00e28ff`.
Preserve the gap's dark, nonmetallic finish. `same_as` shares the electric
family's base finishes, not its selectable skin records: register a new skin in
both `jensen-das-ugly-stik-60` and `stik-electric-6s`. Never change geometry,
UVs or the source livery merely to add a stock paint; custom kits pin that identity.

Layering must replace height as well as colour: clear old relief before painting
a flat hatch or a replacement panel grid. Inclusive drawn borders must also be
included in recolouring crops, or their old bright pixels bleed through mipmaps.
For bare metal, keep dielectric paint separate in the metallic map. For black
coating, keep most of the mask nonmetallic and reserve exposed metal for scuffs.
At Low, retain metal/paint boundaries, use the roughness mean and omit replacement
normal detail rather than inheriting the stock film's sagging normal map.

Use the owning `build_stik_*.py --check`, native Home/flight review at 1920x1080,
and the affected paint/skin tests. On shared hosts follow
[admission](../testqueue/README.md): wait patiently behind other sessions and use
the time for authoring/review. Import time counts toward a job's deadline;
complete compatible caches avoid repeated full-scene imports. Recover a timed-out
submission from its saved receipt before registering another job.

### Ugly Stik: NEON RONIN (US-V19)

`build_stik_cyberpunk.py` authors the cyberpunk covering for the basic Stik, its
three glow configurations and electric 6S. Run it with the visual venv; `--check`
compares the three 2048-square PNGs byte for byte. It reuses the shared CC0 carbon
weave and the bundled OFL Noto font. The registry binds albedo, selective emission
and roughness to instance-owned film materials, retaining the stock film normals.
The stock material adds its emission colour to the map: black emission colour
keeps the carbon dark while the map alone supplies the luminous traces.
Low skin quality skips the roughness map and uses its recorded mean instead.

The stock atlas and custom-kit identity stay unchanged. Both wing faces share UVs;
the acid-yellow belly keel and striped stabiliser underside provide the underside
markings. Fin lettering shares UVs and mirrors on the opposite face. Rebuild the
paint from this source, never edit the generated PNGs. Review Home and flight at
1920 × 1080 and run `test_vehicle_paint.gd` plus the Stik skin-fleet checks.

### Ugly Stik: SILVER ACE (US-V20)

`build_stik_silver_ace.py` generates a fictional early-USAF natural-metal scheme
for the basic, glow and electric Stiks. Run it with the visual venv; `--check`
verifies four 2048-square PNGs, source hashes and the recorded roughness mean.
The public-domain USAF roundel, OFL stencil font and their provenance are in
`sources/silver-ace/`; the brushed roughness reuses the shared CC0 Metal009 map.

Albedo supplies alloy tones, markings and wear. Independent metallic and roughness
maps separate bare, polished and oxidised panels from dielectric paint and grip
strips; an OpenGL normal map supplies flush rivets and recessed panel joints.
These are artistic finish estimates. The skin adds no mesh geometry or emission.
At Low, metal/paint boundaries remain while normal and roughness detail are omitted;
the recorded roughness mean keeps the overall sheen. Returning to factory or
NEON RONIN restores its own material finish.

The stock wing and fin UV sharing still applies. Wing and fin insignia are symmetric;
readable serials are on the two unwrapped fuselage flanks. Stabiliser tops and
some end caps sample a constant metal patch, so they cannot show separate rivet
detail. Dorsal/hatch/underside overlaps are retained. Validate with
`test_vehicle_paint.gd`, the two Stik families in `test_skin_fleet.gd` and native
1920 × 1080 review of the metal under changing view angles.

### Ugly Stik: BLACKBIRD (US-V21)

`build_stik_blackbird.py` generates an SR-71/A-12-inspired charcoal tribute for
all five Stiks. Four 2048-square maps describe dark thermal panels, flush rivets,
subtle titanium scuffs and sparse muted-red safety marks. The black coating is
dielectric; only exposed scuffs have metallic response. No emission or clearcoat.
Panel roughness varies; Low substitutes the recorded mean and omits normals.

Run with the pinned visual venv; `--check` verifies PNG bytes, authoring source
hashes, roughness mean and a coarse atlas red-area limit. The visual review must
still inspect visible red coverage. It reuses `MetalAtlas` authoring utilities,
the shared CC0 Metal009 roughness and bundled OFL Noto font. The inherited USAF
source is verified but no insignia is painted on BLACKBIRD.

Keep text on the separately mapped fuselage flanks. Wing and fin UVs are shared
and use geometric marks; stabiliser tops and some edges retain uniform charcoal
patches. Clearing height before an overlapping region is repainted keeps its
normal map consistent. Validate with `test_vehicle_paint.gd` and native
1920 × 1080 review of both sides and Low detail.

### Ugly Stik: HONEYBEE (US-V22)

`build_stik_honeybee.py` generates honey-yellow film, charcoal abdomen bands,
subtle honeycomb artwork and a bee emblem for all five Stiks. Two 2048-square
maps cover albedo and roughness. The finish is dielectric with a protective
clearcoat; the satin black bands have different roughness from the yellow film.
It retains the original film normals, including when returning from BLACKBIRD.
There is no emission. Low uses the recorded roughness mean.

The bee is the CC0 Openclipart artwork "Simple bee from above" by matzekatze;
unaltered source downloads, licence and hashes are in `sources/honeybee/`.
The builder compensates the fin's UV density to preserve its on-aircraft aspect
and keeps the whole emblem on the fixed fin. It recolours inverse luminance times
alpha, retaining the original negative-space stripes. Dark bands reuse the
shared CC0 carbon texture; lettering uses the bundled OFL Noto font.

Wing marks are geometric because the two faces share UVs. The bee emblem is
bilaterally symmetric for the shared fin; readable lettering stays on the two
fuselage flanks. Uniform tail-top patches and overlapping dorsal/hatch/underside
regions retain the stock mapping. Run the owning generator with `--check`,
`test_vehicle_paint.gd` and native 1920x1080 review once admitted by the shared
queue. Do not regenerate geometry for this paint.
