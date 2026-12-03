# Physical aircraft lighting: twenty investigations — 2026-11-30

This research informs the next FW-RGB-17 implementation pass. Its input is feature commit `79f7d41c50411401058f8fcfc2c7245edaaf946b` (tree `1ae89dc18ae352d3334f07a84ba2ad3ac19058f6`), including integration of main `6461011b7dee6e0f3fa19c01600baea4a7f312db`. The [owning plan](../../plans/night-flight-lighting.md#research-informed-follow-up-work) contains the selected work, dependencies and acceptance gates. The [existing implementation record](physical-leds-2026-11-30.md) retains its original source identities and executed results.

**Subsequent branch reconciliation.** After research commit `b65df399b29a780334a26d675629cb145cd492a2`, main advanced to `ec30d9f60f8cbce747d4bcff509fabd5123a9163`. Merge `ccee3ddfa23fe3c926d3ce9f323aafdc056956e8` preserves its detail/crash work and regenerates the sole overlapping customization companion. The [separate integration receipt](physical-led-research-integration-2026-11-30.json) records seven focused suites, generator checks and a reproducible 345-check physical-emitter/Extra-breakup probe. Those headless results do not close the proposed optical, spill, native-package, device or pilot gates below.

These are **20 distinct engineering questions**, not a count of search requests. Each investigation separates external evidence, the project's proposed adaptation and a discriminating test. Manufacturer manuals and author-maintained references establish their particular products or methods; forum/build accounts supply hypotheses. Technical conclusions use primary documentation, source or research. No third-party code, images or hardware assets were copied into this change.

Engine-specific conclusions were checked against official **Godot 4.8-beta2**, `cafc17a192acf67903910a68aeb3c076c0907a4b`. The project's Blender toolchain is 5.2.2. Moving documentation was accessed on 2026-11-30; exact source snapshots are provided where inspected. Reading an API or paper does not establish target-device performance, optical calibration, pilot acceptance or a newly executed runtime test.

**Priority meanings:** P0 defines correctness and acceptance for the next physical-lighting pass; P1 improves appearance and efficiency after those contracts; P2 is a bounded optional experiment or the later import phase. All new numerical limits in this report are proposed engineering gates, not measurements or hardware specifications. The plan owns their authoritative values.

## R01 — Real RC lamp packages and mounting

**Question.** What should a small installed navigation lamp look like at inspection distance?

**Evidence.** Hangar 9's P-51 manual describes a recessed wingtip LED with a separately fitted lens and routed cable. Flytron describes a complete STROBON v2 unit with a 21.5 mm diameter, mounting holes and optional polycarbonate optics. That unit dimension is not a universal LED-die or lens dimension. The current OpenRC nominal 25 mm lamp parameter generates a dome approximately 21 mm across and a larger socket; this is an implementation choice.

**Decision.** Adopt explicit installation dimensions for package, lens, seat and mounting normal, independent of the minimum-pixel halo. Support recessed covers and exposed packages as distinct authored classes. Preserve builder-owned lenses. Select representative hardware references before changing default physical sizes; a distant visibility parameter cannot serve as a physical measurement. A later installed/unpowered state follows the explicit migration in 17A.2.

**Gate.** Capture three declared package sizes at matched 1080p inspection and flight views. Measure mesh dimensions in metres; verify that changing the physical size leaves halo policy independently controllable. Recheck seating and host transforms. **P0 specification / P1 art, 17A.1 → 17E.1; 17A.2 for visibility.**

Sources: [Hangar 9 P-51D Mustang 60cc manual, January 2014](https://www.horizonhobby.com/on/demandware.static/-/Sites-horizon-master/default/dwab45f0e0/Manuals/HAN4770-Manual.pdf); [Flytron STROBON v2](https://flytron.com/products/strobon-v2-navigation-light), accessed 2026-11-30. Product visibility/regulatory marketing is not used as simulator calibration.

## R02 — Tape placement, routing and orientation

**Question.** How can an installation follow actual aircraft structure and remain readable through motion?

**Evidence.** Night Fly's installation manual uses directional lamps and separable wiring. The Night Timber manual distinguishes navigation and internal LED connectors. An RCUniverse discussion offers individual pilots' experiences with larger illuminated regions and different patterns; one participant's reversed navigation-color advice is corrected later. This is a useful example of why forum suggestions need verification, not a measured readability result.

**Decision.** Retain one tape installation per rigid host, with separate runs at hinges and removable sections. Treat alternate upper/lower shapes and chordwise-versus-spanwise arrangements as hypotheses for a matched pilot comparison. Automatic placement should respect structure and existing authored navigation conventions. A smooth line across two moving surfaces is not sufficient mounting evidence.

**Gate.** Exercise neutral and extreme joint poses with a strip on each side: no bridging gap, silent host switch or transferred light. Compare candidate pattern shapes at matched brightness and camera; publish each pilot's errors and response times under the existing readability gate. **P0 host rules / P1 pilot comparison, 17C.1/17E.1; 17G.1 later.**

Sources: [Night Fly NF-1/NF-1 RC manual](https://nightfly.cz/download/documentation/en/Man_NF-1_en.pdf), undated; [Night Timber X manual, February 2020](https://www.horizonhobby.com/on/demandware.static/Sites-horizon-us-Site/Sites-horizon-master/default/Manuals/EFL13850-Manual-EN.pdf); [RCUniverse discussion, 2010–2011](https://www.rcuniverse.com/forum/rc-gliders-sailplanes-slope-soaring/10187936-led-arrangement-night-flying-print.html). Forum statements are anecdotal. A limited-circulation review draft encountered during research was excluded from relied-on evidence and media reuse.

## R03 — Flexible PCB dimensions, pitch and sleeve construction

**Question.** Which physical tape variants provide defensible modeling references?

**Evidence.** Adafruit's product 1376 specifies a 30 LED/m strip with approximately 33 mm cut segments and a 12.5 mm-wide, 4 mm-thick removable casing. Its guide distinguishes several densities and narrow/classic widths, and cautions against repeated flexing of formed PCB strips. OpenRC's current 15 mm width, 1.2 mm backing and approximate 30/m density are a project baseline, not a reproduction of that sleeved product.

**Decision.** Introduce authored bare-board, clear-sleeve and diffuse-sleeve variants only when needed, with separate backing/cover dimensions, package pitch, cut endpoint and address-group metadata. Preserve declared physical pitch when choosing a distant rendering representation; a geometry cap should not silently redefine the installed hardware. Keep electrical loading outside this visual feature's flight model.

**Gate.** For each selected reference, verify declared width, thickness, pitch and endpoints in metres, then inspect top/bottom/edge appearance. Validate hinge-separated pieces. Do not invent a universal minimum bend radius from a generic flexibility description. **P0 installation contract / P1 variants, 17A.1/17A.3/17C.1.**

Sources: [Adafruit product 1376](https://www.adafruit.com/product/1376), including its October 2022 component revision note; [NeoPixel strip guide](https://learn.adafruit.com/adafruit-neopixel-uberguide/neopixel-strips), accessed 2026-11-30. Dimensions remain product-specific.

## R04 — Diffuser optics and angular emission

**Question.** Does a round luminous mesh establish a realistic emission pattern?

**Evidence.** Bivar's emission-pattern explanation distinguishes directional lensed output from broad diffuse output. LEDiL's TIR guide describes how optics alter mixing, peak intensity and glare. Package shape and angular brightness are related but are not interchangeable measurements; neither guide supplies a universal angular curve for all RC lamps.

**Decision.** Qualify physical lens shading, unresolved angular visibility and receiver illumination separately. A later installation may declare a measured or explicitly estimated angular profile. Keep an inexpensive diffuse approximation where it meets the image and performance gates. A full refraction implementation is an experiment only after an observed deficiency warrants it.

**Gate.** At 0°, 30°, 60° and 80° off the declared mounting normal, record ON-minus-OFF hue and luminance at near and unresolved sizes, using fixed exposure and renderer. Compare the chosen profile with its stated reference; do not require every lamp to be Lambertian. Include upper/lower and opaque-behind controls. **P1, 17A.1/17F.1, with 17D.1 receiver tests.**

Sources: [Bivar emission patterns, July 2022](https://www.bivar.com/resources/blog/led-emission-patterns-and-how-they-affect-your-application/); [LEDiL TIR lens guide](https://www.ledil.com/support/guide-to-tir-lenses/), accessed 2026-11-30. The public explanatory text was used; restricted CAD downloads were not needed.

## R05 — Film, foam and opaque structure

**Question.** When is internal wing glow justified, and when should light stay on the external surface?

**Evidence.** Night Timber documentation identifies internal LED wiring separately from navigation lamps; Horizon describes transparent polyester covering as another real material class. A Timber builder's firsthand report describes visibly different results through thinner and thicker foam. That report supplies an artistic hypothesis, not scattering coefficients. None of these sources provides optical calibration for OpenRC's aircraft.

**Decision.** Keep three cases explicit: reflected spill on opaque paint, authored internal film-bay illumination, and any future family-specific foam treatment. Preserve the base Stik's existing approximation. New internal glow needs an admitted source position, material/structural information and approved artwork; unknown materials stay opaque. Painted blue regions must not be mistaken for evidence of blue light transport.

**Gate.** Matched ON/OFF captures in day/night and upper/lower views must preserve paint and markings. Authored opaque ribs or thick regions stay dark in the internal-light contribution. Disabled treatment restores the instance's original material state. **P1 material treatment in 17F.1 follows 17D.1 receiver fixtures; the P0 17F.1 capability matrix comes first. Material admission feeds 17G.1.**

Sources: [Night Timber X manual](https://www.horizonhobby.com/on/demandware.static/Sites-horizon-us-Site/Sites-horizon-master/default/Manuals/EFL13850-Manual-EN.pdf); [UltraCote Transparent](https://www.horizonhobby.com/product/ultracote-transparent/HANU887.html); [Birdy's RC Timber build, 2018](https://rc-soaring.blogspot.com/2018/10/night-flight-with-e-flite-timber.html), an explicitly anecdotal secondary design input. Accessed 2026-11-30.

## R06 — Radiance, exposure and photometric claims

**Question.** Which brightness behavior is physical and which is a screen-presentation policy?

**Evidence.** Godot documents both arbitrary default light units and optional physical units. Filament separates emissive luminance from an exposure-compensation control. Tone mapping and exposure affect perceived hue and clipping. These references support separating controls; they do not calibrate OpenRC's lamps.

**Decision.** Retain the current 0.9 exposure-scaled, pre-modulation cap for resolved emitters as a stated readability/art choice until a measured alternative wins. Mode and reaction gains apply afterward, so this is not a final radiance or pixel ceiling. Record color space, tone mapper and exposure in image fixtures. A physical-unit mode needs source measurements and a defined camera/unit conversion before any candela, luminance or real visibility-distance claim. An engine-wide exposure-policy change is outside this enhancement.

**Gate.** Measure linear-light ON-minus-OFF RGB signals for bulbs and tape at the existing preview/flight exposure fixtures, including maximum admitted mode/reaction gains. Preserve expected channel dominance and an unclipped core. Add distance and projected-size sweeps with declared integrated-signal tolerances; separate those screen metrics from photometry. **P1, 17F.1/17E.1.**

Sources: [Godot physical light and camera units](https://docs.godotengine.org/en/stable/tutorials/3d/physical_light_and_camera_units.html); [Filament emissive material documentation](https://google.github.io/filament/main/materials.html); [Godot environment/post-processing](https://docs.godotengine.org/en/stable/tutorials/3d/environment_and_post_processing.html). Moving documentation accessed 2026-11-30; the project retains its pinned-engine behavior.

## R07 — Navigation cues and reduced flashes

**Question.** How can decorative lighting retain orientation cues beyond color alone?

**Evidence.** The FAA handbook provides the familiar left-red/right-green/aft-white visual convention. W3C's WCAG 2.2 explanations discuss redundant cues and combined screen flashing. They are design references here, not a claim about RC flight regulation or legal conformance. Color-vision simulation is a useful screen, not participant evidence.

**Decision.** Preserve stock navigation conventions and authoritative custom profiles. Compare upper/lower and fore/aft cues using placement and shape as well as hue. Keep the current reduced-flashes policy authoritative across lamp animation, patterns, reactions and show effects. Screen the combined scene, since several individually mild sources can overlap.

**Gate.** With camera/pose/exposure held, reduced-flashes mode should show the contract's stable lamp/pattern output across accepted-clock periods; ordinary camera motion is evaluated separately. Extend the existing blind pilot gate with at least 20 randomized poses per participant where feasible, report each participant and small-sample uncertainty, and retain the existing ≥95%/2 s objective at spans ≥30 px. **P1, 17E.1 after 17A–D.**

Sources: [FAA Airplane Flying Handbook, chapter 11](https://www.faa.gov/sites/faa.gov/files/regulations_policies/handbooks_manuals/aviation/airplane_handbook/12_afh_ch11.pdf); [W3C Use of Color](https://www.w3.org/WAI/WCAG22/Understanding/use-of-color); [W3C Three Flashes or Below Threshold](https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold.html), accessed 2026-11-30. No regulatory applicability or medical-safety certification is inferred.

## R08 — Stable sweep frames and corner joins

**Question.** How should the tape cross-section remain stable on curved skins and sharp bends?

**Evidence.** Wang et al.'s 2008 rotation-minimizing-frame work describes stable low-twist transport along a curve. It does not prove contact with a separate surface. Godot's pinned Node3D implementation defines transform inheritance and scale isolation. Current tape geometry uses independently built segment prisms; frame stability and join quality remain acceptance work.

**Decision.** Compare shared station cross-sections with the current segmented construction. Transport the across-tape direction, constrain it to the fitted surface and preserve sign. Use bounded bevel/miter joins, endpoint-only caps and explicit splits at reversals or unsupported folds. Pure free-space frame smoothing must not lift the tape off the skin or bridge a joint.

**Gate.** Straight, S-shaped, concave, sharp-corner and reversed fixtures require finite frames, no unintended flips or cracks, and width error within the proposed bound relative to the expected host-transformed width. Repeat under nonuniform/mirrored scale and late host motion. **P0, 17B.1/17C.1.**

Sources: [Wang et al., ACM TOG, March 2008](https://www.microsoft.com/en-us/research/publication/computation-rotation-minimizing-frames/); [pinned Node3D source](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/scene/3d/node_3d.cpp). The publication abstract was inspected; a later implementation should inspect the full algorithm before porting it. This report does not claim a completed RMF implementation.

## R09 — Full-width contact, thin shells and native BVH identity

**Question.** What establishes that the whole tape rests on the intended connected skin?

**Evidence.** The pinned TriangleMesh returns a face index and a ray-facing normal; normal sign alone cannot distinguish opposite skins. PBRT explains why fixed numerical offsets can either reintersect their source or miss nearby geometry. The current fitter samples a pooled centerline and later selects a host; missed gaps between sampled stations remain possible.

**Decision.** Preserve triangle-to-host/component identity through geometry filtering and BVH construction. Validate both edges, interior samples, joins and between-station continuity, not only the centerline. Use bounded adaptive refinement and conservative termination when contact cannot be established within the budget. Keep millimetre query units, but separate numerical bias from allowed physical clearance. Do not increase search radius to conceal an ambiguous shell.

**Gate.** Include two close skins, sub-station gaps, narrow ledges, overlapping disconnected meshes, hidden decoys and small triangles. The plan proposes gap/penetration limits and zero wrong-component jumps. Report each requested zone's supported fraction, omissions and termination reason, including belly tape. **P0, 17B.1; prerequisite for stronger 17E/17G claims.**

Sources: [pinned TriangleMesh implementation](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/core/math/triangle_mesh.cpp); [PBRT fourth edition, §6.8](https://www.pbr-book.org/4ed/Shapes/Managing_Rounding_Error), inspected 2026-11-30. Ray-tracing error analysis informs robustness; its full renderer is not a proposed dependency.

## R10 — Geometry sharing, caches and native ownership

**Question.** Which optimizations reduce actual work without adding lifecycle or threading defects?

**Evidence.** MultiMesh shares repeated geometry but uses aggregate visibility/light behavior. Godot's threading guidance distinguishes detached work from active scene mutation. Its TriangleMesh API supports preparing costly BVHs outside the main publication path. OpenRC already merges tape hardware into two surfaces per zone, so switching to instancing does not inherently reduce submissions.

**Decision.** Measure indexed/shared geometry and projected LOD before adopting per-zone MultiMesh. Preserve detached geometry → owned worker → main-thread publication. Cache compact values/immutable data with model geometry, eligibility, host-local pose, authored layout and fitter-version keys; do not retain cross-instance live nodes. Move a pure-data operation to custom C++ only after its bottleneck and reference/parity gate are identified.

**Gate.** Compare cold/warm fit, publication p95, vertices, draws and memory under existing budgets. Test cancellation, destruction, hidden-surface changes, source replacement, independent instances and cache invalidation. Keep independent material/semantic bindings if batching wins. **P1, 17F.2, with P0 ownership in 17C.1.**

Sources: [pinned MultiMesh API](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/MultiMesh.xml); [Godot thread-safe APIs](https://docs.godotengine.org/en/latest/tutorials/performance/thread_safe_apis.html); [pinned TriangleMesh API](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/TriangleMesh.xml), inspected 2026-11-30. No target-hardware speedup is claimed.

## R11 — Projected detail, aliasing and halo transitions

**Question.** How can close physical detail disappear gracefully when individual LEDs become subpixel?

**Evidence.** The 2020 TAA survey discusses thin-feature loss and history artifacts. Godot distinguishes geometric antialiasing from shading/specular aliasing, and its pinned ArrayMesh supports alternate LOD index buffers. Temporal reconstruction does not solve every source-detail problem, and TAA is not available in every renderer.

**Decision.** Compare procedural geometry LODs that remove distant package/contact triangles while retaining logical LED pitch, semantic bindings and filtered emission. Select by projected size per viewport, including the pilot inset. Preserve spatial pattern filtering and depth ordering, and account for the combined core-plus-halo signal during a transition. Do not increase bloom to conceal a discontinuity.

**Gate.** Sweep fractional-pixel camera positions and LOD boundaries with a steady source, then moving flashes. Test native/no-AA, MSAA and supported temporal modes at 30/60/144 FPS. Use the plan's proposed integrated-signal transition limit, preserve foreground occlusion and report small-aircraft dropout. **P1, 17E.1/17F.2.**

Sources: [Yang, Liu and Salvi, TAA survey, 2020](https://www.leiy.cc/publications/TAA/TemporalAA.pdf); [Godot 3D antialiasing](https://docs.godotengine.org/en/latest/tutorials/3d/3d_antialiasing.html); [pinned ArrayMesh API](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/ArrayMesh.xml), inspected 2026-11-30. Paper figures/code were not reproduced.

## R12 — Spill leakage and receiving surfaces

**Question.** Does blue surface wash illuminate an exposed receiver or leak through opaque geometry?

**Evidence.** A Godot light cull mask selects object layers; it does not determine visibility between individual source and receiver points. Shadows add occlusion with their own cost and bias limits. Current decorative spill is shadowless, and a single combined aircraft mesh cannot have upper/lower triangles separated by a whole-object light mask.

**Decision.** Add a leakage fixture before tuning stronger spill. Compare tight ranges/placement, receiver selection and a separately budgeted shadowed candidate where necessary. Distinguish direct light on opaque paint from admitted internal covering illumination. Correct receiver normals and material treatment, but do not present them as a replacement for obstruction by other geometry.

**Gate.** Use paired opaque panels, a thin wing, an intervening fuselage and a second aircraft. Measure exposed and blocked ON-minus-OFF blue contributions with fixed pose/exposure. The plan's proposed blocked/exposed ratio applies to a mode claiming occlusion qualification; approximation-only modes remain labeled. Check acne, detached shadows, teardown and full-workload cost. **P0 qualification / P1 mitigation, 17D.1 after 17B.1.**

Sources: [pinned Light3D API](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/Light3D.xml); [Godot lights and shadows](https://docs.godotengine.org/en/latest/tutorials/3d/lights_and_shadows.html), inspected 2026-11-30. SSAO/contact effects are not assumed to provide universal positional-light occlusion.

## R13 — Distributed illumination and native area lights

**Question.** Can a native area source improve long-strip illumination within the current budgets?

**Evidence.** Heitz et al.'s LTC method approximates polygonal-light shading. The exact Godot pin already implements rectangular AreaLight3D using LTC; it offers energy normalization and has higher cost than point/spot sources. The pinned shader rejects receivers behind the emitting rectangle. Thus an outward-facing rectangle above a wing does not directly illuminate the wing beneath it.

**Decision.** Run a High/inspection experiment with at most two native area sources versus the current bounded Omni approximation, starting with straight tape. Specify the represented optical path—diffuser backscatter, internal emission or another justified arrangement—and evaluate actual receivers. Keep custom LTC integration deferred; native support already provides a controlled starting point. A uniform rectangle cannot reproduce arbitrary curved, multicolor tape.

**Gate.** Compare spatial wash and specular shape on matte/glossy and curved receivers with matched declared source energy. Require improvement over local pools without greater leakage, retain owner/world grants and meet the existing High GPU budget in full flight. **P2 experiment, 17D.1/17F.1/17F.2 after R12.**

Sources: [Heitz et al., SIGGRAPH 2016](https://eheitzresearch.wordpress.com/415-2/); [pinned AreaLight3D API](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/AreaLight3D.xml); [pinned LTC shader](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/servers/rendering/renderer_rd/shaders/scene_forward_lights_inc.glsl); [authors' reference repository](https://github.com/selfshadow/ltc_code), inspected 2026-11-30. The reference tables have their own parameterization and license; no tables or code were imported.

## R14 — Exact renderer, driver and material capabilities

**Question.** Which effects are actually available at the project's engine pin?

**Evidence.** Pinned source supports the matrix below. Metal is a rendering driver used with Mobile/Forward+, not a separate fourth rendering method. API availability is not a successful device qualification.

| Feature at `cafc17a19` | Forward+ | Mobile | Compatibility |
| --- | --- | --- | --- |
| Uniform rectangular area lighting | Available | Available | Available |
| Area source textures / shadows | Available / available | Available / limited PCSS | Unavailable / unavailable |
| Glow | Available | Lower dynamic range | Separate implementation with fewer controls |
| TAA | Available | Unavailable | Unavailable |
| Screen-space subsurface scattering | Available | Unavailable | Unavailable |

**Decision.** Qualify opaque hardware and existing emitters as the baseline. Keep refractive or screen-space material variants conditional on the actual renderer and evidence. Check overlap/sorting, off-screen information and transparent-behind-transparent limits before choosing a silicone approximation. Record importer capability separately from material-shader capability (R15). Neither a generic stable-document assumption nor an attractive Forward+ demo establishes Mobile/Metal output.

**Gate.** Record the actual renderer and driver after fallback. Repeat fleet views, motion, material overlaps and teardown on admitted devices, including Apple Silicon Mobile/Metal, with output/internal pixel counts and existing performance limits. **P0 capability specification / P1 device qualification, 17F.1/17F.2.**

Sources: [Godot renderer overview](https://docs.godotengine.org/en/latest/tutorials/rendering/renderers.html); pinned [ProjectSettings](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/ProjectSettings.xml), [Environment](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/Environment.xml), [BaseMaterial3D](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/BaseMaterial3D.xml) and AreaLight3D in R13. Inspected 2026-11-30.

## R15 — Material interchange is a capability contract

**Question.** Which glTF material/light properties can the pinned engine actually import, and which require an explicit OpenRC approximation?

**Evidence.** Khronos distinguishes alpha coverage, thin-surface transmission, volumetric thickness/attenuation and emissive strength. The native `GLTFDocument` at `cafc17a192acf67903910a68aeb3c076c0907a4b` parses `KHR_materials_emissive_strength` and `KHR_lights_punctual`; its supported-extension set and registered built-ins do not implement `KHR_materials_transmission` or `KHR_materials_volume`. Required unsupported extensions fail admission. A valid standard does not establish support in this importer.

**Decision.** Adopt an optical capability report: source-requested extension, importer result, OpenRC material treatment and actual renderer. Keep unknown optical materials opaque, with a diagnosed optional approximation; never discard `extensionsRequired` to make an import pass. Preserve native imported lamps through the same scene-light budget instead of accepting unbounded authored lights. A later converter/plugin needs a versioned source identity and pixel evidence.

**Gate.** Use minimal assets for emissive-only, thin film, closed tinted volume, unsupported optional/required extensions and a punctual-light hierarchy. Check both admitted data and rendered result, paint preservation, exposure and per-instance disposal. Compare emissive strength separately from receiver illumination. **Priority:** P0 capability specification; implementation under 17F.1/17G.1.

Sources: [Khronos transmission](https://github.com/KhronosGroup/glTF/blob/da88a3bbbe168cc728eddf71fa5e1915cc2c0629/extensions/2.0/Khronos/KHR_materials_transmission/README.md), [volume](https://github.com/KhronosGroup/glTF/blob/da88a3bbbe168cc728eddf71fa5e1915cc2c0629/extensions/2.0/Khronos/KHR_materials_volume/README.md), [emissive strength](https://github.com/KhronosGroup/glTF/blob/da88a3bbbe168cc728eddf71fa5e1915cc2c0629/extensions/2.0/Khronos/KHR_materials_emissive_strength/README.md), [pinned Godot importer](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/modules/gltf/gltf_document.cpp), [registered extensions](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/modules/gltf/register_types.cpp). Standards snapshot 2026-11-23, inspected 2026-11-30; this is source inspection, not a new runtime import test.

## R16 — Blender authoring for exceptional installations

**Question.** Can creators author special tape paths without making every native airplane a manual asset project?

**Evidence.** Blender 5.2 documents uniform curve resampling, profile extrusion with Curve to Mesh and repeated geometry via Instance on Points. Its exporter documents evaluated meshes and experimental Geometry Nodes instance export. Resample Length is approximate unless the path is trimmed to a compatible multiple. The project tooling pins Blender 5.2.2.

**Decision.** Keep automatic runtime fitting for the built-in fleet. For an exceptional path or optical cover, author a centerline, host, profile and LED pitch in Blender; export a deterministic, evaluated mesh or a reviewed path descriptor through the owning aircraft generator. Do not depend on experimental instance export or flatten a hinge hierarchy silently. Retain source geometry, exporter version, units, paint IDs, host identity and a reversible authoring record.

**Gate.** Round-trip one curved wing and one hinge-separated installation through Blender → GLB/descriptor → current importer → Workshop/trial. Compare metre dimensions, physical pitch, normals, UVs, material/semantic IDs and transforms at neutral/extreme poses. An offline generator must be reproducible without embedding Blender into runtime. **Priority:** P2 authoring aid, 17A.1/17G.1 after automatic-fit contracts.

Sources: [Blender 5.2 Resample Curve](https://docs.blender.org/manual/en/5.2/modeling/geometry_nodes/curve/operations/resample_curve.html), [Curve to Mesh](https://docs.blender.org/manual/en/5.2/modeling/geometry_nodes/curve/operations/curve_to_mesh.html), [Instance on Points](https://docs.blender.org/manual/en/5.2/modeling/geometry_nodes/instances/instance_on_points.html), [5.2 glTF exporter](https://docs.blender.org/manual/en/5.2/addons/scene_gltf2.html). Official indexed sections inspected 2026-11-30; full-page retrieval for parts of the manual was unavailable, so no unobserved exporter behavior is claimed.

## R17 — Reusable reference scenes and repository provenance

**Question.** Which existing repositories can shorten investigation without importing a second rendering framework?

**Evidence.** Godot's official demo repository contains Lights and Shadows, Physical Light and Camera Units, Material Testers and LOD examples. The inspected lighting/material demos declare Forward+, so they do not qualify all project renderers. Khronos Sample Assets provides focused emissive/transmission/volume samples and per-asset credits; its collection is not covered by one uniform asset license.

**Decision.** Use isolated reference scenes to learn native settings, then build small project-owned fixtures around the existing Godot tests. Prefer the native lighting demo for the area-light experiment and focused Khronos examples for import comparisons. Do not add a plugin, copy an entire demo environment, or change renderer defaults merely to reproduce a screenshot. Record exact code/asset revisions and their notices before future reuse; this research vendors no external code or art.

**Gate.** Every adopted fixture must have one stated property, a stock/candidate control, a known source/license and actual renderer. Reference appearance does not close performance or asset-admission gates. **Priority:** P1 test design, 17E.1/17F.1/17F.2; external assets optional.

Sources: [Godot demos, snapshot 281a99f](https://github.com/godotengine/godot-demo-projects/tree/281a99f02178db944bcddef39aa694e3bfbe354a/3d), [lights README](https://github.com/godotengine/godot-demo-projects/blob/281a99f02178db944bcddef39aa694e3bfbe354a/3d/lights_and_shadows/README.md), [demo license](https://github.com/godotengine/godot-demo-projects/blob/281a99f02178db944bcddef39aa694e3bfbe354a/LICENSE.md), [Khronos assets, snapshot e124e8d](https://github.com/KhronosGroup/glTF-Sample-Assets/tree/e124e8d8d7330a5372bc2b4d00d39a4a9d7997ea), [asset notices](https://github.com/KhronosGroup/glTF-Sample-Assets/blob/e124e8d8d7330a5372bc2b4d00d39a4a9d7997ea/REUSE.toml). Inspected 2026-11-30.

## R18 — Addressable patterns without hardware timing artifacts

**Question.** What is useful from real LED firmware, and what should stay outside a simulator renderer?

**Evidence.** WLED separates segments, grouping, spacing, reversal and offsets. FastLED's documented temporal dithering recovers fractional 8-bit brightness by alternating values across hardware frames, and explicitly discusses camera/frame-rate artifacts. These solve different problems from continuous floating-point shader emission. WLED currently declares EUPL-1.2-or-later; FastLED declares MIT.

**Decision.** Adapt the separation between physical packages, logical addressed groups and spatial effect coordinates. One controller group may drive several visible LEDs; reversed wings should share a stable arc-coordinate convention. Keep the current explicit 240 Hz presentation clock, linear-light palette math, deterministic seed and bounded profile schema. Do not port hardware PWM/dither refresh, wall-clock loops or a whole firmware effect engine into flight rendering. Any new grouping field needs a versioned profile/layout migration; existing effects already cover many examples.

**Gate.** At equal accepted ticks, compare 30/60/144 presentation FPS, pause/scrub/restart, mirrored paths and grouped packages. The physical geometry/paint remains fixed while logical address mapping changes. Confirm the same profile sample drives emitter, authored skin and bounded spill; reduced flashes stays authoritative. **Priority:** P1/P2 extension only when an installation needs it, 17A.3/17E.1.

Sources: [WLED segments](https://kno.wled.ge/features/segments/), [JSON API](https://kno.wled.ge/interfaces/json-api/), [WLED code snapshot 59e46f9](https://github.com/wled/WLED/tree/59e46f915304637a1a63438cb9c91c4dcd1666bd), [FastLED 3.10.10 dithering documentation](https://fastled.io/docs/da/d08/binary__dither_8h.html), [FastLED code snapshot 73ccf91](https://github.com/FastLED/FastLED/tree/73ccf91c85dd4d7e6a2156f53a5e6cb1a480f284). Inspected 2026-11-30. No implementation or license-compatibility conclusion follows from this comparison.

## R19 — Visual regression needs separate identities and controls

**Question.** How can we detect lighting regressions that a static gallery or a passing node count misses?

**Evidence.** Filament's renderdiff system keeps platform/backend-specific goldens and pins its rendering environment; it warns that host/compiler/rasterizer differences can change pixels. Godot's rendering counters and render-time APIs measure particular rendering work, not total simulation/application cost, and require actual rendered frames/measurement configuration.

**Decision.** Extend the existing checked runners and capture manifests. Maintain backend/device-specific visual references plus semantic invariants across backends. Pair ON/OFF captures at identical pose/exposure and evaluate emitter, receiver and forbidden-side regions separately. Add motion, oblique viewing, subpixel distance, occluders, lifecycle and negative controls; a black or clipped image must not pass by matching the background. Keep performance collection separate from expensive instrumentation/readback.

**Gate.** Record actual engine, renderer/driver/device, output/internal pixels, tone mapper/exposure, AA, source/model/profile IDs and tick. Use linear-light regional metrics and explicit per-fixture tolerances established before accepting a candidate; retain human inspection and the existing pilot gate. GPU timing needs the project's qualified native production workload and interleaved repetitions, not llvmpipe throughput. **Priority:** P0 test specification / P1 execution, 17E.1/17F.2.

Sources: [Filament renderdiff](https://google.github.io/filament/dup/test_ci_renderdiff.html), [Filament snapshot c9a0f7a](https://github.com/google/filament/tree/c9a0f7a0868fe76e023b46696317d3e1636ddc8e/test/renderdiff), [Godot RenderingServer](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html), [Visual Profiler](https://docs.godotengine.org/en/latest/tutorials/scripting/debug/debugger_panel.html#visual-profiler). Documentation accessed 2026-11-30; exact API availability is checked against the pinned engine before instrumentation changes.

## R20 — Import validation, identity and fit confidence

**Question.** How do imports become repeatable installations instead of plausible one-time guesses?

**Evidence.** Khronos glTF Validator checks schemas, buffers, invalid floats, transforms, animation and recognized extensions, and emits structured issues. Core glTF names need not be unique and skinning has its own transformation rules. Neither a valid file nor a name resembling a wing proves a usable mounting surface or optical material.

**Decision.** Extend the existing customization/admission path in 17G. Record source/geometry digest, units/axes, hierarchy and stable host identity, fitter revision, path/face data, installation profile, optical profile, diagnostics and manual overrides. Classify each requested zone as fitted, review-required or unsupported. Never silently promote an old fitted layout after source, hierarchy, fitter or optical data changes; offer an explicit reviewed rebind. Rigid joints need separate installations; skinned/morphed mounting requires dedicated deformation support and remains unsupported until qualified.

**Gate.** A bounded fixture set covers duplicate names, nested and mirrored transforms, tiny/degenerate geometry, disconnected/overlapping shells, hidden helpers, missing UVs, optional/required extension failures and excessive mesh data. Preview → save → trial → reload must preserve identity or diagnose staleness. Invalid optional tape may be omitted with a per-zone reason; required asset/admission failures cannot be bypassed. The native fleet remains the first milestone. **Priority:** P2 implementation, 17G.1 after 17B.1/17C.1/17F.1.

Sources: [Validator snapshot 40a561d](https://github.com/KhronosGroup/glTF-Validator/tree/40a561dad1bfaee4f1adbcb3d0fb0718fdf6b200), [validator issue catalog](https://github.com/KhronosGroup/glTF-Validator/blob/40a561dad1bfaee4f1adbcb3d0fb0718fdf6b200/ISSUES.md), [glTF 2.0 specification](https://registry.khronos.org/glTF/specs/2.0/glTF-2.0.html). Inspected 2026-11-30. Validation tooling is a proposed development/admission aid, not a new runtime dependency.

## Repository use decisions

| Repository / inspected snapshot | Useful input | Selection for OpenRC |
| --- | --- | --- |
| [Godot demos, `281a99f`](https://github.com/godotengine/godot-demo-projects/tree/281a99f02178db944bcddef39aa694e3bfbe354a) | Native lights, materials, physical-camera and LOD reference scenes; MIT repository license. | Adapt small fixtures; qualify each actual renderer. |
| [Khronos Sample Assets, `e124e8d`](https://github.com/KhronosGroup/glTF-Sample-Assets/tree/e124e8d8d7330a5372bc2b4d00d39a4a9d7997ea) | Focused interchange examples with per-asset notices. | Optional isolated import controls; prefer project-owned minimal geometry. |
| [Khronos Validator, `40a561d`](https://github.com/KhronosGroup/glTF-Validator/tree/40a561dad1bfaee4f1adbcb3d0fb0718fdf6b200) | Structured format/buffer/extension diagnostics. | Evaluate in the later import pipeline, followed by mounting-specific checks. |
| [WLED, `59e46f9`](https://github.com/wled/WLED/tree/59e46f915304637a1a63438cb9c91c4dcd1666bd) | Segments, grouped addressing, reverse/offset and presets; EUPL-1.2-or-later notice. | Conceptual mapping reference; retain OpenRC's effect engine and clocks. |
| [FastLED, `73ccf91`](https://github.com/FastLED/FastLED/tree/73ccf91c85dd4d7e6a2156f53a5e6cb1a480f284) | Color/pattern implementation and hardware-dithering counterexample; MIT notice. | Study behavior; hardware refresh/dither is not a flight-rendering requirement. |
| [Filament, `c9a0f7a`](https://github.com/google/filament/tree/c9a0f7a0868fe76e023b46696317d3e1636ddc8e/test/renderdiff) | Backend-specific visual regression design. | Adapt evidence structure within existing checked Godot tooling. |
| [LTC reference code](https://github.com/selfshadow/ltc_code) | Authors' area/line-light research examples and parameterization. | Research reference; defer custom integration while evaluating native AreaLight3D. |

These entries identify inspected references, not vendored dependencies or a blanket license-compatibility assessment. Any future code/asset reuse retains the specific file's notices and revision. No install, renderer switch, runtime test or performance acceptance is implied by these repository references.
