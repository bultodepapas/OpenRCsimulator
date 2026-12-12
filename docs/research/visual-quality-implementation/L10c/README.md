# L10c — flightline barrier and complete-field review

## 2026-12-12 — L10c-R6 timber, fittings and post foundations

From the pilot eye the four rails read as one brown stripe. Close views showed the same rectangular steel cheek at every joint and a post shoe meeting turf with little indication of how it was set. The revised rails use eight individual board faces from a photographed surface. Each board has its own cut, stain and degree of silvering. Exposed edges vary slightly in section. Formed steel cheeks taper around the bolts, and the two gate posts carry worn ochre paint. Short grass grows against the shoes, with fine taller blades away from the gate and small patches of aggregate where the surrounding turf has worn back. [Before and after, from the pilot eye down to the shoe](timber-2026-12-12/comparison.jpg) · [Wood and vegetation provenance](../../../../app/assets/landscape/flightline/PROVENANCE.json).

Eight matched 1920 × 1080 Compatibility views on Linux llvmpipe gave the same draw count in every pair. The opaque barrier fell from 38,120 to 36,680 triangles. The 48 plant instances fell from 16,366 to 7,895 source triangles, and the soil and concrete use 420 triangles together. The 6 m gate and the four open rows retain the field's original collision dimensions and damage identifiers. These counts describe the captured field. Target-hardware frame times remain unmeasured. [Capture measurements and source hashes](timber-2026-12-12/capture.json).

Five focused suites passed 569 checks covering the barrier, field data, contact shadows, damage and projected shadows. Compatibility and Forward+ each passed all 15 material-tag panels on Mesa software rendering. At 960 × 540, toggling the barrier preserved all 22,740 protected runway pixels in each pilot direction. The independent repeat matched, and the scenery-enabled run also passed. [Capture and ablation tools](../../../../tools/ground/README.md).

## 2026-11-09 — L10c-R5 varied fence growth and ground contact

The vegetation audit's ground follow-up identified uneven fence growth and a
clearer, maintained gate as useful near-field improvements. The post planting
now varies between clear, sparse and fuller groups, with one short plant at
each gate post and richer groups at the outer ends. Selective, smaller,
directional soil contacts replace the repeated collar at every post. Variation
depends on post position, so traversal order cannot change the composition.

This reuses the existing downloaded grass and clover, their materials and three
plant batches. Default plant instances fall **99 → 48**, plant source triangles
**42,761 → 16,366**, and soil triangles **720 → 300**. Fence geometry, damage
IDs, collision, ground contact, runway, walking opening and physics data retain
their existing contracts. Custom fence dimensions keep the full source-mesh
envelope inside their banks and below the pilot sightline.

Native Windows / Godot **4.8-beta2 official cafc17a19** / Compatibility /
NVIDIA RTX 3090, driver **617.42**: eight matched still views and twelve
translated-camera frames at **1920 × 1080** show less repeated post-foot growth
and a quieter gate. The whole-view draw count is unchanged in every pair.
The close, gate, bank and overhead images were inspected; the camera track is
an offline spatial comparison, not live frame-pacing evidence. A separate
candidate repeat matches 19 of 20 images byte-for-byte; the rear view differs
at two soil-contact pixels by one 8-bit green level. Its cause remains
unresolved, so strict native repeat qualification is not claimed. The compact
[verification receipt](planting-variation-2026-11-09.json) records hashes,
counts, per-view comparisons and test identities; raw PNGs remain in ignored
local evidence, with no new images added to Git.

Focused checked tests: **264 barrier**, **144 field-data**, **20 contact-shadow**
and **78 destruction/reset** checks pass with no engine errors. They cover
determinism, gate/outer composition, source geometry, transformed plant bounds,
soil contact and four custom width/gap combinations. The independent review
found no blocking source defect. These observations do not qualify the whole
flight's p95/p99 budget, other renderers, packaged builds or human aircraft
recognition. No frame-time improvement is claimed from the reduced geometry.
The [capture guide](../../../../tools/ground/README.md#l10c-r5-fence-planting-review)
owns reproduction commands.

## 2026-10-20 — L10c-R4 timber and galvanized assembly

The low flightline barrier now uses a sturdier 80 mm top rail and 65 mm lower rails, each 45 mm deep. The first row sits at 0.24 m; shorter custom barriers reduce rail height to preserve open slots. Each board has a 2.5 mm eased edge, a small deterministic bow and twist, exposed cut ends and 6 mm end clearance. Folded steel saddles have bearing and cheek plates, a runway-side domed bolt, a rear nut, and a returned flange with a low-profile rivet fixed to each post face. The 80 mm square steel posts retain formed caps, foot sleeves and their existing planting. The cue still fits its exact 48 × 0.65 × 0.08 m mesh envelope, keeps the 6 m central opening clear and preserves damage IDs.

Unmodified CC0 [ambientCG Wood060](https://ambientcg.com/view?id=Wood060) supplies scanned lengthwise grain, roughness and normal detail. [Metal038](https://ambientcg.com/view?id=Metal038) supplies galvanized spangle and wear on posts and fittings; the earlier Metal026 texture adds restrained corrosion near soil and joints. The shader tones the new dark timber scan toward weathered warm brown. [Asset provenance](../../../../app/assets/landscape/flightline/PROVENANCE.json) records URLs, archive and file hashes and licensing. The bracket shape follows the [Simpson Strong-Tie fence component guide](https://blog.strongtie.com/what-are-the-components-of-a-strong-wooden-fence/) and [Gregory steel-to-wood system](https://www.gregorycorp.com/gregory-fence/wood-fence-system); dimensions and aging remain visual estimates for this RC field.

[Previous detail](assembly-2026-10-20/before-detail.png) · [Finished close view](assembly-2026-10-20/detail.png) · [Post base and hardware](assembly-2026-10-20/foot.png) · [Rear](assembly-2026-10-20/rear.png) · [Flightline](assembly-2026-10-20/flightline.png) · [Pilot view](assembly-2026-10-20/pilot.png). The [native RTX 3090 capture](assembly-2026-10-20/capture.json) records **38,120 fence triangles** and one opaque fence surface. The 80 m boundary variant uses 71,816 triangles, within the revised 75,000 ceiling. The full cue, including existing plants and soil, adds five draws in the [native ablation](assembly-2026-10-20/ablation-summary.json). Independent first/repeat captures match; all five views pass projected bounds, clipping and visible-cue controls. Both pilot directions preserve **22,740 protected runway pixels**. The WSL software renderer timed out before its first image on this revision, so this ablation was run with native Godot 4.7.2 Compatibility instead.

All **517 focused checks pass**: 216 barrier mesh/material, 144 field data, 20 cue shadows, 78 destruction/reset and 59 projected shadows. These establish source, geometry and rendered sightline behavior, not measured structural strength or low-end frame-time acceptance.

## 2026-10-20 — L10c-R3 fitted rail and post assembly

The 48 m flightline cue retains its four open timber rows, 0.65 m top, 6 m walking opening, 80 mm post envelope and existing damage IDs. Each board now has a small deterministic bow, beveled full-depth section and visible saw-cut clearance. Its ends seat in folded galvanized U saddles: an end plate meets the steel post, cheek plates grip both faces, a bearing plate supports the bottom, and a domed carriage-bolt head faces the runway with a washer and hex nut behind. Post tops have a skirt, seam and shallow pressed crown. The buried shoe and local soil/planting remain grounded. These are modeled construction estimates for this RC visual cue, not a safety specification.

The shape and hardware were checked against [AMA's RC flightline guidance](https://aomainc.org/wp-content/uploads/2025/07/Suggested-Flying-Site-Specifications-1.pdf), a [real club barrier upgrade](https://amafoundation.modelaircraft.org/posts/ama-flying-site-improvement-grant-helps-clubs-build-stronger), an [81 mm galvanized cap](https://www.combiarialdo.com/en/products/hardware/square-galvanized-post-cap-2/), [fence carriage-bolt hardware](https://coronaind.com/products/fencing-systems/carriage-bolt/) and a [steel-to-wood bracket system](https://www.gregorycorp.com/gregory-fence/wood-fence-system). The material still reuses the downloaded CC0 Wood049 and Metal026 maps documented in [provenance](../../../../app/assets/landscape/flightline/PROVENANCE.json); the shader now distinguishes the cleaner zinc fittings from the weathered posts. No new texture source or imported fence model was needed for this measured, damage-aware layout.

[Before close view](joinery-2026-10-20/before-detail.png) · [After close view](joinery-2026-10-20/after-detail.png) · [Post and saddle](joinery-2026-10-20/after-foot.png) · [Reverse side](joinery-2026-10-20/after-rear.png) · [Full flightline](joinery-2026-10-20/after-flightline.png).

The default fence rises from **17,520 to 27,752 triangles** while retaining one opaque surface and the same draw count in all five native RTX 3090 views. The 80 m custom boundary has 52,232 triangles; both are below their revised 30,000/55,000 geometry ceilings. All **507 focused checks pass**: 206 barrier mesh/material, 144 field data, 20 contact shadows, 78 destruction/reset and 59 projected-shadow checks. The WSL/Mesa field-cue ablation passes all five views in first, repeat and scenery modes, with no clipped-white pixels and 22,740 protected runway pixels in each pilot direction. This is geometry, sightline and software verification; low-end frame-time and human flight-readability acceptance remain open.

[Before capture](joinery-2026-10-20/before-capture.json), [native after capture](joinery-2026-10-20/capture.json) and [ablation summary](joinery-2026-10-20/ablation-summary.json) retain source identities, camera settings and counters. The before capture predates the detail-builder field in the manifest; its `flightline_barrier_detail.gd` SHA-256 was `45a127c2463b589c1866be3b8b8432ee9b489a9e9e49134fe9872124994c71fa`. Reproduce the native capture with the command below and the ablation with `check_windsock.py --cue flightline_barrier` from the tooling index.

## 2026-10-16 — L10c-R2 planting and weathering

The barrier now has silvered, unevenly faded timber, textured steel corrosion, darker damp bases, and small irregular soil collars. Four unmodified 1K [ambientCG Metal026](https://ambientcg.com/view?id=Metal026) maps supply colour, normal, roughness and metalness; [provenance](../../../../app/assets/landscape/flightline/PROVENANCE.json) retains URLs, CC0 licensing and hashes. Exposure and aging amounts are visual estimates, not a measured corrosion model.

The default field has **99 clumps** of downloaded Quaternius grass and clover beside its 20 posts. The existing vegetation catalog and dirt texture are reused without altering their source files or other consumers. Three instanced plant batches use a local olive foliage material and slight dry-tip colouring. Seeded height, yaw and placement vary each cluster; source bounds keep every leaf outside the walking opening and below 0.23 m. Plants and soil are independent of removable fence parts and introduce no collision proxies or per-frame CPU processing. Plant motion and separate plant shadows are not added.

[Before](weathering-2026-10-16/before.png) · [After](weathering-2026-10-16/detail.png) · [Post-foot close-up](weathering-2026-10-16/foot.png) · [Reverse side](weathering-2026-10-16/rear.png) · [Pilot view](weathering-2026-10-16/pilot.png) · [Full flightline](weathering-2026-10-16/flightline.png).

**505 focused checks pass**: 206 barrier/material/planting, 144 data, 20 contact shadows, 78 destruction/reset and 57 projected-shadow assertions. The barrier checks include source-box grounding, opening/width containment at boundary field dimensions, deterministic layout and mipmaps. Logs and [source identities](weathering-2026-10-16/sources.json) are retained beside the captures. Native Compatibility rendering on an RTX 3090 produces no shader/runtime errors. [Ablation](weathering-2026-10-16/ablation.json) preserves 22,740 protected runway pixels in each pilot direction, rejects the existing occlusion/bounds mutations and has no clipped-white cue pixels.

The barrier plus plants and soil now takes **five draws**, versus one for R1. Source plants contain 42,761 triangles; the imported automatic LODs reduce the whole visible cue to 19,206–19,396 primitives in the five 960×540 ablation views. The opaque fence itself remains 17,520 triangles. These counters are not a whole-flight frame-time or low-end GPU qualification. Full-suite and packaged-build checks were not rerun. The existing capture command below also includes the new post-foot view; [accepted manifest](weathering-2026-10-16/accepted-capture.json) and [baseline manifest](weathering-2026-10-16/before-capture.json) retain native camera and source context.

## 2026-10-15 — L10c-R1 close-view finish

The flightline barrier now uses bevelled timber rails, inset steel posts with caps and ground shoes, and two-sided splice plates, washers and hex fasteners. The horizontal grain, normal and roughness maps reuse [ambientCG Wood049](https://ambientcg.com/view?id=Wood049), licensed CC0; [runtime provenance](../../../../app/assets/landscape/flightline/PROVENANCE.json) records the original files and archive hashes. Runtime tint, dimensions and weathering remain artistic estimates.

[Before](detail-2026-10-15/before.png) · [After](detail-2026-10-15/after.png) · [Reverse side](detail-2026-10-15/rear.png) · [Pilot view](detail-2026-10-15/pilot.png).

The detail builder retains the shared collision parts, dimensions, walking opening and damage IDs. Every fitting belongs to its rail's removable geometry. Model-space texture mapping survives damage-batch rebuilds without adding UV dependencies to the shared scenery code; vertex alpha stays opaque for detached debris. The separate pilot station is unchanged.

Native Godot 4.7.2 Compatibility captures on an RTX 3090 show one added draw and **17,520 triangles**, versus the original 1,320. The intentional detail budget is below 20,000 triangles for the default and 34,000 for the maximum supported width. Three 1024² textures use lossless imports, mipmaps and anisotropic filtering. This is a geometry/material tradeoff, not a measured frame-time improvement or low-end GPU acceptance.

All **485 focused checks** pass: [186 geometry/material](detail-2026-10-15/test-barrier.log), [144 data](detail-2026-10-15/test_flightline_barrier_data.log), [20 contact shadows](detail-2026-10-15/test_flight_cue_shadows.log), [78 destruction/reset](detail-2026-10-15/test_scenery_destruction.log), and [57 projected shadows](detail-2026-10-15/test_field_projected_shadows.log). The native [ten-image ablation result](detail-2026-10-15/ablation.json) passes the existing runway-clearance and outside-bounds mutation guards, with zero clipped-white cue pixels; both pilot views preserve 22,740 protected runway pixels. [Source identities](detail-2026-10-15/sources.json), [before capture manifest](detail-2026-10-15/before-capture.json), [after capture manifest](detail-2026-10-15/after-capture.json).

Reproduce the fixed full-field detail views with the pinned native Godot binary:

```powershell
& .tools/Godot_v4.7.2-stable_win64_console.exe --path app --audio-driver Dummy --rendering-driver opengl3 --script ../tools/ground/capture_barrier_detail.gd -- --out=C:/new-empty-location/barrier-review
```

The capture uses an offscreen 1280×720 4×MSAA viewport and explicit native draws. Full-suite, packaged-build, low-end frame-time and human flight-readability acceptance were not rerun for this visual change. The following section preserves the original delivery evidence.

## Original 2026-10-08 delivery

**Status (2026-10-08): engineering verification passed. Gate L and Gate SC remain open.**

The default field now has a low orange-and-grey flightline barrier: 48 m across, 0.65 m high, with a 6 m central opening. Twenty posts, pale caps, footings and four open slats per bay match the pilot station. All dimensions and colours are estimated original procedural artwork, informed by the existing [field-layout references](../../scenery-investigations/03-rc-field-layout-references.md). This is a visual cue, with no collision or claim of physical protection. Aircraft, pilot datum, runway and physics are unchanged.

![Complete field with optional club scenery](club.png)

The barrier uses one opaque mesh, **1 draw and 1,320 triangles** in the default field. Closed box geometry preserves faces from every viewing direction; the largest supported custom barrier remains below 3,000 triangles. The field loader checks provenance, uniqueness, dimensions, the central opening, rough-ground containment and separation from the station, runway, mown areas and windsock. It also keeps the barrier top plus a 5 cm estimated margin below the pilot-to-near-runway-ground sightline. A 0.9 m barrier at the default position is refused; moving it to north 3.5 m restores clearance. Custom flat fields retain their own footprint; only the exact 40 km horizon ground imposes the 1.5 km flat-radius constraint. See [data contract](data-contract.md).

## Visual evidence

Thirty barrier on/off captures cover front, rear, overview and both threshold directions from the pilot eye: a default run, an independent repeat and scenery enabled. Images and GPU counters repeat exactly. Both threshold views preserve all **22,740 protected runway pixels**, including a two-pixel margin. A deliberately changed runway pixel fails the guard; an unrelated pixel changed outside the projected barrier also fails. The polygon is clipped against the camera near plane before projection, because the opposite threshold can be behind the eye. This is a pixel-difference control, not a rendered occluder or a guarantee for every custom camera/field.

The [barrier report](evidence/barrier-summary.json) records one added draw, 1,320 triangles, visible cue pixels confined to projected bounds in inspection views, and no clipped whites. Existing windsock and station modes pass another 48 captures. [L10d](../L10d/README.md) adds 18 shadow captures: **96 cue captures total**, rechecked with the [final checker and its source hash](evidence/capture-check.json). Cue ablation toggles geometry only; the shared contact-shadow mesh stays present. The separate L10d ablation isolates those shadows.

Eight existing scenery postcard/review cameras were rendered twice with a frozen clock: club, pits, pavilion, meadow, north/south pilot views, runway threshold and car park. All 16 PNGs and per-view counters repeat exactly. The [contact sheet](scene-review.png), [first manifest](evidence/scene-first.json), [repeat manifest](evidence/scene-repeat.json) and [image hashes](evidence/scene-first-hashes.json) preserve the review. The club, cars, tables, people, flowers and distant scenery belong to the existing SC track; this step integrates and reviews them without duplicating their assets.

[Default pilot looking left](pilot-left.png). L8 close tree meshes remain pending: current field trees begin around 270 m, outside the proposed 150 m close-mesh zone, and the detailed source trees are not approved ≤1k-triangle runtime LODs.

## Verification and limits

Focused checks pass: **144 barrier-data, 48 barrier-geometry, 121 windsock-data, 163 station-data and 20 contact-shadow checks**. The [three-second trace comparison](evidence/trace-comparison.json) preserves all 721 numeric samples. [Empty-root Linux pack loading](evidence/pack-check.log) verifies the barrier, shadows, field data, grass and tree resources without source-tree fallback. The explicit scenery launcher boots Home headlessly. Static lint retains zero errors and the same 12 existing warnings.

All **145 headless check sections** completed with exit 0, including golden flights, model contracts and identical state hashes at 30/60/144 FPS. The repository runner was unchanged; a [shared-host timeout wrapper](evidence/timeout-wrapper.sh) extended 60-second deadlines to 180 seconds without changing assertions. The final sightline guard was added after this run started, so all affected field/cue tests were repeated against final sources. Concurrent uncommitted physics work was excluded. [Full log](evidence/app-test.log) · [Verification scope](evidence/verification.json) · [Final source hashes](evidence/snapshot.json).

The [final L6c comparison](evidence/readability-comparison.json) repeats 64 captures in a frozen source tree. All metrics in eight groups and 48 attitude cases are exactly equal to the baseline; the blinded 24-image kit remains available for the owner’s playtest.

Human attitude recognition, landing perception and frame-time measurements on the owner's slowest GPU remain Gate L work. Software-renderer counters and deterministic captures do not close those gates. Wind response still depends on L15a/M5; terrain/contact work remains separate. The full capture pipeline and native Windows/macOS execution are not claimed.

## Open the complete field

```bash
app/run-landscape.sh
# Or enter flight directly:
app/run-landscape.sh -- --quick-flight
```

This explicit launcher enables the existing optional scenery and forwards normal Godot arguments; ordinary app startup retains its current scenery policy. Home's selected aircraft and language still work normally.

Reproduce cue verification:

```bash
"$(app/tests/visual-env.sh)" tools/ground/check_windsock.py \
  --cue flightline_barrier --app app --godot "$(app/get-godot.sh)" --out /tmp/l10c-review
```

`app/capture.sh` now runs all four cue modes and hashes their completion reports. No external asset or dependency was added.

The complete-field review reuses the scenery team's cameras unchanged:

```bash
LP_NUM_THREADS=1 xvfb-run -a -s '-screen 0 1280x720x24' \
  "$(app/get-godot.sh)" --path app --resolution 1280x720 \
  --rendering-driver opengl3 --audio-driver Dummy \
  --script res://scenery/capture_views.gd -- --scenery=on \
  --scenery_audio=off --scenery_birds=off --t=0 \
  --views=postcard_club,postcard_pits,postcard_pavilion,postcard_meadow,pilot_north,pilot_south,runway_threshold,car_park \
  --out=/tmp/l10c-complete-field
```
