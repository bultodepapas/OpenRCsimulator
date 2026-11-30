# Extra 300 EP glass import

This probe tests how the official Godot 4.8-beta2 glTF importer represents the Extra EP's canopy and instrument glass. The endpoint is the actual material object bound to each emitted mesh surface. It measures no pixels or timing.

## Inputs

The exterior GLB comes from OpenRC commit `d2203ae6201db9bfaed8649d77181bb6d54869f0`, Git blob `de123e58652464a4b682175f6d157add4d80054c`. The padded first JSON chunk is 195,164 bytes with SHA-256 `b876a108292bdc73dc226cb718a2c2a2059b4f981c42b4ba5648f73970adfa13`. The fixture copies the complete `Canopy_PETG_Claro` and `Instrumento_Vidrio` material records. Both have transmission factor 1, core albedo alpha 1 and the default opaque alpha mode. The former also declares an index of refraction. The fixture lists the two optional extensions those records use in source order. [Source delivery](https://github.com/bultodepapas/OpenRCsimulator/tree/d2203ae6201db9bfaed8649d77181bb6d54869f0/EXTRA%20300%20Electric)

The opaque control copies the canopy material and removes its extensions. The positive control copies the opaque control, sets `alphaMode` to `BLEND` and sets alpha to 0.25. Each of four primitives binds a distinct material to the same indexed triangle with a supplied normal. Every buffer byte is inline. Their intentional overlap makes this a resource-state fixture only.

## Run

Use the official Godot 4.8-beta2 editor at commit `cafc17a192acf67903910a68aeb3c076c0907a4b`. The checked runner and a fresh absolute output path are required for the example. The fixture SHA-256 is `36b46d18b7cd5d1479018d4a773cd70ae6ed2a720b93ce881efc568444939ac2`. `make_fixture.py --check` also verifies the exact retained exterior metadata against its independent source hash.

```sh
# Set GODOT to the pinned binary, REPO to the source checkout, PROBE to this directory.
python3 "$PROBE/make_fixture.py" --check
work=$(mktemp -d)
python3 "$REPO/tools/godot/run_checked.py" --timeout 60 \
  --require-text 'Extra EP material import verified:' -- \
  "$GODOT" --headless --path "$PROBE" --audio-driver Dummy \
  --script "$PROBE/glass_probe.gd" -- \
  --fixture="$PROBE/materials.gltf.json" --out="$work/glass.json"
```

The probe parses the glTF bytes with `GLTFDocument.append_from_buffer`, generates its scene and reads the four active surface materials. It checks each object against the parsed material at the fixture's source index. The receipt includes the engine version, registered extensions, actual number of surfaces, material classes, transparency modes, albedo RGBA and refraction flags.

## Oracle

The negative control must emit disabled transparency, alpha 1 and refraction disabled. The positive control must emit alpha depth prepass, alpha 0.25 and refraction disabled. Albedo RGB must match each source color after the pinned importer's linear-to-sRGB conversion, within 0.0001 per component. Missing/ambiguous material identities, an unexpected renderer resource class, a wrong engine/fixture or a failed control invalidates the observation and returns status 2. A valid observation returns status 0 whether it supports or contradicts the prediction.

| Observed source material signatures | Interpretation |
| --- | --- |
| Both have disabled transparency, alpha 1 and refraction disabled | Both emit the same three opaque material properties as the negative control. A missing transmission extension in the registry corroborates the fallback mechanism. |
| Neither has that signature | The prediction fails on this importer. Inspect both emitted material records and the extension registry. |
| Exactly one has that signature | Treat canopy and instrument glass separately. |

The pinned importer explicitly enables alpha depth prepass for `BLEND`. It only refuses unsupported extensions listed as required. Registry advertisement and material state are reported independently. A later displayed comparison should count visible cockpit/checker pixels through each surface under fixed lighting. [Core material parser](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/modules/gltf/gltf_document.cpp#L2973-L3243) · [Supported extensions](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/modules/gltf/gltf_document.cpp#L7007-L7026) · [Required extensions check](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/modules/gltf/gltf_document.cpp#L7402-L7418)
