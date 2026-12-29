# Club Field daylight review · 29 December 2026

The strongest remaining cues are the transition from fine turf to a smooth middle distance, the light gap below repeated crowns and shallow clouds. They occupy much of a pilot's view, even when the aircraft spans only a few pixels. [Priorities and acceptance](../../plans/graphics-moonshot.md#return-on-effort) · [Lighting](../../LIGHTING.md) · [Shadow work](../../plans/shadows.md#delivery-order)

## What the pictures show

| Material reviewed | Observation | Limit |
| --- | --- | --- |
| Local RTX 3090 Forward+ gallery `openrc-rt-d1-20261228-6fLDfy6Z`, light frames `directional_off/2400`, `directional_off/2748`, `directional_high/2748`, `flat_high/1920` | Fine grass under the close red Stik gives way to a lime band. In the wide landing view, the cut, individual tufts and distant trunks read as separate layers. Similar crowns and thin cloud streaks repeat across the view. | Compare only the two 2748 frames directly. These older pictures cannot establish the result of the current edits. |
| Local RTX 3060 Ti dusk gallery `openrc-rt-dusk-20261229-7m3`, `off/pilot` | The warm skyline and overlapping cool ridges give convincing depth. In the much darker foreground the wheel contact is hard to judge. The straight edge of the rain curtain stands out. | A still from a patched build. Verify contrast and the curtain in a moving storm before changing exposure. |
| New Club verge and overhead pairs | More colour variation survives beyond the nearest blades. The two touchdown zones now differ in length and intensity. The planted tufts still stand apart, the distant floor looks smooth and the bright line at the wood remains. | Fixed scenery cameras. These frames contain no player landing and cannot qualify aircraft contact. |
| New sky pair | Slightly cooler and darker sheltered cloud interiors. Thin edges stay bright. Near the horizon the deck still flattens. | Colour comparison only. Neither thickness nor cloud motion was added. |

**What changed with RT at touchdown.** At frame 2748 in the 28 December gallery, hold directional fill fixed and compare `directional_off` with `directional_high`. The fence shadow gets sharper and the silhouette beneath the Stik changes. The table uses top-left image coordinates, exclusive right and bottom, and absolute differences of 8-bit PNG channels. The aircraft crop includes the shadow and background. This one frame shows where the lighting modes differ. It gives no timing, pilot preference or result for other angles.

| Crop (x, y, width, height) | Largest channel change | Pixels with any change above 4 |
| --- | ---: | ---: |
| Open sky (50, 30, 1000, 160) | 0 | 0% |
| Mown grass (1080, 550, 560, 60) | 1 | 0% |
| Trees and bases (945, 397, 500, 57) | 108 | 0.07% |
| Model and shadow (898, 521, 92, 44) | 142 | 12.94% |

## Reproduction and scope

The local working tree started at `ef87c215124bb6be176a458388e60c3e892bfe95`. Other work continued in the checkout. These are development comparisons, with raw PNGs and receipts kept outside Git. The sky pair isolates the cloud colour edit within the session. The field pair includes the combined presentation changes. No matched real-field photographs, blind pilot scores or hardware timings were obtained.

Use the [checked runner](../../tools/shared.md#one-godot-script) on the pinned Godot 4.8 beta 2. The captures used 1920×1080, native scale, OpenGL Compatibility, Xvfb and Mesa 25.2.8 llvmpipe with one worker. Set `OPENRC_TELEMETRY_DISABLE=1` and `OPENRC_CLUB_PITS_SEED=VQ-RTL`.

- **Field.** Run [capture_views.gd](../../../app/scenery/capture_views.gd) with `-- --ground_detail=full --rc_track=off --views=runway_verge,runway_aerial --out=<directory>`. Scenery on, Automatic shadows requested. The two receipts agree on camera workload, scene counts and settings. Both report zero shadow draw calls in the view statistics. They give no evidence about moving native shadows.
- **Sky.** Run the app with `OPENRC_SCENERY=off OPENRC_ENGINE_SHADOWS=off` and `-- --capture --t=1.5 --look_az=310 --look_el=31 --hide_airplane --out=<file.png>`. Both receipts report the reference GDScript simulation after the native source check flagged `app/app_state/native_package.gd`. No native flight or performance conclusion follows.
- **Screen values.** In the overhead view the central strip at x=[680,1230), y=[472,534) averaged 155.1 before and 144.9 after. The distant patch at the same x, y=[186,248) stayed at 124.5. These are 8-bit display RGB values weighted by (0.2126, 0.7152, 0.0722), with coordinates from the top left. A discarded reduction of mowing contrast left the strip at 132.5 and hard to locate. A first colour pass also made the verge too yellow. These numbers describe the images, without establishing physical reflectance.

## Woodland controls

**Change the silhouette at runway height and the light on approach.** In the central ±8° of the verge view, the 37 field trees stand about 401–580 m from the eye. Their [roots](../../../app/data/fields/default.json) and the [flat ground](../../../app/render/horizon.gd) agree on elevation. At a 1.25 m eye height and 48° vertical field of view, only about 2.6–3.8 pixels of ground separate these roots from the horizon. Darkening that small area cannot close the bright openings higher up between the trunks.

Use the [four-frame procedure](../../../tools/scenery/README.md) with the settings above. Each cell counts pixels where at least one RGB channel changed by more than four levels out of 255. The verge crop is x=[840,1160), y=[385,457). The approach uses the entire frame. Counts locate a change, without scoring its quality. Rows can overlap.

| Contribution | Earlier Ultra, verge crop | Earlier Ultra, approach | Full trial, verge crop | Full trial, approach |
| --- | ---: | ---: | ---: | ---: |
| Margin plants alone | 1,290 | 33,912 | 809 | 26,642 |
| Floor tint, litter and root shade | 0 | 67,268 | 0 | 67,364 |
| Directional shade | 0 | 70,604 | 0 | 72,939 |

The first Ultra study preceded the shrub and map-edge fixes. Its plant control hides both hedges and understory. Ultra also changes terrain, mowing and the skyline. Judge contributions **within** a column. In the final trial, both bare controls matched the separately captured ordinary Full images exactly in RGB. The combined treatment changed 2,365 pixels above threshold on the verge, all in rows 432–449, and 113,723 on approach. The planting alone left the grove looking detached from the ground. The combined view has clearer contact, though the crowns repeat, the stems end abruptly and the ground remains smooth. The high `grove_edge` view shows soft, sometimes spotty shade beneath isolated trees. I saw no rectangular cutoff in that still.

**Scope and cost.** The [600 m filter](../../../app/render/landscape_upgrade/club_margins.gd) selects 480 tree positions and 884 of the 3,119 baked understory plants, skipping all 4,992 farm boundary plants. The last near shrub is at 578 m and the first far shrub at 742 m, rounded. The trial adds 1,768 source triangles in up to eight batches. It still parses the full JSON when building the planting. The cropped RG8 map measured 1,129 × 1,095, about 3.14 MiB including mipmaps before driver overhead. Ultra measured 2,025 × 2,048. Reported draw calls went from 233 to 236 at the verge and 52 to 53 on approach. Those figures give no GPU timings. Both frames reported zero native shadow draws.

**Shared changes.** The [shrub shader](../../../app/render/landscape_upgrade/club_margins.gdshader) now lights the card in its own basis, aims from the raised crown and uses world east for the overhead fallback. A 180° bank followed by undoing the image rotation reduced the mean absolute green difference from 12.47 to 0.00048 on the side and 40.32 to zero overhead, over the union of lit pixels. The new close oblique case measured 0.014. The [canopy sampler](../../../app/render/treeline_ground.gdshaderinc) fades each texture lookup independently inside the empty map border. This allows an angled ray to enter the map from beyond its edge. With the trial disabled, the two changes together affected 1,764 pixels above threshold at the verge and 15,712 on approach in Ultra.

The [camera fixture](../../../app/tests/test_treeline_backlight.gd) passed ten rendered checks. The [ground materials](../../../app/tests/test_grass_ground_material.gd) passed 62 checks and the [countryside](../../../app/tests/test_countryside.gd) passed 38 headless. Reverse light, FPV motion, other renderers, hardware cost and [pilot acceptance](../../plans/tree-forest-quality.md#outstanding-decisions-and-acceptance) remain open.

## Turf continuity

**Why the strip becomes smooth.** Club already binds the retained 2K [Grass001 maps](../../../assets/landscape/rc-ground/README.md) at 1.4 m and the generated base at 1.5 m. The [photo weight](../../../app/render/rc_ground_detail.gdshaderinc) falls between 28 and 65 m, but also between 0.025 and 0.12 m per pixel along the longer screen derivative. At the verge, a level-camera estimate with a 1.25 m eye, 48° vertical field of view and 1,080 rows puts that footprint fade around 6–13.5 m. The depth estimate is the square root of footprint × eye height × focal length in pixels. The actual tilted camera and off-axis pixels differ. A higher-resolution version of the same source would keep both cutoffs.

**Matched comparison.** The baseline includes the earlier colour and wear pass. Use the [field capture](../../../app/scenery/capture_views.gd) with the settings above, woodland trial off, and `--views=runway_verge,runway_threshold,worn_path,runway_aerial` in that order. Compare the baseline, photo correction alone (first three views) and final cut plus correction. All common views agree on resolution, settings, draw calls, objects, primitives and shadow draws. The table shows mean ± population standard deviation of the weighted display values defined above. Coordinates start at the top left, with exclusive upper bounds.

| View and crop (x, y, width, height) | Baseline | Photo alone | Revised |
| --- | ---: | ---: | ---: |
| Verge foreground (760, 800, 840, 260) | 142.56 ± 15.55 | 142.14 ± 16.90 | 139.22 ± 16.74 |
| Threshold middle distance (655, 600, 180, 44) | 166.55 ± 5.62 | 166.55 ± 5.62 | 163.35 ± 5.74 |
| Overhead strip (680, 472, 550, 62) | 144.86 ± 6.01 | — | 141.94 ± 5.03 |
| Overhead rough (680, 186, 550, 62) | 124.53 ± 5.53 | — | 124.53 ± 5.53 |

The [photo correction](../../../app/render/rc_ground_detail.gdshaderinc) adds back a fraction of the brightness variation lost to blending. For weights `t` and `1−t`, the ideal gain on deviations from the mean of two independent samples is `1 / sqrt(t² + (1−t)²)`. Real offsets are correlated at some frequencies. The correction uses a common brightness delta across channels, tapers with the photo weight and retains the modulation clamp. This limits the correction at coarse mips. In the threshold frame, the photo change alone affected 18,269 pixels above four levels, all from row 720 down. The [cut treatment](../../../app/render/grass_surface.gdshaderinc) reached row 542. No texture fetches, assets or geometry were added. The extra shader arithmetic and branches still need timing.

**Decision.** The 1.60 × 0.22 m noise trial looked smeared along the runway. At 0.94 × 0.085 m the streaks were finer but still regular. The final treatment uses a rotated grid with 0.73 × 0.12 m scale factors and lower amplitude. Its neutral growth multipliers are (0.885, 0.855, 1.0725) at full coverage in linear light. Compatibility applies half the adjustment. Individual patterns filter to their means before the apron fades at 2.5–12 m per pixel. Check that colour transition in a climb. The change is modest. The vertical clumps still stand apart, especially beside the footpath. Compare against the actual [meadow density pattern](../../plans/ground-surface-realism.md#build-the-first-comparison) before adding plants.

**Additional views.** A local copy of the scenery capture reused `runway_west` and `bank_detail` from the [landscape fixture](../../../app/tests/capture_landscape_upgrade.gd). In the west view, a few tall clumps have almost black bases. Isolate imported clumps and meadow cards separately before adjusting root lighting. At the bank the turf grades into soil, but the bright water band and hard shoreline remain conspicuous. The [100 m camera](../../../app/scenery/postcards.gd) faces parked cars with scenery on. Use `--scenery=off` for a surface-only diagnostic and keep both configurations distinct.

**Small camera shift.** Translate the threshold eye and target 0.02 m north, with identical projection and clock. In the middle-distance crop above, the expected horizontal displacement is 1.24–1.95 pixels on the flat plane. Comparing the shifted RGB values to the earlier row with linear interpolation reduced RMS error from 1.56 to 0.50 levels. This checks world alignment over one step. It cannot establish stability in motion or improvement over the baseline.

**Checks.** The shared include initially used a spatial-only colour-space flag in the canvas probe. Selecting the renderer at compile time restored the probe. The normal [Club sampling check](../../../app/tests/check_grass_sampling.gd) reached Ultra before a 220 s timeout on llvmpipe. The [quick run](../../../tools/ground/README.md#shared-grass-sampling-constants) passed the filter grid, negative controls and all seven 1080p views. Its first six results matched the longer run. Full restored with zero peak difference after Ultra. [Gravel](../../../app/tests/test_landscape_gravel.gd) passed 13 checks and [lake world](../../../app/tests/test_lake_world.gd) passed 53 headless. Check the RC verge in motion, overcast, low sun and native GPU cost separately.

## What changed and what to verify next

- **L6c/L8a.** [Card normals](../../../app/render/treeline.gdshader) use world up and the eye relative to each crown. The initial [192 × 192 test](../../../app/tests/test_treeline_backlight.gd) failed both camera checks before and passed all seven after. For a 180° roll, undoing the rotation and comparing common visible pixels reduced the mean absolute green difference from 4.667 to 0.00073 levels out of 255. Check a continuous bank and mesh handoff separately.
- **LGT-24.** [Cloud receivers](../../../app/render/world/cloud_shade.gd) now use the ground's analytic fallback until the correct tile is available. Empty layers cannot produce a clustered shadow. [Cloud shade](../../../app/tests/test_cloud_shade.gd) passed 270 checks with a renderer. The [surface comparison](../../../app/tests/check_cloud_shade.gd) passed 78 checks on 23 surfaces in part 0/8, including a deliberately wrong tile. The other parts, cold compilation and the cost while a tile is unavailable remain open.
- **LGT-33/43.** [Air](../../../app/tests/test_air.gd) passed 308 checks with the interpolated solar disc and painted cards. [Contact](../../../app/tests/test_contact_patch.gd) passed 38 headless checks, including a visibility change at constant strength. The two rendered fixtures initially leaked undrawn sky textures at shutdown. Using the existing [retirement helper](../../../app/render/world/sky_retirement.gd) made both checked runs clean. Review accelerated dawn and a parked wheel under moving shade.
- **VQ-04b.** [Vehicle projections](../../../app/render/projected_shadow.gd) now use the support height for the ray. A 5 cm draw lift previously shortened a 12° cast by 23.5 cm. This is a geometric correction to the planar path. The [moving comparison](../../plans/shadows.md#s11d--restore-direct-lighting-and-realistic-edges) and ShadowCore light separation remain open.
- **LGT-62.** The [cloud treatment](../../../app/render/sky.gdshader) ramps from about 10° to 24° solar elevation. It also reaches eligible stratocumulus layers. It reuses the existing light samples and leaves the density field alone. Review High and Mobile in clear, broken and closed skies before judging colour across renderers.
