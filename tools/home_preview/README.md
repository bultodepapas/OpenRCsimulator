# Cook parked Home geometry

Use the pinned Godot editor on the renderer, CPU and platform to be qualified, with an imported disposable checkout and a private player profile. The cook reads all stock vehicles and their stock paints from the same owners as Home. It writes immutable Godot resources with shared pose, frame bounds, shadow carriers and fixed-wing light fitting data. Material and texture selection stay with the model builder.

Run from the repository root with a fresh output directory and the intended scene detail. Move an existing dataset out of the project first, or choose a new destination. On macOS the M1 qualification uses Mobile/Metal.

```sh
"$(app/get-godot.sh)" --path app --audio-driver Dummy --rendering-method mobile --rendering-driver metal \
  --script "$PWD/tools/home_preview/cook.gd" -- --scene_detail=medium --output=res://home_preview_full --compact-output=res://assets/home_preview
```

Move the full output outside the project before exporting. Keep the compact bundle in `app/assets/home_preview/`. It admits up to 8 MiB of records, ranked by measured daytime geometry work saved per compressed byte across the selectable appearances. Editable checkouts skip imported meshes to avoid GPU readbacks. They skip procedural candidates unless the measured live geometry cost exceeded proof and load by 25% plus 1 ms. Use `--vehicles=id,id` for a smaller pilot. A headless cook is suitable for validating geometry with source-side exact comparisons. An accelerated export requires a rendered cook. Qualify every advertised record with `res://tests/test_home_preview_descriptor.gd -- --scene_detail=medium --require-prepared`, the rendered switch probe, the actual exported player and the original live geometry as the control (`OPENRC_HOME_LIVE_GEOMETRY=1`). Check both daytime and night, and keep the per-record size limit and installed package growth in the measurement.

A rendered cook also measures procedural builds with up to 32 MiB of inputs to verify in a checkout. The cook samples Godot static and video memory while the new model is still held. It includes a new static high water mark if observed. Each slot allows up to 160 MiB for twice the combined increase plus 16 MiB, with a 64 MiB minimum estimate even on a warm cache. These estimates cannot bound an unobserved transient allocation or total process memory. Missing counters and excessive estimates disqualify the appearance.

The cook includes nested selectable variants. A filtered cook such as `--vehicles=mega-stick-biplane` fails if any requested ID produces no eligible record. Use the [stock inventory](../skins/README.md#stock-source-inventory) to check the expected build IDs.

Home requires a matching device profile, scene and aircraft detail, verified inputs, at least 1 GiB of available memory beyond a slot, and twice the measured time plus a 250 ms margin before starting a detached build. The deadline is an admission check. One builder call can run past it.

Cooked timings apply only to Follow scene and include available import settings in the source proof. Locally measured timings use separate keys for each skin mode and tier. They persist across launches only in a package with a cook receipt or clean build identity. An editable checkout keeps timings for the current session. On an interactive checkout cache miss, activity models and optional paint GLBs need a bounded source and import hash before profile geometry can be reused. Idle predictions skip this checkout lookup. Rebuild and requalify older catalogs before distributing them.

Keep the generated `catalog.res`, `build.json` and content-keyed resources together as a target build artifact. To update a dataset, cook into a new output directory with `--reuse=res://assets/home_preview`. The cook compares the exact input geometry and the derivation code, reuses the existing payloads that still match and computes changed records.

The package proof comes from a separate process on the target. Export a temporary pack with `OPENRC_HOME_PREVIEW_QUALIFY=1`, then run the pinned renderer with `--main-pack path/to/temporary.pck --script "$PWD/app/tests/test_home_preview_descriptor.gd" -- --scene_detail=medium --qualify-package=/absolute/new/package.json`. Place the receipt beside `build.json`. Each admitted appearance matched the live package builder's exact geometry, pose, caster vertices and light hosts, including builds in a different order from the cook. Regenerate the receipt whenever the catalog changes.

A normal export finds the dataset under `app/assets/home_preview/`. A build machine can set `OPENRC_HOME_PREVIEW_COOK_DIR` to the directory extracted from the target build artifact. The exporter checks the platform, source receipt, file sizes and hashes, then packages the qualified subset. The player checks its engine, renderer, architecture, live structure and detail. In the final pack, run the fixture with `--require-prepared` to check every advertised appearance and the live fallback for the remaining entries. Editable checkouts verify actual mesh contents on measured source routes.

## Pilot embedded native texture blocks

Use a rendered disposable checkout on the target GPU. This pilot resolves one stock vehicle and paint through the normal catalog. For a self-contained GLB with embedded Basis Universal textures, it saves the renderer's existing compressed blocks and all mip levels inside a second Godot scene. The original glTF materials, channel assignments, nodes and mesh data remain in the serialized resource graph. Unsupported texture formats and external dependencies stop the cook.

Set `GODOT` to the pinned editor executable and `TRIAL` to a new absolute directory outside the project. Invoke the two commands as separate processes under the same renderer, with the same private profile. The example uses the macOS Mobile/Metal configuration.

```sh
pilot=(--path app --audio-driver Dummy --rendering-method mobile --rendering-driver metal
  --script "$PWD/tools/home_preview/native_textures.gd" -- --vehicle=f4u-corsair-250
  --paint=three_tone --out-dir="$TRIAL")
"$GODOT" "${pilot[@]}"
"$GODOT" "${pilot[@]}" --verify
```

To compare a compressed binary Godot scene, add `--compress` to the first command with a separate new output directory and repeat verification there.

The first run emits `selected.scn` and `cook.json`. Direct material slots may share an embedded Basis texture when its original buffer, renderer mip bytes, dimensions, format, name and storage settings match. Scripted, scene-local and metadata-bearing textures are excluded from sharing. Filters, channel choices and color interpretation stay on their original materials. The cook hashes the expected resource graph with these shared references before rebinding the slots.

The second run loads the saved scene without rewriting any references. It compares the graph digest and the ordered texture inventory including all renderer-visible mip bytes, instantiates the scene, and writes `verified.json` on success. `converted` counts the Basis resources converted to native blocks and `deduplicated` counts the redundant objects removed. Home budgets three times the scene file size plus three times the mip bytes of each distinct retained texture object and 1 MiB. The receipts include the renderer, adapter, engine, import and asset identities, readback formats, mip counts and process load times. A single load timing is diagnostic.

For a normal player A/B on the **disposable checkout**, close the player, apply the verified scene, repeat the same launch and menu navigation, then restore before reimporting. Both operations check the source, importer settings and scene hashes. The checked-in source and import settings are preserved.

```sh
python3 tools/home_preview/stage_native_trial.py apply --disposable-app "$PWD/app" --verified-dir "$TRIAL"
# Run the same player route and collect its timings and visual evidence.
python3 tools/home_preview/stage_native_trial.py restore --disposable-app "$PWD/app" --verified-dir "$TRIAL"
```

Measure package size and process memory alongside first draw, switch and frame times before qualifying a target. The pilot writes its artifacts outside the project. A Home export can include the verified native scene alongside the original portable payload. Godot's compressed-image path copies an existing image's native blocks into the resource. [Pinned engine implementation](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/resources/portable_compressed_texture.cpp#L189-L223)


### Include a qualified texture trial in a normal export

Restore the portable import if a local A/B trial is staged. Set `OPENRC_HOME_NATIVE_TEXTURES` to the absolute external trial directory when invoking the standard Godot export. To include multiple assets or devices, give a parent directory with one verified trial per immediate subdirectory. Select one artifact for each asset and device. The plugin compares the source GLB, import settings, imported scene, asset bytes, engine and target OS before including the derivative. The player selects it for the common glTF Home builder when the engine, OS, architecture, GPU, driver, rendering method, API and required texture format families match. Other presentations use the original importer. The original scene remains available to flight.

Qualify the resulting player on the device. Run `res://tests/test_home_native_texture_scene.gd` with `--require-native` on the Mobile/Metal export for the example above. Then compare the same Home navigation, framing, material details and process memory using the prepared export and the ordinary export.
