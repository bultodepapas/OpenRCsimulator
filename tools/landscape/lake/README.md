# Lake water sources

Run `powershell -NoProfile -File tools/landscape/lake/fetch_water_sources.ps1` to fetch the pinned MIT shader source, the selected CC0 audio prototype files, and one retained alternate CC0 sound pack. The helper verifies each SHA-256 and refuses to overwrite a local file whose hash differs. Source and license details are in `assets/landscape/lake/water-source/PROVENANCE.md` and `app/assets/audio/water/LICENSES.md`.

The production adaptation is maintained in `app/render/lake/water.gdshader`; it is not generated from the upstream ocean shader. This keeps the Compatibility/OpenGL depth conversion, deterministic simulation clock, shared lake-physics waves, and finite shoreline behavior explicit and reviewable.

## Club lake detail

LU-22-R2 and RCB share the [reference study](detail-study.md). The lake builds the shore plants and shoals for every activity using Club scenery. Only the boat course places race marks. The visual additions have no collision bodies. The accepted water, shoreline, bottom and buoy radius still belong to the simulation.

| Scene detail | Shore and water |
| --- | --- |
| Low | Existing reeds, rescaled water lilies and the new race marks |
| Medium | Adds sedges, purple spikes, floating litter, young pads and five fish per school |
| High and Extreme | Denser clumps, extra petal crowns and eight fish per school |

Set `OPENRC_LAKE_FISH=0` before launch to omit the swimmers. Set `OPENRC_LAKE_LIFE=0` to omit the entire extra margin kit. Both switches apply on world build. The [fish shader](../../../app/render/lake/shiner.gdshader) uses the wrapped simulation clock and bounded circular paths with radial variation. Shoals are decorative and do not react to the boat. Their opaque silhouettes enter the existing water transmission pass.

### Rebuild

Use Blender 5.2 in a fresh output folder on an [available build host](../../../docs/tools/test-hosts.md).

```sh
blender --background --factory-startup --python-exit-code 1 --python tools/landscape/lake/build_detail.py -- "$PWD/tmp/lake-kit"
```

The [generator](build_detail.py) creates original OpenRC geometry. It checks triangle areas, solid mark topology, diameter, transform handedness and exported colour attributes. The three GLBs are in metres at the local origin. The editable `ClubLake.blend` presents the six parts side by side. Its buoy uses a display colour. The [course shader](../../../app/vehicles/boat/club_mark.gdshader) applies the live numbers, rescue ring, jacket and tape in Godot.

Copy only `club_mark.glb`, `bank_flora.glb` and `shiner.glb` into [pond-plants](../../../app/assets/landscape/pond-plants/) and run the [pinned import](../../../docs/TOOLS.md#developer-setup). Preserve the existing leaf and flower files. Use the [checked runner](../../../docs/tools/shared.md#one-godot-script) for `test_lake_plants.gd`, `test_boat_activity.gd`, `test_manta_activity.gd` and `test_boat_home.gd`. Use a rendered pass for instance readback. Compare calm water and waves, the return marks and a numbered gate. Inspect the wet edge and lily clusters with [the bank capture](../capture_lake_bank.gd). Keep image readback out of frame timing.
