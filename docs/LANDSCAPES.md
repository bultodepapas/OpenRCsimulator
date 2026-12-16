# Select, import or add a landscape

Landscapes are bundled field presentations backed by validated `openrc-field v1` data.
Use [Green paradise](../app/landscapes/green_paradise/) as the minimal working example.
For selection, capture and package checks, see [L21–L24](#selection-and-release-checks). The [project roadmap](../ROADMAP.md) owns release priorities.

## Import Phoenix scenery

Use the [Phoenix scenery player guide](PHOENIX-SCENERY.md) to preview an installed site or archive and fly a calibrated runway revision. This page owns bundled-field registration and qualification.

<a id="kyoto-pontocho"></a>

## Kyoto · Pontocho (experimental)

In **Home → Flight → Landscape**, cycle from Club field through Green paradise to **Kyoto · Pontocho (experimental)**. Choose a wheeled airplane, **Start: runway**, then **Fly**. For a direct launch pass `--quick-flight --landscape=kyoto_pontocho`. Airplanes can also start airborne and helicopters can start in hover. Vehicle activities use their own field builders.

The third bundled landscape places a fictional **140 × 14 m turf strip on the east bank of the Kamo**. The strip follows geographic north–south along the gravel terrace. The pilot stands 11 m from the centreline at the southern threshold, looking across the aircraft toward Pontochō’s wooden riverfront. Shijō bridge lies to the left. The bridge and the buildings beyond the thresholds are obstacles on a low approach.

From the pilot station, the windsock is about 27 m away on the river side of the strip. Read it before takeoff and on final. Paired markings 20 m inside each threshold give a touchdown reference in either direction. On a final approach from the south, clear Shijō’s railings before descending to the strip. Shijō and Sanjō have open spans between the piers. Their decks, railings and approach kerbs have separate contact geometry, as do Shijō’s lamps.

The 1.7 × 1.7 km city contains 229 detailed buildings in Pontochō and 11,438 surrounding buildings from four wards. Full-resolution source photographs cover the 53 buildings nearest the field on Kawabata-dōri. Along that street, sidewalks, crossings, signals and parked cars connect Shijō and Sanjō. A 980 m stretch of the Kamo has water contact and four modeled crossings. Buildings, bridge structures and tall street fixtures have collision geometry. GSI aerial imagery and a 24.6 km terrain mesh show the city and the surrounding hills beyond the level flight area.

Ground detail **Simple** keeps the runway outline and approach marks while reducing grass and gravel shading. Scene detail **Low** retains the Kamo's banks, current and shallow bed with fewer fine ripples. Both controls affect presentation.

[Runway and river looking north over Shijō](research/kyoto-pontocho-2026-12-02.jpg) · [Aircraft and windsock from the pilot station](research/kyoto-pontocho-pilot-2026-12-02.jpg). Both views were captured in Godot at 1920 × 1080 on Windows from revision `4b59015d2`.

### Regenerate the district

The [external survey, entry A07](research/3d-environment-research-2026-12-02.md#a07) identifies the [Kyoto City FY2023 model](https://www.geospatial.jp/ckan/dataset/plateau-26100-kyoto-shi-2023). Use the dataset's **3D Tiles, MVT (v3)** download. In `26100_kyoto-shi_city_2023_citygml_1_op_bldg_3dtiles_26104_nakagyo-ku_lod3/data/1`, extract the files named in the [source tile hashes](../tools/landscape/pontocho_tiles.json). The building meshes and photographic atlases come from that layer. The shipped scene works offline. [Asset attribution](../app/landscapes/kyoto_pontocho/NOTICE.txt)

With Python 3.12, DracoPy 2.2.0, NumPy 2.5.5, Pillow 13.0.0 and Shapely 2.2.0, run:

```sh
python tools/landscape/convert_pontocho.py /path/to/data/1 app/landscapes/kyoto_pontocho
```

The converter verifies each tile, rebases Earth-centred coordinates at 35.00515° N, 135.7722° E, retains the source layout and grounds the buildings individually. It emits the local GLB and scalar collision envelopes from the same geometry. The three landscape GLBs reference 77 JPEGs in `photos/`. Godot generates mesh LODs and imports the photographs with mipmaps in the target GPU format. Materials that use the same photograph share its imported texture.

To regenerate the surrounding wards, river and basin, use the same Python environment with tifffile 2026.11.26 and imagecodecs 2026.11.11. The terrain mosaic was encoded with Pillow 11.2.1. The city and terrain scripts verify source hashes. Supply an external scratch directory for the downloaded tiles.

```sh
python tools/landscape/kyoto_city_context.py /scratch/kyoto-city app/landscapes/kyoto_pontocho
python tools/landscape/kyoto_river.py app/landscapes/kyoto_pontocho/kyoto_river.json
python tools/landscape/kyoto_terrain.py /scratch/kyoto-ground --update-trees
```

The outer city uses the [Kyoto FY2025 model](https://www.geospatial.jp/ckan/dataset/plateau-26100-kyoto-shi-2025). The riverbank rings define both the terrain cut and the water contact boundary. The ground uses [GSI aerial photography](https://maps.gsi.go.jp/development/ichiran.html#seamlessphoto) and the mountain geometry uses [Copernicus GLO-30](https://registry.opendata.aws/copernicus-dem/).

After changing the city meshes, pilot station or obstacle geometry, import the project with the pinned engine and run the [Kyoto bake script](../tools/landscape/bake_kyoto.gd) from the repository root. It saves the city skyline seen from the pilot station and the indexed collision shapes used at flight startup. Append `-- --check` to verify both against the source geometry.

```sh
"$(app/get-godot.sh)" --headless --path app --script "$PWD/tools/landscape/bake_kyoto.gd"
```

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
New bundled entries require this registration. Set the adapter's `RUNWAY_FIELD_ID` to the qualified field ID or `""` for airborne-only operation. The separate Phoenix importer resolves installed, calibrated revisions through the catalog's `phoenix-` ID route.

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
const RUNWAY_FIELD_ID := ""

static func build(field: Dictionary, lighting: Dictionary = {}) -> Node3D:
    var root := Node3D.new()
    root.name = "Field"
    # Add scene-local meshes and lighting metadata as in the working example.
    return root
static func collision_world(field: Dictionary) -> Dictionary:
    return {ok = true, world = {}, errors = PackedStringArray()}
```

The minimal adapter builds a scene-local root and supplies its obstacle inventory. For an expensive builder,
the catalog also accepts `build_staged(field, lighting, checkpoint)`. Club's adapter can receive an optional RC circuit in both its renderer and collision builder. Preserve field/object node names. Set the optional `home_view_azimuth_deg` metadata on the field root to frame a landmark behind the parked aircraft. Register the `lighting_materials` array of `ShaderMaterial` and a detached `lighting_snapshot` for shared lighting updates. A lake renderer needs matching `lake_context`. Validated field surfaces feed ground contact separately. [Green adapter](../app/landscapes/green_paradise/landscape.gd) · [Club adapter](../app/landscapes/club_field/landscape.gd)

Green builds one 40 km flat grass plane with the existing Ground material. It has no objects,
cues, near-grass geometry, pad, lake or obstacle proxies. Field v1 requires a logical runway
rectangle. The grass material shows the maintained strip through mowing and surface normals
using the same rectangle as wheel contact. It has no painted markings. Wheels sample
sub-centimetre grass microrelief beneath the flat render mesh.

Reuse suitable freely available assets with redistribution rights. Retain source, license and
processing provenance. Include `landscapes/*/*.json` and any new asset file types in every export preset.

## Selection and release checks

L21–L23 use the same validated selection for the Home backdrop, the next flight and Workshop trials. Home remembers the ID. Stale preferences recover to Club. A direct launch rejects an unknown `--landscape=<id>`. Switch via **Pause → End flight → Home** to start a fresh session. Green supports airplane airborne starts and helicopter hover. Natural Random requires Club. Truck courses have their own selection.

**L24** covers the complete route. Use the [checked headless runner or configured test pool](tools/shared.md#one-godot-script) with `res://tests/test_landscapes.gd`. For native captures, run that script with the checked runner on an admitted rendering host, omit `--headless` and pass `-- --capture-landscapes=<absolute-dir>` after the script. Inspect its checked verdict and both Home and flight images.

| Check | Expected evidence |
| --- | --- |
| Selection and lifecycle | Keyboard Club → Green → Kyoto → Club, direct launch, restart and saved relaunch use the correct field. Verify lighting, teardown and absence of stale contacts. Include `test_field_integration.gd` and `test_world_flow.gd`. |
| Fleet and package | Run the affected full-fleet Home/start regression (`test_ui_runway.gd`), export for all supported desktop platforms and validate every registered field from a mounted pack in an empty host project. Exercise the downloaded build on its target OS and hardware. [Packed-field checker](../app/tests/check_field_pack.gd) |
| Prior evidence | The October follow-up passed the full fleet suite in Linux CI and all three export/packed-field checks on its recorded commit. Downloaded Windows and Linux packages completed short flight smoke runs. The earlier battery-template mismatch was superseded on that candidate. Native macOS gameplay, target-hardware acceptance and qualification of later release candidates require their own evidence. [L21–L24 verification and captures](research/landscape-upgrade/L21-24/README.md) |
