# Ultra Stick delivery · custody record

Source of the experimental **Mega Stick** ([plan](../../../docs/plans/mega-stick.md), [model review](../../../docs/research/mega-stick/2026-12-17-delivery.md)). Step MGS-00.

The owner delivered "Ultra Stick - Entrega final editable" on 16 December 2026: thirteen Blender 5.3 scenes of an interpretive Ultra Stick Lite with six airframe variants, 59 finishes, a 1:1 GP123 engine with a Walbro WJ-71 carburettor, and supporting scripts, plans and audits. Each `.blend` is 400–460 MB and was split into 90 MiB parts.

**The `.blend` files never enter Git.** They exceed the repository's 50 MiB allowance and GitHub's 100 MiB limit. This folder keeps the delivered records that identify them, byte for byte. The files are kept outside Git and identified only by these hashes.

## Files

| File | Content |
| --- | --- |
| [EMPIEZA_AQUI.txt](EMPIEZA_AQUI.txt) | Owner's start-here note (Spanish): folder layout, how to join the parts, verification |
| [Inventario_Blender_SHA256.csv](Inventario_Blender_SHA256.csv) | Size and SHA-256 of each joined `.blend` |
| [manifests/](manifests/) | One `.blend.manifest.json` per scene: part names, sizes, SHA-256 and MD5 of every part, and of the joined file |
| [restore_blender.py](restore_blender.py) | Owner's script that joins the parts and checks every hash. It refuses to overwrite an existing file |
| [Verificacion_Blender.json](Verificacion_Blender.json) | Owner's Blender 5.3.0 open check of nine scenes: objects, materials, packed images, libraries, embedded texts, finish selector |
| [skins-index.csv](skins-index.csv), [skins-LEEME.md](skins-LEEME.md) | Finish selector index 0–58 with review notes, and its readme (`Indice_Skins.csv` and `LEEME.md` in the delivery) |

All files are unchanged copies of the delivered bytes except the two renamed skin files.

## Obtain and verify

1. Ask the owner for the delivery. Do not publish its storage location.
2. Download a model's subfolder with all its numbered parts next to its `.blend.manifest.json`.
3. Run `python3 restore_blender.py <folder>`. It joins the parts in order and checks each part and the joined file against the manifest.
4. Place the joined files under `ULTRASTICK/` at the repository root, keeping the delivery's folder names. `.gitignore` excludes that folder.
5. Optionally recheck one file: `sha256sum <file>.blend` must equal its row in `Inventario_Blender_SHA256.csv`.

On the owner's Windows workstation keep working copies on `F:` (or `D:` when `F:` is absent), never on `C:`.

## Which files the pipeline uses

| Use | Scene | SHA-256 |
| --- | --- | --- |
| Mega Stick, first variant (high wing) | `01 - Blender finales/01 - Ala alta/Ultra_Stick_Lite_V249_Ala_Alta.blend` | `0db1b168af237fafd1490e9f019ac999c7afa968357d9487bed39258c3c2af1a` |
| Later variants | The other five files in `01 - Blender finales/` | See the inventory |
| Engine and carburettor (exploration) | `engines/GP123_Walbro_WJ71_R7_Escala_Real.blend`, tracked in Git | `ce4519cc92c8f79ff50539502f5cee8d6db907728515a574a3bf2b3ccde3efb0` |

The generators under [research/mega-stick/](../../../research/mega-stick/) refuse a master whose hash differs.

## Rights and limits

- **Authorship.** Owner-supplied model built with an AI modelling assistant. The owner authorised its use for OpenRC on 17 December 2026 by requesting the integration.
- **Third-party names and marks.** The model and several finishes carry kit-maker, engine, carburettor, servo and display-team names and logos. Runtime assets use neutral names and the [Mega Stick plan](../../../docs/plans/mega-stick.md#owner-decisions) holds the rights review (MGS-D5).
- **Not taken into Git.** The delivery's PDFs and its zipped plan set include third-party construction drawings and manuals. They stay with the owner's copy.
- **The author's limits.** The model is an interpretive digital model, not a manufacturing drawing, kit replica or flight project. Interior dimensions are inferred. The model has no mass, balance, strength or tank-capacity data. The engine materials and masses are inherited metadata. See the [model review](../../../docs/research/mega-stick/2026-12-17-delivery.md#limits-stated-by-the-model-author).
