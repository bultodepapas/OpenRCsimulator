# Vehicle skins and quality tiers

**VQ-02 implementation in progress.** A player selects one skin. An artist can change the wing graphics, cockpit glazing, wheel finishes or blade tips independently. One recipe binds the files and colors to the model and selects the required detail for **High**, **Medium** or **Low**. High preserves the best current finish and is the first place to qualify improvements. Every tier must preserve the design, material character and orientation cues.

[Visual quality](../VISUAL-QUALITY-PLAN.md) owns the rendering policy. UI owns selection and settings, vehicle owners supply bindings and assets, AE owns Workshop, and PT and DT qualify cost and delivery. The [roadmap](../../ROADMAP.md#graphics-landscape-and-readability) sets priority. The [AAA rendering study](../research/vehicle-skin-rendering-2026-12-20.md) records the first SK0 audit tools and shadow collection changes.

## Implementation status

| Step | Implemented in source | Still to qualify |
| --- | --- | --- |
| SK0 | The [stock source inventory](../../tools/skins/README.md#stock-source-inventory) joins Home choices and predicted resources to authored rules, image headers, file hashes and import settings. The [single-model probe](../../research/performance/README.md#one-stock-appearance-vq-02-sk0) joins active surfaces to their materials, colors, transparency and assigned textures after a real Home build. | Complete per-part UV, indirect shader input, residency and timing measurements. Capture baselines before changing artwork. |
| SK1 | [HomePaints](../../app/app_state/home_paints.gd) shares provider order and default build IDs. [VehiclePaint](../../app/render/vehicle_paint.gd) stages surface, mesh and LOD changes and [checks required maps and artwork targets](../../app/tests/test_skin_bindings.gd) before applying them. | Complete source revision checks, player-facing diagnostics and rendered comparisons across families. |
| SK2 | [SkinQuality](../../app/render/skin_quality.gd) drives the localized setting, previews and new builds. Lumber, Mega Stick and animated blimp interiors consume the selected detail. [Preview tests](../../app/tests/test_skin_quality.gd) cover late delivery, failure, reversal, re-entry and Workshop scale. [Calibration](../../app/tests/test_auto_calibration.gd) checks the installed finish before sampling and separates verdicts by mode and tier. | Exercise resize during staged loading, retained models and export caches on rendered targets. |
| SK3a | The [Extra EP trial generator](../../tools/skins/README.md#extra-300-ep-trials-vq-02-sk3a) writes one candidate texture, a matching registry and a hash receipt per experiment. Shipping assets and kits are unchanged. | Check close views, motion and cost on target hardware before promoting either trial. |
| SK3b | [Explicit glazing modes](../../tools/skins/README.md#stock-glazing-and-opacity), single application of HX-700 rotor tint and [matched sun and gray-card checks](../tools/graphics.md#stock-finish-comparison). | Compare assembled models in motion, backlit film, cockpit visibility and native shadows on target hardware. |
| SK3c | The [Prism Flutter trial](../../tools/skins/README.md#rc-blimp--prism-flutter-vq-02-sk3c) reduces Medium wing geometry while retaining every flight path and halo. | Review motion and measure GPU cost on target hardware. Continue the family audit. |
| SK4 | The [MT8 route](../../app/tests/test_skin_quality.gd) checks sidewall detail across Home → Drive → Home. [Airship activity](../../app/tests/test_airship_activity.gd) covers cancellation, paused swaps and resume. [Workshop](../../app/tests/test_airship_workshop_flow.gd) checks the trial paint and retained draft. [Packed masks](#material-maps-and-component-colors) remain experimental. | Qualify the remaining routes, rendered motion and exported builds. Refresh [prepared Home records](../../tools/home_preview/README.md) on each target after changes to the paint builder. |

The December 21 Linux headless inventory found **22 selectable vehicles including variants**, **136 vehicle and paint combinations** and **18 distinct kit archives**. It counted **180 / 258 / 258** distinct direct paint dependency paths at Low / Medium / High with the default Aircraft detail. Medium and High can request the same number of files at different resolutions. The counts exclude embedded textures, indirect shader inputs and player archives. They cannot establish residency, picture quality or frame time.

The source audit found **749 material and node rules** across **15 registry families**, including shared bases and inspection layers. All **218 PNG and JPEG files** declared mipmaps. Across all appearances the direct file sets differed for 33 Low versus Medium choices and one Medium versus High choice, Avanti Élan 35. Equal path lists can still select different shader work or geometry. Each column below counts a resource once across the fleet.

| Direct dependency measure | Low | Medium | High |
| --- | ---: | ---: | ---: |
| Source images | 138 | 216 | 216 |
| Base image texels | 494,362,624 | 705,699,840 | 781,197,312 |
| All direct source bytes, including non-image resources | 42,991,557 | 63,928,135 | 70,143,240 |

**Preview reuse.** The [Mega Stick checks](../../app/tests/test_mega_stick_covering.gd) exercise Low to Balanced before attachment, during an asynchronous build, and the reverse on Home re-entry. A prediction missing its frame returns to resource admission. An already retained airframe catches up when it re-enters the tree. Check for blocking frame loads on a cold return. The [Extra check](../../app/tests/test_aircraft_detail.gd) covers enclosed-part range and exterior LOD. The [settings check](../../app/tests/test_aircraft_detail_settings.gd) previews Follow scene using that mode's own calibration. [Home preparation](../../tools/home_preview/README.md) now includes nested variants and separates timing profiles by aircraft detail.

## What the current paths share

At `b4d6ade2f`, the [stock registry](../../app/data/vehicle_paints.json) contains **15 vehicle entries and 56 named paint records**. The [player kit registry](../../app/assets/skin-kit/models.json) has **18 model entries**. These counts overlap and exclude some delivered choices. Counting registry rows alone would miss whole-model liveries and count shared designs more than once.

| Current route | What the common policy must preserve |
| --- | --- |
| [Aircraft builder](../../app/render/airplane.gd) and [model registry](../../app/aircraft/model_registry.gd) | Corsair, MoonRunner and Big Gasser can select a separately verified GLB. Delivered liveries precede registry paints on the default model, then installed skins. The first delivered livery resolves to the default build ID `""`. |
| [VehiclePaint](../../app/render/vehicle_paint.gd) and [vehicle roster](../../app/app_state/vehicle_roster.gd) | Stock paint combines material and node rules. The X-Cell uses HX-700 visuals. Trucks and the FPV quad use their own IDs. The glow and electric Stiks share base rules through `same_as` and keep separate kit identities. |
| [Airship catalog](../../app/vehicles/airship/airship_catalog.gd) and [visual builder](../../app/vehicles/airship/airship_visual.gd) | Three GLB choices and seven repaints form ten choices. The default is `tiburon-blanco`. Some paints add animated shaders and moving interiors. Listing registry paints again would duplicate them. |
| [Player skins](../../app/aircraft/custom_skin.gd) and [Workshop](../AIRCRAFT-WORKSHOP.md#supported-adjustments) | A validated `.orskin` supplies colors and images for a compatible stock revision. [Workshop previews](../../app/ui/workshop_preview.gd) and [trial flights](../../app/main.gd) use the default model with their own pinned edits, including the blimp's default skin. Apply the tier there without importing Home's choice into a build or bundle. [Creator imports](../../app/workshop/creator/visual_paint.gd) retain their original or solid paint contract. |

Most bindings distinguish Low from every other level. Only two distinct `high_albedo_texture` paths exist, both for Élan 35. The shared `_tier_binding()` selects the High map with the original color map as fallback, or the Low scalar substitutes. [Home](../../app/ui/home_scene.gd) matches retained and pending previews on vehicle, livery, mode and effective tier. It keeps the last visible model until replacement succeeds. A mode change also invalidates old build costs and speculative work.

Resource prediction checks availability without loading the atlas. If the optional High atlas cannot load, the builder records the requested and actual paths in `vehicle_paint_fallbacks` on the painted root. A required texture failure identifies the vehicle, paint, tier and file. Named artwork, node patterns and procedural coverings require matching surfaces. Scalar tints can still describe optional fittings.

## Player controls and quality contract

The [settings screen](../../app/ui/settings_screen.gd) exposes **Settings → Graphics → Details → Skin quality** and saves `graphics/skin_quality` in [display preferences](../../app/app_state/display_preferences.gd). **Follow scene** maps [resolved Scene detail](../../app/render/scene_detail.gd) Low → Low, Medium → Medium and High or Extreme → High, including Automatic and tool overrides. A manual selection wins until the player changes it or confirms Restore. The [player guide](../AIRCRAFT-SKINS.md#player-flow) explains when changes apply. [Club pit detail](parked-club-aircraft.md#in-the-simulator) remains independent for scenery models.

Missing keys resolve to **Follow scene**. In this mode retain one existing exception for all profiles. Mega Stick's fine trim follows Aircraft detail, even after an unrelated settings save. Verify Scene Low with Aircraft Balanced and Scene High with Aircraft Low through save and restart. An explicit skin tier controls trim independently. Restore returns to the existing behavior.

| Tier | Color and surface response | Projected and animated finishes |
| --- | --- | --- |
| **High** | Use the best authored atlas, normals, roughness, metal masks, emission and coatings. Preserve current filtering and highlights. | Keep the full shader, markings, relief, interior and motion detail supported by the current renderer. |
| **Medium** | Prefer an approved compact atlas. Keep finish maps by default. Reduce the resolution of expensive microdetail only after a matched visual check. | Keep decals, seams, major reflections and motion. Simplify subpixel patterns or decorative tessellation first. |
| **Low** | Keep readable color, opacity, metal boundaries and functional emission. Skip optional replacement normals and roughness maps. Clear superseded relief and use the roughness multiplier times the recorded map mean. | Use the approved simpler shader or disable fine work. Reduce secondary instances and segments while retaining the main action, timing, readable symbols and silhouette. |

Author the least expensive version that passes each tier. Reuse the same resource across tiers when it already meets the budget, including solid colors and verified GLBs. Never manufacture three copies, upscale a source, or silently substitute another paint. Keep current custom image dimensions and mipmaps across tiers initially. Preserve all original files, UVs, pivots, hinge names, material groups and authored geometry.

**First comparison.** The [Élan 35 generator](../../tools/skins/build_vehicle_paints.py) already supplies an 8192×8192 fuselage and 8192×4096 wing for High. Medium and Low use 4096×4096 and 4096×2048. That removes 75% of the top-level texels on those two maps. Low also skips the bound detail maps. Verify the instruments, metallic mask, lettering and sheen on the jet. Use an MT8 color change as the control that needs no extra atlas. Measure resident memory separately.

**Animated comparison.** [Prism Flutter](../../app/vehicles/airship/prism_flutter.gd) selects the wing mesh once from the installed paint tier. The [assembled model check](../../app/tests/test_airship_presentation.gd) counts each mesh across its instances. The wing batch includes bodies and feelers.

| Skin tier | Butterflies | Segments per lobe | Instanced vertices | Wing triangles | Halo triangles |
| --- | ---: | ---: | ---: | ---: | ---: |
| High and previous Medium | 68 | 28 | 16,864 | 23,120 | 136 |
| Medium trial | 68 | 20 | 12,512 | 16,592 | 136 |
| Low | 44 | 16 | 6,688 | 8,624 | 88 |

Medium removes 4,352 vertex inputs and 6,528 triangles from the wing batch. All tiers sample the flex ring and the narrow tail at one quarter span. Medium retains High's glass, halo quads and flight paths. The same transparent surfaces still overlap. Compare moving outlines, transparent overdraw and frame times on target hardware before acceptance. Restore Medium to 28 segments if movement degrades or the cost comparison fails.

## One skin with separate texture files

Use one gallery card, one favorite and one stable skin ID for the whole design. Keep a common palette and aligned artwork in the owning generator. Split outputs where parts have independent material targets, need different resolution or change separately. A file can serve many surfaces. A part can use several files. Keep small uniform parts as color and finish values.

### Worked example from the Extra 300 EP

The stock [Radiolink recipe](../../tools/skins/build_extra300ep_radiolink.py) already demonstrates this layout. The [player kit](../../app/assets/skin-kit/models.json) uses the same four material groups with its own image sizes. These are two delivery paths. The kit images are editable inputs for a player's own design.

| Part and material | Stock file under [extra-300-electric](../../app/assets/vehicle-paints/extra-300-electric/) | Player kit file |
| --- | --- | --- |
| Wing and ailerons · `Film_Ala` | `radiolink_wing.png` · 4096×2048 | `Paint-01.png` · 3072×1536 |
| Fuselage · `Film_Fuselaje` | `radiolink_fuselage.png` · 4096×2048 | `Paint-02.png` · 3072×1536 |
| Stabilizer · `Film_Estabilizador` | `radiolink_stab.png` · 2048×2048 | `Paint-03.png` · 2048×2048 |
| Fin and rudder · `Film_Deriva_Timon` | `radiolink_fin.png` · 2048×1024 | `Paint-04.png` · 2048×1024 |

**Resolution trial.** If texel density limits the rudder's `T16D` legend, regenerate just the fin and rudder atlas from the master at 4096×2048 for High. Bind `radiolink_fin_albedo_high.png` through `high_albedo_texture`. Keep the current file for Medium and Low. The four active stock color maps would grow from 23.1 to 29.4 million base texels. Doubling both dimensions everywhere would require 92.3 million. Keep the larger atlas only if the lettering visibly improves in production views. The other three files must remain byte-identical.

**Finish trial.** Test a satin patch against glossy film with a separate `radiolink_fuselage_roughness.png` at 1024×512 on the same UVs. Use `roughness_texture` with an explicit multiplier and regenerated mean. Hold all color images fixed. Compare High and Medium with the scalar finish and check the Low mean under moving light. Rebuild all affected channels when a shared stripe or palette changes.

**December 20 headless checks.** The stock fin regenerated byte for byte. Both scratch PNGs were decoded into memory and applied separately to the Extra EP using their candidate registries. High selected the larger image on both fin surfaces. Medium and Low kept the stock fin. The fuselage used the mask at High and Medium with a 0.36 multiplier. Low omitted the mask and used 0.14685 roughness. These checks isolated binding and scalar selection.

**December 21 import and image checks.** Imported each PNG separately in a scratch project, then substituted the imported texture and its matching recipe on the stock EP builder. Godot 4.8 beta 2 on Linux used OpenGL Compatibility with llvmpipe at 1920×1080, High skin and Balanced aircraft detail. Both captured sides kept the T16D marking readable. The 4096×2048 fin used 5,592,424 bytes of compressed image data including 12 mip levels below the base. It changed 1,288 left-view and 1,164 right-view pixels by at least one RGB code value. Only 20 and 63 respectively changed by more than 16. Keep the stock fin pending a visible benefit in closer views.

The 1024×512 satin mask used 699,051 bytes with 10 mip levels below the base. With light yaw at +35° the change affected 444 pixels on the left and 11,305 on the right. At −35° on the left it affected 11,465 pixels, concentrated along the upper fuselage. Review the moving highlight before adopting the mask. These figures describe imported image data and matched frame differences. Hardware memory, timing and production export remain open.

### Choose where resolution pays

1. Inspect the real surfaces, including untextured primitives. Check UV density, wrap, stretch, overlap, seams, mirrored lettering and tangent direction. A second file cannot separate two faces that still use the same binding and coordinates. Use an existing node override, a mask or rest-space projection. Request a new UV layout from the model owner only if those fail, with a separate revision and kit review.
2. Size graphics for the smallest important mark. Aim for at least 20 atlas pixels in letter height, then review actual screen pixels. The [directional audit](../research/vehicle-skin-rendering-2026-12-20.md#measure-the-weakest-direction) on [Avanti](../../app/assets/aircraft/avanti-s-a200/avanti_s.glb) material `paint_fuselage` reports median density **3.06 → 6.12 px/mm** at 4096² → 8192². Stretch above 3:1 stays at **49.5%** of surface area. Check the weakest direction at the lettering and fix its placement or projection before spending more memory.
3. Compare one large atlas with the proposed split at matched visible detail. Four 2048² images have the same base texel count as one 4096² image. Savings come from sizing each part independently, sharing repeated finishes and skipping unused maps. Count extra materials, draws, samplers, mips, uploads and file opens. Keep a common sheet for tiny fittings that always appear together.

### Stock files and player packages

Keep one [stock entry](../../app/data/vehicle_paints.json) per design and vehicle. For each part record the existing material name, optional node restriction, mapping, color factor, channel paths and quality exceptions. Use the family directory and `<skin_id>_<part>_<channel>` for new files, with a tier suffix only for distinct variants. Preserve existing paths. Keep reusable finishes in `shared/` and editable masters outside the runtime payload. Track generator, license, input and output hashes in the [source register](../../app/assets/vehicle-paints/SOURCE.txt) or linked family record.

Five of the 18 kit entries already use multiple images. The [packer](../../tools/skins/pack_image.py) takes the complete set of `Paint-NN.png` files and writes one `.orskin` containing a manifest and numbered textures. **Keep v1 compatible.** Each material accepts one optional color texture. Several materials may reference the same PNG. The Extra kit uses 15,728,640 of 16,777,216 allowed pixels, leaving 1,048,576 pixels under that cap. File, archive and record limits [also apply](../AIRCRAFT-SKINS.md#authoring-routes-and-quality).

Keep compatible substrate finishes beneath player colors. Remove relief or glow tied to an old logo. Respect the v1 linear `base_color` factor. PNG alpha alone cannot reliably enable blending on an opaque material, especially in [procedural adapters](../../app/aircraft/procedural_skin.gd). Test factor alpha and texture alpha separately.

If players need to supply normals, roughness or glazing masks, design a separately versioned extension after proving the stock path. Allow only declared channels on approved targets. Validate names, model revision, dimensions, aggregate decoded cost and every referenced file before binding anything. Keep executable shaders and arbitrary paths out of imports.

## Material maps and component colors

At the audited revision, distinct registry paths per field include 98 base color maps, 2 High alternatives, 45 roughness, 33 normal, 26 metallic and 22 emission maps. These counts exclude references inside shader templates and GLBs. Keep editable channels separate. Choose the cheapest runtime representation that preserves the result.

Use [SILVER ACE](../../tools/skins/README.md#ugly-stik-silver-ace-us-v20) as the reference for one part using several files. Its four 2048² maps put markings in color, exposed alloy in metallic, polishing in roughness and rivets in normals. Low keeps color and metal. Swap to [NEON RONIN](../../tools/skins/README.md#ugly-stik-neon-ronin-us-v19) to verify that luminous traces replace the old surface detail without lighting the surrounding carbon.

| Channel | Authoring and rendering rule |
| --- | --- |
| Base color and coverage | Store artwork in sRGB without painted sunshine, reflections or cast shadows. Interpret alpha as linear coverage or opacity only on a declared surface. Keep lettering and wing orientation bands in the base artwork if they must survive every tier. |
| Normal and height | Use subtle film sag, fabric weave, panel grooves or fasteners at the part's physical scale. Bake height into an OpenGL +Y tangent normal. Check imported tangents and mirrored UVs. Fade subpixel relief. Keep silhouettes in the source model. [Godot normal maps](https://docs.godotengine.org/en/latest/tutorials/3d/standard_material_3d.html) |
| Roughness, metallic and ambient occlusion | Use linear data. Roughness varies highlight width. Separate exposed metal from painted areas. Use optional occlusion only for local recesses in indirect light. Avoid baked dark edges across moving hinges. |
| Clearcoat and emission | Use a second highlight sparingly on lacquer, varnish or resin over carbon. Preserve control of lamps and instruments by the lighting rig. Clear inherited glow when replacing an emissive design. [Filament coating examples](https://google.github.io/filament/main/materials.html) |
| Decals, tint and detail masks | Keep editable masks for gloss variations, bands, wear and glazing borders. Bake static markings into the part map when possible. Protect logos from normal-map seams and keep Workshop markings independently editable. |

The [stock binder](../../app/render/vehicle_paint.gd) accepts an optional [packed roughness and metal trial](../../tools/skins/README.md#packed-roughness-and-metal-trial-vq-02-sk4) using the green and blue channels of [Godot's ORM convention](https://docs.godotengine.org/en/stable/classes/class_basematerial3d.html). Keep occlusion independent. High and Medium can share one texture on `StandardMaterial3D`. Low retains the separate metal boundary and uses the original roughness mean. The [binding checks](../../app/tests/test_skin_bindings.gd) exercise independent channel patterns, layer overrides and fallback to the originals.

**December 21 desktop trial.** Godot 4.8 beta 2 on Linux Compatibility with llvmpipe bound both candidates in memory. Counts include every mip of the two masks only. Peak errors compare the decoded top mip with the corresponding 8-bit source.

| Binding | Surfaces | Image bytes, separate → packed | Peak roughness error | Peak metal error |
| --- | ---: | ---: | ---: | ---: |
| HX-700 Escualo Negro tail blades, BC1, 512×192 | 2 | 131,152 → 65,576 | 15 → 34 | 31 → 33 |
| Ugly Stik Silver Ace film, BC7, 2048² | 19 | 11,184,864 → 5,592,432 | 6 → 6 | 13 → 79 |

Keep both shipped pairs separate. The candidate halves the compressed image bytes but increases local error, especially along the Stik's metal mask. Compare moving highlights and mask edges before adoption. Measure shader samples, package growth, actual residency and frame time separately. The original maps must remain available for Low and fallback.

### Component palette

Treat the following colors as examples from existing stock recipes. Each design specifies its primary color, contrast marks and component accents. Unspecified parts retain their authored finishes. Check one assembled model under neutral light before testing it outdoors.

| Component | Treatment and reference |
| --- | --- |
| Tires, sidewalls and hubs | The [stock overrides](../../app/data/vehicle_paints.json) give the [Stik wheels](../../app/aircraft/ugly_stik_equipment.gd) charcoal tread `#25262a` at roughness 0.86, sidewall detail `#35373b` at 0.70 and aluminum hubs `#c9ced3` with brushed roughness. Preserve rubber grain and steel hardware. [DU-BRO foam wheels](https://www.dubro.com/products/super-lite-wheels) show a nylon hub alternative. |
| Spinner, cowl, ring and wheel pants | The Extra EP uses red `#e62227` on `Pintura_Roja` with charcoal `#322d2d` overrides on `Spinner`, `Capota_Aro_Spinner` and gear fairings. Check neighboring surfaces sharing that material. A [red nylon spinner](https://www.horizonhobby.com/product/dubro-products-4-pin-spinner1-3-4red/DUB268.html) should read as glossy plastic. Preserve machined highlights on actual alloy hardware. |
| Propeller, blade tips and rotor disc | Follow the [Stik's grain](../../app/aircraft/ugly_stik_finish.gd) along the wooden blade. Preserve molded carbon or nylon on other installations. [Hartzell's contrasting tips](https://hartzellprop.com/taking-care-of-your-propellers-paint/) inspire the visibility check. Twin Porter's `nuit_ivoire` uses `#293949` and `#f1e9d8` for [blur](../../app/render/propeller_blur.gd) with the tip starting at 81% radius. Check stopped, partial and full blur, opaque hub and broken prop. |
| Frame, struts, chassis and fittings | Match weave direction, brushed grain and scale across adjacent parts. Reuse [carbon](https://ambientcg.com/view?id=Fabric004), [brushed metal](https://ambientcg.com/view?id=Metal009) and [rubber](https://ambientcg.com/view?id=Rubber004) from the [licensed local set](../../app/assets/vehicle-paints/shared/LICENSES.txt). Compare the HX-700 frame and truck suspension. Keep indicators, lens colors and exposed shafts independent of body paint. |

On the Extra EP, `Goma` also covers the wing retaining band. Restrict a tire edit to the wheel nodes. Within `Canopy`, target `Canopy_PETG_Claro` for tint and leave `Canopy_Marco_Negro` opaque. Include both neighbors in the before/after check. Use external product photos as visual references only.

## Sunlight, reflections and transparency

**Start with the light already in the scene.** Rotate the model under a fixed sun, then move the camera. A glossy cowl should show a tight moving highlight, matte foam a broad one. Look for the [Fresnel effect illustrated by Filament](https://google.github.io/filament/main/filament.html) on clear plastic. Reflections strengthen at grazing angles while the interior stays visible head-on. Keep dielectric highlights the color of the light. Never brighten a paint with emission or retune world exposure for one skin.

| Surface | Binding and visual target |
| --- | --- |
| Paint, clearcoat and printed markings | Keep the substrate opaque. Composite decal coverage into its channels. Use a roughness mask for a gloss logo on matte film. Reserve alpha scissor for actual holes such as a perforated grille. Check coverage in distant mips. |
| Clear or smoke-tinted canopy | Begin with the imported blend mode and separate values for tint, opacity and roughness. Avanti's `canopy_glass` has no `TEXCOORD_0`. Use a uniform there. Élan 35's `#39536e59` gives about 35% authored alpha. It provides no measurement of transmitted light. |
| Mixed opaque and glazed regions | Preserve the HX-700 visor's texture alpha and [Turbo Lumber's](../../app/render/timber_stock_paint.gd) canopy depth prepass. [Vitral](../../app/assets/vehicle-paints/turbo-lumber-evolution/vitral.tres) supplies a turquoise tint. Its wing shader simulates panes on a solid surface. Check frame edges and objects behind them. A [depth prepass](https://docs.godotengine.org/en/latest/tutorials/3d/standard_material_3d.html) can still leave sorting errors. |
| Colored covering over ribs | Compare [clear](https://www.horizonhobby.com/product/ultracote-transparent/HANU887.html) and [blue RC film](https://www.horizonhobby.com/eu/en/product/ultracote-transparent-blue/HANU954.html). Keep structural wood and opaque stripes distinct from tinted bays. Use the [Mega Stick pattern](../../app/assets/vehicle-paints/mega-stick/circuit.gdshaderinc) to check the boundary under backlighting. Respect Aircraft detail's opaque fallback. |

**Treat alpha blending as an approximation.** For a High experiment, compare a tinted canopy against a neutral one over a gray card. Aim to filter the scenery while retaining a neutral sun glint, as in [Khronos thin transmission](https://github.com/KhronosGroup/glTF/blob/main/extensions/2.0/Khronos/KHR_materials_transmission/README.md). Only add a dedicated shader if the standard material fails that comparison and the new path passes cost and overlap checks. Reserve [thickness-dependent absorption](https://github.com/KhronosGroup/glTF-Tutorials/blob/main/AddingMaterialExtensions/AddingMaterialExtensions_003_TransmissionAndVolume.md) for geometry with validated volume data. These are reference behaviors to test on the pinned engine.

**Keep a portable path.** Use available sky lighting and direct specular. [Compatibility disables sky reflections in flight](../../app/render/atmosphere.gd). Identify simulated reflections such as [Silver Mustang's horizon tint](../../app/assets/vehicle-paints/big-gasser-123/silver_mustang.gdshader) in reviews. Preserve existing specialist effects on High. For new effects, Medium, Low and unsupported renderers keep the tint and gloss without screen refraction. [Diamond](../../app/assets/vehicle-paints/big-gasser-123/diamond.gdshaderinc) and its [Low shader](../../app/assets/vehicle-paints/big-gasser-123/diamond_low.gdshader) show how to omit the screen sampler entirely. [Godot's 3D screen copy](https://docs.godotengine.org/en/latest/tutorials/shaders/screen-reading_shaders.html) excludes transparent passes. Avoid stacked refraction and extra cameras.

Check the [projected shadow mask](../../app/render/projected_shadow.gd) alongside native shadows. Blended surfaces are normally excluded, depth prepasses cast solid, and textured cutouts can retain a whole surface in the mask. Recheck cached casters on a repaint. Preserve the planned [Clear and Realistic cockpit modes](universal-fpv.md#placement-cockpit-control-and-glass) and restore the current exterior finish on exit. Keep UI glass settings independent.

**December 20 comparison.** In the pinned 4.8 beta 2 Linux Compatibility
renderer on llvmpipe, the 1920×1080 sample check passed at all three tiers.
With the light at −42° and +42°, the peak moved from −56 to +55 pixels relative
to the center of the Élan sample and from −58 to +52 on Vitral. Both peaks
were neutral. The gray card remained visible through both tints. The MT8 lacquer
responded more strongly than the shared Stik rubber. These isolated samples
do not establish in-flight readability, physical transmission or hardware cost.

## One resolution and binding path

1. **List once.** Adapt the existing aircraft and activity providers to return a common description with vehicle ID, visual family and variant, public skin ID, label, optional thumbnail, source kind and revision. Scope IDs to the vehicle. The Stik and Big Gasser both have a `blackbird`. Keep order and aliases with the provider. [HomePaints](../../app/app_state/home_paints.gd) owns session rotation and history. Preserve [saved selections](../../app/app_state/preferences.gd) in `liveries`, `vehicle_skins`, `flight/airship_skin` and `paint_favorites`. Changing quality consumes no random draw and writes no paint history.
2. **Resolve once per build.** Capture the effective ID, verified source, ordered layers, tier, relevant geometry settings and renderer capabilities in an immutable request. Extend the existing stock binding resolver to select texture paths, scalar substitutes, shader features and optional prop counts. Use the same result for loading hints and application. For an unknown next choice, warm only common stock dependencies. Never discover or decode user archives during speculation. The production builder still validates the actual input.
3. **Bind through the owning builder.** Preserve base fixes, skin overrides, ordered node rules, wildcard precedence, explicit null resets and inspection layers. Bind against rest transforms before articulation. Share immutable meshes, textures and templates. Copy mutable materials from the original once per distinct binding and instance. Keep spatial transforms, lights, blur, damage, Workshop edits and motion state instance-local. If a required binding matches no surface, fail with the vehicle, skin, tier and target.
4. **Publish atomically.** Prepare an isolated candidate or use the existing all-or-nothing parked repaint when both paints are eligible. Rebuild for mesh changes, coverings, projections or ownership conflicts. Keep the last valid preview on failure, identify the problem and allow retry. Preserve stale-ID default resolution. Reject the build if the selected archive or a required asset fails validation. A missing optional variant may reuse only a documented equivalent of the same design, with the actual choice reported.

### Validation and reproducibility

- Retain existing stock fields. Add optional tier overrides per channel only when needed. An absent override inherits the existing rule. Explicit null clears a supported map. Check duplicate IDs within a vehicle, alias targets, unknown keys, missing dependencies and roughness means across material and node layers.
- Generate every size from the master. Preserve aspect ratio, pad atlas edges, renormalize filtered normals and generate mipmaps. Replace relief and finish masks under repainted details together. If fine normals cause sparkle, test [normal-aware roughness filtering](https://docs.godotengine.org/en/latest/tutorials/assets_pipeline/importing_images.html) on the matching pair. Compare imported channels against a lossless reference on each target.
- Run the owning generator's byte check and the [toolkit UV audit](../../tools/skins/README.md#stock-vehicle-paints). Preserve template compatibility and regenerate affected [presentation proofs](../../app/render/presentation_sources.gd) when changing a hashed input. Include file contents, import settings and recipe revision in dependency checks so a replacement at the same path invalidates derived previews.

### Specialist boundaries

| Owner | Required behavior at all tiers |
| --- | --- |
| Ugly Stik, Extra 300S, P-51D and [Turbo Lumber](../../app/render/timber_stock_paint.gd) | Preserve procedural film and shader coordinates, per-part uniforms, foam response and rotor materials. Keep Lumber's visual repairs before stock projection. Test both Stik kit families and the electric Extra's separate projected scheme. |
| Avanti, Big Gasser and [Twin Porter](../../app/render/twin_porter_prop_paint.gd) | Restore paint-specific LOD bias, door liners, transparent coverings and engine inserts on swaps. Key derived prop meshes by source, pose and detail. Test two differently painted Porters together. |
| [Mega Stick covering](../../app/aircraft/mega_stick_covering.gd) | Aircraft detail alone selects the opaque shader without wood at Low or the transparent shader with a frame at Balanced or Full. Skin quality controls optional trim through `fine_detail`. Reapply both decisions in `set_detail()`. Check opacity, frame visibility, shadow casters, trim and custom UV carriers for all nine combinations, including live changes on all six variants. |
| HX-700, FPV quad and both trucks | Preserve blade-to-blur colors, powered indicators, inspection layers, suspension finishes and light-driven emission. Check factory restoration after a luminous paint. |
| [Animated airship paint](../../app/render/paint_motion.gd) | Retain the [C++ driver](../../tools/skins/paint_motion.cpp) and portable fallback. Match accepted flight ticks, isolated preview clocks, pause, seeks and reduced motion. Test material replacement at a stationary tick in a fixture. Shaders never read `TIME`. |

## Switching and resource cost

- On a tier change, refresh the visible Home or Workshop preview from its current selection. Follow the [settings transaction](automatic-graphics.md#startup-saved-choices-and-recovery-a1a2). **Keep changes** saves the draft. **Revert** or **Close** restores the saved appearance. A failed save leaves the draft retryable. Display timeouts revert only the fields owned by that trial.
- A running session keeps its installed tier until the next build. Changing skin quality alone leaves Scene detail, Aircraft detail, collision, simulation inputs and the 240 Hz clock unchanged.
- For [Automatic calibration A5-R2/R3](automatic-graphics.md#open-work-and-dependencies), record the skin mode and installed tier before warmup. Discard mixed samples and reject incompatible verdicts. Pass the resolved scene level into the tier lookup to avoid calling `SceneDetail.level()` recursively from calibration.
- Match model reuse and pending requests on the vehicle, skin, resolved features and tier, including relevant source, variant, layer and capability revisions. Cancel stale publication and drain its work. Scope [build cost estimates](../../app/ui/home_preview_build_costs.gd) to the effective tier. Recheck [prepared records](../../tools/home_preview/README.md) and geometry reuse when alpha, casters, poses or light hosts change. Share unchanged geometry across tiers only with matching inputs.
- Reuse the [bounded Home loader](../../app/ui/home_preview_dependencies.gd) and [memory admission rules](instant-home-vehicle-switching.md#21-reserve-memory-before-starting-work). Load only selected dependencies. Audit transitive shader templates, embedded GLB textures and static preloads. A disabled sample can still retain a texture. Count staging, resident and peak bytes separately. Release obsolete references before admitting more speculative work.
- Keep selection and one-time binding in Godot's existing builders. Prefer built-in resource loading and instancing. Profile before moving additional numeric work into C++. If a repeatable CPU bottleneck remains, batch detached inputs through a render-only GDExtension, compare against the portable implementation and include transfer cost. Keep active scene edits on the [main thread](../STACK.md#godot-runtime-boundaries). No per-frame registry scans, texture resizing or material duplication.

## Delivery and acceptance

Start with [GLB inspection](../../tools/skins/glb_inspect.py). Record unassigned faces on the Extra EP and unmapped glass on Avanti separately from UV bake targets. Use the [normal mip audit](../research/vehicle-skin-rendering-2026-12-20.md#find-normal-maps-worth-a-lighting-trial) to prioritize moving-light comparisons. Begin with the shared carbon weave.

| Step | Smallest useful change | Exit |
| --- | --- | --- |
| **VQ-02-SK0** | Enumerate every selectable vehicle, variant, factory choice, delivered livery, stock recipe and supported kit through the real providers. Extend the [texture inventory](../../research/performance/README.md#runtime-texture-inventory-vq-02a) beyond fixed wings. | Record generator, binding, UV coverage, dimensions, format, mips, shader and cost. Classify each part for reuse, tint, shared finish, unique map, projection or model-owner review. Freeze captures and budgets. |
| **VQ-02-SK1** | Share choice normalization and binding selection. Start with Ugly Stik and MT8, then Élan 35. Keep the current effective levels. | Ordered choices, actual resources, factory restoration and rendered output match the old builders. A missing target and an unrelated unpainted part exercise failure and isolation. |
| **VQ-02-SK2** | Pass the request through every specialist and preview route. Update cache identities before exposing the localized setting. | All selectable builds resolve every tier. Hold a High request, select Low on the same skin, release High last, then revert. Only the latest request can appear. Test mixed window and skin edits, timeout, failed save, retry, restart and Restore. |
| **VQ-02-SK3a** | Run the two Extra EP trials separately. Compare the Élan atlases and a shared Stik wheel finish. | Keep only visible improvements within budget. A fin edit updates its preview without reworking the rest of the design. |
| **VQ-02-SK3b** | Compare Avanti and Vitral glass, Mega Stick film and the HX-700 canopy. Check the same reflection rules on a truck body. | Frame, cockpit, blade blur, shadow and light checks pass at each tier. Unsupported effects have a tested fallback. |
| **VQ-02-SK3c** | Migrate the remaining fleet by family. Optimize one measured expense at a time, including animated paint. | Account for every SK0 entry. Record saved loads, bytes, shader work or triangles. Reuse the existing finish wherever the new one fails review. |
| **VQ-02-SK4** | Qualify source and exported builds. Repeat Home → flight or drive → Home and Workshop → Test fly → Workshop, including canceled loads and failed imports. | Record per-route results and gaps. Keep a temporary installation-time fallback until [rollback checks](one-engine-qualification.md#release-and-rollback) pass. Restore the prior resolver and assets on failure without rewriting saves. |

### Software checks

- Compare [stock bindings](../../app/tests/test_vehicle_paint.gd) and [livery builds](../../app/tests/test_aircraft_liveries.gd) with [parked repaints](../../app/tests/test_home_parked_paint.gd). Include High → Low → High and luminous → plain → factory with a second instance unchanged.
- On disposable copies, replace one file at the same path, remove a required map and swap distinct channel patterns. Detect stale previews, incomplete bundles, inverted normals and misread roughness or metal. Verify packed and separate maps against the same reference.
- Exercise the [image packer](../../tools/skins/test_pack_image.py) and Blender exporter with a four-file kit. Check shared textures, missing and oversized files at the archive boundary. Check [Vitral and Prisma glazing](../../app/tests/test_vehicle_paint.gd), [propeller blur](../../app/tests/test_propeller_blur.gd) and [shadow casters](../../app/tests/test_projected_shadow.gd) before and after swapping paints.
- Verify [kit compatibility](../../app/tests/test_skin_fleet.gd), [archive rejection](../../app/tests/test_custom_skin.gd), [favorites](../../app/tests/test_home_skin_favorites.gd), [preferences](../../app/tests/test_display_preferences.gd) and [Workshop edits](../../app/tests/test_workshop_customization.gd) across upgrades and restarts.
- Extend [Mega Stick](../../app/tests/test_mega_stick_covering.gd) and [airship](../../app/tests/test_airship_presentation.gd) cases for mixed tiers and native/fallback motion parity. Verify identical accepted simulation state under identical commands across tiers. Run affected generator checks, [checked scripts and required CI](../tools/shared.md#verification-scope).

### Visual and performance checks

Compare production views at matched pose, tick, FOV, exposure and lighting. Inspect both flanks, top, underside, deflected controls and passes at 20/50/100 m against sky, trees and ground by day, dusk and night. Approve intended High improvements by region against the best matching baseline. Require unchanged areas to match. Define permitted Medium and Low differences before review at display size.

Inspect a gray card, lettering and cockpit detail through glazing at 0°, 60° and 80° from the surface normal. Repeat from behind and inside where supported. Cross a sunlit patch into shade. Include overlapping panes, smoke and a spinning propeller. Reject detached glints, dark fringes, double tint, disappearing objects, shimmer, seam bleed, mirrored or lost marks and impaired attitude recognition. Record pilot orientation accuracy, response time and verdict separately.

Follow the [paired-run protocol and budgets](global-performance-visual-quality.md#baseline-protocol) and [Home switch targets](instant-home-vehicle-switching.md#what-counts-as-instant). Hold other settings fixed. Measure cold and warm time to correct draw, CPU and GPU time, frame p95/p99, draws, submitted primitives, package size, RAM and VRAM.

- Compare High against the existing best finish, then each cheaper tier against the one above. Require no repeatable High regression or unexplained growth over 20 warm cycles. On a cold Low build, verify zero requests for optional High-only maps. A distinct cheaper variant must reduce the targeted resource or work without shifting a regression to load time or frame pacing.
- Report embedded GLB textures and a maximum-size valid player skin separately, including unchanged cost. If player uploads dominate, trial a smaller GPU copy after full validation, retaining the original archive and identity. Include decode and mip generation in peak RAM. Reject any loss of legibility.
- For 60 Hz flight target process-loop p95 ≤18 ms and p99 ≤25 ms. Claim an optimization only above run variation with ≥5% complete-workload improvement or a demonstrated hitch or memory defect removed.

Use 1920×1080 first, then higher resolutions and 1280×720 last. Use native output on Apple Silicon Retina with native-size reconstruction where available. Record output, drawable and internal pixels, actual renderer, driver and backend. Qualify Forward+ on Windows/Linux, Mobile/Metal on Apple Silicon and Compatibility on representative low-end hardware. [Display policy](../../AGENTS.md#display-resolution-priorities) and [desktop gates](../DESKTOP-DELIVERY-PLAN.md) apply per measured configuration.
