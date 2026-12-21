# Aircraft skin toolkit

The registry at `app/assets/skin-kit/models.json` covers eleven visual families:
Ugly Stick (basic and three glow configurations), electric 6S, Extra 300S, Extra 300 EP,
P-51D, Corsair, Vantage Jet, Turbo Lumber, MoonRunner X99, Twin Porter and HX-700/X-Cell.
Kits use the same paint bindings as the runtime.
See [the skin contract and player flow](../../docs/AIRCRAFT-SKINS.md).

## Stock source inventory

Run [the source audit](audit_stock_paints.py) on its own to check declared resources, including optional High textures, without starting Godot. To include the actual Home providers and their tier choices, use a fresh scratch directory on an admitted host. Run from the repository root.

```sh
work="$(mktemp -d)"
python3 tools/godot/run_checked.py --timeout 120 --require-text "0 failed" -- \
  "$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script res://tests/test_skin_inventory.gd -- --report="$work/home.json"
python3 -B tools/skins/audit_stock_paints.py --inventory "$work/home.json" --out "$work/stock.json"
```

The join checks the registry hash. Regenerate both files after changing any source. `home.appearances` lists the vehicle, visual family, build ID, kit, scene and direct dependencies per tier. `families` records shared bases, optional components and layer references. `rules` keeps the authored material names, node patterns, colors, maps and finish values. `resources` contains source hashes, image headers and import settings. Source bytes count each direct path once per appearance and tier. They exclude indirect inputs, decoded buffers, renderer allocations and optional player archives.

The audit catches duplicate JSON keys, unknown finish fields, broken layer references, missing files and invalid Low roughness means. It does not merge glob matches, inspect decoded pixels or prove a surface was painted. Run [binding tests](../../app/tests/test_skin_bindings.gd) and the [built appearance probe](../../research/performance/README.md#one-stock-appearance-vq-02-sk0) for those runtime checks.

## Avanti REVOC release check

Run the following command with the pinned visual environment.

~~~sh
"$(app/tests/visual-env.sh)" tools/skins/check_revoc.py
~~~

The checker rebuilds the four RGB atlases from the Avanti mesh and REVOC artwork. It verifies PNG integrity, dimensions, colour mode and every decoded byte. It refuses added metadata, animation and alpha. Lossless compression can change the PNG bytes across platforms. The general generator still supports byte-exact checks in the original encoding environment.

## Generate

Run `python tools/skins/build_guide.py` and `--check` first. The guide includes
all nine simulator languages, image and Blender prompts, and community submissions.

For a guide-only update, regenerate the standalone guide, then run
`python tools/skins/build_guide.py --refresh-kits --output-dir <fresh-external-scratch>`.
This copies the registered ZIPs while replacing only `guide.html`, checks every
other entry's digest and attributes, and leaves the source archives untouched.
Review and install those ZIP copies in the checkout, then run
`python tools/skins/test_skin_kits.py`. No Blender rebuild is needed when the
models, paints, metadata, scripts and original rights notices are unchanged.
Use `python -m unittest discover -s tools/skins -p test_guide_refresh.py` for the
documentation-refresh boundary.

For an authorized supplemental-notice update, run
`python tools/skins/build_guide.py --refresh-notices --output-dir <fresh-external-scratch>`.
This replaces only `BETA-DISTRIBUTION.txt` from the registered family's source
notice, or the project's own `ASSET-LICENSE.txt` provenance notice for Twin Porter.
It retains original third-party licences, guides, artwork, models and metadata.
Review and install the resulting ZIP copies, then run the same checks above.

The procedural families and Turbo Lumber need a prepared scene. Run the
checked Godot exporter for each of `jensen-das-ugly-stik-60`, `stik-electric-6s`, `gp-extra-300s-60`,
`p51d-mustang-120`, and `turbo-lumber-evolution`:

```powershell
$GodotWindows = (Resolve-Path '.tools/Godot_v4.8-beta2_win64_console.exe').Path
python tools/godot/run_checked.py --timeout 180 -- $GodotWindows --headless --path app --audio-driver Dummy --script ../tools/skins/export_procedural.gd -- <family> <absolute-output-directory>/<family>.glb
```

Create the output directory first. The exporter validates the stock model before
copying it, applies the same paint mapping as the runtime and reports its identity.
The neutral six-view starters for Extra, P-51 and Timber are not stock-paint bakes;
unchanged packaging yields neutral paint. Projection overlaps and seams are
intentional limitations documented in the guide. Both Ugly Stick families retain the
existing covering atlas; electric 6S has its own model and package identity.
Hidden maintenance/fracture subtrees are omitted from the editable
kit copy where required for glTF import; runtime nodes remain intact.

Then use Blender 5.2.2:

```sh
blender --background --factory-startup --python-exit-code 1   --python tools/skins/build_skin_kits.py -- --prepared-dir <absolute-output-directory>
```

Optional trailing family IDs rebuild only those kits; `--output-dir` builds into
scratch. The generator checks imported GLB hashes or prepared-scene hashes against
the registry, and writes each ZIP atomically. Source deliveries and stock GLBs
are unchanged. `.blend` output need not be byte-identical across rebuilds.

Each kit contains `Aircraft.blend`, `Export OpenRC Skin.py`, `pack_image.py`,
`kit.json`, numbered `Paint-NN.png` / `UV-NN.png` pairs, `README.txt` and `guide.html`.
The guide is stamped with its aircraft family. `kit.json` records material groups,
base-color factors, source dimensions, template kind and stock compatibility hash.
The HX boom is proportionally reduced from 8192 × 880 to 4096 × 440.
The Turbo Lumber and MoonRunner kits also include the original asset attribution
and beta-specific distribution notice. Their technical paint-editing workflow
does not itself establish permission to modify or redistribute the asset.

## Stock vehicle paints

Built-in paint schemes are separate from the player kits above.
`app/data/vehicle_paints.json` lists them per vehicle: an
always-on `base` (the HX-700 carbon fibre, which the Blender export left as a
white unbaked procedural) and named skins chosen in Home's paint gallery.
`app/render/vehicle_paint.gd` applies them as per-instance `StandardMaterial3D`
copies matched by glTF material name, before lights, rotor blur and damage copy
the materials. Saved choices: `[liveries]` for the helicopter, `[vehicle_skins]`
for the cars. The agent workflow is the `openrc-skins` skill.

### Stock glazing and opacity

For a standard material, omit `transparency` to keep the imported mode or declare
one of the following in a material or node binding.

| Mode | Use | Projected shadow |
| --- | --- | --- |
| `opaque` | Solid panels including the MT8's printed smoke windows | Solid |
| `blend` | An alpha-blended surface such as clear film | Excluded |
| `depth_prepass` | Glazing with a depth prepass, including Élan 35 and the HX-700 visor | Solid |

`albedo` accepts an sRGB tint with optional alpha. For either transparent mode,
an optional numeric `opacity` from 0 to 1 replaces that alpha factor. The
texture's own alpha still multiplies the factor. Keep glass and opaque frames
on distinct targets. A change in shadow casting requires a fresh preview build.
The legacy `glazed_albedo: true` flag means `depth_prepass`. Do not combine
it with the new fields or assign them to a custom shader.

Run the [stock finish comparison](../../docs/tools/graphics.md#stock-finish-comparison)
to inspect direct sunlight and gray-card contrast. Check the assembled model
separately for overlapping glass, cockpit visibility and blade motion.

### HX-700 factory and Nácar Abisal

Home offers **Original** (cobalt and coral) and **Nácar Abisal** (ivory, petrol
and copper) for the X-Cell helicopter. Run `build_hx700_canopies.py` and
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

### Packed roughness and metal trial (VQ-02-SK4)

Keep the grayscale `roughness_texture` and `metallic_texture` masters. Only
trial `packed_rm_texture` on a standard material when the two masks use the
same dimensions, UVs, filtering and mip chain. Use a linear RGB texture with
red fixed at 255, roughness in green and metallic in blue. Leave occlusion on its
existing binding. Record the standalone roughness mean in `detail_map_means`.

High and Medium select the same texture for both slots. An unavailable pack
falls back to the separate files and records both paths in
`vehicle_paint_fallbacks`. Low uses the standalone metal mask and scalar
roughness. Replacing either source in a layer discards the inherited pack.
Use `"packed_rm_texture": null` to switch back to the originals explicitly.

Run the [comparison](check_packed_masks.gd) with the pinned editor on a
[desktop render host](../../docs/tools/test-hosts.md) with BC1 and BC7 support.

```sh
python3 tools/godot/run_checked.py --timeout 120 --require-text 'Packed mask comparison: complete' -- \
  "$(app/get-godot.sh)" --path app --audio-driver Dummy --windowed --resolution 320x200 \
  --script "$PWD/tools/skins/check_packed_masks.gd"
```

The tool reads the original grayscale PNGs, builds mipmaps, compresses the
candidate in memory and binds it to the HX-700 tail blades and Ugly Stik film
through the production builder. It reports compressed image bytes across all
mips and top-level mean absolute and peak errors against each source in 8-bit
units. The separate baseline uses the installed textures decoded to L8.
Completion verifies the binding. Review the errors and highlights before
adopting a pack. No files are installed or changed.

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

The procedural P-51D has no UVs: its stock finish (`app/aircraft/p51d_finish.gd`)
draws from object-space positions per part. The registry's `covering`
(`p51d-mustang-120/radiolink_red_arc.tres`) replaces each finish copy, as on the
Extra 300S; `vehicle_paint.gd` copies every uniform both shaders declare (part,
panel lines, wing and tail numbers) from the stock material. A real renderer
reports shader defaults for unset parameters, so the copy cannot be selected by
"unset". The "Signal" design starts at a red nose cap with a white keyline; red rings
on spheres centred on the spinner tip circle the charcoal cowl aft of the exhaust
stacks, thick to thin. The outermost leaves as a charcoal-edged sweep that rises
past the canopy, widens over the spine and ends in a red fin and rudder, where a
white speed stripe carries the logo along its axis. The hero logo sits on the white
aft flanks, centred on the widest line and tilted with the rising centreline so it
never shows as slivers from above or below (it is also masked by normal). Smaller
repeats sit on the outboard upper wing panels (visible from both 3/4 views) and the
outboard undersides (clear of the gear at x 0.45 m and the pitot at x 1.14 m). A
wave on both wing faces stays ahead of every hinge, ends in the red tips and
crosses the belly and scoop; the stabiliser and elevator tips are red with a
charcoal keyline (elevators are recognised as the only plain parts beyond that
span). Panel lines stop around the logos. Node rules make the spinner, cowl band,
rudder, rudder tab and wing tips red and the anti-glare panel and carburettor
intake charcoal.
`build_p51_radiolink.py` scales the logo into its atlas and checks the shader's
`LOGO_RECT`; run it with the visual venv, then `--check`. Provenance:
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

Helper tools (Python from `.tools/visual-venv`, Godot windowed for renders):

```sh
python tools/skins/glb_inspect.py <model.glb> [--material <name>]   # materials, nodes, bounds, UV traps
python tools/skins/paint_audit.py <model.glb> <mat>[,<mat>] <W>x<H>  # texel density, stretch, conflicts
python tools/skins/normal_mip_audit.py <normal.png> [more-maps...]  # RGB normal variation at 2, 4 and 8 texels
python tools/skins/test_paint_audit.py
<godot> --path app --audio-driver Dummy --windowed --resolution 320x200 \
  --script ../tools/skins/paint_preview.gd -- --vehicle=<id> --skin=<id> --out=<abs dir> [--views=...] [--zoom=1]
```

Inspect unassigned and UV-less primitives before choosing a part atlas.
The shared stock reader expects indexed triangles with float positions, normals
and UVs. Each requested material needs some usable UV area. The audit measures
the ratio between the strongest and weakest sampling directions. Use its
weak-direction letter estimate as a starting point and inspect the intended
island. The 512² grid compares triangle centres and can miss overlaps.

For RGB tangent normals with dimensions divisible by eight, compare the
length loss of block averages before renormalization. Higher loss identifies
maps worth a moving-light review. See the [method and stock comparisons](../../docs/research/vehicle-skin-rendering-2026-12-20.md).

`paint_preview.gd` builds the vehicle through the game's builders (aircraft ids,
`xcell-60-research` for the HX-700, or an RC car id). It saves 1600×1000 studio
views by default. Set `--size=1920x1080` for matched captures. Both studio
scripts accept `--skin-quality=scene|low|medium|high` and independently
`--aircraft-detail=low|balanced|full`. With the default `--skin-quality=scene`,
prefix `OPENRC_SCENE_DETAIL=low` to check Follow scene at Low.

Bindings may set albedo/emission colours and maps, metallic, roughness,
clearcoat, and object-space triplanar detail: the shared CC0 twill-carbon,
brushed-metal and rubber maps in `app/assets/vehicle-paints/shared/`
(ambientCG, see its `LICENSES.txt`). With a `roughness_texture`, `roughness`
is its multiplier. Low skin quality skips replacement normal and roughness maps.
Keep albedos out of pure black (charcoal plastic and rubber sit near sRGB
`#19`–`#20`) and keep `Pala_Carbono` dark: the rotor blur samples its colour.

Per-part rules use the same mesh-node globs. `base_nodes` always applies (part
finishes such as TiN shock shafts, powder-coated springs, glass-filled nylon
arms or red urethane bump stops); give it finishes, not colours a skin changes.
`default_nodes` applies with the delivered paint, and a skin's `nodes` with that
skin, for parts that carry a scheme's own colours, for example the MT8's
machined shock bodies and anodised caps. A skin may map exact mesh-node names
to minimum Godot LOD biases in `node_lod_bias` when simplification distorts a painted
line. REVOC Custom uses this on the Avanti fuselage. Changing skins restores the
original node bias.

A fixed-wing skin from this registry appears in Home's paint gallery after the
delivered liveries and repaints the default asset (no livery GLB of its own). The
Avanti jet's "Verde Neón Carbono" is designed in the jet's scene space (all node
transforms applied) and baked through the stock UVs. Those UVs need three
precautions, all in the builder:
- They repeat outside 0..1, and the bake wraps them as the sampler does.
- Left and right parts share mirrored UVs, so the bake folds about X = 0.
- Cove and edge faces share texels with the skin, so the face that best faces the
  skin direction owns each texel.

The stock wing doors reuse the wing image over the wing's leading edge, so the
skin gives them their own texture.

"Sabre Plata" adds a metallic mask and a normal map baked from a height field
(panel grooves, flush-rivet dimples, oil-canned skins); slopes use each texel's
scene-space size and stop at UV-island borders. Compatibility flight and Home
disable sky reflections (`render/atmosphere.gd`), so its bare panels use a partial
metallic share (0.44-0.70) instead of 1.0, which would read near-black there.
`"albedo_texture": null` and `"emission_texture": null` remove a stock map (the
tiled carbon trim, the stock glow). Its design layers are per texel, so the
builder evaluates them in chunks to bound memory.
"Steampunk Cobre" reuses that bake (`build_metal_skin`) with an emission map. Its
gears share one circular pitch and `mesh_phase` aligns each tooth with the
neighbouring gap, so the drawn gear train meshes.
"Camuflaje Selva" (fictional low-visibility markings) reuses the same bake with dielectric
matte paint; only chips expose metal. Its stabiliser patches vary along the span only,
because the stock stabiliser UVs let faces several centimetres apart share texels and a
3-D pattern shatters there. Wing roundels sit inboard of the fences (|x| 0.575 m).
"Marquetería Real" lays photographed CC0 veneers (ambientCG) in scene space with
book-matched leaves, stringing, cross-banding, compass-rose medallions and Cinzel
numerals; control surfaces get their own woods from hinge lines fitted to their stock
primitives. The photographs stay out of Git: the builder fetches them into the ignored
`.tools/skin-sources/marquetry/` and verifies each against
[sources/marquetry](sources/marquetry/README.md). Its stabiliser grain runs chordwise
for the same shared-texel reason.

Fixed-wing families may have entries too. `AirplaneBuilder.build` applies a
family's base right after model validation, before lighting, customization or
paint kits copy materials. The procedural Ugly Stik materials are named
`profile:colour` (`aluminum:858d91ff`) and are shared across parts (wheel hubs
and engine case), so the Ugly Stik landing-gear finishes bind by node:
rubber-grain tyres, brushed hubs, the brushed 2024-T3 strap, piano-wire nose leg
and black-oxide collars. `stik-electric-6s` reuses them with `same_as`.

A vehicle may also define `layers`, applied only on request
(`VehiclePaint.apply(root, id, skin, ["inspection"])`). A layer binds by material
name or, under `nodes`, by mesh-node glob with `"*"` for all of a node's
materials. The HX-700 `inspection` layer is the colour key of the advanced
mechanics view (`app/tools/inspect_hx700.gd`). Orange is servo input, red the
fixed swashplate and blue rotating parts. Violet is the swashplate driver, yellow
the pitch links and green tail control. Steel, nylon, screws and carbon keep
their real finish. Painting is authoritative for its own copies, so a layer
switched off returns those surfaces to their base finish. Do not bind the
articulated landing gear's `Plastico_Grafito`. A duplicate of that imported
material on its surface logs a dummy-renderer error when the model is freed. The
mechanics view's fresh technical gear materials do not.

Every texture there imports with mipmaps and high-quality VRAM compression;
normal maps also set `compress/normal_map=1`. Godot only detects 3D use in the
editor, so set these in the `.import` files of new textures, then reimport.

Generated textures (canopy and boom liveries, re-tinted Monster Car 2 livery and
emission maps) come only from assets already in the repository. Canopy designs,
including the mirrored "HX-700" lettering (Noto Sans, SIL OFL), are evaluated in
the canopy's model space and baked through its plan-projected UVs:

```powershell
.tools/visual-venv/Scripts/python.exe tools/skins/build_vehicle_paints.py
.tools/visual-venv/Scripts/python.exe tools/skins/build_vehicle_paints.py --check
```

`--check` is byte-exact with the visual venv's Pillow 12.3.0 and NumPy 2.5.3;
another Pillow/FreeType build may anti-alias the lettering differently.
Import new outputs once with Godot `--headless --path app --import`. A colour-only
skin (all MT8 schemes) needs no texture: edit the JSON only.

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

## Export and check

From an extracted kit, edit the paint images and run standard-library Python 3:

```sh
python pack_image.py --output my-design.orskin --label "My design"
```

A single-image kit also accepts an explicit PNG argument. The legacy X8 packer
calling convention remains supported. For Blender painting, run the embedded
exporter or use:

```sh
blender --background --factory-startup Aircraft.blend --python-exit-code 1   --python "Export OpenRC Skin.py" -- --output my-design.orskin --label "My design"
```

The exporter rejects geometry, UV, material-slot and unsupported-shader changes.
It emits only paint materials and PNGs, deduplicating shared textures. The image
packer checks bounded PNG decoding, dimensions, checksums, aggregate pixels and
atomic failure. The runtime independently validates the archive and exact stock
identity; it applies instance-owned materials to the verified model.

From the repository root:

```sh
python tools/skins/build_guide.py --check
python tools/skins/test_pack_image.py
python tools/skins/test_skin_kits.py
```

Use the [checked Godot runner](../godot/README.md) for:

- `res://tests/test_custom_skin.gd`: malformed archives, compatibility, isolation
  and existing X8 imports.
- `res://tests/test_skin_fleet.gd`: every catalog ID, import/selection, texture
  assignment, stock geometry and wrong-family rejection.
- `res://tests/test_procedural_skin.gd`: projected geometry, LODs, preserved shader
  coordinates and material properties. Re-encoding a copied Godot mesh can change
  normals/tangents by less than 0.0002; triangle positions remain unchanged.
- `res://tests/test_skin_tools.gd`, `test_livery_picker.gd`,
  `test_aircraft_liveries.gd` and `test_ui_preview_requests.gd`: dialog, selection
  and preview regressions.

The adapter compatibility hash binds the verified model manifest and adapter
source; Timber additionally binds the visual-detail layer used before mapping.
Exported applications carry those source proofs and the kit JSON. A changed
mapping requires regenerating identities, prepared scenes and kits together.

The [TT-21-R1 LOD repair](../../docs/research/timber-integration/TT-21/lods/README.md)
keeps the distributed Timber paint identity through one exact, reviewed old-kit/new
runtime-identity pair. Base geometry/paint mapping and existing kit bytes are unchanged;
unrelated identities and future source drift remain rejected. Its `source_sha256`
generation fingerprint is separately updated to the repeated pinned-engine export.

The Stik and Extra retain their distributed paint identities through separate
exact old-kit/current-model pairs. A same-engine comparison of the historical
assemblies found identical target paths, transforms, mesh arrays, UVs and materials
on all 19 Stik and 14 Extra paint surfaces. The Stik engine loading change leaves
its paint unchanged; the Extra propeller correction changes non-paintable geometry,
so its starter was regenerated to show the current propeller. Source fingerprints
were refreshed from repeated beta2 exports. The electric kit uses its own verified
overlay and adapter identity, and does not accept basic Stik packages.

## Evidence

US-V19, 2026-11-14: NEON RONIN was selected through the Spanish Home paint gallery
and reviewed in Home and flight at 1920 × 1080 on Windows, Godot 4.8-beta2,
GL Compatibility and an RTX 3090. Top, underside, opposite side and night views
confirmed atlas placement, the cyan ventral fin and emission confined to traces.
The visual session's final skin records match the workspace and frozen test input;
captures are outside Git at `D:/OpenRCsimulator-evidence/neon-ronin/`. The session
reported no error-level engine records; loading/catch-up hitches were present.
The checked `test_vehicle_paint.gd` run passed 1,621 assertions with zero engine
errors or warnings. The generator's three maps passed byte-exact `--check`.
These are visual checks, not a sustained performance qualification.

US-V20–US-V22, 2026-11-14: SILVER ACE, BLACKBIRD and HONEYBEE were reviewed on
the basic Stik in native Home and flight at 1920 × 1080, Windows, Godot 4.8-beta2,
GL Compatibility and an RTX 3090. Both flanks, top, underside and Low detail were
inspected. SILVER ACE's final roundels retain their proportions and clear the
hinges; shared wing faces carry no lettering. HONEYBEE's complete bee emblem
stays on the fixed fin; source hardware partly obscures its first-flank label.
The final owned session passed with no crash or leaked objects. Loading and
catch-up hitches and the existing inertia information remain in the logs.

Checked tests passed 1,880 vehicle-paint, 181 stock-livery, 285 picker and 47
custom-skin assertions: 2,393 total, with zero engine errors or warnings.
Paint checks cover all five Stik IDs, repainting and Low. Mask assertions read
imported textures, including CPU decompression when required. All three generators
passed `--check`; the seven downloaded originals also retained their recorded
hashes through a fresh Git archive. Captures stay outside Git in
`D:/OpenRCsimulator-evidence/{silver-ace,blackbird,honeybee}-20261114/`; checked
reports and source identities are under `honeybee-20261114/checks/` there.
This evidence qualifies the reviewed appearance and targeted software behavior,
not sustained performance, physical validation or an exported application.

The original X8-only integration was checked on Windows on 2026-10-28 with Godot
4.8-beta1 and Blender 5.2.2. It passed 36 importer, 114 dialog, 285 picker, 179
stock-livery and 25 preview checks. The supplied shark image was subsequently
packaged without resizing and inspected at 1920 × 1080 in Home and a short flight;
it was usable with visible panel discontinuities and asymmetric markings.
See the [dated prompt findings](../../docs/research/aircraft-skin-prompts-2026-10-28.md).

Fleet evidence is retained under ignored `tmp/skin-standard-*` and checked-runner
reports under `tmp/godot-checks/`. ZIP tests exercise real image packing for every
family; Blender checks reopen all eight starters and export them. Review captures
stay outside Git. These checks establish source-workflow behavior, not published
desktop-package acceptance, image-generator reliability or flight-model validation.
A full `app/test.sh` run has not been claimed for this changing shared checkout.

Fleet integration on Windows, 2026-10-28: the checked runner passed 552 fleet,
3,458 mapping/LOD, 147 dialog (nine locales and all eleven kit selections),
36 importer, 285 picker, 179 stock-livery and 25 preview assertions. All eight
translation catalogs covered 2,573 source messages. The guide, seven PNG-packer
tests and two fleet ZIP/round-trip tests passed. The fleet comparison destroys
children before parents because simultaneous detailed Timber trees expose a
material-lifetime error during whole-subtree teardown in the dummy renderer;
engine diagnostics remain enabled.

Actual 1920 × 1080 debug-bridge runs loaded the helicopter skin through Home and
into its flight route, retained selection after restart, and rendered diagnostic
atlases on Extra, P-51 and Timber. Timber retained its custom paint in a short
flight and returned to stock paint afterward. Both owned rendered sessions ended
with no engine error records, crashes or leaked objects. Export-plugin parsing
passed; an exported application was not produced or qualified by these checks.

Release repair on Windows, 2026-11-09 (`755eb8813`): the checked fleet passed 628
assertions, packaged source proofs passed 339, and an isolated host loaded the
final PCK with 54 paint/resource assertions. Blender 5.2.2 reopened and exported
the regenerated electric and Extra starters; decompressed archive scans found no
local paths. Both exported paints were inspected in Home and the flight route at
1920×1080 using GL Compatibility on an RTX 3090, including moving controls.
The owned session stopped with no reported crash, leaked objects or error-level
records; hitches and experimental-aircraft warnings remain recorded. Evidence is
outside Git under `D:/OpenRCsimulator-evidence/release-skins/`. This does not
qualify a distributable executable, sustained performance or physical behavior.
