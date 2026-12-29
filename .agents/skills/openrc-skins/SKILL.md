---
name: openrc-skins
description: Author, adapt, optimize or verify stock OpenRC paints, animated skins, liveries, decals and material finishes across vehicle variants. Player .orskin files use a separate pipeline.
---

# Vehicle skins in OpenRC

[tools/skins/README.md](../../../tools/skins/README.md) owns the stock-paint workflow.
Keep skins render-only: preserve generated geometry, UVs, node/hinge names and physics.
Runtime bindings normally copy `StandardMaterial3D` per instance before lights,
blur, damage and custom paint kits. Projected finishes use `ShaderMaterial`.
Home lists fixed-wing registry paints after the delivered liveries.

## Required for every stock finish

Follow the [quality contract](../../../docs/plans/vehicle-skin-quality.md) and
[development checklist](../../../tools/skins/README.md#develop-a-stock-skin).
Treat one selection as one appearance across all variants and tiers. Keep its
ID, favorite, palette, orientation cues, opacity, metal boundaries, lights,
hinges and moving parts intact. Keep player kits and their hashes separate.

1. Resolve [SkinQuality](../../../app/render/skin_quality.gd) when building.
   Follow scene uses the effective scene tier. An explicit choice wins.
   Preserve the installed tier through live structural changes.
2. **High** uses the best approved source, full markings, authored surface
   detail and justified highlights. **Medium** keeps the finish with compact
   art where available. **Low** removes optional maps and fine work. Give
   important masks and emission a cheap fallback. Share identical resources.
   Keep sharp procedural graphics procedural. Verify any resolution increase
   with matched renders.
3. Audit film, glass, frames, tires, hubs, gear, spinner, stopped blades and
   blur as applicable. Match the predicted Home dependencies to the actual
   installed materials. Exercise High → Low → High and return to factory.
   Check a second instance and inspect the full variant × tier matrix at 1080p.
4. For [Mega Stick](../../../assets/aircraft/mega-stick/SKINS.md), inherit
   family hardware, use the variant's model and covering libraries, and test
   all three Aircraft detail levels independently. Explicitly check the opaque
   pass, backlit timber, upper-wing supports and partial propeller blur.

## Authoring workflow

1. **Identify the surface the player sees.** Resolve the catalog ID and
   `VehiclePaint.family_for()`. Check the assembled model for generated stock
   layers, a separate custom UV shell or a different exploration model.
   Check existing schemes and generators for reusable work.
   For original liveries, [inspect the delivery](../openrc-blender/SKILL.md#before-rebuilding-a-delivered-model)
   before designing substitutes. Distinguish indexed finishes from those actually ported.
   Use `tools/skins/glb_inspect.py` for GLBs and
   `paint_audit.py` for UV density, stretch and conflicts. For procedural aircraft,
   inspect a built instance and its UV source. Material names can be shared by
   unrelated parts; use node bindings when a finish belongs only to one part.
2. **Choose the cheapest sufficient layer.** Start with registry colours/finishes,
   node rules and shared CC0 maps. Bake a new atlas when the design needs unique
   panels, lettering or wear. The procedural Ugly Stik can reuse its atlas.
   [Mega Stick](../../../assets/aircraft/mega-stick/README.md#stock-covering-and-structure)
   uses separate stock film. If a gap persists across finishes, inspect the
   underlying faces and seams before repainting. Geometry repairs belong in
   the owning generator when model work is in scope.
3. **Generate reproducibly.** Use the pinned visual venv and the owning generator,
   not hand-edited PNGs. Record sources, licences and hashes. Read-modify-write
   `app/data/vehicle_paints.json` to preserve parallel work. Regenerate the recorded
   roughness mean whenever its map changes; run the actual generator's `--check`.
4. **Review the production builders.** Inspect Home and flight at the [target resolution](../../../AGENTS.md#display-resolution-priorities),
   both flanks, top and underside. Vary the setting that controls each layer.
   Aircraft detail can change geometry independently of paint trim or scene detail.
   Use the [live selection check](../openrc-debug/SKILL.md#check-a-fixed-wing-skin-in-game)
   for picker, variant or preview changes.
   Record the actual viewport dimensions and renderer from the running app.
   Check lettering at its actual screen size, reflections at multiple angles and
   small accents on the visible aircraft. Atlas-area percentages alone cannot
   establish visible coverage when UVs repeat. Independent render review is useful.
5. **Verify new skin bindings and affected behavior.** New registry/material
   bindings merit the targeted paint test even when loader code is unchanged. Run
   the checked
   `app/tests/test_vehicle_paint.gd` and relevant livery, picker, custom-skin and
   vehicle tests. Cover variant registration, repainting and each skin tier.
   Colour-only edits do not justify broad physics suites or new tests that repeat
   the implementation. Read engine errors/warnings and completion markers as well
   as assertion counts. Keep captures in ignored evidence, not tracked image folders.
   Inspect imported masks through `Texture2D.get_image()` and decompress its CPU
   copy if needed; raw `Image.load_from_file(res://...)` emits export warnings.

## Read for your case

| Working on | Read |
| --- | --- |
| Sprint 460 or Manta 720 Electric | [Boat finishes and projection](../../../tools/boat/README.md#stock-paint) and [God Test paint checks](../../../tools/godtest/README.md#boat-paints). Compare top and side views across the painted hull, raised markings and moving outboard. Check that the shared Nitro mesh stays factory-painted. |
| Mega Stick finishes | [Mega Stick](references/mega-stick.md) |
| Shader-projected paint, missing UVs, clear film or shadows | [Projected and transparent finishes](references/projected-and-transparent.md) |
| Atlases, lettering, baked maps, metal, coatings or emission | [UV and materials](references/uv-and-materials.md) |
| Animated skins and moving props | [Animated skins](references/animated.md) |

## Shared-host verification

Use [checked batches](../../../tools/testqueue/README.md#mcp-checked-batches) for independent scripts and [openrc-debug](../openrc-debug/SKILL.md) for interactive checks. [Choose a host](../../../docs/tools/test-hosts.md) before renders or heavy bakes. Distinguish an infrastructure failure from a failed paint assertion.

## Sources and permissions

When using photos for inspiration, look for an overall view and a close-up of
the finish. Record the reference URLs and which cues were adapted. Distinguish
original lettering and emblems from assets actually copied into a texture.
Reuse suitable ambientCG CC0 maps, bundled OFL fonts and public-domain artwork.
Record exact source URLs, licences, hashes and transformations in the existing
SOURCE/LICENSE files. Keep downloaded originals separate from generated textures.
Preserve checksummed originals with local Git `-text` attributes when line-ending
conversion would alter them; verify their hashes and generator checks from a fresh
Git archive as well as the working tree.
Trademarked sponsor artwork requires the owner's confirmation of permission; keep
its original bytes and provenance. Do not turn a paint task into a geometry,
lighting, simulation or host-configuration change.
