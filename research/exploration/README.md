# Exploration pack generators

Generators for the [Anatomy exploration mode](../../docs/plans/aircraft-exploration-mode.md).

| Step | Script | Input | Output |
| --- | --- | --- | --- |
| XPL-05 | [export_engine_pack.py](export_engine_pack.py) (Blender 5.2.2) | `engines/GP123_Walbro_WJ71_R7_Escala_Real.blend` (tracked, SHA-256 pinned in the script) | `app/assets/exploration/gp123-wj71/gp123-wj71.glb` and `app/data/exploration/gp123-wj71.json` |
| XPL-09 | [export_airframe_pack.py](export_airframe_pack.py) (Blender 5.2.2, `--variant`) | A Mega Stick master `.blend` from the [delivery](../../assets/source-deliveries/ultra-stick-delivery/README.md) (SHA-256 pinned in [derive_low.py](../mega-stick/derive_low.py) `VARIANTS`) | `app/assets/exploration/mega-stick/<pack id>.glb` and `app/data/exploration/<pack id>.json` |
| XPL-09 | [glossary.py](glossary.py) (pure Python; [test_glossary.py](test_glossary.py)) | Source part names and metadata | English part labels and material, process and standard texts for both exporters; the Spanish source text stays in `source_text` |
| XPL-06/07 | [mechanisms.py](mechanisms.py) (Blender) | A master's own rigs | Pack `mechanisms`: each moving part's measured motion per control value |
| XPL-09 | [make_materials.py](make_materials.py) (Python, `--check`) | none (procedural) | Tileable balsa, lite-ply, spruce, hardwood and carbon textures in `app/explore/materials/` for [explorer_materials.gd](../../app/explore/explorer_materials.gd) |
| XPL-06/07 | [engine/engine_lab.py](engine/engine_lab.py) (Blender, called by the engine exporter) | The engine file | The engine pack's `labs[0].data` (crank geometry, port timing, chamber, venturi, trigger, routing points) and the crank's `direction`; record: [engine-lab.md](../../docs/research/exploration/engine-lab.md) |
| XPL-06/07 | [engine/derived_parts.py](engine/derived_parts.py) (Blender, called by the engine exporter) | The engine file at rest | Added parts the file does not model (transfer passages, impulse nipples and hose, muffler inlet, baffle and outlet), with clearance checks against every mesh and the moving parts at 36 crank angles; packed with `added: true` and `section_only` |
| XPL-09 | [airframe_additions.py](airframe_additions.py) (Blender, called by the airframe exporter) | A Mega Stick master | D-tube sheeting lofted through each rib's cap profile, rib caps trimmed to the spar, covering laid on the sheet; record: [airframe-structure.md](../../docs/research/exploration/airframe-structure.md) |
| MGS-16 | [design_audit.py](design_audit.py) (Blender, `--variant`, `--repaired`) | A Mega Stick master | `design-audit-<variant>.json`: parts that touch nothing, with their gap and nearest neighbour |

```sh
blender -b --factory-startup --disable-autoexec engines/GP123_Walbro_WJ71_R7_Escala_Real.blend \
  --python research/exploration/export_engine_pack.py -- [--check]
```

The script drives the engine file's own `despiece` (explode) control from 0 to 1 and records every part's displacement as its explode offset, so no offset is hand-authored. It also samples the file's rigs as pack `mechanisms`: the crank over one turn in 5° steps (pistons, rods, propeller train and the spark's visibility), the throttle (`acelerador`, shaft 8° to 90°) and the choke (`estrangulador`). Each sample is a part's rigid motion about its seat, `[dx, dy, dz, qx, qy, qz, qw]` in the model frame. Meshes that the file's `corte` control cuts open become hidden `<part>__section` nodes for the explorer's section view. The file's fuel-metering demonstration drives shape keys whose drivers are constant, so it is not exported. Parts above 2,000 triangles are decimated to a third. It runs in about 10 s and 0.6 GB on the development VM. `--check` compares the pack JSON byte for byte; the GLB is rewritten to a temporary file and not compared.

The airframe exporter keeps every visible part of a master (1,449 on the high wing), classifies it by assembly and system (structure, covering, controls, radio, fuel, engine, propeller, gear), welds the split faces and decimates everything to one shared ratio that meets a 260,000-triangle budget (about 9 MB per GLB). The covering keeps 4 % of its triangles and is see-through by default. GP123 parts take the master's own `despiece` offsets; airframe parts get a section offset plus a radial spread, an explanatory layout and not a disassembly path. The master's rigs become mechanisms too: the embedded GP123's crank (the propeller turns with it) and throttle, and the root properties that drive ailerons, elevator, rudder (with the tailwheel) and flaps through their servos and linkages. A run takes about 5 min on DEVIL.

```sh
blender -b --factory-startup --disable-autoexec <master>.blend \
  --python research/exploration/export_airframe_pack.py -- --variant high_wing --out <dir>
```

Materials: the exporter names each surface `XPL_<class>`: woods by species from the master's material names (balsa, lite-ply, spruce spar caps, hardwood), epoxy joints, hardware by finish, and films by their own colour (`XPL_covering_<rrggbb>`). The explorer replaces them with triplanar textured woods, a see-through film shader whose opacity rises toward grazing angles, and opaque films for the Solid mode. Before the budgeted decimation every part is welded and its coplanar faces are merged (1°), so laser-cut plates keep their outlines.

Additions: the masters glue the firewall to the fuselage with nothing behind it; stick kit plans fillet that joint with balsa triangle stock on all four sides (the RHB Ultra Stick 120 plan in `references/ultra-stick-120/`). The exporter adds four 1/2 in strips there, labelled "(added)".

The design audit pads every visible part's box by 1 mm and measures the true gap of any part whose box meets no other, from its vertices to the surfaces within 80 mm; a part more than 1.5 mm from everything floats. On 17 December 2026 it found, on all six masters, the receiver antenna elements (about 10 mm) and the wing-lead and throttle sleeves (2 to 18 mm) floating inside the fuselage, and on the biplane 16 fuselage receptor doublers 70 to 120 mm above the upper wing and four slot helpers between the wings, all copied from the low wing. [derive_low.py](../mega-stick/derive_low.py) `apply_repairs` drops the copied parts, turns the upper wing's root connectors to its underside and moves the floating interior parts into contact; with `--repaired` the audit then reports nothing on the biplane and high wing beyond the sleeve now also snapped.

In the app, **Explore This Model** on Home opens [explorer_screen.gd](../../app/explore/explorer_screen.gd) for any catalog aircraft that lists `exploration` packs. The standalone bench is `"$(app/get-godot.sh)" --path app res://explore/explorer.tscn`. The checks are in [test_exploration_pack.gd](../../app/tests/test_exploration_pack.gd) and [test_ui_explore_model.gd](../../app/tests/test_ui_explore_model.gd).
