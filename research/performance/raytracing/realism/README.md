# VQ-RTL measurement tools

Run from the repository root with Python 3.10+ and the standard library. The [plan](../../../../docs/plans/optional-ray-tracing.md#64-later-tiers) owns acceptance. The [GPU fixtures](../README.md) run separately on an admitted device. The Python tools run offline.

For the complete experimental engine, use the [optional build](../../../../tools/graphics/raytracing/README.md#optional-realism-experiments). The individual patch steps below reproduce earlier subsets. Do not apply them twice.

## Analytic controls

```sh
python3 research/performance/raytracing/realism/preflight.py
python3 research/performance/raytracing/realism/preflight.py --width 3840 --height 2160 --rays 16
python3 -B -m unittest discover -s research/performance/raytracing/realism -v
```

[preflight.py](preflight.py) prints JSON. Compare **linear** isolated terms before tonemapping, fog or camera exposure. Use the [signal reference](../../../../docs/research/ray-tracing/VQ-RTL-01/signals.md) to interpret the differences.

- A Lambertian 18% card under unit radiance returns 0.18. Replace a 45° cone around its normal with a black cap and the result is 0.09. A green cap gives (0.09, 0.18, 0.09). This catches both missing π factors and directional sampling errors.
- For smooth air to water at index 1.333, compare 0°, 60° and 80° with the analytic values. The shader's direct-lobe parameter fit is a separate calculation. The true Fresnel curve depends on angle.
- At 100 m an opaque vertical strip spanning 0.10–0.30 m to the right of the solar axis covers 0.245235 of a uniform projected disc. The centre ray misses. Compare raw blockage, or 0.754765 for visibility. Disable limb darkening and use a plane perpendicular to the axis for this fixture.

The illustrative payload is four simultaneous half-width, half-height RGBA16F images plus 64 hero and 128 scenery **BC7 layers**. Each mip is rounded to whole 4×4 blocks. Use `--hero` and `--scenery` for total layer counts, `--surfaces` for image count, and `--rays` for primary queries per eligible pixel. Every pixel is eligible in the example. A second BC7 map per material doubles the layer counts. Other formats need a separate ledger.

| Example | Half-size pixels | Primary queries | Images and layers |
| --- | ---: | ---: | ---: |
| 1920×1080, four rays | 518,400 | 2,073,600 | 47.83 MiB |
| 3840×2160, sixteen rays | 2,073,600 | 33,177,600 | 95.29 MiB |

This is a subtotal. Add alignment, occupancy, frame overlap, rebuild scratch, live and retired acceleration structures, vertex and material buffers, other guides, histories, SDK allocations and staging. Count shared resources once and confirm aliasing with a trace. The reported remainder is arithmetic headroom before those items. It cannot qualify a tier or predict milliseconds.

## Display FLIP

For the [three-ray pass](../../../../docs/research/ray-tracing/VQ-RTL-V2/README.md#display-comparison) use an isolated analysis environment with `flip-evaluator==1.7` and NumPy. Capture the [V1d motion paths](../../../../docs/research/ray-tracing/VQ-RTL-V1d/README.md) at High with combined, reduced and reduced plus `--rt_ambient=3` respectively. Run once per path.

```sh
python3 research/performance/raytracing/realism/pass_flip.py --ppd 60 combined reduced three
```

The reader checks repeated frames, ray hits, poses and capture settings. Verify engine identity, colour transforms and display assumptions separately. It measures the sRGB PNGs directly. Do not use it for HDR images.

## Paired GPU cost

The [viewport probe](v2_viewport_probe.gd) inherits the R0b script. Run it with the minimal project, both research startup switches, 1920×1080, Vulkan and `--disable-vsync`. Keep validation off for timing. Give each admitted invocation a separate runner directory. Use `--round=1` after the separator, adding `--candidate` for the second launch. Repeat with rounds 2 and 3, reversing launch order in round 2. Use `--frames=180` only for pilot sizing. The default series uses 3,660 draws per arm. Keep the parent and fixture unchanged and inspect engine logs separately.

```sh
python3 research/performance/raytracing/realism/viewport_cost.py control1 trial1 trial2 control2 control3 trial3
```

[viewport_cost.py](viewport_cost.py) checks the receipts, sequence and duration before pairing each draw. The [first hardware run](../../../../docs/research/ray-tracing/VQ-RTL-V2/README.md) compares two enabled modes.

For [Club and lake](../../../../docs/research/ray-tracing/VQ-RTL-V2/README.md#club-and-lake), stage [the Club script](v2_club_probe.gd) with its parent under `res://realism/` in an imported app and R0b at the project root. Set `OPENRC_RT_ROUND`, `OPENRC_RT_FRAMES=3660` and `OPENRC_CLUB_PITS_SEED=VQ-RTL`. Use the same runner options with `--capture --scripted --t=1.5 --aircraft=jensen-das-ugly-stik-60 --engine_shadows --rt_quality=high --rt_realism=combined` plus the output argument and either `--rt=off` or `--rt=full`. For the reduced series replace combined with reduced in both arms.

* Club uses `--visual_pose=level --visual_distance=14 --visual_elevation=5 --autozoom=0 --time-of-day=12:00`.
* Lake uses `--lake_target=level --time-of-day=08:00` at 2560×1440.

Sample `nvidia-smi --query-gpu=timestamp,memory.used,temperature.gpu,utilization.gpu --format=csv,noheader,nounits -lms 500` into each run's `memory.csv`. Pass the six directories in launch order to `viewport_cost.py` with `--club` or `--lake`, adding `--reduced` for the smaller ray counts. For the [three-ray Club trial](../../../../docs/research/ray-tracing/VQ-RTL-V2/README.md#three-ambient-rays), use `--rt_samples=4 --rt_ambient=3` on both arms, `--rt_realism=combined` only with Full and `--reduced --ambient 3` on the reader.

For the [two-ray lake trial](../../../../docs/research/ray-tracing/VQ-RTL-V2/README.md#two-ambient-rays-at-the-lake) keep `OPENRC_RT_QUAD_AZIMUTH=1` in both processes. Use `--rt_quality=high --rt_samples=4 --rt_ambient=2` alongside `--rt=off` or `--rt=full --rt_realism=balanced`. Read the alternating sequence with `viewport_cost.py --lake --reduced --ambient 2`. The explicit count overrides the arm default and bypasses the three-ray pattern.

### Active planar timestamps

Stage [the water comparison](v2_lake_probe.gd) beside the Club probe. Use the lake pose above at **1920×1080**, High and Full for both arms. Replace `--rt_realism=combined` with `--rt_field=on --rt_specular_range=100 --rt_apertures=on`. Keep the sample frame fixed and leave `OPENRC_RT_FIELD_BUDGET` unset.

* Run the control with `OPENRC_LAKE_REFLECTIONS=planar` and `--rt_debug_flags=3356360`. Each tagged interval starts at the active 960×540 reflection viewport and ends after the main viewport. Reject missing or unordered timestamps.
* Unset `OPENRC_LAKE_REFLECTIONS` and use `--rt_debug_flags=3389128` for traced water with the static probe available. Time only the main viewport. Both arms verify the water material and probe mask before and after the tape.

Use `viewport_cost.py --water-owner` on the alternating pairs in launch order. The reader requires the fixed arguments above and compares sun transform, colour, energy, shadow state and rendered wind across all reports. The earlier Club tapes depend on their launch records for time of day and weather. This measures the marginal viewport change with the lit scene running in both arms. It excludes work outside those intervals and cannot qualify the cost over Off.

### Timing files

[paired_cost.py](paired_cost.py) analyzes a supplied CSV. Use completed GPU duration records. Do not substitute CPU frame intervals, wall time or the historical summary tables.

```sh
python3 research/performance/raytracing/realism/paired_cost.py timings.csv --samples 3600 --rounds 3
```

The example represents a planned 3,600 deterministic render samples per arm per round, with 21,600 rows in total. Use the actual planned counts. Size the tape for at least 60 s on the faster arm. Run both to completion. If that duration falls short, repeat the full series with a longer tape. The exact header and first pair of a synthetic example follow. These two rows alone must fail the completeness check.

```csv
round,arm,workload,variant,sample,sample_id,gpu_ms
1,control,club-noon-1080p-v1,lane-off,1,t2400-p0-camera1-frame1,4.000
1,candidate,club-noon-1080p-v1,lane-full,1,t2400-p0-camera1-frame1,4.100
```

- Use one workload ID linked to a manifest of shared inputs, device and timing boundaries. Give each arm a distinct, stable variant ID linked to the build and treatment. Record effective settings and actual counter state beside the CSV.
- Exclude warmup before numbering. Use consecutive 1-based round and sample numbers. Derive each unique sample ID from actual rendered input including frame, accepted state, presentation fraction, view and seed. Match it across both arms and every round. Do not pair unrelated uncapped flights by row number. Keep live pacing separate.
- Export positive finite milliseconds only after resolving timestamp availability, queue domain, valid bits, wrap and period. Retain the raw receipts. The tool rejects malformed, mixed, missing, shifted or duplicate records. It cannot verify hardware provenance, warmup, duration, clock synchronization, alternation or the truth of labels.
- Evaluate `candidate_minus_control_ms.p95` per round. The tool subtracts first, ranks second, preserves negative differences and reports the cross-round range. In the [test counterexample](test_paired_cost.py) both arms have p95 of 14 ms yet the p95 difference is 10 ms because the slow frames differ. Report inconclusive runs. Never pool away a failing round.

## Renderer-owned surface table (H0)

Build the pinned Linux editor with the [ordered lane](../../../../tools/graphics/raytracing/README.md), then apply [the experimental H0 patch](h0-surface-table.patch) to that engine tree and rebuild with the same flags. Keep a copy of the original executable as control. The experimental patch lives outside the lane build list.

Copy the F2 `project.godot`, [the parent hit-colour fixture](../r0b_hit_color_probe.gd) and [the H0 fixture](h0_surface_table_probe.gd) into a fresh directory, retaining the relative script layout. Add these lines under the existing `[rendering]` section and launch the H0 fixture with the [guarded runner](../README.md#guarded-runner), Vulkan Forward+ at 1920×1080 and a fresh output directory.

```ini
openrc/ray_tracing/scene_queries=true
openrc/ray_tracing/surface_table_probe=true
```

The fixture toggles diagnostic bit 4. A reflected red caster should turn blue and a blue caster should turn red only when the fragment shader reads the table. The two colours trade places, one caster leaves, both leave, and two visible MultiMesh items enter alongside a regular mesh. Raising the visible batch to 4,096 should preserve ordinary packed colours for the entire 4,097-entry scene. Reducing it to two items should restore the lookup. Each capture checks the traced population, published row count, allocated table bytes or colour as applicable. Clearing the bit must release the table and restore the original reflection. For a negative control, run the same fixture on the baseline executable. To test admission on the candidate, remove the second startup setting, add `--expect-table-disabled` after the engine's `--` and require the packed colours in every frame captured.

For valid-geometry F2 checks pass `--surface-validation` to the F2 script. On Vulkan, request `--gpu-validation --verbose` and retain loader output proving the Khronos layer was inserted into the Godot process. Keep the swapped-UV control in a disposable project. The [hardware record](../../../../docs/research/ray-tracing/VQ-RTL-H0/README.md) identifies the measured configurations and remaining gates.

## Per-hit material and instance identity (H1)

Apply the [H1 patch](h1-material-identity.patch) on top of H0 and rebuild the same editor. Use the F2 project and both startup settings above. Copy the [standalone H1 fixture](h1_material_identity_probe.gd) into the project. On an admitted Linux GPU run the following with fresh output directories.

```sh
export RT_RESOLUTION=1920x1080
export VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation VK_LOADER_DEBUG=layer
export VK_LAYER_ENABLES=VK_VALIDATION_FEATURE_ENABLE_SYNCHRONIZATION_VALIDATION_EXT
runner=research/performance/raytracing/run_gpu_fixture.sh
bash "$runner" "$editor" "$project" "$project/h1_material_identity_probe.gd" "$out/pass" --gpu-validation --verbose
RT_USER_ARGS=--swap-expected-materials bash "$runner" "$editor" "$project" "$project/h1_material_identity_probe.gd" "$out/mutated" --gpu-validation --verbose
```

The fixture sets debug bit 8. Each committed hit reads one 48-byte row by TLAS ordinal, checks that the BLAS geometry index is zero and bounds the primitive index by its surface's triangle count. Read its three `uvec4` fields in order. Split 64-bit values are low word first.

| Field | Contents |
| --- | --- |
| Material | Base material RID, mesh surface index, primitive count |
| Instance | Renderer instance lifetime key, MultiMesh item index, packed caster RGB |
| Binding | Material parameter revision, explicitly assigned `texture_albedo` RID (zero when absent) |

The table holds up to 4,096 entries (192 KiB of GPU payload). The startup probe tracks Forward+ parameter updates even with bit 8 clear. Bit 8 controls row construction, upload and diagnostic access. Raster overlays and subsequent material passes are outside this base-material contract.

The status dictionary lends the engine TLAS and table together for a synchronous query inside one render-thread callback. Keep both handles within that callback. A positive publication generation identifies one completed build and upload. An incomplete caster contributes zero rows. A missing pair, an out-of-range address or an unexpected miss on a target fails the positive fixture. The negative control must finish the same scene sequence and reject the two exchanged material identities. Inspect its structured report and the engine log alongside the exit code.

## Transactional publication and geometric normals (H1, H2a)

On the H1 engine tree, apply the [publication patch](h1-publication.patch), then the [primitive-edge patch](h2a-primitive-edges.patch). Rebuild the editor. Keep the H1 startup settings and the admitted Vulkan runner above. Copy the three fixtures below alongside the H1 identity fixture. Copy [the F2 script](../f2_known_answer/f2_fixture.gd) into a sibling `f2_known_answer` directory. The guarded runner passes `--out=<file>` and each invocation needs a fresh output directory.

| Fixture | Positive result | Negative control |
| --- | --- | --- |
| [H1 publication](h1_publication_probe.gd) | Match raw hits and GPU generation tags through retained publication, capacity, motion, BLAS retirement and recovery. | `--wrong-generation` offsets the expected GPU tag. |
| [H2a analytic scene](h2a_face_normal_probe.gd) | Signed world-space face normals match the authored planes. Outgoing rays clear the face and reach the close blocker. Also runs on the official Vulkan editor. | `--wrong-winding` reverses a triangle edge. |
| [H2a engine scene](h2a_engine_normal_probe.gd) | Repeated instances share an edge buffer. Different BLAS resolve their own streams. Check both materials and signed normals 1 mm to either side of the mirrored seam. | `--wrong-winding` reverses the edge order in the GPU cross product. |

For [D.2](../../../../docs/research/ray-tracing/2026-12-27-audit.md#mirrored-seam-and-material-recovery), use the full research series. Run H1 [with and without row reuse](#world-and-material-rows). Require 27 captures per positive run. Keep 4,094 single-surface batch items resident alongside two measured objects. Add one prepared caster for exactly one update, then withdraw the old object. Expect 4,096 current rows, 4,097 instances with zero published rows and no handles, then 4,096 current rows with the replacement hit. Resizing the batch instead can temporarily exclude dirty surfaces and miss the boundary. Check consecutive updates across the capacity boundary and on the first recovery after the upload and build failures. The separate BLAS retirement check lets the scene settle for six frames before sampling the surviving anchor.

Run the H2a engine scene twice. Require six captures with four hits and one miss each. The reversed control must reject all 24 normals, including all four at the seam. For both negative controls check the intended failure in the JSON and a clean engine log. A nonzero exit alone proves nothing.

With bit 8 active, bits 16 and 32 inject an upload and build failure respectively. The upload arm queues the candidate rows and skips the final generation write. The build arm skips the candidate TLAS build. The last valid diagnostic pair remains readable until a replacement succeeds or its scene or BLAS is retired. Empty and oversized scenes withdraw both handles. The renderer still selects its ordinary packed or empty fallback for the current scene. The 48-byte H1 rows are followed by two 32-bit words containing the publication generation, low word first. Record the dispatch in the same render-thread callback that borrows the pair. The tested route publishes at most once per rendered update.

Bit 64 additionally builds a per-BLAS stream of two `vec4` edges per LOD-0 triangle. A compute pass decodes positions and indices from device-to-device copies of the original build inputs. Edges are in BLAS coordinates. Transform each edge by the linear part of the intersection's object-to-world transform, then normalize their cross product. Compressed geometry already includes its decode in that transform. Only a current publication exposes `material_probe_edges` indexed by TLAS ordinal. An invalid entry means the stream is unavailable. The experiment caps resident edge payload at 16 MiB and allocates at most 16 MiB of input scratch per scene update. Size limits and deferred destruction make total device memory a separate measurement. Clearing bit 64 releases the streams. Lighting, temporal history and production descriptor selection remain separate gates.

## Lit reflections and field lighting

Apply [L1](l1-lit-reflections.patch) after H2a. Use the same two startup settings as H0. Put [the reflected shadow fixture](l1_reflection_probe.gd) in the minimal project's `realism/` directory and [the parent probe](../r0b_hit_color_probe.gd) in its root. Use the admitted GPU fixture runner at 1920×1080 with validation and a new output directory. Check `probe.json`, 25 PNGs and the engine log. Repeat to compare linear windows and image hashes.

Compare `fixed_face` with `blocked_fixed_face`. The red box is unshaded in the camera view while the secondary hit still receives the sun. Only the hidden blocker moves. Require the visible red face, white reflection and floor control to stay stable. Subtract the corresponding occlusion baseline. The clear direct term must match the ordinary direct pair within 1% and the blocked residual must be at most 1% of that signal. Inspect `lit` and `blocked_lit` for the retained sky contribution.

The flight control `--rt_debug_flags=200` combines H1 (8), H2a (64) and lit hits (128). Add 2 to disable pooling or 256 to isolate direct light. H0's colour swap takes precedence over L1. The atlas uses binding 41 only after successful current-frame publication. Each span stores an edge offset in words, primitive count, packed colour, low generation word and light layers. Unavailable spans fall back to the packed estimate.

### VQ-07e · Official engine

Use the pinned Forward+ Vulkan editor at 1920×1080 with High, Automatic shadows and RT off. For this pre-LGT-26 comparison set `OPENRC_NATURAL_LIGHT=off`, `OPENRC_GRAPHICS_PROFILE=high`, `OPENRC_SCENERY=on` and `OPENRC_CLUB_PITS_SEED=123`. Use the [checked runner](../../../../docs/tools/shared.md#one-godot-script) and a fresh output directory per launch. [Results](../../../../docs/research/ray-tracing/VQ-RTL-L1/README.md)

1. Run [the card fixture](../../../../app/tests/capture_rt_sky_experiment.gd) with `-- --out=<fresh-directory>/sky.json`. It selects each mode internally, reuses the sky through both weather presets and checks restoration.
2. Run [the flight fixture](../../../../app/tests/capture_field_reflections.gd) with `-- --out=<absolute-directory> --rc_track=off --scene_detail=high`. This isolates the native Stik flight with Club scenery. Repeat stock to check variation across launches. Run each trial in a separate process. Append `--flow` to both sides for the evening at 20× sky speed.
3. Compare the [receipts and original images](compare_field_reflections.py) from the repository root with `"$(app/tests/visual-env.sh)" research/performance/raytracing/realism/compare_field_reflections.py LEFT RIGHT`. The tool checks each camera, lighting input, recorded state and image hash. It counts pixels whose largest absolute RGB channel change reaches 1, 4 and 16 display codes. Inspect the actual images for colour, glint and silhouette. The synchronous readbacks preclude timing claims.

| `OPENRC_RT_SKY` | Ambient source | Lower hemisphere | Solar disc in lighting |
| --- | --- | --- | --- |
| unset | Resolved by the world | Haze | Retained |
| `stock-field` | Resolved by the world | Field | Retained |
| `stock-haze-no-disc`, `stock-field-no-disc` | Resolved by the world | Haze, field | Omitted |
| `color-haze`, `color-field` | Explicit colour | Haze, field | Omitted |
| `sky-haze`, `sky-field` | Sky | Haze, field | Omitted |

The visible sky keeps the disc. The field uses a uniform grass estimate. Sky ambient also changes diffuse shading. Leave the variable unset for normal flight.

### Directional wing cards

D.1 isolates the shared natural fill. Use the same imported app, GPU and driver in three fresh processes. Set absolute paths for `PATCHED`, `OFFICIAL`, `PROJECT` and a fresh `OUT`. Use the [guarded runner](../README.md#guarded-runner) on an admitted host. Leave photographic daylight and legacy sky overrides off.

```bash
set -eu
D="$PWD/research/performance/raytracing/realism"
mkdir -m 700 "$OUT"
unset OPENRC_NATURAL_LIGHT OPENRC_RT_SKY
export OPENRC_TELEMETRY_DISABLE=1 OPENRC_GRAPHICS_PROFILE=high RT_RESOLUTION=1920x1080 RT_USER_ARGS=--wing
for arm in flat field official; do
    editor=$PATCHED
    trial=0
    if [ "$arm" = field ]; then trial=1; fi
    if [ "$arm" = official ]; then editor=$OFFICIAL; fi
    OPENRC_RT_DIRECTIONAL_FILL=$trial bash "$D/../run_gpu_fixture.sh" "$editor" "$PROJECT" \
        res://tests/capture_rt_sky_experiment.gd "$OUT/$arm" --single-window --max-fps 60
done
"$(app/tests/visual-env.sh)" "$D/compare_field_reflections.py" "$OUT/flat" "$OUT/field" --wing "$OUT/official"
```

The [fixture](../../../../app/tests/capture_rt_sky_experiment.gd) compares sky and ground light on three matte cards, a mirror and the same Stik at ±35° bank. Inspect [the original results](../../../../docs/research/ray-tracing/2026-12-27-audit.md#phase-d-follow-up) and any nonzero field-to-official differences. For a flight comparison set `OPENRC_RT_DIRECTIONAL_FILL=1` on **both** Off and Full. Restart without the switch to restore the patched renderer's flat estimate.

## Field and diffuse fixtures

Apply [L2](l2-diffuse.patch) after L1 and rebuild. Copy [the L2 fixture](l2_diffuse_probe.gd) beside the L1 fixture. Run through the same admitted GPU runner with both startup settings and a fresh output directory. Require 19 PNGs, 30 passing checks in `probe.json` and clean validation. The fixture disables pooling, measures linear regions and forces one unrepresentable span. The custom irradiance receiver must respond to ambient visibility and keep both panel readings when the diffuse bit changes. A neutral or black result cannot pass the green control.

For flight captures use `--rt=full --rt_quality=high --rt_debug_flags=200 --rt_field=on`. The near consolidated ground uses mask 0x04 without consuming an emission slot. Add 512 (712 total) for diffuse lighting. Specular and L2 see this mask. Sun, lamp and legacy visibility queries ignore it. Use `--rt_specular_range=10` to test reach in metres and `--rt_ambient_range=3` for the diffuse range. Check effective bits, lit_reflection_only and surface_table_reason. A partial table retains packed ambient and emission on diffuse hits missing a normal. L2 uses geometric receiver normals in this build. [Results and limits](../../../../docs/research/ray-tracing/VQ-RTL-L2/README.md)

## Directional sky and copy synchronization

After L2 apply [A4](a4-diffuse-filter.patch) and [the graph dependency](v1-buffer-copy.patch). Copy [the A4 fixture](a4_sky_probe.gd) alongside L2. Run it with the same project, startup settings and Vulkan runner. Check all 18 linear comparisons and compare raw.png with disabled.png byte for byte. Bit 1024 filters incoming diffuse radiance over a 2×2 quad while preserving the four original ray directions per pixel. Bit 2 disables this resolve. Bit 2048 chooses the receiver shading normal for sampling.

For Club comparisons set `OPENRC_CLUB_PITS_SEED=VQ-RTL` before launching each arm. Record the installed layout under `visual_evidence.seed` and check the final RT log after warmup. Use Full 0 without the field and 200, 712, 1736 and 3784 with the field. Repeat 200. Validate the [seeded series](../../../../docs/research/ray-tracing/VQ-RTL-A4/README.md) with the Khronos synchronization layer on Linux. Keep the copy dependency separate when profiling its renderer-wide cost.

## Hit attributes and albedo

Apply [H2b](h2b-attributes.patch) then [H3](h3-albedo.patch) after A4 and the copy dependency. The [attribute fixture](h2b_attribute_probe.gd) inherits H1. Run it again with `--wrong-uv` and require exactly eight rejected hits. The [texture fixture](h3_texture_probe.gd) inherits L1. Both use the same minimal project and Vulkan runner. Check all 12 texture comparisons, including the seam and final mip.

Bit 4096 with bits 8 and 64 appends three four-word records per triangle after all geometric edges, increasing the payload from 32 to 80 bytes per triangle. Each corner holds two UV floats, an octahedral normal and a tangent with handedness. The 16 MiB stream cap still applies. Bit 8192 additionally requires L1 and enables a single sampled 2D image at binding 42. The eight extra words per instance follow all five-word spans. They store a presence bit, linear tint, UV scale and UV offset. Test repeated, linearly filtered opaque albedo only. Read `textured_instances` in the native receipt. [Hardware checks and limits](../../../../docs/research/ray-tracing/VQ-RTL-H3/README.md)

## Baked arrays

Stage [the packer](h3_pack_arrays.gd) under `res://realism/` in a disposable imported app. Run the pinned editor headless with `--script res://realism/h3_pack_arrays.gd -- --out=<new-absolute-directory>`. Keep the output outside the project. It stores sRGB colour with linear-light mips, renormalized normals and linear roughness in BC7 and RGBA8.

Set `OPENRC_RT_ARRAYS` to that directory. Stage [the loader](h3_array_source.gd), [sampler check](h3_array_probe.gd) and [hit check](h3_array_hits.gd) beside the H2b fixture and run both checks with Vulkan validation. The sampler covers both formats. Hit defaults to 512² BC7. Use `--scenery` for 256², `--rgba8` for the fallback and `--wrong-layer` for an expected failure. Pass fixture switches after the engine separator.

## Flight albedo layers

**Saved Maximum.** Use [the Maximum trial](#maximum-trial) with `OPENRC_RT_BAKED=1` on the full research editor. Leave `OPENRC_RT_ARRAYS`, `OPENRC_RT_ARGS` and developer flags unset. Start the Stik from Home or with `--rt=settings`. Check `admission.paint_layer_bound` at startup, then `engine_status.baked_albedo_instances` while flying. The first describes the binder and the second counts published instances. Neither counts sampled hits. Repeat with Silver Ace and return to factory. Inspect reflected markings and glints at 20, 50 and 100 m with a mirror in range. Repeat without the baked switch as a control.

The binder uses the active opaque covering and hinge-gap albedo. It keeps the original RGBA8 or BC7 mips from 512² to 1² and binds the same image in both slots of the two-layer H3 array. Raster keeps its normal textures. Missing, mixed or unsupported paint uses ordinary residency. Replacing the aircraft rebuilds the binding. An in-place texture change withdraws the copy. See [hit data maps](#hit-data-maps) for optional normal and roughness inputs.

**Developer pack.** Use the [baked arrays](#baked-arrays) and a series editor including [layered albedo](h3-layered-albedo.patch). Set `OPENRC_RT_BAKED=1` before launch and `OPENRC_RT_ARRAYS` to the absolute bake directory. Add `--rt_baked=bc7` or `--rt_baked=rgba8` to a combined or balanced developer flight. For the regular four-slot control omit the argument. Keep the same seed, camera and lighting. Check `baked_albedo_available`, `baked_albedo_instances` and `albedo_overflow_instances` in the status. A stale pack, unsupported renderer, absent source or invalid layer retains the ordinary path.

[The application](../../../../app/render/ray_tracing/hero_layers.gd) pins the current stock Stik and carbon payloads. Recheck the source and both encodings after an intentional art change. The [mirror fixture](h3_layer_probe.gd) uses synthetic layers to isolate colour and address modes. Stage it with L1 and R0b in the imported app and run with `OPENRC_RT_BAKED` set to 0 and 1 in separate processes.

### Count paint samples

For D.3 only, apply [the counter patch](diagnostics/h3-paint-counters.patch) **after** the research series and rebuild a private editor. Keep this patch out of `series`. It writes fragment counters into extra storage on the surface buffer. Use the original editor for controls and performance.

1. Start with the two [Windows wing](#windows-wing-and-coverage-run) paint commands in [the runner](../../../../tools/graphics/raytracing/windows_wing.py). Keep the same import, seed and saved Maximum settings. A source checkout needs the matching registry and geometry from `assets/aircraft/` beside `app/`. Use [the regular probe](live_paint_probe.gd) for the control. With the instrumented editor run [the audit](live_paint_audit.gd) beside that script in fresh directories. Keep `OPENRC_RT_BAKED`, `OPENRC_RT_HIT_NORMALS`, `OPENRC_RT_HIT_DATA` and `OPENRC_RT_MAXIMUM` set to `1`.
2. Compare the PNGs at 4, 20, 50 and 100 m, marker and restore. Require the same pose, light, exposure, sample pattern and material counts. Quantify cross-editor pixel differences. Require exact restoration within each run. Inspect the fin, cross, linkage and fuselage. Compare patterns 0, 7 and 19 using the [fin mask](fin_noise.py) only at the same framing. `no_layer` keeps raster paint installed. Removing an individual source map can affect raster too.
3. In `result.json`, read each frame's `hits` only after the H1 trailer, spans and current generation agree. Count published surfaces, surfaces sampled at least once, and array, normal and roughness samples separately. The shader counts executed hit lookups including diffuse and glossy paths. A lookup that returns packed color contributes no texture sample. These counts can include overdraw and multiple samples per pixel.
4. For each overflow, record the instance serial, item and surface and resolve the node using material and texture IDs. Check the transform if multiple candidates share a material. Confirm the packed fallback before changing any limit. IDs are local to the run.
5. Check the missing-map rows, the alternate covering and the exact return. The swap replaces just the bound covering and hinge materials on the same geometry. Compare independent full launches for the rest of each livery. Pair the results with the [linear data controls](#hit-data-maps) and [array mirror](h3_layer_probe.gd).

## Hit data maps

Apply [H3 data](h3-hit-data.patch) in series order. Follow [flight albedo layers](#flight-albedo-layers) with `OPENRC_RT_HIT_NORMALS=1` and `OPENRC_RT_HIT_DATA=1`. The extra two descriptors are compiled only when baked arrays and the new switch are active. The first valid linear 2D view wins for each role. Unsupported or excess normal maps retain the previous shading normal. Missing roughness maps retain the mapped-material fallback. No data slot displaces a colour slot.

For [the mirror check](h3_data_probe.gd) use the L1 setup and retain [scalar response](h3_response_probe.gd) next to the script. Enable all three environment switches including `OPENRC_RT_BAKED=1`. Repeat with only `OPENRC_RT_HIT_DATA` unset. Require all 27 checks per arm. Inspect `normal_map_instances` and `roughness_map_instances` in the renderer status. [Results](../../../../docs/research/ray-tracing/VQ-RTL-H3/README.md#live-normal-and-roughness-maps)

For the [native Stik comparison](../../../../docs/research/ray-tracing/VQ-RTL-H3/README.md#native-chase-replay)
use the [isolated kernel](../../../native-kernel/README.md#isolated-vq-rtl-editor-on-linux) before adding the surface table override.
Run `v1_flight_probe.gd` with the recorded arguments and a fresh `--out=<directory>/result.json` per arm.
Keep `OPENRC_CLUB_PITS_SEED=VQ-RTL`, `OPENRC_RT_BAKED=1`, `OPENRC_RT_HIT_NORMALS=1`
and the same `OPENRC_RT_ARRAYS` directory. Record Off once. Set `OPENRC_RT_TAPE` to that
`flight.orfl` for all four Full arms. Use `OPENRC_RT_HIT_DATA=1` except for the BC7 layer-only control.
Verify the backend identity, hashes, replay count, per-frame pose and actual residency before comparing RGB.

## Reflected shading normals

Append [the hit-normal patch](h3-hit-normals.patch) in series order. Start the process with `OPENRC_RT_HIT_NORMALS=1` and the combined arm. Run [the normal check](h3_smooth_probe.gd) beside L1 with the switch both off and on. Mapped opaque records use a spare bit above the material flags. Terrain, cutouts and absent attributes retain the face. Both indirect diffuse hits and reflections interpolate octahedral corner normals with committed barycentrics. The inverse transpose handles nonuniform scale. Degenerate and back-facing results revert to the face, which still owns the horizon test and shadow origin. Inspect `smooth_hit_instances` after publication.

## Reflection identity

Apply [L3a](l3a-hit-classes.patch) after A4 and the copy dependency, with or without H2b and H3. Bit 16384 requires L1 and forces bit 2 so the classification belongs to this pixel. Use flags 16584 and check for 16586 in the final receipt. Repeat the seeded parked comparison with and without the field and at 2.5, 10, 25 and 100 m. Use `--capture --scripted --t=1.5 --visual_pose=level --visual_distance=5 --visual_elevation=20 --autozoom=0 --time-of-day=08:00` for the underside. The [first-hit records](../../../../docs/research/ray-tracing/VQ-RTL-L3a/README.md) include the remaining switches.

## Lake reflections

Apply [L4](l4-water.patch) after L3a. Copy the [water fixture](l4_water_probe.gd) alongside L1 and use the same GPU runner. Bit 32768 selects one independent ray from the displaced lake fragment along its wave reflection. Explicit planar radiance retains ownership. The fallback is the existing probe path.

For the [off-screen aircraft](../../../../docs/research/ray-tracing/VQ-RTL-L4/README.md) set `OPENRC_CLUB_PITS_SEED=VQ-RTL` and launch the app with the same startup settings and 1920×1080 output.

```text
--capture --scripted --lake_target=level --t=1.5 --aircraft=jensen-das-ugly-stik-60 --engine_shadows --time-of-day=08:00 --rt=full --rt_quality=high --rt_debug_flags=32968 --rt_field=on --rt_specular=1 --rt_specular_range=100 --out=<file.png>
```

Compare 2.5 m and 100 m, flags 49352 for the hit classes and `--lake_target=knife_left` for a bank. Use flags 200 with zero specular samples for the probe and repeat with `OPENRC_LAKE_REFLECTIONS=planar` on High. Check the active capture size in the manifest. For the overhead view replace the lake target with `--look_alt=40 --look_az=51.45 --look_el=-13.0`.

### Mustang flight and Home handoff

Use the [moving shadow setup](#moving-shadows-and-vehicle-changes) below, a fresh folder per process and the same editor and imported project throughout. Set `OPENRC_TELEMETRY_DISABLE=1`, `OPENRC_GRAPHICS_PROFILE=high`, `OPENRC_NATURAL_LIGHT=on` and `OPENRC_CLUB_PITS_SEED=VQ-RTL`. Run with `--disable-vsync --max-fps 60`. These are visual checks. Frame times include readback and file writes.

**Live gear.** Run [B.2/B.3](b23_mustang.gd) as a checked script with the following arguments. Repeat with `--rt=full`, then with Off and `OPENRC_B23_PROJECTED=1` for projected shadows only. Leave that variable unset otherwise. Omit `--capture` so the main scene presents the retracts.

```text
-- --out=<directory>/result.json --aircraft=p51d-mustang-120 --start=airborne --alt=1.5 --rates=full --view=chase --physics-backend=gdscript_reference --weather=calm --time-of-day=12:00 --engine_shadows --rt=off --rt_quality=high
```

1. Require a clean exit, `complete=true`, identical `states`, `poses`, `lighting`, `editor` and `backend` across the three results and 483 draws each. Use Full control rates in all three modes. The default Sport pitch response leads to a ground strike on this route. The probe drives the session every tick, renders every fourth tick, requests gear down at launch and up after tick 964, then banks. The test camera follows the midpoint between the Mustang and its ground shadow.
2. Compare the PNGs at the same tick. Inspect the first door and leg motion, both directions of travel, full extension and the climbing turn. At 964 check the nose between cowl and spinner against the [detail regression](../../../../app/tests/test_aircraft_detail.gd). Check all three leg pivots on every projected draw against the [mask reuse limit](../../../../app/render/projected_shadow.gd). Require a single silhouette without a delayed leg or an old shadow after the bank.
3. Compare Full’s `yield`, `resume`, `failure` and `fallback` with Off at 1928 and `reacquired` with Full at 1928. Inspect the pixels and the corresponding ownership and build counts. The first draw after resume can be intermediate. The injected controller failure exercises release and raster recovery. A rejected GPU build requires the [publication fixture](#transactional-publication-and-geometric-normals-h1-h2a) and a separate in-flight check.

**Home.** Run [B.3 Home](b3_home.gd) with `OPENRC_RT_ARGS="--rt=off --rt_quality=high"`, then `OPENRC_RT_ARGS="--rt=full --rt_quality=high"`. Use the loading probe’s `--output` spelling. Record `max_fps` and `vsync_mode` from the report because Home can override the launch flags.

```text
-- --output=<directory>/result.json --observe-camera --aircraft=p51d-mustang-120 --start=runway --input=keyboard --cycles=1
```

Require a clean exit, `complete=true` and no `shutdown.issues`. Compare the first uncovered camera and aircraft positions, FOV, tick, factory paint and gear. Review both PNGs and `shutdown.rt.views`. Require draws 1 and 10, starting at tick zero and advancing by draw ten. The second tick can differ between processes. Check Full owns the aircraft by draw ten, Off never claims it and Home releases the scene. [Results and limits](../../../../docs/research/ray-tracing/2026-12-27-audit.md#mustang-flight-and-home-handoff)

### Moving shadows and vehicle changes

Run [E.4](e4_moving_shadow.gd) as a checked `--script` in the imported project with the patched editor. Use native Vulkan Forward+, 1920×1080, 4× MSAA, High, natural light, seed `VQ-RTL` and a 60 FPS cap. Provide real Stik and P-51D assets including their [authoring inputs](../../../../app/data/aircraft_models/p51d-mustang-120.json). Use a fresh output directory for each process. Repeat with `--rt=full`.

```text
-- --out=<directory>/result.json --capture --scripted --visual_pose=level --visual_distance=5 --visual_elevation=20 --autozoom=0 --t=1.5 --weather=calm --time-of-day=09:00 --engine_shadows --rt=off --rt_quality=high
```

1. The probe owns aircraft and landscape selection. Each process loads Stik at Club, P-51D at Club, then P-51D at Green Paradise. Require a clean checked exit, `ok=true`, different field hashes and three release records with a freed flight and no retained engine scene.
2. Compare `pose`, `parts`, lighting and visibility between Off and Full. Inspect `entry` and `ready` at each change. Raster may cover parts while builds finish. Require a single silhouette, no projected overlap and no old aircraft. For ground contact use the [landing comparison](#club-flight-comparison) separately.
3. The camera looks down from 2 m, below the airframe. Inspect the four consecutive `first` PNGs against `settled` replays. The Stik advances 0.30 m per 1/60 s of scripted time. Inspect the parked blades, blur, broken stubs and reset. Check the P-51D at zero, half, full and zero extension. Its position stays fixed to isolate gear motion. Require no trace of hidden parts, a visible gear difference and exact restoration. Read `owners` per mesh. A raster classification means eligible for native shadow maps and does not measure that mesh’s pixel contribution.
4. Run [the projected-shadow regression](../../../../app/tests/test_projected_shadow.gd) for the fallback poses. The overhead comparison tests renderer handoff and presentation. Use the [Mustang checks](#mustang-flight-and-home-handoff) for the Home button and live gear controls. Collision logic needs its own test.

**Combined chase.** Use [the chase probe](e4_chase_cost.gd) beside [the timestamp reader](club_gpu.gd) and [the flight host](v2_live_probe.gd). Use the [lake entry flags](#lake-entry-and-handoff) with Full and the circuit enabled. On an exclusive GPU run noon, 21:00 and noon again at 1920×1080. On the 3090 follow with noon at 2560×1440. Keep the 60 FPS cap and disable VSync. Compare the same 120 accepted Stik poses at four ticks per draw. Require a matching tape digest and 480 consecutive tagged intervals after ten seconds of warm-up. Reject any pause or loss of cache deferral during the measured draws (`first_invalid_draw` must stay −1). Split the durations in milliseconds into four consecutive blocks of 120. Subtract block 1 from 2 and block 4 from 3 at matching poses. Pool the 240 differences for the median and p95. Report the two absolute distributions separately. Verify daytime ownership, night lamp matches with the sun suspended and zero pending builds at all four block boundaries. Check the held images outside timing. This isolates the cost of aerial lake detail. Use the [paired protocol](#paired-gpu-cost) for any preset change. [Results](../../../../docs/research/ray-tracing/2026-12-27-audit.md#moving-ground-shadows-and-gear)

### Lake entry and handoff

Use the imported Club app and the matched L4 research editor at native 1920×1080, Vulkan Forward+, High, 4× MSAA. Include the [mipmapped slope texture](../../../../tools/boat/README.md#water-detail). Set `OPENRC_GRAPHICS_PROFILE=high`, `OPENRC_NATURAL_LIGHT=on` and `OPENRC_CLUB_PITS_SEED=VQ-RTL`. Use one checked process per case with `--script <probe> -- --out=<fresh-directory>/result.json` and the flags below. Require a clean exit and `ok=true`. [E.3 results](../../../../docs/research/ray-tracing/2026-12-27-audit.md#lake-entry-and-reflection-ownership)

**Chase entry.** Run [the entry probe](e3_lake_entry.gd) with `OPENRC_LAKE_REFLECTIONS` unset. Repeat with `--rt=full`. Omit `--rc_track=on` for the field without the circuit. The camera turns away and returns without stepping the simulation.

```text
--capture --t=1.5 --aircraft=jensen-das-ugly-stik-60 --physics-backend=gdscript_reference --start=airborne_half_power --view=chase --weather=calm --rc_track=on --time-of-day=12:00 --engine_shadows --rt=off --rt_quality=high
```

Match the editor, seed, lighting, track, pose and clock between processes. Inspect `first`, `settled` and `return` for black frames or stale reflections. Compare `original` against `restored` and `flat`. The latter removes fragment slopes only. Check the single sun highlight against `no_specular`. On an exclusive host, add `--max-fps 60` before `--script` and set `OPENRC_E3_GPU=1` for four blocks of viewport GPU times without image reads. To reproduce the longer Full repeat in a scratch copy, use the sequence on/off/off/on, off/on/on/off, on/off/off/on in `_cost()`. This is a held-view diagnostic. Use [active planar timing](#active-planar-timestamps) to reconsider L4 cost.

**Moving aircraft.** Run [the handoff probe](e3_lake_target.gd) with `OPENRC_LAKE_REFLECTIONS=planar`. Repeat with `--lake_target=knife_left`.

```text
--capture --scripted --lake_target=level --t=1.5 --aircraft=jensen-das-ugly-stik-60 --engine_shadows --time-of-day=08:00 --rt=full --rt_quality=high --rt_debug_flags=3356360 --rt_field=on --rt_specular=1 --rt_specular_range=100 --rt_apertures=on
```

The mirror sees a camera that excludes the lake for one update. The script restores the camera mask before drawing. Check the planar viewport stops, the probe and basin masks recover, the water bit toggles and each path returns the same pixels. Inspect both crops for wing markings and a single aircraft silhouette. The class mask must move with the off-screen target. This exercises the real camera rejection path and manual ray selection. It does not simulate device loss.

### Moving lake target

Stage [the L4 sweep](l4_motion_probe.gd) under `res://realism/` in the imported Club app. Use the [active planar timing](#active-planar-timestamps) 1080p **traced** configuration with the guarded fixture runner, Vulkan validation, fixed pits seed and separate output directories. Leave planar disabled throughout.

1. Use 100 m reach and flags 3389128.
2. Use 100 m and flags 3405512 for the first-hit display. Expect the engine to add bit 2.
3. Use 2.5 m and flags 3389128.

Run `python3 l4_motion.py LIT CLASSES SHORT` with NumPy and Pillow. Each saved crop covers (320, 280) through (1600, 800) exclusive. Check same-pose hashes and the [still thresholds](../../../../docs/research/ray-tracing/VQ-RTL-L4/README.md#club-lake). Compare the first and third draws at each step. The Stik moves by 0.5 m per 1/60 s of scripted wave time and then seeks to steps 0 and 6. Check the three probe draws and three restored draws at the final pose independently for black pixels and delayed transitions. This is a scripted motion and withdrawal test with readbacks.

## Solar disc

Apply [S1](s1-solar-disc.patch) after L4. Copy [the disc probe](s1_disc_probe.gd) next to L2. Run the admitted Vulkan fixture at 1920×1080 and check all 16 comparisons. Compare 100_disabled.png to 100_raw.png and 100_return.png to 100_spatial.png. Run preflight.py for the independent quadrature and analytic visibility. [Results](../../../../docs/research/ray-tracing/VQ-RTL-S1/README.md)

Bit 131072 varies radius uniformly in disc area within each Vogel ring. Bit 65536 uses closest hits to bound quad filtering across compatible receiver planes. Bit 2 withdraws the filter. All three can be tested without enabling L1.

## Aircraft covering

Apply [clamped albedo](h3-clamped-atlas.patch) after S1 with H2b and H3. Bit 262144 restricts the single texture slot to the first clamped atlas outside the static lake capture set. All users of that texture keep their own sampler mode. Compare [the lake view](#lake-reflections) with flags 37064 (attributes), 45256 (first image) and 307400 (restricted selection). Repeat the last arm and check the bank and underside with the same selection, omitting the lake bit for the underside. [Receipts](../../../../docs/research/ray-tracing/VQ-RTL-L4/README.md#aircraft-covering)

## Lamp apertures

On the 0019 lane with the experiments through S1 apply [N1](n1-apertures.patch). The optional covering patch is independent. Run [the emitter probe](n1_aperture_probe.gd) alongside L2 with the same admitted Vulkan runner at 1920×1080. Run `python3 n1_profile.py <capture-directory>` from this directory with Pillow installed. Run [the production selector](../native_light_capacity.gd) against the app scripts both with and without `--apertures` after the engine argument separator. [Windows measurements](../../../../docs/research/ray-tracing/VQ-RTL-N1/README.md)

For developer Full use `--rt_apertures=on`. Check `lights.light_apertures` and each listed radius and count. The trial uses the fitted lens diameter or optical sprite size for aircraft lamps and the visible lens diameter for REIL and beacon lights. Other lamps use Light3D size as a trial disc radius. The radius is capped at 10 m. It assigns four rays for landing beams and within 12 m of the camera or aircraft, one elsewhere and one for point lights. Housing stops remain independent. The native slot encodes the count above 20 bits of radius in 10 µm steps, exactly representable in the existing float slot. The legacy three-argument call retains its shared count.

### Night receivers and beacon crossing

Use an admitted Windows GPU and the imported Club research project with [native light reporting](e2-light-buffer.patch), disc and strip support. Keep the aircraft model registry, geometry and appearance sources beside the project. Use a fresh output directory per process, native 1920×1080 Vulkan Forward+, 4× MSAA, High graphics, natural light, `OPENRC_CLUB_PITS_SEED=VQ-RTL` and `OPENRC_RT_LIGHT_REPORT=1`. Use the checked runner with `--script <probe> -- --out=<fresh-directory>/result.json`. Require a clean exit and `ok=true` in every report. [Results and limits](../../../../docs/research/ray-tracing/2026-12-27-audit.md#night-lamps-and-spill)

1. Run [the helicopter](e2_heli_receivers.gd) twice with the arguments below. Set `--rt_lights=off` on the second run. Repeat both with `OPENRC_RT_DUSK=1` for the evening −4° crossing. Leave `--capture` unset so the probe owns the view.

   ```text
   --physics-backend=gdscript_reference --start=ground --view=chase --heli-lights=all --rt_debug_flags=1 --time-of-day=21:00 --rt_lights=on --soundscape=off --accident-report=off --engine_shadows --rt=full --rt_quality=high
   ```

   Require settled cues and no pending builds within 600 draws. Keep the same field source IDs within each camera view while isolating carried lamps. Match the editor, lighting, pose, exposure and instance count across each pair. Verify the PNG hashes. In each arm subtract `optics` from each single-lamp frame, or `tail_optics` from `tail`. Look for red on the left, green on the right and a single white beam ahead. Both members keep Full active. Toggling local tracing affects the field lights too.
2. Run [the beacon crossing](e2_beacon_probe.gd) at the fixed light phase below. Check both beam IDs on every step, landing priority, the 12 m ray count change, any missing field IDs and the two return PNGs. Use [the seeded slot comparison](e2_light_probe.gd) separately for ranking and malformed native replies.

   ```text
   --capture --scripted --t=1.5 --aircraft=jensen-das-ugly-stik-60 --visual_pose=level --visual_distance=5 --visual_elevation=20 --autozoom=0 --engine_shadows --time-of-day=21:00 --rt=full --rt_quality=high --rt_realism=combined --rt_profile=on --rt_apertures=on
   ```

3. Run [the fitted receiver](e2_strip_receiver.gd) with only the output argument. It takes each real strip axis directly from the controller helper, isolates the lamp and matte card on one camera layer and traces only the test barrier. Require a positive unclipped control, ≤5% blocked blue above dark, a partially exposed line near 40% with the point still blocked, and recovery when clearing the traced source list with the full barrier back in place. Repeat [N1](n1_aperture_probe.gd) for housings and [N3](n3_strip_probe.gd) for matte spill and reflected pulses. These two scripts write `probe.json`. Automatic strip selection, airframe occlusion and timing require separate flight evidence.

### Disc transition

Run the [12 m fixture](n1_range_probe.gd) alongside the aperture probe in the imported Club app. Use 1080p 4× with the complete Linux lane. Preserve the editor and apply [this separate trial](transitions/n1-disc-transition.patch) to the same engine sources after the frozen series. Rebuild and compare all five PNGs. Run strict F2, the line fixture and the [disc fixture](n1_transition_probe.gd) on the additional build with Vulkan synchronization validation.

For the opt-in flight route set `OPENRC_RT_DISC_TRANSITION=1` with `--rt=full --rt_quality=high --rt_realism=combined`. Run the [Club crossing](n1_club_probe.gd) as a guarded script with the arguments for [the night pose](../../../../docs/research/ray-tracing/VQ-RTL-E2b/README.md#night-in-the-club) except the output path, which the guard sets. Keep the same fixed pits seed. [Measurements](../../../../docs/research/ray-tracing/VQ-RTL-N1/README.md#range-crossings)

The controller requires native disc support and the additional capability. The counts array carries `0x4e3100 + step` for transition steps 1 through 7. Only the CPU translates this into upper slot bits 9 through 15. Normal counts remain 1 through 8. The shader interpolates the four-ray and one-ray visibility results in eighths before the shared spatial mean. Affected light records show five rays and `disc_far_weight`. Zero-sized lights, strips and landing beams retain the existing policy.

## Moving solar shadow

Run [S1](s1_disc_probe.gd) with `--motion` after the engine argument separator. This is a separate 42-sample series. Require every first-draw offset and width error below 0.5 px, peak previous-pose darkness below 0.01, and identical centre frames within each mode. [Results](../../../../docs/research/ray-tracing/VQ-RTL-S1/README.md#moving-strip)

## Split lake radiance

Apply [M3b](m3b-water-interface.patch) after S1. The [linear interface fixture](m3b_fresnel_probe.gd) inherits L4. Use the same admitted GPU runner. Compare the independent dielectric values in preflight.py with the two before-tonemap windows.

For a still capture add bit 524288 to the L4 flags. The matched shader uses the RGB channels of a zero-weight irradiance override to carry preweighted screen colour past the lighting and fog stages. Only the lake layer with both shader overrides participates. Use 307400 and 831688 with the covering experiment for the [lake views](#lake-reflections). Compare 08:00, 17:40 and 20:00, the overhead view, and a repeat at 08:00. Check effective flags and the lake's `split_capture` diagnostic. [Results](../../../../docs/research/ray-tracing/VQ-RTL-M3/README.md#m3b-surface-and-transmission)

## World and material rows

Build the complete series including [E2a world and row changes](e2-world-rows.patch). Run the [H1 publication test](h1_publication_probe.gd) first without overrides and then with `OPENRC_RT_REUSE_ROWS=1`. Repeat the wrong-generation mutation on the second arm. Leave reuse unset for timing other changes. Only the engine writes the lent material buffers. Read them during the reporting callback and never cache or write their RIDs.

For the [lake comparison](../../../../docs/research/ray-tracing/VQ-RTL-E2a/README.md#scene-handoff-and-repeated-rows), use the Club capture at 1080p with `--lake_target=level --time-of-day=08:00 --rt=full --rt_quality=high --rt_realism=combined --rt_profile=on` and the same two environment settings. Use `--rt_gate_audit=on` separately to observe the native and controller generations in `world_audit`.

## Static caster audit

Apply [E2a](e2-gates.patch) after N1. Copy [the fixture](e2_gate_probe.gd) into a disposable app project, enable scene queries and run at 1920×1080 on the admitted Vulkan device. Supply `--out=<file.json>` in a fresh directory. Require identical submitted actions and images with and without the observer, and rejection of an incomplete row and a corrupted answer. Use `--rt=full --rt_gate_audit=on` in developer runs to check the engine scene's `gate_audit` counters. No counters means that no audit was installed. [Windows result](../../../../docs/research/ray-tracing/VQ-RTL-E2a/README.md)

[Light slot prediction](e2-light-slots.patch) extends the same switch. Run [the seeded comparison](e2_light_probe.gd) under `res://realism/` with the current light selection script and a fresh `--out=<file.json>`. To exercise the controller, capture the stock Stik with `--capture --scripted --t=1.5 --aircraft=jensen-das-ugly-stik-60 --visual_pose=level --visual_distance=5 --visual_elevation=20 --autozoom=0 --engine_shadows --time-of-day=21:00 --rt=full --rt_quality=high --rt_realism=combined` and a fixed Club seed. Repeat with `--rt_gate_audit=on`. Compare PNGs, inspect `lights.slot_audit` and check actual matched counts separately. [Results](../../../../docs/research/ray-tracing/VQ-RTL-E2a/README.md#light-slots)

### Native light selection

Use the same [night comparison](../../../../docs/research/ray-tracing/VQ-RTL-E2b/README.md#native-light-selection) with
`--rt_slots=native` on the full research editor. Compare the complete light list, counts and PNG against
the script route. Check `lights.slot_route`, `lights.native_slots.batches` and `lights.native_slots.fallbacks`.
Require `native` with positive batches and no fallback for native evidence. Adding `--rt_gate_audit=on`
retains the script and reports `lights.slot_audit`. Run [the slot fixture](e2_light_probe.gd) with
`--out=<file.json>` for both paths, startup refusal, invalid input and same-call recovery.

[Source reporting](e2-light-buffer.patch) adds a developer-only view of the last omni and spot buffer. Set `OPENRC_RT_LIGHT_REPORT=1` before starting the combined flight comparison. Inspect `lights.list[].in_light_buffer` only on the source-ID route. A selected light can be outside the view. The report includes runtime IDs and adds work, so disable it for timings. [Night results](../../../../docs/research/ray-tracing/VQ-RTL-E2a/README.md#last-view)

[Cloth transform prediction](e2-cloth.patch) uses the same `--rt_gate_audit=on` switch. Inspect `motion_proxies.cloth_audit` alongside the static and light reports. Run [the motion checks](../../../../app/tests/test_rt_motion_proxies.gd) on the custom editor for the numeric comparison and the official editor for the fallback. [Windows results](../../../../docs/research/ray-tracing/VQ-RTL-E2a/README.md#cloth-transforms)

## Bounded albedo residency

The [residency patch](h3-resident-albedos.patch) follows E2a in the series. Bit 1048576 with H3 requests four slots. Check effective flags. The startup-enabled shader uses constant indices and binds white for empty slots. Devices below 256 sampled images per stage or set retain the original single slot when supported. Run [the residency fixture](h3_residency_probe.gd) and re-run [the one-map fixture](h3_texture_probe.gd) alongside L1. [Measurements](../../../../docs/research/ray-tracing/VQ-RTL-H3/README.md#bounded-residency)

## Scalar hit response

Add bit 2097152 to 12488 with the [surface response patch](h3-surface-response.patch) and run [the GGX probe](h3_response_probe.gd). The shader reads UNORM8 metalness, roughness and specular from the hit binding. Its direct GGX term uses correlated Smith visibility and a 0.08 roughness floor. The reflected environment uses the existing DFG lookup. This targets opaque scalar base layers. Texture overflow keeps packed colour. [Calibration and Club captures](../../../../docs/research/ray-tracing/VQ-RTL-H3/README.md#scalar-response)

## Diffuse strata

[The L6a patch](l6a-diffuse-strata.patch) adds 4194304 to 1736. [The fixture](l6a_strata_probe.gd) tests a two-colour sky, partial and near blockers, repeated frames and fallback. For the paired viewport run add `--strata` to every fixture launch and to `viewport_cost.py`. This changes the floor to a diffuse dielectric and compares 1736 with 4196040. The existing R0b mirror comparison remains available without that switch.

A full 4× MSAA quad with close normals, view depths and roughness divides the cosine sequence into four radial bands. Each fragment traces one band and exchanges incoming light across eligible edges. The symmetric weights preserve summed radiance. Incomplete coverage, other sample counts and incompatible receivers keep the inline estimator. Bit 2 disables sharing. [Quality and timing](../../../../docs/research/ray-tracing/VQ-RTL-L6a/README.md)

## Alpha scissor

[H5](h5-alpha-scissor.patch) adds bit 8388608 to 12488. A partially covering instance with a resident scissor map tests alpha before confirming the intersection. Validity, UV transform, addressing and cone mip selection use the same hit data as H3. The threshold uses 16 fractional bits. Without a current binding the existing barycentric coverage decision applies. The [sun blocker](h5_cutout_probe.gd) and [nearest visible hit](h5_through_probe.gd) run separately. [Measurements](../../../../docs/research/ray-tracing/VQ-RTL-H5/README.md)

## Solid-marked cutouts

Add 16777216 to H5 for [the cutout-only trial](h5-solid-cutouts.patch). It reserves the map slots for alpha candidates and limits other edge streams to the first quarter of the existing arena. Solid-marked cards keep mask 1. Missing alpha data keeps them opaque. Run [the MultiMesh fixture](h5_solid_probe.gd) and [the population fixture](h5_person_probe.gd). For the latter copy the two shader files listed in its header to the fixture project. [Measurements](../../../../docs/research/ray-tracing/VQ-RTL-H5/README.md#solid-marks)

## Daylight transition

Run [the S3 probe](s3_handoff_probe.gd) in the imported app on Forward+ at 1920×1080 with Vulkan synchronization validation and a fresh `--out=<absolute-file>.json` after the argument separator. Keep the probe and engine fixed. For the original arm use the atmosphere, controller and sky shader from b963213b6. Set `OPENRC_RT_SKY=column` for original and revised, then leave it unset for both defaults. Run [the comparison](s3_handoff.py) with the four result directories in that order. It checks the default frames, solar weights, texture count and each PNG digest. Each region lists mean, p95, peak and pixels above three display codes.

[Results](../../../../docs/research/ray-tracing/VQ-RTL-S3/README.md#dawn-and-dusk) use the midpoint of a 0.1° sky step in each direction. The camera faces north under a clear sky with the moon below the horizon. The probe applies the interpolated frame to the same environment, restores the stepped ephemeris and computes the shadow ratio. It waits eight draws per sample after a 24-draw initial warmup.

## Fixed irradiance volume

The [volume shader](l5a_volume.glslinc) uses the engine TLAS. Run [the room](l5a_volume_probe.gd) and [the pavilion](l5a_pavilion_probe.gd) in the startup-enabled Vulkan fixture project with separate `--out=<file>.json` results. Include the shader source as text under `res://realism/`. After the normal app import, generate the pavilion in the disposable fixture project with [the mesh script](l5a_pavilion_mesh.gd).

```sh
"$(app/get-godot.sh)" --headless --path app --audio-driver Dummy \
  --script "$PWD/research/performance/raytracing/realism/l5a_pavilion_mesh.gd" \
  -- "--out=$FIXTURE_PROJECT/pavilion.res"
```

The output path must be absolute and unused. [Measurements and residual leaks](../../../../docs/research/ray-tracing/VQ-RTL-L5a/README.md)

## Moving irradiance volumes

[The cascade fixture](l5b_cascade_probe.gd) compiles the scrolling variant of the L5a shader. Its [scheduler](l5b_schedule.gd) keys samples by snapped world cell across two levels at both foci. Epoch changes and backward seeks discard the allocation map. Age uses accepted ticks. A negative lookup entry suppresses a stale slot. Run as for the room fixture. [GPU results](../../../../docs/research/ray-tracing/VQ-RTL-L5a/README.md#snapped-cascades)

### Flight irradiance

Use the [flight comparison](#flight-comparisons) with native physics and the published surface table. Record Off, then replay that tape in combined High using `v1_flight_probe.gd` as control. Repeat Full with [the observer](l5_flight_probe.gd), [flight shader](l5_flight.glslinc), volume shader and scheduler under `res://realism/`. Set only `OPENRC_RT_REUSE_MOVED=1` for reuse, neither variable for swept bounds, and only `OPENRC_RT_FOCUS_GROUND=1` for ground priority. Use Vulkan synchronization validation for every replay.

Run `python3 l5_flight.py TAPE CONTROL REUSE SWEPT GROUND` with the original Off tape and four output directories. [The checker](l5_flight.py) requires matching camera, settings, images, surfaces and inline integrals. `--diagnose` reports failed image and secondary comparisons with `comparison_valid=false`. Image diagnostics require NumPy and Pillow. Use noon airborne at 12 m or 08:00 from the runway, chase camera, calm weather and no camera cut. [Results](../../../../docs/research/ray-tracing/VQ-RTL-L5a/README.md#stik-replay)

Each group integrates 512 cosine-weighted directions. Offset rays must agree on instance, geometry and triangle to supply a normal. A hit with a known face uses packed diffuse colour, a 256-direction sky visibility reference and a separate 128-direction estimate. Invalid cache samples use open light. The previous estimate excludes slots written in this draw. A second estimate includes new slots only for diagnosis. RMS compares integrated linear luminance per valid receiver. The reference shares the material, sky function and geometry with the approximation.

## Clustered night lights

Run [N2](n2_overlap_probe.gd) like L2 with `--profile-only` after the argument separator, then repeat without it in a fresh output directory. The experimental shader recognises only N1 point emitters with zero radius, one sample and the exact fixture layer mask 0x80001. Other omnis and spots retain exhaustive evaluation. Flag 33554432 displays eligible, selected and other omni counts divided by 32. Flags 67108864, 134217728 and 268435456 select one, two and four candidates respectively. A hashed per-pixel phase selects K of N eligible lights without replacement. Each selected light receives N/K once. [Measured moments](../../../../docs/research/ray-tracing/VQ-RTL-N2/README.md)

## Half-resolution spatial filter

Run [the L6a spatial fixture](l6a_spatial_probe.gd) like L2 on the H1 publication lane. [The compute shader](l6a_spatial.glslinc) requests 4× MSAA depth and packed normal/roughness through the post-opaque effect, decodes the dynamic bit per sample and filters incident diffuse and mirror signals with separate distance weights. Use Vulkan standard sample locations and a 1920×1080 single view. The diagnostic buffer and strip readbacks are for [accuracy tests](../../../../docs/research/ray-tracing/VQ-RTL-L6a/README.md#half-resolution-spatial-reconstruction).

## Frozen radiance

Run [P2](p2_frozen_probe.gd) in the H1 publication project with [the shader](p2_frozen.glslinc), L5a and its base scripts under `res://realism/`. Pass `--out=<absolute-file>.json` after the separator. Add `--film` to accumulate the full frame and save the first 256-sample batch beside the report as linear EXR. Use a fresh path. Without that switch only the measured strip is allocated.

Use the [Cycles reference](p2_cycles.py) independently on the CPU and [compare](p2_compare.py) the 30 patches. From this directory with Blender 5.2.2 on the path and a fresh temporary output location, run the following commands.

```sh
blender --background --factory-startup --python-exit-code 1 --python p2_cycles.py -- "$OUT/cycles.json"
python3 p2_compare.py "$OUT/cycles.json" "$OUT/film.json"
```

[Measured disagreement and limitations](../../../../docs/research/ray-tracing/VQ-RTL-P2/README.md)

## Recorded poses

Stage [the scripted capture](p2_recorded_probe.gd) and [its compositor parent](l1_reflection_probe.gd) under `res://realism/` in an imported app with R0b at the project root. Use the research editor including [P2 diffuse sampling](p2-diffuse-sequence.patch), Forward+ Vulkan, 1920×1080, 4× MSAA, and set `OPENRC_RT_POSE_LOG` to the absolute path of `research/aircraft-editor/AE-01-R1/baseline.orfl`. Set `OPENRC_CLUB_PITS_SEED=VQ-RTL`. Give the probe a fresh output directory and these user arguments.

```sh
--capture --scripted --aircraft=jensen-das-ugly-stik-60 --autozoom=1 --engine_shadows --time-of-day=12:00 --rt=full --rt_quality=high --rt_realism=combined --out=/absolute/new/result.json
```

From this directory run `blender -b --factory-startup --python-exit-code 1 -P p2_check_film.py -- /absolute/new/result.json /absolute/new/stats.json`. The [checker](p2_check_film.py) requires the selected ticks, finite linear images, distinct batches and exact return to the middle pose. [Measured results](../../../../docs/research/ray-tracing/VQ-RTL-P2/README.md#recorded-poses)

## Static receiver history

Run [L6b](l6b_history_probe.gd) like L6a with [the history include](l6b_history.glslinc) and the spatial files. The effect reads current MSAA velocity after opaque rendering, before the normal velocity resolve. Only diffuse light on static, complete tiles can accumulate. A shifted Sobol sequence rotates the diffuse samples. Rejection uses the current spatial result. [Measurements](../../../../docs/research/ray-tracing/VQ-RTL-L6a/README.md#l6b-post-opaque-motion)

### Subpixel motion

Run the same post-opaque fixture with `OPENRC_RT_DIAGONAL=1` in both arms. Leave `OPENRC_RT_SUBPIXEL` unset for the nearest control, then set it to `1` for four-tap reconstruction. Use separate output directories. Compare the 512-ray estimate and the first 20 motion and reset cases before the diagonal moves. Inspect each of the four new motion reports, the weights on the interior of the strip and the final pair of forced rejections. [Linux results](../../../../docs/research/ray-tracing/VQ-RTL-L6a/README.md#subpixel-motion)

The fixture reuses the current history buffer to retain a fixed spatial result through a second gather. It rotates only the candidate for accumulation. Both arms pay for the extra spatial passes. No history buffers or dispatches enter flight.

## Club flight comparison

Use the [Phase B](../../../../docs/plans/optional-ray-tracing.md#62-compare-aircraft-shadows-and-full-in-flight) recorder on a [free NVIDIA host](../../../../docs/tools/test-hosts.md). Use the pinned official editor and the [regular patched editor](../../../../tools/graphics/raytracing/README.md#build) with the same imported checkout. Run from the repository root. Supply absolute paths in `OFFICIAL`, `PATCHED` and a new `RUN` outside the checkout. Give Godot a private test profile. Each arm writes its own display preferences and uses the settings route, including self-test and latch. This does not exercise Keep or Home.

```bash
set -eu
D="$PWD/research/performance/raytracing/realism"
mkdir -m 700 "$RUN"
export OPENRC_TELEMETRY_DISABLE=1 OPENRC_CLUB_PITS_SEED=VQ-RTL OPENRC_RT_APPROACH=1
export RT_RESOLUTION=1920x1080 RT_TIMEOUT_S=600
export RT_USER_ARGS="--capture --t=0 --aircraft=jensen-das-ugly-stik-60 --physics-backend=gdscript_reference --weather=calm --engine_shadows --time-of-day=12:00 --rt=settings --view=pilot"
unset OPENRC_RT_TAPE
for arm in official_off aircraft patched_off full; do
    case "$arm" in
        official_off|aircraft) editor=$OFFICIAL ;;
        *) editor=$PATCHED ;;
    esac
    OPENRC_RT_ARM=$arm bash "$D/../run_gpu_fixture.sh" "$editor" "$PWD/app" \
        "$D/club_flight_probe.gd" "$RUN/$arm" --single-window --max-fps 60
    export OPENRC_RT_TAPE="$RUN/official_off/flight.orfl"
done
python3 -B "$D/club_compare.py" "$RUN"/{official_off,aircraft,patched_off,full}
```

Only official Off drives [the approach](club_approach.gd). The other three processes read that log at 240 Hz. The official editor uses the normal replay checks. The two patched processes start fresh because editor version strings differ. They accept only inspected input rows with matching solver digest, backend, aircraft, field, time step and channel names. All three compare simulation data byte for byte at every tick. No checkpoint crosses editors. Check the bank at tick 1920, low pass at 2400, flare at 2640, first wheel support between 2744 and 2748 and rollout at 2880. Each report includes every fourth tick even with sparse PNGs. At the first settled draw, check the aircraft inventory and Full field summary. `composite_candidate` means the A2 mesh passed the bind filter and left the raster map. A2 cannot prove an individual mesh contributed to a pixel. Full must confirm at least one actual field mesh through the engine and record its path in `traced_field_caster`. Investigate raster fallbacks and exclusions in the scene before treating a difference as a bug. The comparator needs Pillow. It verifies the runner, flight and PNGs. Different PNG hashes alone say nothing about quality.

- Use a fresh directory per view. Repeat with `--view=chase` and `--view=closeup`. Unset `OPENRC_RT_APPROACH` for a short two-second flight, optionally with `OPENRC_RT_CUT=chase` from pilot. Add `--start=runway` for the four-second takeoff and hold checks.
- For blind review, export `OPENRC_RT_SEQUENCE=1` **before** capture. Allow space for 3,364 native PNGs per approach comparison and the clips. Append `--blind "$RUN/blind"` to the comparator with FFmpeg and libx264rgb available. Give the reviewer only `blind/review`. Show each pair at 1920×1080 and 60 Hz. Record the better cue or a tie for both pairs before sharing `blind/controls`. That third pair repeats the Off clips and can reveal both controls. Record the third result before opening `blind/key.json`. Pair 1 compares the official editor, pair 2 the patched editor. Synchronous diagnostics and PNG readback invalidate timing.
- Use the checked runner with `--script "$D/test_club_approach.gd"` for the headless landing and input log check. Append `-- --native` to include a verified native kernel. Run `(cd "$D" && python3 -B -m unittest test_club_compare)` for synthetic camera, timing and route controls. The [research flight](v1_flight_probe.gd) still requires the combined flags and lit hits.
- For the [Green Paradise check](../../../../docs/research/ray-tracing/2026-12-27-audit.md#green-paradise-at-0800), unset `OPENRC_RT_APPROACH`, set `OPENRC_RT_CUT=chase`, replace the time and view with `--time-of-day=08:00 --view=closeup` and add `--landscape=green_paradise --alt=4`. The recorder accepts zero scenery casters only on Green with the single visible grass plane. Keep the same four arms and reader.

## Moving Club GPU timing

Use this [C.2 diagnostic](../../../../docs/plans/optional-ray-tracing.md#63-deliver-the-windows-experiment) after the [Club flight comparison](#club-flight-comparison). Keep its source tape, imported checkout, private profile, patched editor and environment, including `RT_USER_ARGS`. Choose a fresh absolute path for `TIMED`. Reserve the GPU host exclusively and disable validation layers. Run both arms on the regular patched engine at noon. Both replay all 3,361 accepted samples from the same tape.

```bash
set -eu
mkdir -m 700 "$TIMED"
export OPENRC_RT_TAPE="$RUN/official_off/flight.orfl"
export OPENRC_RT_TIMING=1 OPENRC_RT_FLIGHT_HOST=1
unset OPENRC_RT_SEQUENCE OPENRC_RT_CUT
for arm in patched_off full; do
    OPENRC_RT_ARM=$arm bash "$D/../run_gpu_fixture.sh" "$PATCHED" "$PWD/app" \
        "$D/club_flight_probe.gd" "$TIMED/$arm" --single-window --disable-vsync --max-fps 60
done
unset OPENRC_RT_TIMING OPENRC_RT_FLIGHT_HOST
python3 -B "$D/club_cost.py" "$TIMED"/{patched_off,full}
```

The [recorder](club_flight_probe.gd) waits another ten seconds at tick zero after scene warm-up. It checks pipeline cache deferral at both endpoints. Each of the 841 draws gets a [GPU tag](club_gpu.gd) containing its simulation tick. The completed tag, frame number and root viewport timestamps stay together in `result.json`. No PNGs or hold draws run during timing. Reject any missing, repeated or out-of-order interval. Allow 250 ms of jitter in the minimum submission span at 60 FPS and one second for the guarded duration recorded in whole seconds. Inspect both engine logs.

The [reader](club_cost.py) checks the guarded receipts, engine, tape, pose, camera, clock, caster ownership and live terms. High Full uses 16/4/1 rays with 5 m ambient reach, 2.5 m specular reach and a 300 m vegetation limit. Each delta subtracts Off from Full at the same tick before computing percentiles. For repeats pass directories in launch order, reversing the order in every even pair. Run `python3 -B -m unittest test_club_cost test_club_compare test_viewport_cost test_paired_cost` here for synthetic checks. The headless approach test also checks the tag collector.

**The result is always inconclusive for a preset.** The approach lasts 14 seconds and per-draw status checks can stall the CPU. The root viewport interval excludes other GPU work, presentation and peak memory. Follow the [verification protocol](../../../../docs/plans/optional-ray-tracing.md#7-verification) for a complete 60-second tape and independent measurements. Use [live flight](#live-flight) for pacing and [controller profiling](#live-cpu-profile) for night lighting. This daylight check requires an active solar shadow owner and rejects a suspended sun. Keep the [frozen research comparison](#paired-gpu-cost) separate.

### Sustained native circuit

Use the [circuit](club_sustained.gd) for C.2 on Windows. Keep the [portable candidate](../../../../tools/graphics/raytracing/README.md) intact for real launch, menu and pacing controls. A release template can ignore an external `--script`. Require the circuit completion line or the live status line from the selected mode.

**Private benchmark export only.** Use a disposable checkout of the paired source, a distinct output and the regular Windows editor, template and verified native installation. Copy the following into a new `app/rt_circuit/` before import. Use the files from this directory plus [sustained_input.gd](../../sustained_input.gd).

```text
club_sustained.gd   club_flight_probe.gd   v1_flight_probe.gd   v2_live_probe.gd
club_gpu.gd         club_approach.gd       club_shadow_review.gd sustained_input.gd
```

In that copy alone, use a single Node named `AppRoot` with `res://rt_circuit/club_sustained.gd` as the contents of `app/app_root.tscn`. Freeze the copy. Keep Startup and the cache gate. Follow the [isolated exporter](../../../../tools/graphics/raytracing/package_windows.py) through checked import, release export, native finalization and template code comparison. Record the two SHA-256 file receipts in `identity.json` at the run root, with `exe` for the embedded executable and `dll` for `native/kernel/openrc_native_kernel.dll`. Preserve source, pair, driver, run order and logs. Never distribute this build or copy its entry scene into the game.

**Run on an exclusive desktop.** Use fresh APPDATA and LOCALAPPDATA directories per launch. Set `OPENRC_TELEMETRY_DISABLE=1`, `OPENRC_GRAPHICS_PROFILE=high`, `OPENRC_NATURAL_LIGHT=on`, `OPENRC_CLUB_PITS_SEED=VQ-RTL` and `OPENRC_RT_ARM=patched_off` or `full`. Clear RT diagnostics, validation, profiling and overrides. Use the checked runner with these common arguments in order.

```text
--audio-driver Dummy --rendering-method forward_plus --rendering-driver vulkan --windowed --resolution 1920x1080 --single-window --disable-vsync --max-fps 60 -- --aircraft=jensen-das-ugly-stik-60 --physics-backend=native --rates=full --start=airborne --view=chase --weather=calm --engine_shadows --time-of-day=12:00 --rt=settings
```

- **GPU pair.** Append `--capture --t=0 --out=<absolute path>` for `off/result.json` and `full/result.json`. The circuit replaces image capture with a ten-second warm-up at tick zero and a tagged draw every four ticks at the default 60 FPS cap. Require `Club circuit 14400 ticks, 3601 draws` at that cap and clean exit. The synthetic pilot uses seed 20261021 and 10% stick demand with normal throttle and keyboard rate limits. It independently regenerates the commands on each launch. Hash inputs and accepted state from tick zero through 14,400, then compare those hashes and all submitted poses. Only the settled endpoints inspect ownership.
- **Live pair.** Instead append `--warmup=10 --t=60 --frametimes=<absolute path>` in separate processes. Keep `liveoff/frames.json`, `livefull/frames.json` and the associated checked logs. Verify the final `Club live` status, native identity, clearance, input count and cache deferral. Use [native_summary.py](../../native_summary.py) to validate the raw wall intervals, render progress and simulation ratio. Live starts moving during warm-up. Do not pair these frames by index with the manually stepped draws.

Keep each checked runner’s `engine.log` and `report.json` under its arm, for example `off/<check>/engine.log`. Run `python3 -B club_sustained_cost.py <gpu-root> --live <live-root>` here. Use the same root twice for one batch. A separate live pair may change the cap in both arms with an identical build receipt. Omit the live argument to inspect just the GPU pair. The [reader](club_sustained_cost.py) compares one pair of root viewport intervals by tick. The result cannot prove uninterrupted ownership, application-wide GPU time, main-thread cost, display cadence or peak memory. Use the [preset protocol](../../../../docs/plans/optional-ray-tracing.md#7-verification) for those decisions. Run `python3 -B -m unittest test_club_cost` for the timestamp and mismatch checks.

**Bind each GPU flight to its receipt.** Keep the exact `--out=` path in the report and one checked capture ID per arm. New exports record the ID and executable and log the result SHA-256 after closing the file. The reader also checks the engine banner. Older results without those fields or the digest are marked `legacy output path only`. Use those for diagnosis and rerun before promotion.

**Measure repeat variation.** With the same complete patched export and GPU arguments, run three fresh processes in order. Write `off/result.json`, then `repeat/off/result.json` with `OPENRC_RT_ARM=patched_off` again, then `full/result.json`. Keep each checked receipt and clock log under its own output directory. Run `python3 -B club_sustained_cost.py <root> --repeat-off --clock-offset-minutes -300` for UTC−05:00. Adjust the offset for the test host.

- Require unique capture IDs, matching executable and result digests, and identical input, state and pose hashes. Run each process to completion before starting the next. The reader checks that each measurement falls within its checked run and that no two runs overlap, including setup and warm-up.
- Compare the p95 of absolute Off-to-Off changes with the [Off allowance](../../../../docs/plans/optional-ray-tracing.md#5-budgets-and-gates). If repeat variation is larger, this test cannot resolve that allowance. Keep the original signed differences as well.
- Inspect both Full comparisons. `over_2_5_ms_against_both` lists stretches where Full exceeds both controls by more than 2.5 ms. Its peak uses the smaller of the two differences at each tick. Treat these as leads for profiling. One Full flight counts once. Keep all samples in the primary p95.

**Player cap and quality.** Keep each series at a single cap and RT quality. To test a 120 FPS cap, replace `--max-fps 60` with `--max-fps 120` in both GPU launches and pass `--cap 120` to the reader. Expect 7,201 draws at two ticks per draw over the same 14,400 inputs plus the initial state. For High, add `--live <live-root>` to check the separate live runs against the same build. The official and repeat-Off controls still use the 60 FPS circuit. The accelerated pass profile still uses the 60 Hz tape. Never compare poses or timings across cadences.

For a separate Medium GPU pair, set `OPENRC_CLUB_QUALITY=medium` on both launches and add `--quality medium` to the reader. Leave the graphics profile on High. The private circuit writes the actual RT choice to its isolated display file and checks the Full profile, eight sun samples, four ambient samples at 3 m and one glossy sample. Use the same variable for bank and landing pictures. Clear it before live, driver, official and pass-profile controls. High remains 16/4/1 at 5 m. Leave all player files untouched.

**Three alternating GPU pairs.** Use six fresh processes with the same complete build and tape. Save exactly three ordinary pair directories, for example `one`, `two` and `three`, each with `identity.json`, `off/` and `full/`. Record clocks for both arms in every pair. Start with either arm, reverse the order in the second pair and return to the original order in the third.

Run `python3 -B club_sustained_cost.py <root> --alternating --clock-offset-minutes -300` for UTC−05:00. Add `--power-context` for the extended logs below. With extended logs every sampled flight must have an active display. Retain any invalid pair outside the comparison directory with its original receipts and explain the exclusion. Keep the original directory names of replacements. The reader sorts pairs by launch time, checks the six receipts together, rejects reused or overlapping captures and compares the input, state and pose hashes across pairs. `within_gpu_budget` requires all three paired p95 values to meet the limit. Keep every result, including runs where clocks differ. The two pair boundaries give an adjacent Off repeat and an adjacent Full repeat. Keep the game in front, including during warm-up. Capture the foreground PID or a per-process focus flag alongside the driver log. If focus is lost, check for a pause and reject an interrupted flight. The probe stops before manually stepping with a missed pilot input. Use the reported absolute changes to check variation. Check display, CPU and peak allocations separately before changing the preset.

**Official Off control.** Use the same frozen development tree and all assets. In a second private staging directory use the [pinned official editor](../../../../app/get-godot.sh) and [release template](../../../../app/get-templates.sh) with the same Windows content filters. Clear the experimental custom feature, run [prepare_windows and finalize_windows](../../../../research/native-kernel/package.py) without an `rt_engine` binding, and verify the exported code against the official template. Keep each native DLL with its own executable. Never modify a portable candidate.

- Record `official.json` beside `identity.json`. Each has the same clean `build` source record, `omitted: []` and `dll` file receipt. Keep separate `exe` receipts. Save the official `editor` and `template` receipts and the experimental `pair`. Verify these inputs against their trusted pins before the run. The reader checks the official file hashes, engine commit, build options and patch list. The exporter must separately verify the actual patched binaries and template code.
- Use the GPU arguments above with `OPENRC_RT_ARM=official_off` and `official/result.json`. Require the official engine to lack the patched methods. Its draw terms are unavailable. Keep the checked logs with each arm. Add `--official` to the reader. The two Off runs must match on the native kernel, inputs, accepted states, submitted poses and scene. Inspect both the difference between p95s and the p95 of paired differences. Report clock bias before interpreting the [Off allowance](../../../../docs/plans/optional-ray-tracing.md#5-budgets-and-gates).

**VSync control.** To isolate a slow clock, run both live arms at the same supported cap, such as 120 FPS. In a third fresh process repeat live Off with only `--disable-vsync` removed. Store the result under `sync_off/` and add `--sync-control` to the reader command. Keep the GPU comparison at its original 60 FPS cap. The reader verifies VSync enabled, matching cap and display, and matching scenery, shadows, antialiasing, reconstruction and reflection settings between the Off flights. All three samples must use the same executable, device and monitor. A driver override, dropped frame or presentation delay may still be invisible to the process loop. Inspect each `process_in_limits` flag separately. A valid report can describe a failed performance target.

**Clock context for a GPU pair.** Start this poll before each launch and stop it after the circuit. Save the output as `gpu.csv` under that arm. Use one device and the same driver throughout.

```sh
nvidia-smi --query-gpu=timestamp,driver_version,name,memory.used,utilization.gpu,temperature.gpu,clocks.gr,power.draw --format=csv,noheader,nounits --loop-ms=250
```

Run `python3 -B club_sustained_cost.py <gpu-root> --clock-offset-minutes -300` for UTC−05:00. Substitute the local offset at capture. The reader aligns elapsed GPU time to the host start, checks both spans within 50 ms of the host duration and requires polls covering the run without gaps over 500 ms. It reports the range of polls inside and bracketing ±50 ms around each estimated draw start. The span check cannot detect a constant delay between submission and execution. Treat these polls as context only.

**Memory speed and power state.** For a clock investigation collect one extended stream per arm. Add `,display_active,clocks.mem,pstate` after `power.draw` above and use `--loop-ms=25`. Save it as `gpu-raw.csv`. Copy the first eight columns from those same rows to `gpu.csv`. Add `--power-context` alongside `--clock-offset-minutes`. The reader checks every row against the base stream. A mixed window contains more than one memory speed or power state. The output counts each draw once, including transitions, and lists changes around ticks 9240–9380. These observations cannot establish the frequency at execution or prove a frame reached a display. Keep monitoring identical within a comparison.

Use `over_2_5_ms_windows` with or without clock logs to locate consecutive draws where Full minus Off exceeds 2.5 ms. Tick ranges include both ends. Compare the longest stretches and the largest peak across repeats before isolating an effect. Keep every draw in the paired p95. The budget applies to that percentile.

**Private release pictures.** Use the [sustained host](club_sustained.gd) in a private export with its own matching native receipt. Set `OPENRC_CLUB_PICTURES=bank` or `landing` and `OPENRC_RT_ARM=full`. Use the [bank or approach arguments](../../../../tools/graphics/raytracing/windows_club.py) with `--physics-backend=native`, a fresh profile and a fresh output directory. Leave `OPENRC_RT_TAPE` and `OPENRC_CLUB_PASSES` unset. The executable owns its own log identity. Record each scripted flight from tick zero and compare `accepted_sha256`, which covers initial state, controls and every accepted step including the last. Check the recorded engine and DLL against each build, all poses, settings, integrated ownership, sample counts and contact. Compare every PNG at `BANK_TICKS` and `LIGHT_TICKS` from [club_compare.py](club_compare.py). Keep these readbacks out of timing.

For moving pilot review, set `OPENRC_CLUB_PICTURES=bank_motion` or `landing_motion`. Compare `OPENRC_RT_ARM=patched_off` with `full` in separate profiles. This also saves every bank draw (ticks 0–480) and two pilot windows (1800–2036 and 2628–2864) at four ticks per draw. Play each sequence at 60 FPS at native size. Compare orientation against the trees, fin grain in the bank and wheel contact through touchdown. Keep the original PNGs for inspection. Exclude gaps between windows from playback.

Check each pair with `python3 club_compare.py --native-motion identity.json OFF_DIR FULL_DIR`. Supply the circuit identity from the private export, including the executable and native DLL digests. Each flight folder needs the checked runner’s child directory with `report.json` and `engine.log`, plus `result.json`, `flight.orfl` and the numbered PNGs. The checker verifies the two independent recordings against each other before review. It does not score visual quality or timing.

**Locate a long wait with tracing Off.** In a new private export use the live arguments above with `OPENRC_RT_ARM=patched_off`, `OPENRC_CLUB_PHASES=1`, `--max-fps 120`, `--warmup=10` and `--t=10`. Keep other diagnostics off. Run `liveoff/` with `--disable-vsync`, then `sync_off/` without that flag. Retain the build receipt, frame reports and checked logs. Read these two flights alone with `python3 -B club_sustained_cost.py <root> --wait-control`. Unset `OPENRC_CLUB_PHASES` for normal measurements.

Compare the [main-loop phases](../../../../tools/godtest/frame_phases.py) between runs. Each drawn interval must reconcile exactly to wall time on the main render thread. If all frames stall, compare phase medians across runs. The slow-frame excess is relative to the same run. A long `render` phase directs the next trace to rendering and presentation. A long `between` phase includes the limiter, events and sync. Neither isolates a specific wait or proves display cadence. Exclude these instrumented runs from the performance decision.

### Profile the Club circuit

Use the [private circuit export](#sustained-native-circuit) on one idle Windows host. Keep the same binary, full assets, native DLL, settings and checked command. To avoid exhausting GPU timestamp slots during startup, put this `override.cfg` beside a disposable **diagnostic copy only** and retain the file with the measurements.

```ini
[debug]
settings/profiler/max_timestamp_query_elements=2048
```

Add `--gpu-profile` just before `--max-fps`. Set the cap, `OPENRC_RT_ARM` and `OPENRC_CLUB_PASSES` for each fresh process in this order. Put each checked log and `result.json` under its named folder.

| Folder | Cap | RT arm | Passes | Sun / ambient / glossy |
| --- | ---: | --- | --- | --- |
| `normal_full` | 60 | full | full | 16 / 4 / 1 |
| `normal_off` | 60 | patched_off | off | 0 / 0 / 0 |
| `fast_full` | 240 | full | full | 16 / 4 / 1 |
| `fast_off` | 240 | patched_off | off | 0 / 0 / 0 |
| `fast_sun` | 240 | full | one_sun | 1 / 4 / 1 |
| `fast_ambient` | 240 | full | no_ambient | 16 / 0 / 1 |
| `fast_gloss` | 240 | full | no_gloss | 16 / 4 / 0 |
| `fast_again` | 240 | full | full | 16 / 4 / 1 |

Keep the same eight-column `gpu.csv` per flight. For this short burst request a 25 ms polling period. Run `python3 -B club_pass_cost.py <root> --clock-offset-minutes -300` for UTC−05:00. The [reader](club_pass_cost.py) checks all 3,601 tagged draws against the same input, state and pose hashes. Inspect the median paired changes before, during and after the burst. Compare each variant with both fast Full flights and check repeat variation before attributing a difference to one term.

- The five GPU intervals cover the root viewport exactly. The boundaries are viewport start, `Render 3D Scene`, the pre-opaque callback, `Render Opaque Pass`, the post-opaque callback and viewport end. These groups cover scene work through culling, preparation and depth, pre-opaque work including shadow maps, opaque shading through any resolve before the callback, then the remaining passes.
- Full must also report `OpenRC Ray-Traced Caster Scene` inside the first interval. Its time through culling includes more than the TLAS build. Never add it to the total. The CPU field `shadow_update_us` wraps the projected cue, separate from the RT controller’s pre-draw submission.
- The fast replay submits the same poses at a higher cap to check clock sensitivity. Its wall time can be shorter than 60 s. The one-sun flight retains one solar ray and can also change lamp sampling. Check the light counts at both endpoints. These observations cannot rule out lamps between them. Keep every instrumented run out of preset decisions. Clear `OPENRC_CLUB_PASSES` and remove `--gpu-profile` before timing the ordinary circuit.

**Solar trial.** In a private engine tree with the regular patches through 0023, apply [the trial](diagnostics/c2-sun-shadow.patch) after checking it with `git apply --check`. Rebuild the editor and template as a separate research pair. Keep the verified package and regular patch list untouched. Use [the ownership fixture](../e4_ownership_probe.gd) with scene queries, 16 samples and 4× MSAA. Compare all five PNGs with the control, then check bank and landing on both builds. Require an uninstrumented Full-to-Full improvement above repeat variation before proposing adoption. [Current evidence](../../../../docs/research/ray-tracing/2026-12-27-audit.md#skip-fully-shadowed-sun-queries)

### Windows desktop observation

Run this short check **separately** on an unlocked, unobstructed primary display at 60 Hz or faster. On NVIDIA, check `nvidia-smi --query-gpu=display_attached,display_active --format=csv` before and during the flight. An [attached display](https://docs.nvidia.com/deploy/nvidia-smi/index.html) can have an inactive display engine. If it stays inactive, defer the display check and keep the GPU measurements separate.

Build [the reader](club_desktop.cpp) with Windows x64 MinGW in the private test directory.

```sh
g++ -std=c++17 -O2 -Wall -Wextra -static -D_WIN32_WINNT=0x0A00 -o club_desktop.exe club_desktop.cpp -ld3d11 -ldxgi -ldxguid -luser32
```

1. Use the [private circuit](#sustained-native-circuit) with `OPENRC_CLUB_DESKTOP=1`, VSync off, a 120 FPS cap, `--warmup=10 --t=15` and the live frame file. Keep phase timing off. Retain `identity.json` and the checked logs. Repeat for Full and Off.
2. In the same managed desktop attempt start `club_desktop.exe <game-pid>` during warm-up without taking focus. Bind the PID to the checked child executable. On scaled displays use a per-monitor DPI-aware launcher. Verify the physical client rectangle and foreground PID during warm-up. Save stdout as `desktop.csv`, stderr separately and the PID and exit code as `observer.json` (keys `pid` and `exit`) under each live arm. The Windows reader copies just one row of the foreground client's binary marker to the CPU. It saves no images.
3. Run `python3 -B club_sustained_cost.py <root> --desktop livefull`, then repeat with `liveoff`. The reader checks the draw sequence, PID, checked capture tag and at least 14 seconds of coverage. Time only changes of draw number using [DXGI desktop update timestamps](https://learn.microsoft.com/en-us/windows/win32/api/dxgi1_2/ns-dxgi1_2-dxgi_outdupl_frame_info). Report repeated images, unseen draw numbers between the endpoints and accumulated updates separately. Missed updates make the exact count of skipped draws uncertain. The final draw number must not exceed the logged marker count, even at shutdown. The recorder hides the marker when the timed sample ends. This measures desktop composition. It cannot establish physical scan-out or qualify performance with observation disabled.

**Measure allocations and presentation in the same short check.** Build [club_vulkan.cpp](club_vulkan.cpp) in a private directory with the pinned engine’s Vulkan headers. Use an absolute output path. Keep the DLL, manifest and CSV files out of all player distributions.

```sh
g++ -std=c++17 -O2 -Wall -Wextra -static -shared -I"$GODOT_SOURCE/thirdparty/vulkan/include" -o club_vulkan.dll club_vulkan.cpp
```

Put this [explicit layer manifest](https://github.com/KhronosGroup/Vulkan-Loader/blob/main/docs/LoaderLayerInterface.md) beside the DLL in a directory containing no other manifests. Substitute the absolute DLL path.

```json
{"file_format_version":"1.2.0","layer":{"name":"VK_LAYER_OPENRC_club","type":"GLOBAL","library_path":"D:/absolute/path/club_vulkan.dll","api_version":"1.3.0","implementation_version":"1","description":"OpenRC private diagnostics"}}
```

- Set `VK_LAYER_PATH` to that directory, `VK_INSTANCE_LAYERS=VK_LAYER_OPENRC_club` and `OPENRC_CLUB_VK_LOG` to a new absolute `vulkan.csv` beside each `desktop.csv` in the child environment only. No registry changes. Use the checked command `python.exe -B <absolute path to club_standard.py> <benchmark.exe> <desktop arguments>` in each arm. The [launcher](club_standard.py) uses the [existing standard-user helper](../../../../tools/graphics/raytracing/standard_editor.py) so the loader can see the private layer under an elevated queue worker. Observe the game PID, one level below Python.
- The desktop reader requires the same PID and clock for the two streams. It checks the entire allocation history and reports [device-local Vulkan allocation](https://docs.vulkan.org/refpages/latest/refpages/source/VkMemoryAllocateInfo.html) peaks from device creation through teardown. Include allocator blocks, exclude internal driver allocations and report OS residency samples separately. Subtract Off peak from Full peak and compare with +256 MiB.
- Read present calls over the observed marker interval and desktop changes separately. The number of present starts must match the last minus first draw ID within two calls, allowing one boundary draw at each end. Include missed IDs, repeated images and coalesced updates. Presentation requests alone cannot identify which images reached the display. A missing trace, failed call, incomplete lifetime or swapchain transition in the window invalidates the corresponding Vulkan measurement. New traces number every present and check the count at teardown. Older traces without those fields can report submission intervals only.
- For a [presentation timing](https://docs.vulkan.org/refpages/latest/refpages/source/VK_EXT_present_timing.html) run, first verify that the active Win32 surface advertises present ID 2 and the first-pixel-out stage, and that the device supports calibrated timestamps and present timing. Set `OPENRC_CLUB_PIXEL_OUT=1` in the diagnostic child only. Use the unmodified 0023 presentation path without another timing or ID provider. The layer requests timestamps without scheduling presents. Compare one ordered, complete report per present ID in the desktop window. [First pixel out](https://docs.vulkan.org/refpages/latest/refpages/source/VkPresentStageFlagBitsEXT.html) measures delivery to display hardware. It cannot establish when the panel emitted light. A missing or zero timestamp leaves the drop count unresolved. Distinct present IDs can also carry identical nonzero times. Reject those intervals, record the count and retain the trace even when every desktop marker appeared.

If no marker is observed, distinguish incorrect foreground ownership, zero DXGI image updates and an unreadable marker. A positive focus flag in Godot alone is insufficient. Unset `OPENRC_CLUB_DESKTOP` and exit the observer before timing pairs.

## Flight comparisons

On the [realism editor](../../../../tools/graphics/raytracing/README.md#optional-realism-experiments) with both scene queries and the surface table available at startup, use `--rt=full --rt_quality=high --rt_realism=combined` after Godot's argument separator. Use the same command without `--rt_realism` for the existing Full control. Keep the same field, camera and light state.

| Arm | Numeric flags | Reach | Contribution |
| --- | ---: | ---: | --- |
| `lit` | 200 | 2.5 m | Near field, lit hits and secondary shadows |
| `diffuse` | 1736 | 2.5 m | Lit hits with filtered diffuse replacement |
| `lake` | 3190984 | 100 m | Lit hits with textured GGX response and traced water |
| `combined` | 3389128 | 100 m | Lake plus filtered diffuse, spatial stratified sun and supported N1 apertures |
| `balanced` | 3389128 | 100 m | Combined with four sun, three ambient and one specular ray. [Flight sequence](../../../../docs/research/ray-tracing/VQ-RTL-V1d/README.md#continuous-frames-and-camera-cut) |
| `reduced` | 3389128 | 100 m | Combined with four sun, one ambient and one specular ray. Diagnostic only. |

The names apply only to explicit Full requests with the engine caster scene. Individual field, range and aperture arguments win. Supplying `--rt_debug_flags` bypasses the named arm entirely. Renderer flags are installed after the controller claims the world and restored when it releases the claim. [Integrated Club evidence and limitations](../../../../docs/research/ray-tracing/VQ-RTL-L4/README.md#combined-flight-comparison)

## Windows Club and fin run

Use the same [private checkout, bulk drive and exclusive queue](#windows-wing-and-coverage-run) as the wing run. Build the [regular editor](../../../../tools/graphics/raytracing/README.md#build-on-windows) in its own directory through patch 0023 with `RT_REALISM` unset and `-Extra "vulkan=yes module_openrc_fireflies_enabled=no"`. Add the compiler options for that host. Keep the original build log with its final editor digest. The worker needs Pillow and `nvidia-smi`. The desktop opens several 1080p windows.

```powershell
$env:OPENRC_TELEMETRY_DISABLE = '1'
$env:OPENRC_TESTQUEUE_OWNER = 'rt-club'
python -B tools/graphics/raytracing/windows_wing.py D:\OpenRC\scratch\rt-regular --club
```

Inspect `rt-club/checks.json`, the checked logs and the comparison files under the owned attempt. Allow two hours of execution after snapshot preparation. The [runner](../../../../tools/graphics/raytracing/windows_club.py) verifies the regular build, runs F2 and imports the project once. It uses the registered official editor for Off and Aircraft shadows and the regular editor for Off and Full. Each arm uses its own display file.

- **F.1** uses the [held factory Stik](fin_noise_probe.gd) at noon, 4 m from the camera. Saved High is the control. Keep the sun at 16 rays and test zero ambient, zero specular, both zero, eight ambient or two specular. Restore High and require identical PNGs for each of the three ray patterns. Inspect the fin and the black cross at native resolution. Run `python -B fin_noise.py PATH/TO/rt-club/fin` to reproduce `metrics.json`. Verify the mask still falls inside the fin if the model or framing changes.
- The [reader](fin_noise.py) takes each pixel's largest RGB channel range across patterns 0, 7 and 19 inside a fixed polygon. It reports the mean and nearest-rank p95 in 8-bit display codes, the count above eight and the mean grayscale value. Fixed paint detail cancels. These are sensitivity checks across chosen patterns. A stationary capture does not measure shimmer in motion or absolute lighting error.
- Use the zero-ray arms only to locate the source. For this trial, follow up on a higher count if both mean and p95 fall by at least a quarter, mean grayscale shifts by at most two codes and the cross stays crisp. Check the result in motion and measure the cost before changing a preset.
- **B.1** records [three sparse comparisons](#club-flight-comparison) in `pilot`, `chase` and `closeup`. Review each `comparison.txt` and the matching PNGs. Use the separate sequence recipe for blind clips.
- **C.2** replays the matched pilot tape without PNGs for [short GPU timing](#moving-club-gpu-timing). Inspect `timing/cost.json` and each `gpu.csv`. These flights use the GDScript reference backend.

To repeat C.2 alone, replace `--club` with `--club-timing`. This fixed partition runs F2, import and all four pilot controls before the two timed arms. It skips the fin, chase and close-up captures. Require a successful pilot comparison and a complete timing pair from the same attempt. The output directory is still `rt-club`. The peak temperature retains fractional readings from `nvidia-smi`.

### Four-ray ambient comparison

Use the regular editor for both runs. Apply [the isolated trial](diagnostics/ambient-quad.patch) only to the second source copy after the surface receiver correction. Keep the rest of the build and project identical. The trial rotates four shared spirals by quarter turns. Each pixel keeps its four radial strata. Unshared pixels, other sample counts, the sun and glossy rays keep their original patterns. The [filtered diffuse experiment](l6a-quad-azimuth.patch) uses a different signal.

Run the [same held Stik](fin_noise_probe.gd) in two fresh output directories. Keep the guarded receipt in each capture folder. For Windows keep the checked launch report and log under it and the editor hash in `engine.json` in its parent directory. From this directory run `python3 -B fin_noise.py CONTROL --four-ray-trial TRIAL`. The reader checks both sets of 21 PNGs, matches device, lighting, pose and instance counts, then requires identical no-ambient, sun-only and eight-ambient frames. Apply the [F.1 screen](#windows-club-and-fin-run) to the saved High row. Require a drop of at least 25% in both mean and p95 range, a mean grayscale shift of at most two codes and an intact cross. Inspect the fin and marking at native size. A quieter static patch alone cannot justify a preset change.

If it passes, compare the [moving windows](#moving-ambient-and-wing-comparison) with the same fill. Preserve the wing marking at ticks 156/160/164 and the grass shadow at 420/480. Inspect the fin at 120 and 2400, linkage at 320, wing against trees at 1920 and wheel contact at 2748. Repeat the [sustained circuit](#sustained-native-circuit) before adopting a change.

### Eight ambient rays in motion

For D.1 and F.1, use the regular editor with the [Green bank](#green-low-sun-bank) and [Club approach](#moving-ambient-and-wing-comparison). Use separate directories and a fresh Off tape for each view. Keep the same seed, weather, 1920×1080 viewport, 4× MSAA and flat fill. Set `OPENRC_RT_DIRECTIONAL_FILL=0`. For each view run only these three `OPENRC_RT_LIGHT_TRIAL` values with [the recorder](club_flight_probe.gd). Omit timing and held diagnostics.

| Directory and trial | `OPENRC_RT_ARM` | Tape and expected result |
| --- | --- | --- |
| `flat_off` | `patched_off` | Unset `OPENRC_RT_TAPE`. Record `flat_off/flight.orfl` with no tracing. |
| `flat_high` | `full` | Set `OPENRC_RT_TAPE` to that absolute path. Confirm saved High and 16/4/1 on every draw. |
| `flat_ambient8` | `full` | Replay the same tape. Leave the saved High profile alone. The recorder changes only the controller's ambient count to eight. |

In each view run `python3 -B path/to/club_compare.py --ambient8 flat_off flat_high flat_ambient8`. Keep all 14 Green and 51 Club PNGs per trial. The [reader](club_compare.py) requires matching tapes, poses, lighting, Full coverage and control settings. Inspect the same windows as the four-ray trial. A quieter close-up with unchanged pilot readability supports a close-view trial only. Keep High unchanged until a visible improvement and sustained cost are both confirmed.

### Pilot bank isolation

Use the regular editor in an exclusive checked Windows job with the [pilot recorder](pilot_bank_probe.gd) as the script. The `--club-light` launcher runs a different recorder. Set `OPENRC_GRAPHICS_PROFILE=high`, `OPENRC_CLUB_PITS_SEED=VQ-RTL`, `OPENRC_NATURAL_LIGHT=on`, `OPENRC_RT_APPROACH=1` and `OPENRC_RT_DIRECTIONAL_FILL=0`. Use Vulkan Forward+ at 1920×1080 with 4× MSAA. Leave timing and research flags unset.

1. Under a fresh root create `factory-constant`, `factory-large`, `silver_ace-constant` and `silver_ace-large`. Set `OPENRC_BANK_ZOOM` to the suffix, either `constant` or `large`. In each run `flat_off` and then `flat_high` using the arm, trial and tape values [above](#eight-ambient-rays-in-motion).
2. Pass `--out=ARM_DIR/result.json` followed by [windows_club.APPROACH](../../../../tools/graphics/raytracing/windows_club.py) and `--view=pilot`. The approach expands to `--capture --t=0 --aircraft=jensen-das-ugly-stik-60 --physics-backend=gdscript_reference --weather=calm --engine_shadows --time-of-day=12:00 --rt=settings`. Add `--livery=silver_ace` only for Silver Ace.
3. Require `windows_club.MARKER`. Save `windows_club.receipt(folder, editor, script, timing=False)` as `receipt.json` in the arm directory. Keep the checked runner subdirectory with `report.json` and `engine.log`. The reader matches the capture ID and script path to the checked launch.

Run `python3 -B path/to/pilot_bank.py ROOT` with NumPy and Pillow. Inspect the 17 original 160×96 tiles per layer in order at native size. Each pose holds the sun and simulation while drawing the field alone, aircraft over sky and empty sky, then restores the normal view. Compare the full frames at 1888, 1920 and 1952 and recheck the close view at 2400 and touchdown at 2748. Never time these flights.

The [reader](pilot_bank.py) takes the larger of the two background differences per pixel to include a pale tip that disappears against the sky. The mask needs a change above 12 codes in any RGB channel. It counts pixels above 32 against each backdrop, including separate counts for red (R at least 32 above G and B over sky) and the rightmost fifth of the projected span. That fifth contains the upper tip only in this bank. Check the restored background and aircraft lighting before interpreting counts. [Results](../../../../docs/research/ray-tracing/2026-12-27-audit.md#bank-size-and-background)

### Shadow review

For B.2–B.4 replace `--club` with `--club-shadows`. The same F2, import and four-way approach checks run for chase and pilot. The chase Aircraft arm saves a Full request on the official editor and requires the fallback note. Pilot requests Aircraft directly. Check the memory breakdown, both drives and the hub on raster, then inspect `rt-club/chase/comparison.txt`. These readbacks and extra draws exclude timing.

- At tick 2400 the [held draws](club_shadow_review.gd) isolate the effect of removing ambient or glossy visibility or both. Compare `no_gloss` with `raster_sun` for the sun handoff with ambient intact. Compare `half_ambient` with High for a strength trial. Each setting lasts four draws. At 2400 and 2744, compare the bounds shortcut disabled with restored High. Require the restored PNG to match the next ordinary High draw byte for byte.
- The [reader](club_shadow_review.py) also compares the first and restored High images. Require identical RGB throughout the low-pass shadow and grass references at 2400 and the contact area at 2744. Elsewhere report the count of changed pixels and reject drift larger than one display code. Confirm the fixed sample patches are still on grass before interpreting the linearized luminance.
- For the [blind comparison](#club-flight-comparison), run `club_compare.py` with the four pilot directories in the usual order and append `--blind` with a new directory. Each lossless 60 Hz clip cuts once after frame 59. The first second shows ticks 1800–2036, the second 2628–2864. Bank is frame 30 and wheel support changes from frame 89 to 90, counting from zero. Record orientation, contact and any shimmer separately. Withhold the controls and key as above.

### Moving ambient and wing comparison

For B.4 and D.1 use `--club-light` in the [regular Windows command](#windows-club-and-fin-run). Keep the same regular editor through 0023 for all six launches. Each group uses its own Off control with the same environment. The first Off run records one input log. All five replays must match every accepted sample and camera pose.

| Shared lighting | Off | Full High | Full with half ambient visibility strength |
| --- | --- | --- | --- |
| Regular flat fill | `flat_off` | `flat_high` | `flat_half` |
| Sky and field fill | `directional_off` | `directional_high` | `directional_half` |

From `rt-club/light` run `python -B PATH/TO/club_compare.py --light flat_off flat_high flat_half directional_off directional_high directional_half`. Check the exit status and the actual PNGs. A changed digest alone says nothing about readability. Compare within a row for the traced contribution and across rows for shared lighting. The [recorder](club_flight_probe.gd) overrides only the two half-strength runs after High submits. Check 16/4/1 rays, 5 m ambient reach, fixed exposure, sun and settled ownership across all 841 draws.

Review the 17 consecutive frames around each cue at native size, four simulation ticks apart. Use pilot view for the bank at 1920 and wheel contact at 2744 → 2748. The cut to close-up at 2100 and back at 2544 isolates the shaded fin and markings around 2400. Keep orientation, contact and moving grain separate. Retain High on a tie. Readbacks exclude performance conclusions. Use a separate paired run with the winning settings before promotion.

**Time the same ambient change.** Use `--club-ambient` instead of `--club-light` on the idle Windows host. The regular editor runs only the flat row in launch order. Off records a fresh tape. Both Full runs replay it in pilot view. Each has at least 10 s of warm-up, then 841 tagged draws over 14 s with VSync disabled, a 60 FPS cap and no image capture. The half override stays connected through warm-up and submission. Check `rt-club/ambient/cost.json` or run `python -B PATH/TO/club_cost.py --ambient flat_off flat_high flat_half` in that directory. Read p95 of per-tick differences against Off and against High. This short comparison cannot qualify a preset under the [cost protocol](../../../../docs/plans/optional-ray-tracing.md#7-verification).

**Share one import on a free Windows host.** Use `--club-light-cost` for the same six image runs followed by the three `--club-ambient` timings. This saves a second checkout and asset import on the bulk drive. Reserve an idle machine for the whole comparison. Keep other builds, captures and file transfers off the host until the attempt finishes. Timing runs only after all six visual flights and their reader pass. It records a new Off tape with separate profiles and no screenshots. Read both `rt-club/light/comparison.txt` and `rt-club/ambient/cost.json`. A reader pass does not establish pilot preference.

### Green low-sun bank

**Windows.** Use `--club-bank` in place of `--club` in the [regular Windows command](#windows-club-and-fin-run). This runs import, F2, six moving flights and the held replay. Read `rt-club/green/comparison.txt` and the original PNGs under each arm. A passing comparison confirms the inputs, poses and isolation. Inspect the actual images for quality.

**Linux.** Use the [Club setup](#club-flight-comparison) in an isolated imported checkout with a regular patched editor, fresh absolute `RUN` and private profile. Run from the repository root. Use one editor throughout. The earlier Linux series through 0018 supports this daylight diagnostic with unknown memory. Verify the correction on the regular Windows build through 0023.

```bash
set -eu
D="$PWD/research/performance/raytracing/realism"
mkdir -m 700 "$RUN"
export OPENRC_TELEMETRY_DISABLE=1 OPENRC_NATURAL_LIGHT=on OPENRC_GRAPHICS_PROFILE=high OPENRC_CLUB_PITS_SEED=VQ-RTL
export RT_RESOLUTION=1920x1080 RT_TIMEOUT_S=480
export RT_USER_ARGS="--capture --t=0 --aircraft=jensen-das-ugly-stik-60 --physics-backend=gdscript_reference --weather=calm --engine_shadows --time-of-day=08:00 --rt=settings --view=closeup --landscape=green_paradise --alt=4"
unset OPENRC_RT_APPROACH OPENRC_RT_TIMING OPENRC_RT_TAPE OPENRC_RT_SEQUENCE OPENRC_RT_CUT OPENRC_RT_SHADOW_REVIEW OPENRC_RT_BANK_TERMS
trials=(flat_off flat_high flat_half directional_off directional_high directional_half)
for name in "${trials[@]}" held; do
    export OPENRC_RT_ARM=full OPENRC_RT_DIRECTIONAL_FILL=0 OPENRC_RT_LIGHT_TRIAL=$name
    if [[ $name == *_off ]]; then export OPENRC_RT_ARM=patched_off; fi
    if [[ $name == directional_* ]]; then export OPENRC_RT_DIRECTIONAL_FILL=1; fi
    if [[ $name == held ]]; then export OPENRC_RT_LIGHT_TRIAL=flat_high OPENRC_RT_BANK_TERMS=1; fi
    XDG_DATA_HOME="$RUN/$name-data" XDG_CONFIG_HOME="$RUN/$name-config" \
        bash "$D/../run_gpu_fixture.sh" "$PATCHED" "$PWD/app" "$D/club_flight_probe.gd" "$RUN/$name" --single-window --max-fps 60
    export OPENRC_RT_TAPE="$RUN/flat_off/flight.orfl"
done
(cd "$RUN" && python3 -B "$D/club_compare.py" --light --bank-terms held "${trials[@]}")
```

The Stik starts at 4 m. The recorder adds a roll and reversal to the solved trim. Reject wheel contact. Compare the fin at 120, wing underside and gear at 156/160/164, backlighting at 280–360 and the long ground shadow at 420/480. The shared camera enters orbit at 128 and changes angle at 132, 260 and 376. Require 481 matching states per replay and 121 identical poses across all six flights. Green has a grass receiver and no field caster.

The optional seventh run freezes tick 160 for [lighting isolation](club_shadow_review.gd). Require all 14 ordinary PNGs to match flat High and check the eight extra images, including High before and after. Compare `160_no_ambient.png`, `160_no_gloss.png` and `160_sun_only.png` before changing either term. Omit `held` from the loop and `--bank-terms held` from the reader for motion only.

**0022 visual check.** Compare the red wing behind the silver leg and the white marking across all three bank views. At 160 the reader prints mean underside RGB and the standard deviation of grayscale on the upper white panel for each held term. Use [the measured patches and controls](../../../../docs/research/ray-tracing/2026-12-27-audit.md#surface-receiver-correction) as references. Investigate a new dark stripe or lost markings even if the controls match. Some contact shading should remain at the root. Check the fin and the linkage separately for grain. Keep the long grass shadow crisp enough to distinguish wing, tail and gear.

## Windows wing and coverage run

On an enrolled Windows desktop use the [exclusive test queue](../../../../tools/testqueue/README.md#presets) for this fixed GPU sequence. Use a private LF checkout on a [bulk drive](../../../../docs/TOOLS.md#scratch-and-caches). The app, scripts and patches must refer to the same source as the build. The checked runs use the reference physics backend for the approach. They do not qualify a package, time the GPU or enable an in-game default.

1. Build the [research editor](../../../../tools/graphics/raytracing/README.md#optional-realism-experiments) in a fresh directory with `RT_REALISM=1` and extra arguments `vulkan=yes module_openrc_fireflies_enabled=no`. Use the pinned compiler dependencies. Keep the build log with its final `editor_sha256` line. Rebuild editors made before the builder recorded that digest.
2. Use an authority with the [Windows file signature correction](../../../../tools/testqueue/snapshots.py). An older worker can misreport a change to an unchanged `.cmd` file. On DEVIL the private copy of the unused GOD TEST launcher was stored as `tools/godtest/godtest.cmd.txt` to preserve the source bytes without executable metadata. Leave the installed checkout alone. On the idle host with an unlocked desktop, run the following from that private checkout. Pass the work directory containing `build-editor.log` and `godot/bin`. Example paths use DEVIL's D drive. This opens multiple short 1080p windows.

```powershell
$env:OPENRC_TELEMETRY_DISABLE = '1'
$env:OPENRC_TESTQUEUE_OWNER = 'rt-wing'
python -B tools/graphics/raytracing/windows_wing.py D:\OpenRC\scratch\rt-research
```

3. Add `--vehicles` for a short rerun of just F2, import, the two helicopter views and the propeller transition. The [launcher](../../../../tools/graphics/raytracing/windows_wing.py) checks the pin, patch list, Vulkan options and editor hash against the completed build log before submission. It stages an archive under `.wing-editor` during submission and removes it on exit. The admitted attempt unpacks just the named executable into its private temporary directory and verifies its digest again before launch. The queue owns its snapshot. Allow up to two hours of execution for the full matrix or one for the vehicle subset, separate from queue preparation. Keep the original ticket through completion. Do not commit or publish the temporary files.
4. Inspect `rt-wing/checks.json` in the owned attempt, each checked log and the per-scene report. The F2 surface validation and app import gate the later work. The fixed set covers the directional cards, reflected blocker, layered mirror, cutouts, the [Club camera pan](#ground-contacts), aperture and strip emitters, HX-700 lights at 21:00, a Stik blade strike, two saved Maximum Stik paints, moving and fixed terrain, and the [approach variants](#wing-light-in-flight). A failed lit flight skips dependent replays. No custom arguments or additional suite settings are accepted.

The [strike check](prop_strike_probe.gd) changes the real Stik propeller from parked to blurred, broken and restored at tick zero. It inspects the two meshes on the first draw and after the next aircraft health check. Inspect the per-mesh owners independently of the aircraft cue. Require aircraft confirmation once settled. Retain a first-frame raster handoff only if it produces a visible shadow. Require exactly the intended visible blade mesh to trace once settled, neither during blur and no trace of the hidden mesh. This exercises the presentation transition independently of impact physics.

The [paint probe](live_paint_probe.gd) saves views at 20, 50, 100 and 4 m. At 4 m it substitutes a green layer in the ray-hit array only, then restores the original. The probe requires a visible change and a byte-identical restored PNG. Inspect a changed pixel against the original and repeat before attributing a difference to the layer. An unchanged image gives no evidence of visible influence. The [helicopter pair](heli_lamps_probe.gd) keeps the kit lit and switches traced local lights. Both sides set `OPENRC_RT_LIGHT_REPORT=1` and flag 1 to inspect native light IDs with the same bounds settings. The sun can be suspended at night. Check active scene submission and the actual light buffer independently of daytime shadow ownership. Both views require an active engine scene, flag 1 and identical positive TLAS instance counts. Require zero native light matches with traced lights off. The launcher also checks poses, lighting and image hashes as a pair. Inspect the beam and navigation IDs, actual buffer matches and the shadows on receivers. Preserve all controls when comparing motion or light transport.

## Wing light in flight

For [D.2 and D.5](../../../../docs/plans/optional-ray-tracing.md#64-later-tiers), use the [wing recorder](wing_light_probe.gd) with one [research editor](../../../../tools/graphics/raytracing/README.md#optional-realism-experiments) and a disposable imported app with [both startup settings](#renderer-owned-surface-table-h0). Set absolute paths in `RESEARCH`, `PROJECT` and a fresh `RUN`. Start from a clean environment on an admitted NVIDIA host. This developer comparison uses the [Club approach](#club-flight-comparison) and bypasses player admission.

```bash
set -eu
D="$PWD/research/performance/raytracing/realism"
mkdir -m 700 "$RUN"
export OPENRC_TELEMETRY_DISABLE=1 OPENRC_CLUB_PITS_SEED=VQ-RTL OPENRC_RT_SSAO=on
export RT_RESOLUTION=1920x1080 RT_TIMEOUT_S=600
export OPENRC_RT_WING_REVIEW=1 OPENRC_NATURAL_LIGHT=on OPENRC_GRAPHICS_PROFILE=high
unset OPENRC_RT_SEQUENCE
base="--capture --t=0 --aircraft=jensen-das-ugly-stik-60 --physics-backend=gdscript_reference --weather=calm --engine_shadows --time-of-day=12:00 --rt=full --rt_quality=high --view=chase"
unset OPENRC_RT_TAPE OPENRC_RT_QUAD_AZIMUTH
for arm in lit raw filtered three rotated fallback; do
    case "$arm" in
        lit) options="--rt_realism=lit" ;;
        raw) options="--rt_debug_flags=712 --rt_field=on" ;;
        filtered|fallback) options="--rt_realism=diffuse" ;;
        three|rotated) options="--rt_realism=diffuse --rt_samples=4 --rt_ambient=3" ;;
    esac
    case "$arm" in
        rotated|fallback) export OPENRC_RT_QUAD_AZIMUTH=1 ;;
        *) unset OPENRC_RT_QUAD_AZIMUTH ;;
    esac
    OPENRC_RT_ARM=$arm RT_USER_ARGS="$base $options" bash "$D/../run_gpu_fixture.sh" \
        "$RESEARCH" "$PROJECT" "$D/wing_light_probe.gd" "$RUN/$arm" --single-window --max-fps 60
    test -s "$RUN/$arm/result.json"
    export OPENRC_RT_TAPE="$RUN/lit/flight.orfl"
done
```

Review the bank at tick 1920, low pass at 2400, touchdown at 2748 and rollout at 2880. The chase camera looks down at the aircraft. With `OPENRC_RT_WING_REVIEW=1` each launch writes the following:

- Four full chase PNGs and 17 consecutive native crops per window centred on 1920, 2400 and 2880. The 640 × 464 crop starts at (640, 392). Compare each centre with its full image. Check moving struts, grain, silhouettes and trails at 60 Hz.
- Two held views at tick 2436, after the low-pass window. Inspect `underside.png` for wing colour and occlusion and `porch.png` for post noise, rail continuity and light leaks. The recorder restores the chase camera after these extra draws. Leave the switch unset for the original sparse pass or use `OPENRC_RT_SEQUENCE=1` without the review switch for a continuous full-frame sequence.

Compare lit (200), raw diffuse (712) and filtered diffuse (1736) at 16/4/1. [L2](l2-diffuse.patch) retains ambient visibility and adds a separate diffuse gather on eligible receivers. Keep the 2.5 m glossy reach, 5 m ambient reach and near field. Compare three versus rotated at 4/3/1 to isolate [interleaving](#three-ray-azimuths). Compare filtered versus fallback at 16/4/1. The shader requires exactly three diffuse rays for interleaving, so the four-ray pair should look the same. If hashes differ, replay fallback then filtered into fresh directories using the same lit tape. Compare the number and location of changed pixels with repeats of each setting before attributing an effect to the switch.

Repeat with a new `RUN`, `OPENRC_RT_SSAO=off` and just `lit filtered` in the loop. Record a fresh lit tape for that pair. Check the same poses and lighting across both SSAO settings. Keep [terrain crossing](#horizon-crossing) separate.

Check the runner receipt, log and `result.json` for every arm. Replays require the lit log, matching poses and lighting, a current surface publication and matching instance counts on all 841 draws. A `lit_partial` draw includes packed fallback spans. Inspect `lit_instances` against `tlas_instances`. The counts describe available spans. They cannot prove which pixels sampled them or whether an eligible shader branch ran. Readbacks exclude timing claims. The [headless test](test_wing_light.gd) exercises the status and pairing checks with synthetic data through the [checked runner](../../../../docs/tools/shared.md#one-godot-script).

## Maximum trial

On the complete research editor with scene queries and surface tables available, set `OPENRC_RT_MAXIMUM=1` before launch. Select Full and **Maximum (experimental)** in the ray-tracing settings, save and start a flight. To use the saved route on a direct launch pass `--rt=settings`. For the developer comparison use `--rt=full --rt_quality=maximum`. Explicit realism arms and numeric flags keep priority.

This trial uses the combined lighting path with High's ray counts. Without the switch, the research features or Full, the saved choice uses High's profile. Restore returns to High. Existing settings and Scene lights are independent. [Windows verification](../../../../docs/research/ray-tracing/VQ-RTL-D7/README.md)

## Secondary clearcoat

[The H3 extension](h3-secondary-coat.patch) adds 536870912 to the scalar-response flags to enable one constant coat at an eligible opaque hit. Run [the coat fixture](h3_coat_probe.gd) like the scalar-response comparison. Keep its parent fixtures in the project. [Results and fallbacks](../../../../docs/research/ray-tracing/VQ-RTL-H3/README.md#secondary-clearcoat)

The [geometry guard](v1-geometry-validation.patch) runs before BLAS creation. On this lane only, run F2 with `--strict-geometry` and Khronos synchronization validation. Omit `--surface-validation` to exercise invalid descriptors. Check [the full control](../../../../docs/research/ray-tracing/VQ-RTL-V1e/README.md#invalid-geometry) separately from the assertion count.

## Strip emitters

Apply [N3](n3-strip-emitters.patch) through the series. Use the N1 project with [the strip probe](n3_strip_probe.gd) and its N1 parent. Run both at 1920×1080 with a fresh `--out=<dir>` per script. The sixth argument of `openrc_rt_set_light_sources` optionally supplies a world-space half-axis per ID. Two float32 words encode the sample count, millimetre extent, quarter-millimetre stop and 12-bit octahedral coordinates. Zero axes preserve discs. Earlier callers retain their three- and five-argument forms.

For a flight trial add `--rt_strips=on` to `--rt=full --rt_realism=combined` on a fitted Neon RGB installation. Explicit `--rt_apertures=off` wins. The line only changes visibility and withdraws the base highlight in proportion to reflected tape coverage. See [measurements and limits](../../../../docs/research/ray-tracing/VQ-RTL-N3/README.md).

## Ground contacts

The current High profile disables engine contact shadows. Run the [S2 pan](s2_motion_probe.gd) through the [Windows queue](#windows-wing-and-coverage-run) or a checked renderer with the same arguments and seed. The current test uses combined Full at 09:00 and 4× MSAA. It freezes simulation time, rotates the pilot camera through six degrees in half-degree steps, then returns. Inspect both ends and the midpoint at native resolution for missing or popping people, foliage and wheel shadows.

Require the same camera and instance count on return. Check PNG hashes against all 25 records. Inspect any `changed_on_return` pairs at the edges and around moving silhouettes before judging stability. A repeatable held scene does not establish correct wind response. The [older stock and ground-only comparison](../../../../docs/research/ray-tracing/VQ-RTL-S2/README.md) requires its original build and contact preset.

### Wind and cutouts

For [E.1](../../../../docs/plans/optional-ray-tracing.md#phase-e--extend-coverage) keep the frozen control separate. Run [the wind recorder](s2_wind_probe.gd) on the same research editor, imported Club app and host as the frozen pan. Use the [wing comparison setup](#wing-light-in-flight) for startup settings, seed, native resolution, telemetry and graphics profile. On Windows use exclusive admission. The fixed Windows wing sequence above runs only the frozen pan.

Set `OPENRC_RT_PAN` to each row in order. Use fresh processes and output directories. Leave `OPENRC_RT_PAN_SOURCE` unset for fixed. For both trials set it to the absolute path of that pass's fixed `result.json`. Use these user arguments in addition to `--out=<fresh-directory>/result.json` and the row's `--rt_debug_flags=<integer>`.

```text
--capture --t=1.5 --aircraft=jensen-das-ugly-stik-60 --start=runway --physics-backend=gdscript_reference --weather=steady --engine_shadows --time-of-day=09:00 --look_az=0 --look_el=-14 --look_alt=1.65 --rt=full --rt_quality=high --rt_field=on --rt_apertures=on --rt_specular_range=100
```

| Arm | Flags | Purpose |
| --- | ---: | --- |
| `fixed` | 3389128 | Combined S2 with explicit field, apertures and glossy reach |
| `scissor` | 11777736 | Add [alpha scissor](#alpha-scissor) with the same allocation |
| `reserved` | 28554952 | Add [solid-marked cutouts](#solid-marked-cutouts) and their reservation |

Leave `OPENRC_RT_PAN_EDGE` unset for the first set. Require 125 draws per arm. Repeat all three with `OPENRC_RT_PAN_EDGE=1` and a new fixed control for 25 draws each. The extra four degrees carry the east fence off screen. Inspect the remaining shadow and the return.

Each pan advances four 240 Hz ticks per draw. Compare draws 0, 12 and 24 at full resolution. For playback crop those three to match the other 22 native 960 × 720 images, starting at (960, 180) for pilot and edge or (480, 180) elsewhere. Compare gaps, trunks, grass, moving people, distant brightness and wheel contact on the outward and return passes. Compare hashes across settings. Wind advances on return, so identical return images are only required for frozen controls.

Reject mismatched states, poses, lighting, wheels or instance counts. Check the generation, lit and textured instances, map count and overflow in `result.json`. Confirm threshold, mip and fallback behavior on the separate [H5 fixtures](#alpha-scissor). The reservation changes material coverage as well as cutout access. Do not credit its whole image difference to alpha testing. [Windows comparison and measurements](../../../../docs/research/ray-tracing/2026-12-27-audit.md#field-coverage-in-wind).

### L7 secondary irradiance

Run [L7](l7_bounce_probe.gd) as for L6a with [the bounce functions](l7_bounce.glslinc)
and [the L5 volume](l5a_volume.glslinc) in the same directory. It uses a fixed
white sky, an invisible lower blocker and a horizontal ceiling. See the
[matched controls](../../../../docs/research/ray-tracing/VQ-RTL-L7/README.md).

### H4b terrain materials

For [the terrain probe](h4b_terrain_probe.gd) stage the L1 and L2 scripts
and the R0b base under their existing relative paths in a full app.
Use `OPENRC_RT_TERRAIN=clipmap`, the realism lane with surface publication
and the L2 launch settings. At 192, 224 and 256 m from the clipmap centre,
the sampled panel should return the full runway tint, half the difference
from rough grass and rough grass respectively. The 288 m cut must recover
the runway when the focus moves. See [the Club trial](../../../../docs/research/ray-tracing/VQ-RTL-H4b/README.md).

### Horizon crossing

Use [the crossing script](h4b_horizon_probe.gd) with `res://tests/capture_rt_pass.gd` in the imported Club app. Set `OPENRC_CLUB_PITS_SEED=VQ-RTL`, `OPENRC_RT_TERRAIN=clipmap` and `OPENRC_RT_HORIZON=off`. Use 1920×1080 at 4× MSAA, `--capture --scripted --t=1.5 --aircraft=jensen-das-ugly-stik-60 --visual_pose=level --visual_distance=5 --visual_elevation=20 --autozoom=0 --engine_shadows --time-of-day=12:00 --rt=full --rt_quality=high --rt_realism=combined` and a fresh `--out=<directory>/result.json`. Repeat with `OPENRC_RT_HORIZON=on`. The fixed scan covers 12 × 3 m centred on the 800 m seam. [Results](../../../../docs/research/ray-tracing/VQ-RTL-H4b/README.md#horizon-crossing)

For the [moving scan](../../../../docs/research/ray-tracing/VQ-RTL-H4b/README.md#moving-across-the-seam), set `OPENRC_RT_FLY_SEAM=1` in both processes. Allow 621 draws after setup. The report pairs terrain IDs with source buffer availability from the same publication. Check missing rays, hits with no stream (`unbacked`), pending builds and repeat hashes separately.

In the moving sectors-on case repeat with [the H4b edge patch](h4b-terrain-edges.patch) and `OPENRC_RT_TERRAIN_EDGES=1`. The trial limits ordinary new streams to a 15 MiB total and lets marked terrain use the full 16 MiB. Compare displaced scenery and packed fallback counts. Require all 221 paired scans to have zero missing, unbacked and unmapped hits. Each hit needs a source stream, a current atlas span and a clipmap header in the same publication. A normal stream alone cannot prove valid terrain shading. Inspect the reverse crossing for stale colour or clipping.

Keep the edge switch and sectors enabled, unset `OPENRC_RT_FLY_SEAM` and run in a fresh directory for the fixed poses. After the settled origin, compare `first_1` through `first_7` with each corresponding settled image. The first draw must have a new generation, valid spans and the expected mask before warm-up. The jump to the origin (`first_6`) must remove the far half of the grid (32,768 misses). Returning to 800 m (`first_7`) must close it immediately. A pending build fails this check. Inspect the return image for stale texture detail even if the counts pass.

#### Compare the terrain reservations

Use a single imported Club project, seed, camera and research series. Keep the 16 MiB total and 2.5 m glossy reach. Omit the paint counters. Start a new process with a fresh folder for every capture.

| Reservation | Editor | `OPENRC_RT_TERRAIN_EDGES` |
| --- | --- | --- |
| Off | Standard research | `0` |
| 1 MiB | Standard research | `1` |
| 512 KiB | Apply [this change](diagnostics/h4b-512k.patch) after the research series and rebuild | `1` |

Only `1` enables the reservation. For each row run both crossing modes with sectors on and `OPENRC_RT_CONTACT=1`, then the separate [fade fixture](#h4b-terrain-materials). The contact switch adds first-draw scans to the fixed control. Missing required spans and bindings fail the run after the probe records the whole crossing.

On the two passes (300 and 320) and settled return (7), [the footing probe](h4b_contact.gd) casts a 64 × 64 grid down through a 12 m square around the Club tower at 890 m east, 50 m north. It includes opaque and reflection-only instances (mask `0x05`). Look up each key in `contact[frame].nearest` by zero-based index in `rows`. Match the resolved material and surface against `footing.candidates`, allowing for shared materials. A hole, an unknown material or a missing unit normal on a required stream fails the contact check. With a reservation, a ground hit at the tower must also have a current terrain span and clipmap header, independently of the seam grid. Compare instance, item, surface, primitive count and packed colour before attributing a lost stream. Strides of 0, 32 and 80 mean absent, geometric edges only and edges with attributes. Instances can share a stream. Use `edge_bytes` for actual consumption.

Check height (1.25 m minus travel), count of valid geometric normals and terrain flag. Each face normal uses the same primitive's transformed source edges. These vertical rays cannot establish a particular camera ray's final shading. Inspect the matching PNG at `footing.pixel`, especially the concrete pads and ground contact. Reject visible loss even if the seam scan passes. Exclude these diagnostic readbacks from timing.

## Three-ray azimuths

With [the sampling patch](l6a-quad-azimuth.patch), set `OPENRC_RT_QUAD_AZIMUTH=1` before starting a [balanced flight](#flight-comparisons). Omit the switch for the original 4/3/1 sequence. Only filtered, fixed-frame three-ray diffuse with 4× MSAA and quad sampling allowed uses the new sequence. The four-ray combined path is unchanged.

Capture both passes over the same views. Compare with `python3 pass_flip.py --ppd 60 --balanced-pair HIGH ORIGINAL ROTATED`, using 16/4/1 for HIGH. For the Club cost tape use the same environment on Off and combined with `--rt_samples=4 --rt_ambient=3` and analyse with `viewport_cost.py --reduced --ambient 3`. [Evidence](../../../../docs/research/ray-tracing/VQ-RTL-L6a/README.md#three-ray-azimuths)

## Field sampling

[The field experiment](l6a-field-budget.patch) specializes the consolidated ground shader in a combined High run with 4× MSAA and sample frame zero. Set `OPENRC_RT_FIELD_BUDGET=sun` to test four solar samples, `both` to also test two diffuse directions, or `mask` for a coverage diagnostic. Omit it for the control. All four launches need the same editor. The green interior identifies eligible fragments and the red interior identifies rejected ground. Water, aircraft and the lake bed keep their own shaders. Coverage of a primitive cannot certify every resolved silhouette.

Use the [Club tape settings](#paired-gpu-cost) at noon and 14 m. Run the main scene under the guarded fixture runner with Vulkan validation, naming each image `stik.png` in its own output directory. Compare with `python3 field_quality.py CONTROL MASK SUN BOTH` using NumPy, Pillow and flip-evaluator 1.7. Repeat with `--lake_target=level` at 08:00, still at 1080p. Add `--lake` to the comparison to require byte-identical RGB. Keep the MSAA, exposure and tone curve unchanged. The diagnostic uses exact post-tonemap interior codes at noon and leaves blended edges unclassified.

For timing, launch both arms with the selected budget. Use `viewport_cost.py --club --field-budget sun` or `both` with three alternating pairs. This measures total viewport cost over Off. Confirm coverage in the matching camera and binary before interpreting the cost. Check a separate Full control before attributing a saving to this option.

## Live flight

Stage [the recorder](v2_live_probe.gd) as `res://realism/v2_live_probe.gd` in an isolated Club checkout. Use the research editor with the same scene query and surface table settings as [flight comparisons](#flight-comparisons). It runs the normal live clock, disables external pilot input on ready and reads the effective renderer once at the end. Set `OPENRC_CLUB_PITS_SEED=VQ-RTL` and `OPENRC_RT_QUAD_AZIMUTH=1` for both arms. Use fresh absolute report paths.

```sh
"$editor" --path "$project" --audio-driver Dummy --rendering-method forward_plus \
  --rendering-driver vulkan --windowed --resolution 1920x1080 --disable-vsync --max-fps 60 \
  --script res://realism/v2_live_probe.gd -- --warmup=30 --t=60 --frame-diagnostics \
  --aircraft=jensen-das-ugly-stik-60 --physics-backend=gdscript_reference \
  --start=airborne --alt=60 --view=chase --weather=calm --engine_shadows --time-of-day=12:00 \
  --rt_quality=high --rt=full --rt_realism=balanced --frametimes="$report"
```

Replace `--rt=full --rt_realism=balanced` with `--rt=off` for the control. For [Maximum](#maximum-trial) use its launch switch and `--rt=full --rt_quality=maximum` without a named realism arm. Inspect the terminal `V2 live` line for backend, RT state, counts and crash status. Check the report and log with [frame_diagnose.py](../../frame_diagnose.py). Keep first and repeat runs separate. [Windows results](../../../../docs/research/ray-tracing/VQ-RTL-V2/README.md#real-time-chase)

For [native Linux](../../../../docs/research/ray-tracing/VQ-RTL-V2/README.md#native-linux-chase),
use the [isolated editor](../../../native-kernel/README.md#isolated-vq-rtl-editor-on-linux) and substitute
`--physics-backend=native` in the exact argument order above. Use separate guarded runner directories with
`frames.json`, `engine.log` and `receipt.json`. Run `python3 live_cost.py OFF BALANCED BALANCED_REPEAT OFF_REPEAT`
in launch order. The main-thread reader uses two samples of `/proc/thread-self/schedstat` and records empty
endpoints when unavailable. The analysis requires complete diagnostics, distinct reports, matching identities,
the expected terminal route and counters within 5 ms of both frame ends. Compare warm pairs separately.

## Live CPU profile

For a new timing comparison set `OPENRC_RT_FLIGHT_HOST=1` consistently in every process. This gives the production [cache gate](../../../../app/render/pipeline_cache_gate.gd) its flight and pause state through a small host under the usual AppRoot name. Without the host, the standalone recorder does not defer saves. [The reader](live_cost.py) verifies both endpoints and keeps earlier reports without gate observations separate.

Stage [the E1 probe](e1_live_probe.gd) beside the [live recorder](v2_live_probe.gd) and substitute its script in the native Linux command. Append `--rt_profile=on` to the balanced arm. Use 12:00 and 21:00, then repeat the latter with `--rt_flag=native`. For exit diagnostics use `--verbose` before the separator and `--quit_trace` after it. Keep profiling separate from uninstrumented comparisons.

The `E1 counters` records contain process-frame number, timestamp and interval in microseconds, then cumulative pipeline counts in canvas, mesh, surface, draw and specialization order. Capture the first observation, changes and gaps over 25 ms. Subtract the last value before the measured start from the last one up to its end. Match long frame intervals to observations within 20 ms on either side. Counts track requests and cannot rule out ongoing worker activity. Inspect the controller ring in the final `V2 live` record.

### Shader specialization

The [E1 compiler trial](specialization/e1-vector-extract.patch) adds support for dynamic vector reads to the lane's existing re-spirv integration. It is separate from the frozen series used to qualify the native Linux editor. In a disposable source tree with the full series applied, use the same compiler options as [the Linux editor](../../../../docs/research/ray-tracing/VQ-RTL-H3/README.md#native-flight-editor). Run the control before applying this additional patch.

```sh
trial="$PWD/research/performance/raytracing/realism/specialization"
git -C "$engine_source" apply --check "$trial/e1-vector-extract.patch"
git -C "$engine_source" apply "$trial/e1-vector-extract.patch"
bash "$trial/verify.sh" "$engine_source"
```

The [small shader](specialization/extract.comp) and [test driver](specialization/specialize.cpp) require a C++17 compiler, glslangValidator 15.1.0 and SPIRV-Tools 2025.1. The test validates both specialized modules and checks whether the dynamic read and its two inputs survive only where needed. Repeat strict F2, L1, and the 5 m noon Club capture with Vulkan validation. Use a project without the optional physics kernel for the scripted comparisons. Preserve the qualified editor separately.

## Native lifecycle

Stage [the Home probe](../../loading_probe.gd) and [its RT subclass](v2_lifecycle_probe.gd) under `res://realism/` in the isolated Linux project. Use the same native editor, resolution, 60 fps cap and azimuth switch as the live flights. Set `OPENRC_RT_ARGS="--rt=full --rt_quality=high --rt_realism=balanced"` and the same Club seed. Use the guarded main-scene invocation with `--script res://realism/v2_lifecycle_probe.gd` before the user argument separator so no automatic `--out` is added.

Pass `--output=/absolute/path/to/cycles.json --cycles=21 --input=keyboard --start=airborne --dwell-ms=200`. Use a fresh path under the guarded receipt directory. Run [lifecycle.py](lifecycle.py) on that directory. It requires clean exit and cleanup, an explicit RT success record, first use and at least 20 more transitions. The inherited first-draw field includes settling. Calculate the first post-draw from the handoff time and the subclass offset. The tick in the inherited record is sampled after settling.

## Sequence quality

Use [the continuous flight recipe](../../../../docs/research/ray-tracing/VQ-RTL-V1d/README.md#continuous-frames-and-camera-cut) with a single accepted Off input log. Keep the editor, project and seed fixed. Replay combined High, balanced and rotated balanced in separate processes and output directories. Use `OPENRC_RT_QUAD_AZIMUTH=1` only on the third launch. The recorder saves the requested switch, seed, scale and MSAA state. Verify compiled support and keep the launch receipt with the data.

Run `python3 sequence_quality.py HIGH ORIGINAL ROTATED` on the uncompressed directories with Pillow, NumPy, CPU Torch 2.8.0 and cvvdp 0.5.7. The script checks reports and PNG hashes, scores the two camera segments separately and reports the complete display around the cut. The worst tick uses the channel responses computed with temporal context. Review those frames at native scale. [Measurements](../../../../docs/research/ray-tracing/VQ-RTL-V1d/README.md#moving-image-quality)
