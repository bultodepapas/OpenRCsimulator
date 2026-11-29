# Select, import or add a landscape

Landscapes are bundled field presentations backed by validated `openrc-field v1` data.
Use [Green paradise](../app/landscapes/green_paradise/) as the minimal working example.
For selection, capture and package checks, see [L21–L24](#selection-and-release-checks). The [project roadmap](../ROADMAP.md) owns release priorities.

## Import Phoenix scenery

Open **Home → Flight → Import scenery** beneath the landscape selector. Choose a Phoenix installation,
site folder, `.pxf` or `.pxi` descriptor, or ZIP (including ZIP64). Large ZIPs are indexed without extracting
their contents. Select a result to load its six faces. Drag to look
around if the seams match, or use the numbered buttons to inspect the individual faces. Choose
**Install preview** to keep the scenery in the local library. Installed previews reopen even if the
source folder is disconnected. Removal asks for confirmation. Preview conversion uses up to
1024 pixels per face and rejects source panels that exceed the decoder's size limits.

For the calibrated revisions of Airfield, Aircraft Carrier X98, Frönäs, Farmland and Aero Club
Dolores, install the preview and choose **Fly calibrated runway**. The importer verifies the site's
revision and six images. It starts the selected runway-capable airplane in the calibrated direction
using a fixed pilot eye and calm practice conditions. The calibration uses estimated geometry and
contact properties. It covers the launch strip and leaves source terrain, obstacles, water and
landing fidelity unqualified. Other revisions remain available to preview, including recognizable
InfinityScape titles. The built-in landscape selector still controls ordinary Home flights.
[Compatibility and remaining work](plans/phoenix-scenery-import.md)

## Files and registration

```text
app/landscapes/
  catalog.gd
  green_paradise/
    landscape.gd       # required adapter
    field.json         # required definition for a new field
    assets/            # optional meshes/textures, licenses and provenance
```

Use a unique snake_case ID for the folder, adapter `ID` and `field.id`. Set a readable
`DISPLAY_NAME` such as “Green paradise”. Club field deliberately retains its legacy
field ID `default` and `res://data/fields/default.json`. Keep its assets and sources in place.

Add one `preload("res://landscapes/<id>/landscape.gd")` to `ADAPTERS` in
[catalog.gd](../app/landscapes/catalog.gd). The selector follows registry order, with Club first and selected by default.
New bundled entries require this registration. The separate Phoenix importer resolves installed, calibrated revisions through the catalog's `phoenix-` ID route.

Field JSON contains `format`, `id`, `runway`, `pilot`, `surfaces` and `objects`.
Coordinates are local NED metres. Quantities use `{value, unit, kind, source}`.
Use `FieldLoader.load_from(path)` to validate and normalize them. Optional objects/cues/pads
must satisfy that loader's contract. `data/fields/grass.json` is grass-placement data, not a field definition.

## Adapter interface

```gdscript
extends RefCounted
const ID := "green_paradise"
const DISPLAY_NAME := "Green paradise"
const FIELD_PATH := "res://landscapes/green_paradise/field.json"

static func build(field: Dictionary, lighting: Dictionary = {}) -> Node3D:
    var root := Node3D.new()
    root.name = "Field"
    # Add scene-local meshes and lighting metadata as in the working example.
    return root
static func collision_world(field: Dictionary) -> Dictionary:
    return {ok = true, world = {}, errors = PackedStringArray()}
```

The minimal adapter builds a scene-local root and supplies its obstacle inventory. For an expensive builder,
the catalog also accepts `build_staged(field, lighting, checkpoint)`. Club's adapter can receive an optional RC circuit in both its renderer and collision builder. Preserve field/object node names. Register the `lighting_materials` array of `ShaderMaterial` and a detached `lighting_snapshot` for shared lighting updates. A lake renderer needs matching `lake_context`. Validated field surfaces feed ground contact separately. [Green adapter](../app/landscapes/green_paradise/landscape.gd) · [Club adapter](../app/landscapes/club_field/landscape.gd)

Green builds one 40 km flat grass plane with the existing Ground material. It has no objects,
cues, near-grass geometry, pad, lake or obstacle proxies. Field v1 requires a logical runway
rectangle. Green leaves it unpainted and uses maintained-grass contact. Wheels sample
sub-centimetre grass microrelief beneath the flat render mesh.

Reuse suitable freely available assets with redistribution rights. Retain source, license and
processing provenance. Include `landscapes/*/*.json` and any new asset file types in every export preset.

## Selection and release checks

L21–L23 use the same validated selection for the Home backdrop, the next flight and Workshop trials. Home remembers the ID. Stale preferences recover to Club. A direct launch rejects an unknown `--landscape=<id>`. Switch via **Pause → End flight → Home** to start a fresh session. Green supports airplane airborne starts and helicopter hover. Natural Random requires Club. Truck courses have their own selection.

**L24** covers the complete route. Use the [checked headless runner or configured test pool](tools/shared.md#one-godot-script) with `res://tests/test_landscapes.gd`. For native captures, run that script with the checked runner on an admitted rendering host, omit `--headless` and pass `-- --capture-landscapes=<absolute-dir>` after the script. Inspect its checked verdict and both Home and flight images.

| Check | Expected evidence |
| --- | --- |
| Selection and lifecycle | Keyboard Club → Green → Club, direct launch, restart and saved relaunch use the correct field. Verify lighting, teardown and absence of stale contacts. Include `test_field_integration.gd` and `test_world_flow.gd`. |
| Fleet and package | Run the affected full-fleet Home/start regression (`test_ui_runway.gd`), export for all supported desktop platforms and validate every registered field from a mounted pack in an empty host project. Exercise the downloaded build on its target OS and hardware. [Packed-field checker](../app/tests/check_field_pack.gd) |
| Prior evidence | The October follow-up passed the full fleet suite in Linux CI and all three export/packed-field checks on its recorded commit. Downloaded Windows and Linux packages completed short flight smoke runs. The earlier battery-template mismatch was superseded on that candidate. Native macOS gameplay, target-hardware acceptance and qualification of later release candidates require their own evidence. [L21–L24 verification and captures](research/landscape-upgrade/L21-24/README.md) |
