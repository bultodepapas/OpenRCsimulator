# Extra 300 EP linkage optimization — AS-VF-OPT-01

The renderer now decodes the delivered linkage samples once into compact per-target channels, caches the rest basis inverse and decomposition, and skips an unchanged hinge basis before quaternion extraction. Godot's native C++ vector, quaternion and basis operations still perform interpolation. GDScript retains presentation orchestration; adding a custom extension for these existing native operations would add an unnecessary platform and deployment boundary.

The owning source is [extra_300_electric_linkage.gd](../../../app/aircraft/extra_300_electric_linkage.gd). The [comparison tool](../../../research/extra-300-electric/bench_linkage.gd) builds two production aircraft, binds the previous implementation to one, drives both through the imported-model hinge adapter and compares all 12 component transforms exactly. The tape includes independent mixed controls, both travel signs, over-travel clamping, neutral returns and crossings of the neutral threshold. The persistent [linkage check](../../../app/tests/test_extra_300_electric_linkage.gd) also checks every delivered key and midpoint directly against the raw samples, repeated inputs, instance isolation and shared-source immutability.

## Source and scope

The baseline is `489a50f40641735515857819f5995066ac438134`, with linkage SHA-256 `1c0b83cf901e591638a9ff0e8151046deb94d943a88859fdacb82a27fbe65c35`. The candidate linkage SHA-256 is `3d56edd59d23c8f2354bc263ea8d98d8835f4fb4fa0b7b4ccb57cf04af3c2ba4`. These hashes describe LF text. The measurements used the dirty working tree on `main`; concurrent licensing, Twin Porter and other presentation work was preserved. The numerical comparison concerns this linkage component, not the combined tree's flight or release qualification.

The Extra's GLB SHA-256 remains `037fb66280142a9b8effe70ba99b28d58f8c50393a27deb632c3a5592021baa0`: all 1,189,741 triangles, 293 mesh instances, 313 surfaces, 20 textures, morph targets and named pivots are retained. The visual generator and its delivery-equivalence tests passed without regenerating the GLB. Physics inputs and simulation code were not changed.

The source review found only five further opaque, rigid pairs that could merge without baking different local transforms. Their potential five-draw reduction would change the GLB identity and require renewed LOD, culling, wreck and skin checks. It was deferred. Compacting batch indices could reduce file storage, but no runtime gain was established. This pass keeps the existing mesh/texture identities.

## Measured result

Native Windows, Ryzen 9 5900X, official Godot `4.8-beta2` / `cafc17a192acf67903910a68aeb3c076c0907a4b`. Seven measured rounds of 6,000 updates followed one warm-up round; reference and candidate order alternated. The timer surrounds linkage application only, excluding hinge setup, rendering and simulation. No other Godot process was present at the start of the final comparison. [Full component result](2026-11-30-linkage-comparison.json)

| Case | Reference | Candidate | Reduction |
| --- | ---: | ---: | ---: |
| Held controls, median update | 4.04 µs | 2.74 µs | 32.0% |
| Moving controls, median update | 37.08 µs | 17.85 µs | 51.9% |
| Bind existing rig, median | 295 µs | 609 µs | Extra 314 µs once per model |
| Retained Godot allocation at bind | 10,420 bytes | 29,860 bytes | Extra 19,440 bytes per model |

All 12,396 compared component poses were exactly equal. A first cache using per-pose dictionaries retained about 208 KB; the final compact channels retain about 30 KB, including the existing node bindings. These are Godot static-allocation deltas, not process RAM or VRAM measurements. A component update saves about 19 µs in the moving case; neither a GPU improvement nor a whole-flight FPS gain has been measured.

## Verification and compatibility

The checked runner reported zero engine/script errors for the final functional checks:

| Check | Result |
| --- | --- |
| Extra linkage | 1,628 checks, 0 failures |
| Extra premium crash sections, paint, pose and reset | 319 checks, 0 failures |
| Aircraft detail, source meshes and exposed wreck interiors | 29 checks, 0 failures |
| Aircraft model manifests | 113 checks, 0 failures |
| Aircraft customization | 260 checks, 0 failures |
| Workshop customization integration | 0 failures |
| Visual delivery equivalence | 5 tests passed |
| Visual, model, customization and Workshop generators | Current |

The existing studio tool also rendered and was visually inspected at 1920×1080 on a GeForce RTX 3090, NVIDIA OpenGL 3.3 driver `621.40`, Compatibility renderer. Its source identity stayed stable during capture. The neutral view retained the covering, canopy, cockpit, pilot, gear and control surfaces. This is one studio appearance check, not a rendered animation comparison or a performance measurement. The exact pose comparisons supply the motion-equivalence evidence. Full CI, other operating systems, physical validation and pilot acceptance were not run for this local presentation optimization.

The normal generators repin the linkage dependency, model manifest, customization companion and stock Workshop descriptor. Existing `.orskin` packages retain the same GLB identity. Previously saved Extra v2/v3 Workshop variants remain readable but cannot start a trial against the changed model manifest. The current presentation-rebind operation also refuses a model-hash change; this work supplies no migration and does not weaken that validation.

Independent read-only research and Good Enemy review found no additional correctness regression for the shipped rig. The review identified the cache memory tradeoff and saved-variant consequence; both are recorded above.

## Reproduce

Use the pinned engine and the [checked runner](../../tools/shared.md#one-godot-script), with configured host admission when required. Keep scratch, profiles and output on `F:` on the owner's Windows workstation. First save the baseline linkage bytes with `git show 489a50f40641735515857819f5995066ac438134:app/aircraft/extra_300_electric_linkage.gd` to a scratch `.gd` file. Preserve its LF bytes if comparing the recorded hashes.

Then run the comparison through the checked runner, replacing the engine and scratch paths for the host:

```sh
python tools/godot/run_checked.py --timeout 45 --out-dir /scratch/extra-checks \
  --require-text '0 failures' -- /path/to/pinned-godot \
  --headless --path app --audio-driver Dummy \
  --script "$PWD/research/extra-300-electric/bench_linkage.gd" -- \
  --reference=/scratch/reference.gd --out=/scratch/comparison.json
```

Run the functional scripts listed above through the same runner and the generator commands in the [aircraft guide](../../../research/extra-300-electric/README.md#regenerate-and-verify). For the studio view, use [the existing media tool](../../media/README.md) with `--aircraft=extra-300-electric --stills-only`. Timings qualify only the measured host and method.
