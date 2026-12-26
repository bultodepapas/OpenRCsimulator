# Build and verify an aircraft model package

An `openrc-aircraft-model` manifest binds a catalog configuration's `visual_family` to one builder, its source and geometry revision, datum, assets, controls, rotor, gear and crash sections. Physical coefficients and control travel belong to the [aircraft contract](../AIRCRAFT_CONTRACT.md#coordinates-signs-and-units). Several configurations can share a family. For example, the base Stik and three finite-glow variants share one model. An unknown family fails resolution. [Catalog](../../app/app_state/aircraft_catalog.gd) · [Model registry](../../app/aircraft/model_registry.gd)

## Bind the source

Edit [base model bindings](../../assets/aircraft/model-bindings.json) for ordinary families. The generator writes `app/data/aircraft_models/<family>.json`. MoonRunner X99 and the 6S electric Stik have separately registered source bindings and proof records. Their output lives in `app/data/aircraft_model_overlays/`. The overlay resolver rejects base-family collisions, missing or extra files, subdirectories and unregistered or changed proof sources. Historical `skywalker-x8` remains separately resolvable for frozen records. [MoonRunner bindings](../../assets/aircraft/moonrunner-x99-overlay/model-bindings.json) · [Electric Stik bindings](../../assets/aircraft/stik-electric-6s/model-bindings.json) · [Overlay resolver](../../app/aircraft/model_overlay_registry.gd)

Version 1 calls the family's zero-argument builder. Version 2 selects `imported_glb` and calls `res://aircraft/imported_model.gd` with `build(manifest, livery_id)`. An empty livery ID selects the default. The flight renderer uses the accepted manifest. Turbo Lumber's inspector delegates to the same imported builder. Reuse the geometry's pivot/range/sign definitions. Derive articulation and crash mappings from the actual asset revision. [Manifest validator](../../app/aircraft/model_manifest.gd) · [Render adapter](../../app/render/airplane.gd)

Keep the public `airplane`, `propeller` and `*_hinge` nodes. Each control declares `visual_only` and a nonempty list of unique `{key, node, source, geometry_ref}` hinges. Conventional models bind `aileron_left`, `aileron_right`, `elevator` and `rudder`. Elevon models bind both `elevon_left` and `elevon_right` and exclude those four conventional roles. The optional flap roles are `flap_left` and `flap_right`. Each rendered elevon adds elevator to that side's aileron in trailing-edge-up degrees, including after saturation.

## Import an articulated scene

The version 2 manifest's closed `construction` version 1 uses the following bindings. Check neutral and full travel on separate instances. [Construction validator](../../app/aircraft/imported_model_contract.gd) · [Imported builder](../../app/aircraft/imported_model.gd) · [Sampled rig](../../app/aircraft/retractable_model.gd)

| Binding | Geometry and behavior |
| --- | --- |
| `hinge_axis` | Must be `+X`. Each control rotates about its local X axis from the measured rest basis. Multiple hinges may share one conventional role. Geometry supplies ranges and `app_sign`. Physical commands pass through unclamped. The separate visual-only inspector clamps its controls. |
| `rotor` | Bind `{frame_node, geometry_ref, axis}` to the measured parent frame and its spin child. Use a signed cardinal axis in that frame. The public wrapper exposes `propeller.rotation.z`. An absent rotor uses `{}` and a compatibility marker. |
| `gear` | Each fixed role binds `{role, node, geometry_ref, wrapper}`. Build ancestor wrappers first and preserve rest transforms. At rest wheels rotate about root X and steering about root Y. |
| Optional `retraction` | `{geometry_ref}` selects a version 1 rig. Static `gear` must be empty. Bind left/right/steering and one nose or tail role matching the family's gear keys. The rig supplies sampled local transforms, rest bindings and wheel paths. Imported carriers rest at sample zero, fully stowed. Interpolate carrier translations/quaternions from accepted physical extension, then apply wheel-local +X spin, +Y steering and lower-strut compression. Compression can offset a sampled carrier, including an oleo slider. Spin and steering helpers must remain unsampled. |
| Optional `folds` | One or two `{key, geometry_ref}` groups. Geometry declares members parented at the model frame, pivot, unit axis, sign, `max_angle_deg`, `time_s`, `lock_release_fraction` and `travel_fraction`. Angle is maximum × clamp((q − release)/travel, 0, 1) for q in [0, 1]. Move members in place so child hinge deflection composes with the fold and node, paint and section paths survive. The session uses `set_throttle_hold` to hold idle until spread and locked. |
| Optional `mechanisms` | One entry per installed `canopy`, `tailhook` or `cowl_flaps`, each `{key, geometry_ref}`. Geometry supplies `time_s` and parts whose members are parented at the model frame. Slide by `offset` or rotate about a pivot/unit axis up to `max_angle_deg`, proportional to [0, 1] state. Optional `ground_point` limits travel against terrain. Refuse any member at, above or below a node moved by a hinge, fold or another mechanism. |
| `material_grow` | Each `{node, materials, amount_m}` makes an instance-owned StandardMaterial3D surface offset in (0, 0.01] m. Use an empty list for none. Turbo Lumber r2 uses 0.8 mm on black/red cowl surfaces. |

Each geometry record provides `node`, `parent`, `rest_translation` and `rest_basis` as applicable. The importer requires unambiguous nodes, unique wrappers, matching ancestry and rest transforms within 0.00002 per vector norm for six-decimal measurements. Nonfinite transforms and scaled, sheared or reflected articulation ancestors fail construction. These mechanisms consume presentation state. They add no aircraft force law. [Migration and pose evidence](../research/aircraft-standardization/AS-09-10-import/README.md)

Use `gltf_extras` for a sectioned imported GLB, with empty `metadata_script` and `asset_node`. Every mesh and articulated pivot must declare a supported string `extras.openrc_section`. Missing/invalid tags or a detachable ancestor that would carry a different section, such as an engine carrying the propeller, fail validation. V2 can also declare no sections. A V1 merged asset can use a generated triangle map bound to that mesh revision. [Blender handoff](BLENDER-AIRCRAFT-DELIVERY.md) · [Turbo Lumber r2 handoff](TIMBER-R2-BLENDER-HANDOFF.md) · [Section-map evidence](../research/crash-damage-investigations/CR-09c/README.md)

## Bind paint and lighting

Optional version 2 `liveries` lists 2–16 GLBs of one airframe. Each `{id, label, path, sha256, import_sha256}` has a unique lowercase ID (up to 32 characters), a printable nonblank label (up to 48), and a unique GLB and import sidecar. Entry zero must match the default `asset`. In the family's bindings, `asset.liveries_path` points to generated geometry rows `{id, label, path, glb_sha256}`. Verify identical node names, hierarchy, rest transforms, section tags, mesh bounds and triangle count. Material, texture and surface splits may differ. Apply Workshop paint slots/markings only to the default paint.

`ModelRegistry.describe()` verifies the default GLB. `livery()` verifies the selected alternate GLB and sidecar at build time, and construction checks its scene against the same geometry. The root records `livery` and the selected `asset_sha256`. Home saves choices per aircraft in `[liveries]`. The direct route accepts `--livery=<id>`.

Player texture packages (`openrc-skin` v1, `.orskin`) use the registered paint kit for the visual family and the verified default stock scene. Imported and procedural kits have their own pinned base identities and explicitly reviewed historical compatibility pairs. Apply paint to instance-owned materials. Preserve geometry, UVs, controls, physical data and stock livery/asset metadata. Store the package under `custom_skin` and the selected `custom_<hash>` in the livery preferences. Lighting uses per-model anchors/groups, flight-local manual overrides and one [shared rule](../LIGHTING.md#when-lamps-are-lit) for when they come on. [Skin authoring and player flow](../AIRCRAFT-SKINS.md) · [Skin toolkit](../../tools/skins/README.md) · [Aircraft lighting](../AIRCRAFT-LIGHTING.md)

## Regenerate and verify

From the repository root, refresh every affected family and its downstream dependencies in order. The first command applies when a registered overlay's proof inputs have changed. Run the sequence again with `--check` on each applicable command. The ordinary model/customization generators include the overlays. [Proof generator](../../research/aircraft-standardization/build_overlay_proof.py) · [Manifest generator](../../research/aircraft-standardization/build_models.py) · [Workshop generation](../TOOLS.md#aircraft-workshop)

```sh
python3 research/aircraft-standardization/build_overlay_proof.py
python3 research/aircraft-standardization/build_models.py
python3 research/aircraft-standardization/build_customization.py
python3 research/aircraft-editor/build_descriptors.py
```

Review every changed dependency and manifest hash, even for visually identical geometry. Source text uses the declared UTF-8 LF-normalized SHA-256, binary assets use raw SHA-256, and generated manifests use canonical LF bytes. Workshop v2/v3 pin the exact manifest bytes. A frozen trial passes the accepted hash to the builder, which refuses any intervening replacement. Rebuild/trial preparation resolves dependencies afresh. The render adapter caches the accepted datum outside ordinary render frames and physics ticks. Saved variants keep their original pins.

**When an overlay manifest changes but the aircraft does not.** The MoonRunner X99 and electric Stik manifests also pin the scripts that verify them, so editing `model_registry.gd` or its neighbors renews both manifests. Builds players saved earlier would then be refused. Before you regenerate, note the old manifest and `runtime-proof.json` hashes. Afterwards:

1. Move the old manifest hash into `predecessors` in [model_lineage.gd](../../app/workshop/model_lineage.gd) and set `current` to the new one.
2. Add the old proof hash to [test_workshop_model_lineage.gd](../../app/tests/test_workshop_model_lineage.gd). The test puts it back into the current manifest and requires the predecessor's exact bytes, so a real model change cannot pass.
3. Update the two manifest hashes in [fpv_stock_mounts.gd](../../app/render/camera/fpv_stock_mounts.gd) and `ELECTRIC_STIK_CURRENT_PAINT_IDENTITY` in [custom_skin.gd](../../app/aircraft/custom_skin.gd).

A new or moved customization slot, such as a smoke outlet, renews the same manifest through its `overlay_customization_source` pin. The model is still the same: follow the same steps and record the old pin of that source too.

If the geometry, model bindings or dependencies did change, delete that aircraft's lineage entry instead. Its older builds must be refused.

The export plugin packages a proof table and one proof per source. A text or `.res` proof is the source itself. A GLB proof is a short receipt with the source path and the SHA-256 the exporter computed, because the package already carries the imported scene and a second copy of every model cost about 300 MB per ZIP. The runtime checks the table, deterministic source-to-proof paths, hashes and actual compiled/imported resource resolution. Missing, malformed or incomplete package proofs block acceptance without consulting neighboring checkout files. These hashes identify exporter inputs. Godot can change the built resource representation per platform. Verify manifest freshness, package loading, neutral/full travel, independent instances and each skin through the [conformance workflow](../tools/physics.md#aircraft-conformance-and-unchanged-behavior). Report mesh counts against the aircraft's brief and retain physical and hardware qualification separately. [Export plugin](../../app/addons/aircraft_contract/export_plugin.gd) · [Godot FileAccess reference](https://docs.godotengine.org/en/4.3/classes/class_fileaccess.html)
