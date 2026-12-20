# Mega Stick generators

Scripts that turn the owner's Ultra Stick Blender masters into the Mega Stick assets ([plan](../../docs/plans/mega-stick.md)). The masters stay outside Git; [custody and verification](../../assets/source-deliveries/ultra-stick-delivery/README.md) explains how to obtain them and checks their hashes.

| Step | Script | Input | Output |
| --- | --- | --- | --- |
| MGS-01 | [inventory.py](inventory.py) | One master `.blend` | [source-inventory-high-wing.json](../../assets/aircraft/mega-stick/source-inventory-high-wing.json) |
| MGS-02/03 | [derive_low.py](derive_low.py) (Blender, GPU bake) | High-wing master | Runtime GLB and [derive-low-report.json](../../assets/aircraft/mega-stick/derive-low-report.json) |
| MGS-03 | [build_visual.py](build_visual.py) (Python, `--check`) | Runtime GLB and report | [geometry.json](../../assets/aircraft/mega-stick/geometry.json), [model-bindings.json](../../assets/aircraft/mega-stick/model-bindings.json), `app/aircraft/mega_stick_geometry.gd` |
| MGS-04/08 | [build_covering.gd](build_covering.gd) (Godot, `--check`) | Imported exploration packs | [Stock film and structure](../../assets/aircraft/mega-stick/README.md#stock-covering-and-structure) for all six variants |
| MGS-06 | [build_aircraft.py](build_aircraft.py) (Python, `--check`) | geometry.json, Stik donor, evidence | `app/data/aircraft/mega_stick.json`, wheel profiles |
| MGS-14 | [build_costing_entry.py](build_costing_entry.py) (Python, `--check`), then `research/crash-economics/build_runtime.py` | Aircraft data, contact probes | Costing entry and game allowances in `research/crash-economics/`, runtime economy catalog |

## Run

All Blender scripts need the pinned Blender 5.2.2 ([developer setup](../../docs/TOOLS.md#developer-setup)) and run headless against a verified master:

```sh
blender -b --factory-startup --disable-autoexec "ULTRASTICK/Ultra Stick - Entrega final editable/01 - Blender finales/01 - Ala alta/Ultra_Stick_Lite_V249_Ala_Alta.blend" \
  --python research/mega-stick/inventory.py -- --out assets/aircraft/mega-stick/source-inventory-high-wing.json --check
```

Omit `--check` to write the file. The script refuses a master whose SHA-256 is not pinned in the script. The committed inventory was written and then reproduced byte for byte with `--check` by Blender 5.2.2 on Windows; a Linux run has not been compared.

**Memory.** Evaluating one airframe peaks at about 7.5 GB; the Low-tier derivation peaks at about 12 GB. Use a host with at least 16 GB of RAM ([host limits](../../docs/tools/test-hosts.md)). On the 64 GB Windows workstation the inventory takes about 12 s; on the 9 GB development VM it takes over a minute and swaps.
