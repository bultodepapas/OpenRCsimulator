# Exploration pack generators

Generators for the [Anatomy exploration mode](../../docs/plans/aircraft-exploration-mode.md).

| Step | Script | Input | Output |
| --- | --- | --- | --- |
| XPL-05 | [export_engine_pack.py](export_engine_pack.py) (Blender 5.2.2) | `engines/GP123_Walbro_WJ71_R7_Escala_Real.blend` (tracked, SHA-256 pinned in the script) | `app/assets/exploration/gp123-wj71/gp123-wj71.glb` and `app/data/exploration/gp123-wj71.json` |

```sh
blender -b --factory-startup --disable-autoexec engines/GP123_Walbro_WJ71_R7_Escala_Real.blend \
  --python research/exploration/export_engine_pack.py -- [--check]
```

The script drives the engine file's own `despiece` (explode) control from 0 to 1 and records every part's displacement as its explode offset, so no offset is hand-authored. Parts above 2,000 triangles are decimated to a third. It runs in about 10 s and 0.6 GB on the development VM. `--check` compares the pack JSON byte for byte; the GLB is rewritten to a temporary file and not compared.

Open the bench with `"$(app/get-godot.sh)" --path app res://explore/explorer.tscn`. The checks are in [test_exploration_pack.gd](../../app/tests/test_exploration_pack.gd).
