# Vehicle skins and quality tiers

**VQ-02** · [Player guide](../AIRCRAFT-SKINS.md) · [Authoring and checks](../../tools/skins/README.md) · [Rendering research](../research/vehicle-skin-rendering-2026-12-20.md)

One appearance has one stable build ID, gallery card and favorite across all tiers. Preserve markings, component colors, working lights, articulation and orientation cues. Keep geometry, calibration, physics and the 240 Hz clock independent of paint.

## Player controls and quality contract

[SkinQuality](../../app/render/skin_quality.gd) resolves **Settings → Graphics → Details → Skin quality**. Follow scene uses resolved Scene detail, including Automatic, and maps Extreme to High. An explicit choice overrides it. Home refreshes its preview. A running vehicle retains its installed tier until rebuilt.

| Tier | Stock finish | Player PNG upload per file |
| --- | --- | --- |
| High | Largest approved artwork, authored maps and full decorative detail | Original dimensions |
| Medium | Compact artwork where available, authored finish maps and reduced decorative geometry where useful | Largest mip at or below 4,194,304 pixels |
| Low | Compact color, metal boundaries, opacity, emission and silhouette. Omit optional normal and roughness maps and use the roughness factor times the recorded map mean | Largest mip at or below 1,048,576 pixels |

Share identical assets across tiers. Avoid upscaling and duplicate files. Keep all remaining mips. [Player packages](../../app/aircraft/custom_skin.gd) retain full validation, original bytes and identity. The pixel budget applies after decode, so a 4096×440 tail fits Medium. These limits do not reduce download size or bound decoder memory.

Aircraft detail controls structure. On [Mega Stick](../../assets/aircraft/mega-stick/SKINS.md#skin-quality-on-mega-stick), the installed skin tier selects maps, trim and finish even in Follow scene. Changing Aircraft detail can replace translucent film with an opaque carrier and hide timber. Preserve the installed paint on both carriers.

[Prism Flutter](../../app/vehicles/airship/prism_flutter.gd) uses 28/20/16 segments per lobe and 68/68/44 butterflies at High/Medium/Low. Preserve flight paths, halo alignment and simulation-driven phase.

## One skin with separate texture files

1. Enumerate [Home providers](../../app/app_state/home_paints.gd), including variants. Use the empty build ID for factory aircraft and the provider's named default for the blimp. Preserve existing IDs and favorites.
2. Inspect UV coverage, density, overlaps and hinges with the [inspection tools](../../tools/skins/README.md#inspection-and-previews). Split files where parts have independent targets, update rates or texel needs. Use a uniform for plain hardware or unmapped glass. Keep a single palette in the owning generator.
3. Put shared stock finishes in the family base of [vehicle_paints.json](../../app/data/vehicle_paints.json). Override by material, then by mesh-node pattern for individual parts. Keep whole-model liveries, procedural film, animated effects and player kits in their own builders. Use the same tier and Home selection contract for each.
4. Pair an optional `high_albedo_texture` with a required `albedo_texture` of matching aspect and channels. Élan 35 uses 8192×8192 and 8192×4096 on High, 4096×4096 and 4096×2048 otherwise. Increase resolution only where a matched view shows a benefit. Keep [Extra EP fin and satin experiments](../../tools/skins/recipes.md#extra-300-ep-trials-vq-02-sk3a) independent.
5. Use the [kit registry](../../app/assets/skin-kit/models.json) for player material groups. Multiple records can share a PNG. Keep original UVs, model identities and filenames. Player packages supply base color and optional PNGs. Stock builders own shaders and finish maps.

## Material maps and component colors

| Component | Authoring rule |
| --- | --- |
| Film, foam, fabric and decals | Put markings in sRGB albedo. Supply OpenGL +Y normals at physical scale. Check mirrored islands and distant mips. Keep sunlight and shadows out of the artwork. |
| Metal, resin and lacquer | Use linear metallic and roughness maps. Reserve clearcoat for a second highlight. [Silver Ace](../../tools/skins/recipes.md#ugly-stik-silver-ace-us-v20) separates color, metal, relief and polish. Keep [packed masks](../../tools/skins/README.md#packed-roughness-and-metal-trial-vq-02-sk4) experimental until edge errors and cost pass review. |
| Tires, hubs, spinners and fittings | Keep rubber dark and rough, rims and axles distinct, and spinner color independent of the blades. Reuse shared rubber, carbon and brushed-metal maps. |
| Propellers, rotors and lamps | Match static blades, tips and blur. Apply tint once and preserve vertex coverage. Clear stale emission on repaint. Keep functional lamps under the lighting rig. |

Use GPU compression and mipmaps for stock images. Set normal import mode only on normals. Keep projection when any mapped finish survives. Skip unused samples and map-free projection. Reuse one texture per file within a build.

## Sunlight, reflections and transparency

Use direct specular and available sky lighting. Every renderer reflects the sky in flight and in Home by day. Judge finishes in the studio's default sky environment at fixed exposure. Keep opaque paint in the opaque pass. Choose [opaque, blend or depth prepass](../../tools/skins/README.md#stock-glazing-and-opacity) per surface. Tint controls color and opacity multiplies texture alpha. Alpha blending approximates transmission.

Check Élan smoke and Vitral turquoise over a neutral card under two sun angles. Preserve neutral glints, cockpit visibility, visor edges and backlit Mega Stick ribs. Inspect sorting through overlapping panes. Check [projected casters](../../app/render/projected_shadow.gd) and native shadows after repaint. Blended surfaces normally skip projected shadows and depth prepasses cast solid. Keep a portable tint and gloss path for unsupported effects.

## Binding, switching and verification

- [VehiclePaint](../../app/render/vehicle_paint.gd) resolves effective rules before committing instance-owned copies. Missing required artwork or glazing targets fail the build. Replacing an atlas clears inherited High art. Optional load failures report the selected fallback in `vehicle_paint_fallbacks`. Never mutate shared source materials.
- Match pending and retained Home models on vehicle, appearance, quality signature and relevant detail. Keep the last good model until replacement succeeds. Discard stale requests and refresh [prepared Home records](../../tools/home_preview/README.md) when inputs change. Bind once at build time.
- Run the [source inventory](../../tools/skins/README.md#stock-source-inventory), [binding tests](../../app/tests/test_skin_bindings.gd), [fleet checks](../../tools/skins/README.md#export-and-check) and [rendered comparisons](../tools/graphics.md#stock-finish-comparison). Exercise High → Low → High, luminous → plain → factory, a second untouched instance and Home → activity → Home.
- Review 1920×1080 first, close and in motion, above and below. Check controls, seams, distant lettering, blurred tips and shadows. Measure cold load, switches, peak memory, GPU time and frame tails separately on the target renderer. [Assigned resources](../../research/performance/README.md#one-stock-appearance-vq-02-sk0) and source bytes alone cannot establish residency or frame time.
