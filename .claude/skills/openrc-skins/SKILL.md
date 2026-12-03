---
name: openrc-skins
description: "Author and verify stock skins, liveries, decals and material finishes for OpenRC aircraft, helicopters and RC cars through the paint registry and source texture generators. Use for vehicle appearance work; player-created .orskin packages have a separate pipeline."
---

# Vehicle skins in OpenRC

[tools/skins/README.md](../../../tools/skins/README.md) owns the stock-paint workflow.
Keep skins render-only: preserve generated geometry, UVs, node/hinge names and physics.
Runtime bindings make per-instance `StandardMaterial3D` copies before lights, blur,
damage and custom paint kits. Home lists stock skins from the registry.

## Authoring workflow

1. **Inspect existing schemes and the actual asset.** Check the registry and source
   generators for suitable work to reuse, preserving requests for a distinct design.
   Use `tools/skins/glb_inspect.py` for GLBs and
   `paint_audit.py` for UV density, stretch and conflicts. For procedural aircraft,
   inspect a built instance and its UV source. Material names can be shared by
   unrelated parts; use node bindings when a finish belongs only to one part.
2. **Choose the cheapest sufficient layer.** Start with registry colours/finishes,
   node rules and shared CC0 maps. Bake a new atlas when the design needs unique
   panels, lettering or wear. A new Stik skin can reuse its stock atlas directly;
   a Blender export is unnecessary for a paint-only task.
3. **Generate reproducibly.** Use the pinned visual venv and the owning generator,
   not hand-edited PNGs. Record sources, licences and hashes. Read-modify-write
   `app/data/vehicle_paints.json` to preserve parallel work. Regenerate the recorded
   roughness mean whenever its map changes; run the actual generator's `--check`.
4. **Review the production builders.** Inspect Home and flight at 1920x1080 first,
   both flanks, top and underside, then Low scene detail. Studio/atlas previews
   support authoring; their default dimensions do not establish native 1080p review.
   Record the actual viewport dimensions and renderer from the running app.
   Check lettering at its actual screen size, reflections at multiple angles and
   small accents on the visible aircraft. Atlas-area percentages alone cannot
   establish visible coverage when UVs repeat. Independent render review is useful.
5. **Verify new skin bindings and affected behavior.** New registry/material
   bindings merit the targeted paint test even when loader code is unchanged. Run
   the checked
   `app/tests/test_vehicle_paint.gd` and relevant livery, picker, custom-skin and
   vehicle tests. Cover variant registration, repainting and Low when affected.
   Colour-only edits do not justify broad physics suites or new tests that repeat
   the implementation. Read engine errors/warnings and completion markers as well
   as assertion counts. Keep captures in ignored evidence, not tracked image folders.
   Inspect imported masks through `Texture2D.get_image()` and decompress its CPU
   copy if needed; raw `Image.load_from_file(res://...)` emits export warnings.

## Load detail for the affected layer

- For atlas layout, decals, texture baking, normals, reflection or finish changes,
  read [UV and material authoring](references/surface-authoring.md).
- For an engine validation run on a shared machine, read
  [skin verification](references/verification.md); use
  [openrc-remote-tests](../openrc-remote-tests/SKILL.md) when submitting or recovering
  managed jobs. A paint-only authoring step does not require a host session.

## Sources and permissions

Reuse suitable ambientCG CC0 maps, bundled OFL fonts and public-domain artwork.
Record exact source URLs, licences, hashes and transformations in the existing
SOURCE/LICENSE files. Keep downloaded originals separate from generated textures.
Preserve checksummed originals with local Git `-text` attributes when line-ending
conversion would alter them; verify their hashes and generator checks from a fresh
Git archive as well as the working tree.
Trademarked sponsor artwork requires the owner's confirmation of permission; keep
its original bytes and provenance. Do not turn a paint task into a geometry,
lighting, simulation or host-configuration change.
