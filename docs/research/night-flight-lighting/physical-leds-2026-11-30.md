# FW-RGB-17 physical aircraft LEDs — 2026-11-30

This record qualifies the physical-lighting implementation at commit `e54fcd702919dd3060e0ab245e28bdc11d6e6fa3`, based on `0a5085f1a55850a93a45b7739cc045f0f73aaca3`. It is a focused software and rendered-image record. [Plan](../../plans/night-flight-lighting.md#physical-aircraft-leds-and-automatic-installation-fw-rgb-17) · [Current authoring/behavior](../../AIRCRAFT-LIGHTING.md#physical-bulbs-tape-and-attachment-fw-rgb-17) · [Native decision](../../decisions/presentation.md#physical-leds-use-native-meshes-and-surface-queries)

## Inputs and scope

The actual engine was official **Godot 4.8-beta2**, `4.8.beta2.official.cafc17a19`. Rendered checks used Linux X11, Compatibility, OpenGL 4.5, Mesa 25.0.7 and **llvmpipe (LLVM 19.1.7, 256 bits)** at 1920×1080. This is native engine shader execution with a software graphics device. It supplies no discrete/integrated GPU frame-time or Apple Metal qualification. The locally installed app had no native physics stage library; flight-state independence used the selectable GDScript reference.

The fleet fixture builds the catalog dynamically. Its nine families are Jensen Ugly Stik .60, electric Stik, GP Extra 300S .60, electric Extra 300, P-51D, F4U Corsair, the Avanti/Vantage jet family, Turbo Lumber Evolution and MoonRunner X99. Packaged GLB models belong to this built-in scope. Arbitrary user imports do not.

The closed v3 companion source inventory was preserved and regenerated. It covers the fitter, rig, effects and shaders. Home snapshot and GroundGear are application consumers outside that existing inventory; their LF-normalized hashes are included in the [verification manifest](physical-led-verification-2026-11-30.json), alongside every changed implementation/regression file. The full implementation commit pins those consumers. Companion hashes alone do not.

## Implemented result

Physical lamps combine a mounted diffuser dome with a dark passive lens/socket and a distant halo. LED strips add a 1.2 mm backing, copper contacts and individual packages at approximately 30 per meter, capped at 64. These are explicit design choices, not a claim of calibrated hardware photometry. A resolved physical emitter uses a 0.9 exposed-radiance ceiling to preserve dome shading and hue; generic distant sprites retain their established cap.

The fitter refines visible skin triangles with the engine's native CPU BVH using millimeter query units. It starts outside a concave skin, uses outward normals and a 0.15 mm contact bias, rejects hidden/damage helper branches, and keeps the longest contacted run around discontinuities. MoonRunner's winglet gap previously erased the whole proposed run; it now stops the continuous tape before that gap. Automatic lamps are seated on triangle hits, and the aft fallback starts from real tail geometry instead of an arbitrary bounds height. Existing authored positions remain authoritative.

Installations retain complete host-relative transforms. Gearless aircraft receive dynamic updates. Each scene-budgeted spill light is a child of its source strip, with scale disabled on the light. Late rigid host motion is inherited immediately. Liveness checks release invalid sources and grants; the cache retains mesh identity rather than extending mesh/material resource lifetime.

The RGB rig still binds one animated surface per semantic zone. Profiles, ALL/NAV/OFF, reduced flashes, accepted clocks and bounded uniform writes retain their existing interfaces. The additional passive surface receives scene lighting. The original field/rotorcraft sprite helper remains available. Turbo Lumber gains an external orientation-tape retrofit while its disabled factory fittings remain disabled.

## Verification results

The [machine-readable receipts](physical-led-verification-2026-11-30.json) record exact commands, checked-run IDs, log hashes, warnings and summaries. The final focused batch has **25 functional headless suites with zero failures**. The explicitly headless-only skip of the separate skin pixel fixture is not counted as pixel evidence; the native skin run is recorded separately.

| Boundary | Recorded result |
| --- | --- |
| Physical mesh/contact regressions | 31 checks: 3D thickness, finite normals, clockwise winding, per-instance materials, authored transforms, moving hosts, small triangles, concavity and hidden-parent decoys. |
| Built-in fleet | Nine families, no unresolved fitting diagnostics, 236 headless checks. The fixture inspects 90 core semantic meshes: four wing strips and six lamp nodes per family, including intentionally disabled factory nodes. Those inspected meshes contain 400,212 vertices across the fleet; this is not the total aircraft geometry or an active-frame performance measurement. |
| Spill attachment/lifetime | 37 checks, including true path/axis color sampling, transformed normals, late pose inheritance, scale isolation, source removal/replacement, gates, exposure, distance, quality and quota release. |
| Home geometry ownership | 80 checks: raw collector compatibility, independent visible-surface oracle, worker/synchronous equality after model destruction, unit normals and analytic plane contact. |
| Flight observer and existing consumers | Gearless observer 9; P-51 lights 13; ground-gear pose cache 12; field/aircraft lighting 90. |
| Rig, profiles and scene policy | Rig 30; frame-write budget 18; scene grants 44; scene integration 24; VFX LOD 64. Saved-profile, sequence/frame-rate, capability, Workshop and existing skin-material fixtures also pass; see receipts. |
| Source admission | 233 source-proof checks; model/customization generators report current output; final checked editor import completed without engine errors. |
| Physical-state independence | 120 ticks each for OFF, Classic and Festival; 35 checks. Equal physical-row digest `bee928e1998dbcb58dd5f4526ea3645880c623cce6e06e886df5481e6a6209a2` on the reference backend. |
| Rendered fleet | 27 upper/lower/detail frames, nine families, 293 checks; every capture had active budgeted blue spill. |
| Rendered bulb color/shape | 29 checks across stock/RGB red, green and blue bulbs at exposure 8, including emission-off comparison, averaged hue, unclipped core and center-to-edge gradient. The clipping ceiling accounts for 8-bit sRGB quantization: code 253 remains resolved; 254/255 are rejected by the averaged linear threshold. |
| Rendered bent path | 11 checks, including expected failure of the historical axis-only control and passing forward/reverse color around bends and on a rotated, nonuniformly scaled host. |
| Rendered authored film | 26 checks across steady/animated patterns, mirrored span and inverse-energy exposure compensation, including exposure 49,131. |

## Visual inspection

The fleet views were inspected as a [27-view contact sheet](physical-led-fleet-2026-11-30.jpg). Close views show separate round emitters, contacts, backing thickness and mounted red lenses. The [Stik detail](physical-led-detail-2026-11-30.jpg) retains the existing authored film-bay illumination. The [Extra underside](physical-led-spill-2026-11-30.jpg) shows actual blue light on painted surfaces. Paint/liveries stay present across the nine families. The two representative spill sources create local light pools; they approximate distributed tape illumination and still need art/photometric review in moving night flight.

![Physical bulb, contacts and LED tape on the Stik](physical-led-detail-2026-11-30.jpg)

The fleet capture uses an isolated viewport, fixed exposure 8, ambient energy 0.035, key energy 0.08, and held tick 1980/240 s. These are inspection conditions, not an outdoor lighting calibration. The [capture manifest](physical-led-captures-2026-11-30.json) records actual renderer/engine, cameras, source PNG hashes and per-frame spill counts. Committed JPEGs are quality-85 visual summaries; regenerate PNGs for pixel measurement. Images are engine captures of project-shipped assets with procedural lighting, retaining the assets' existing notices and provenance. No reference photographs or generated third-party artwork were introduced.

## Reproduction

Use the pinned engine and the repository's test-pool/admission policy. On an unenrolled host with no configured pool, the checked runner catches script errors even when Godot exits zero. Import assets and ensure generated proofs are current before starting a batch; do not mutate their sources during a running proof-checked test.

```sh
python3 research/aircraft-standardization/build_models.py --check
python3 research/aircraft-standardization/build_customization.py --check
python3 tools/godot/run_checked.py --label physical-led-geometry --timeout 180 -- .tools/Godot_v4.8-beta2_linux.x86_64 --headless --path app --audio-driver Dummy --script res://tests/test_lighting_physical_geometry.gd
python3 tools/godot/run_checked.py --label physical-led-fleet --timeout 180 -- .tools/Godot_v4.8-beta2_linux.x86_64 --headless --path app --audio-driver Dummy --script res://tests/test_lighting_fleet_attachment.gd
```

For actual pixels, use a native display and select the intended rendering method/driver. The captured configuration used `--rendering-method gl_compatibility --rendering-driver opengl3`; a software X11 display was supplied only to make that renderer available in this workspace. On the target GPU use its normal display.

```sh
python3 tools/godot/run_checked.py --label physical-led-fleet-native --timeout 240 -- .tools/Godot_v4.8-beta2_linux.x86_64 --path app --audio-driver Dummy --rendering-method gl_compatibility --rendering-driver opengl3 --script res://tests/test_lighting_fleet_attachment.gd -- --capture-physical-led-fleet=/absolute/new/capture-directory
python3 tools/godot/run_checked.py --label physical-led-bulbs-native --timeout 120 -- .tools/Godot_v4.8-beta2_linux.x86_64 --path app --audio-driver Dummy --rendering-method gl_compatibility --rendering-driver opengl3 --script res://tests/test_lighting_bulb_pixels.gd -- --capture-physical-bulbs=/absolute/new/bulb-directory
```

The existing `test_lighting_path.gd` accepts `--capture-rgb-path=...`; `test_lighting_skin_patterns.gd` accepts `--capture-rgb-skin=...`. Headless pixel skips are explicit and establish no fragment-output result.

## Integration with current main

Main advanced to `6461011b7dee6e0f3fa19c01600baea4a7f312db` during publication. Merge commit `1d61eaf2254f6428a776882fb9eb10a6f52b8f47` preserves those changes and combines them with this lighting implementation. Its tree is `03e55cd8684923358ee6acc9f5f579def17aaeca`. The sole overlapping file was generated `app/data/aircraft_customization.json`; it was regenerated with both main's current Extra 300 Electric model manifest and the physical-lighting presentation sources.

Main's Extra geometry update changes linkage-angle rounding for reproducible generation; the shipped GLB is unchanged. Its matching model/Workshop manifests, FPV nose pin, generator dependencies, skin kit/license and crash-energy classification are preserved. All original lighting source hashes remain unchanged except the regenerated customization companion. Existing saved Extra presentations pinned to the previous model-manifest identity retain the model-change admission restriction inherited from main.

The [integration receipts](physical-led-main-integration-2026-11-30.json) record four passing checked headless suites on the combined tree: fleet attachment (nine families, 236 checks), FPV stock mounts, Workshop trial (69 checks, including the expected frozen-presentation warning), and presentation source proofs (233 checks). Model/customization generators are current; their Python tests pass 19 and 18 tests respectively. The original rendered captures and receipts above retain their original implementation identity; they have not been relabeled as merged-tree renders. Required CI and device qualifications remain separate.

## Remaining gates and limits

- Required repository CI, exports, production native-backend/package gates and the full target-renderer matrix remain independent of this local record. Read the current PR status before merging.
- Measure cold fitting/main-thread lamp seating, mesh/draw cost, memory and whole-flight p95/p99 on qualified GPUs. A per-attach BVH cache and capped geometry bound the work but do not prove the staging/performance targets.
- Qualify full-width edge contact, extreme oblique views, perspective/inset and moving joint paths. A strip has one host; joint-crossing installations need explicit authoring or a later multi-host design. Under late rotation beneath nonuniform ancestor scale, source motion is immediate but perpendicular spill clearance is recomputed at the next rig advance. Ordinary rigid/uniform-scale attachment is covered by the same-frame regression.
- OFF/NAV preserve the existing equipment visibility contract; inactive retrofit hardware is hidden. Always-visible installed hardware needs an explicit installation/emission separation and saved-build policy.
- Material-specific Stik film illumination remains available. New foam/internal transmission, refractive silicone and calibrated photometry need authored structural/thickness information and renderer evidence. The two spill lights approximate the distributed emitter and are shadowless under the existing budget policy.
- The inherited single-mesh wreck splitter can remove an original follow host before remapping; full per-debris lighting ownership remains a separate crash-presentation gate.
- User-import admission, fitter/layout identity, manual mount review and optical-material authoring are the extra phase in FW-RGB-17G.

## Primary technical references

- [Pinned Godot TriangleMesh implementation](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/math/triangle_mesh.cpp): CPU BVH, segment hits and ray-facing returned normals.
- [TriangleMesh API](https://docs.godotengine.org/en/stable/classes/class_trianglemesh.html): physics-free geometry queries and the cost of constructing the BVH.
- [Godot base material properties](https://docs.godotengine.org/en/stable/classes/class_basematerial3d.html): backlight, clearcoat, transparency and transmission are separate material controls.
- [Project native-kernel ownership](../../../research/native-kernel/README.md): the custom extension's current purpose and qualification boundaries. This feature reuses engine-native rendering/query capabilities; it does not add a lighting backend to the simulation extension.
