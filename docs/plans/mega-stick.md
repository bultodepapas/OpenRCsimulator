# Mega Stick · Experimental ultra-detailed aircraft

**OpenRC Simulator · MGS-00…16 · 17 December 2026 · Status: in progress (experimental, in the player catalog)**

Fly **Mega Stick**, built from the owner's ultra-detailed Ultra Stick delivery, as an experimental aircraft, with its wood structure, servos, linkages, radio, fuel system and GP123 engine visible and working. Keep as much of the delivered detail as real hardware allows, scale it down cleanly for weaker machines and leave flight physics identical at every graphics setting.

**Name.** The owner named the aircraft **Mega Stick** on 17 December 2026; the catalog ID is `mega-stick` ([MGS-D1](#owner-decisions)). "Ultra Stick" remains only the name of the source delivery. Each later variant is its own ID with a suffix, for example `mega-stick-low-wing`.

**Progress (17 December 2026).** MGS-00 and MGS-01 are done. The Low tier (MGS-02/03), model manifest and flight data (MGS-06) exist and fly on the GDScript reference backend: the standard card's trim, stall, top speed, roll and pull tests are valid, and with a catalog entry applied the render contract and a headless God Test pass succeed. Catalog exposure with its fleet registrations (MGS-05/14), native registration and the skin streak defect (MGS-04) are next. [Results and limits](../research/mega-stick/2026-12-17-low-tier.md).

**Progress (17 December 2026, later).** The Mega Stick is in the player catalog as Experimental, after the Big Gasser. Registered: economy route ([build_costing_entry.py](../../research/mega-stick/build_costing_entry.py), unpriced with game allowances), Workshop descriptor, parked club shells, statistics profile, FPV nose mount, telemetry contract, God Test scenario `mega-stick-pass` and the fleet lists in the tests. Data fixes found by the catalog suites: Cm0 now matches the strip law at the 20 m/s trim (regime switch without a trim step); the carburettor idle stop is 1250 rpm because at 1500 rpm the 26×12 three-blade out-pulls the wheels' rolling hold and no parked runway pose exists. Airfield and Aircraft Carrier X98 stay preview-only for it, as for the Mustang: no idle hold is possible on their asphalt. Open: a player paint kit (`test_skin_fleet` reports no kit, as for the Big Gasser), native registration, MGS-04.

**Progress (18 December 2026, MGS-16).** The five shape variants are Experimental catalog entries reached through the high wing's **Variants** button (`variant_of`), each with its own ID (`mega-stick-low-wing`, `-forward-sweep`, `-aft-sweep`, `-glider`, `-biplane`), Low tier, data, wheel profile, exploration pack and the high wing's fleet registrations. Approximations, as the variant table above warns: the high wing's estimate changed only where geometry changes it ([build_aircraft.py](../../research/mega-stick/build_aircraft.py): κ-Weissinger planform terms, the biplane as Prandtl's equivalent monoplane, tail-volume and rate cross terms). The low wing, both sweeps and the biplane keep fixed gear (`fixed_taildragger`) on 100 mm longer legs, so the 26 in disc clears the ground in the level attitude; retract simulation stays open. Their drawn R168 legs put the main wheels almost under the CG (1.8–11.7° from the contact to the CG in the level attitude, against Raymer's 16–25°): the taildragger nosed over and struck the propeller after a throttle cut. The legs are now raked forward at the axle ([derive_low.py](../../research/mega-stick/derive_low.py)): low wing and forward sweep to 22° (64 and 107 mm), biplane to 18.4° (112 mm, with its corrected CG height); the aft sweep keeps 22°. Native rosters (liquid, liquid stage, live hull, wake, propeller, reference sources) now include the whole family. Found and fixed on the way: the body crossflow terms and the contact hull were scaled with each variant's span instead of the shared fuselage's, which put the glider's stabilizer probe under the runway at rest. Measured exceptions: Cnp on four variants (the high wing's 1.5–1.65× adverse yaw) and CYβ on the glider and biplane (13–14 % low, the missing −CD·β wing drag). Taildragger ground checks per airframe: [test_mega_stick_variants_ground.gd](../../app/tests/test_mega_stick_variants_ground.gd). [Record](../research/mega-stick/2026-12-18-variants.md).

**Progress (20 December 2026, MGS-04/08/16).** All six variants have [three stock finishes and batched structure](../../assets/aircraft/mega-stick/README.md#stock-covering-and-structure). The display rig corrects the swept controls. Custom kits retain the original UV shell. Detailed internals, hardware qualification, swept flight throws and owner review remain open.

[Model review and measurements](../research/mega-stick/2026-12-17-delivery.md) · [Exploration mode plan](aircraft-exploration-mode.md) · [Aircraft contract](../AIRCRAFT_CONTRACT.md) · [Blender delivery contract](../BLENDER-AIRCRAFT-DELIVERY.md) · [Model packages](../aircraft/model-packages.md) · [Fixed-wing physics baseline](fixed-wing-physics-unification.md) · [Roadmap](../../ROADMAP.md) · [Track owners](../TRACKS.md)

## Pilot outcome

On a capable machine the pilot sees through the clear covering to ribs and spars. On a low pass the aileron servo arm, pushrod and horn move with the stick. The throttle servo pulls the carburettor lever. Fuel sits level in the tank in a climb and runs to the back of it. The engine sounds and pulls like the gasoline twin on the nose. On a weak machine the same aircraft flies the same way with an opaque finish and a simpler interior.

The aircraft is **experimental**: a first physics estimate, not flight-validated. The Ugly Stick stays the reference flight.

## Starting point

The [review](../research/mega-stick/2026-12-17-delivery.md) measured the delivery. The facts that drive this plan:

- Six airframe variants, each 3,700 to 5,800 objects, 4.5 to 6.6 M visible triangles, about 300 visible materials and 220 MB of packed images.
- 78 % of visible objects have fewer than 1,000 triangles and almost none share mesh data. Cost comes from object and material count first.
- Geometry depends on about 1,700 modifiers per low-wing file (booleans, geometry nodes, bevels).
- Motion comes from native drivers on root properties. There are no armatures and most parts have no pivot of their own.
- Model units are nominal: 206 mm per unit from a 2,060 mm span.
- The author states there is no mass, balance, strength or capacity data and that the drawn 123 cc engine on this airframe is not a flight project.
- The drawn propeller (three blades, about 590 mm or 23 in) is smaller than the 25–26 in the engine maker lists for the drawn engine.

Earlier integrations set the route and the lessons:

| Precedent | Lesson used here |
| --- | --- |
| Corsair R59 master, 5.66 M triangles in 5,616 objects ([F4U-18](../research/f4u-corsair/F4U-18/README.md)) | 15 to 22 ms per frame as delivered, about 1 ms merged into 97 meshes; 83 k to 450 k triangles all cost about the same. Merge first, then reduce. Check face winding |
| Turbo Lumber Evolution, 1.13 M → 42 k triangles in 21 meshes | A dedicated game revision, never the master |
| Big Gasser 123 ([plan](big-gasser.md)) | Generator scripts with `--check`, imported-model route, GP123-class gasoline installation with finite liquid fuel, gasoline audio, experimental catalog entry, the full list of files a new aircraft touches |
| Extra 300 EP and Gasser "transparent" finishes | Visible balsa structure through film already ships. [aircraft_detail.gd](../../app/render/aircraft_detail.gd) distance-culls enclosed parts on the Extra only; the Gasser uses its list only to skip scuff queries |
| Ugly Stick maintenance installation ([controls](../../app/aircraft/ugly_stik_controls.gd)) | Servo arms, pushrods and horns already follow the sim's hinge pose through a crank-and-rod solve with two mechanism kinds (direct and cable). The Extra EP has a separate solver ([linkage](../../app/aircraft/extra_300_electric_linkage.gd)) |

## Scope

**In scope for the first aircraft:** one variant, flyable through the normal Home route on the native backend, three detail tiers, working control linkages, throttle linkage, wheel spin, visible fuel level, one default finish, gasoline sound, experimental catalog entry.

**Staged after it:** the other variants, flaps, retracts, more finishes, crash reveal of the wood structure, parked-club copy.

**Not in this plan:** the exploration mode (its [own plan](aircraft-exploration-mode.md) shares the source pipeline), new aerodynamic laws beyond what a variant strictly needs, and any change to the delivered Blender files.

### Variant order

| Order | Variant | Contract fit | New work |
| --- | --- | --- | --- |
| 1 | 01 High wing | `conventional`, `fixed_taildragger`, `single_tractor`, `finite_liquid_fuel`; flaps `not_simulated` first | None in the contract |
| 2 | 01 with flaps | `flaps: simulated` on the existing hinged trailing-edge law | Flap data and a fleet check on an aircraft that already uses the law. The optional wing-station slipstream block admits only a wing without flaps, so this variant either omits that block or waits for a contract extension |
| 3 | 02 Low wing, straight | `retractable_taildragger`, as the P-51 and Corsair | Retract samples from the delivered 0–100 action; dihedral and wing-height terms |
| 4 | 05 Extended high wing | Same as 1 with a 3.06 m wing | New span, inertia and structural limits for the estimate |
| 5 | 03 and 04 Swept wings | The conventional strip law has no sweep input | A sweep term owned by the shared aero law, adopted under the [physics baseline](fixed-wing-physics-unification.md), exercised on another aircraft before use |
| 6 | 06 Biplane | No biplane support | Two-wing interference, struts and a second set of ailerons: a capability extension with its own research and gates |

Each variant is its own catalog ID with its own physics file, geometry, hinge bindings and wheel profile. A shape change is a configuration, not a skin ([delivery contract](../BLENDER-AIRCRAFT-DELIVERY.md#6-skins-one-airframe-reproducible-appearance-variants)). Shared fuselage, tail and engine sub-assets across variants are new: the manifest has no shared sub-asset today. Until that exists each variant exports whole GLBs, and package size is tracked per variant ([MGS-14](#delivery-sequence)).

## Architecture

```text
Owner delivery (immutable, outside Git)
   └─ research/mega-stick/   tracked generators, Blender 5.2.2 headless
        inventory  → inventory.json            every object, counts, hashes
        export map → export-map.json           include / merge / simplify / instance / exclude, per tier
        derive     → game .blend + GLBs        metres, pivots, hinges, sections, baked materials
        measure    → geometry.json             span, areas, arms, hinge lines, wheel points, tank volume
        verify     → verification.json         contract checks, counts, deviation
   ├─ assets/aircraft/<family>/               pinned game sources, manifests, README
   ├─ app/assets/aircraft/<family>/*.glb      runtime, per tier
   ├─ app/data/aircraft_models/<family>.json  generated manifest (bindings, hashes)
   ├─ app/data/aircraft/<id>.json             openrc-aircraft v2 physics data (generated)
   └─ app/data/exploration/<family>.json      exploration pack (other plan), same export map
```

The export map is the single place where a master object is named, assigned to a part, a section, a system and a tier. Both the flight asset and the exploration asset are built from it, so a pushrod has the same name and pivot in both.

### Source custody (MGS-00)

- Record the delivery under `assets/source-deliveries/` with a README, the manifests, the SHA-256 inventory, the acquisition recipe and the author's limits text. The `.blend` files stay out of Git: each exceeds the [50 MiB allowance](../../tools/repo/check_large_files.py). The documentation rule for large inputs applies: hash plus acquisition recipe.
- Keep one working copy location per host. On the owner's Windows workstation the copies go on `F:`, not `C:`.
- State rights: owner-authored model; engine, carburettor, servo and kit brand names and several finishes carry third-party marks ([MGS-D5](#owner-decisions)).

### Geometry and materials

Work on evaluated meshes. Apply every modifier, then check materials on the result; the delivery's own audit found slots that change after a boolean.

**Remove.** History and archive collections, cutters and tools, studio, cameras, lights, reference images, diagnostic objects, non-render sources, the aquarium fauna and water unless that finish is requested.

**Reduce, in this order.**

1. **Merge by ownership.** One mesh per (crash section × motion group × material class × tier). The low wing's 2,033 visible objects become tens of meshes. This is the largest gain.
2. **Instance repeats.** Screws, nuts, washers, collars, clevises and servo cases repeat. Export one mesh per kind and place instances; merge them into their section on the lower tiers.
3. **Bake small relief.** Bevels, threads, knurls, grip ribs, laser-cut chamfers and wood grain go to normal and ambient-occlusion maps. A machine screw falls from about 5,000 triangles to under 100.
4. **Planar reduction for flat stock.** Ribs, formers, doublers and sheeting are flat laser-cut wood. Dissolve coplanar faces and keep outlines and lightening holes exactly. No global decimation: it dents skins and moves hinge lines.
5. **Covering film.** About 1.25 M triangles of nearly flat film. Rebuild each panel from its boundary with a regular sparse grid and carry the sag between ribs in a normal map. Keep film as its own meshes so finishes and transparency stay independent of the wood.
6. **Curved hardware.** Wheels, spinner, propeller, cylinders and crankcase get curvature-aware reduction with silhouette checks.
7. **Hidden faces.** Remove faces that no allowed pose or tier can show: mating faces inside glued joints, the inside of solid blocks. Check every moving pose, hatch state and crash separation face first.
8. **Engine.** The flight asset keeps the exterior and what the cowl-less nose shows: cylinders, crankcase, carburettor exterior with moving throttle lever, plugs, leads, mufflers, mount. Pistons, rods, crank, bearings, reeds and carburettor internals are excluded from flight tiers and kept for the exploration asset.

**Materials.** About 300 visible procedural materials become a small set: wood atlas, hardware and metals, plastics and rubber, covering (per finish), clear film, engine metals, propeller and spinner. Target at most 24 materials on the top tier and 12 on the lowest. Bake to base colour, normal, and packed occlusion-roughness-metallic. Repack the irregular images into power-of-two atlases, VRAM-compressed with mipmaps, 2048 px maximum unless a close view proves a need.

**Transparency.** The clear covering over dense structure is the signature look and the main rendering risk. Use one film mesh per section. Lowest tier: opaque finish. Middle tier: dithered film. Top tier: blended film with a depth pre-pass. Verify sorting against sky, ground and the aircraft's own interior, with backface culling on.

### Detail tiers

Provisional targets with their reasons. They become limits only after [MGS-13](#delivery-sequence) measures them.

| Tier | Content | Triangles | Mesh nodes | Materials | Basis |
| --- | --- | ---: | ---: | ---: | --- |
| **Low** | Exterior shell, opaque finish, moving surfaces, simple engine exterior, wheels. No interior | 60–90 k | ≤ 25 | ≤ 12 | Timber r2 (42 k, 21 meshes), X8 (38 k) |
| **Balanced** | Low plus clear covering with merged wing, tail and fuselage structure, servos and moving linkages, tank with fuel level, fuller engine exterior | 250–350 k | ≤ 60 | ≤ 18 | Corsair g2 (338 k, 57 surfaces) |
| **Full** | Balanced plus all visible internals merged per section, instanced fasteners, harness and radio, throttle linkage, clunk line, full engine exterior | 600–900 k | ≤ 110 | ≤ 24 | Gasser LOD2 (369–537 k); Corsair merged tests show triangle count is cheap when draw calls stay near 100 |
| Exploration | Every part addressable; engine internals | 1.5–2.5 M, streamed | Per assembly | Shared atlas set | [Other plan](aircraft-exploration-mode.md#budgets-provisional) |

Rules:

- Tiers bind to the existing **Aircraft detail** setting (low, balanced, full). Recommend the initial value from hardware and measured performance; keep saved overrides.
- Interior meshes carry two separate tags in the GLB node extras: a **cull class** (may be hidden beyond a distance) and a **shadow class** (may leave the shadow passes). [aircraft_detail.gd](../../app/render/aircraft_detail.gd) today derives one enclosed flag from a per-family material list, and only the Extra uses it for culling. Its shadow shortcut assumes an opaque covering casts the silhouette; under clear film that is false, so interior parts under clear film keep their shadows. Move both decisions to the tags in the owner of the behaviour and keep the Extra's appearance and cost unchanged as the existing installation.
- Which rule governs: a tier decides what is **loaded**; the distance rule (4 m, 18 m, unlimited by setting) then applies only to interior parts that tier loaded. Low loads no interior, so nothing is culled there. Unused interior GLBs are not loaded and allocate nothing.
- Godot generates LODs at import. No visible LOD copies inside a GLB.
- Each GLB stays under 50 MiB. Split interior content into add-on GLBs per section that the top tiers load on demand.
- Every tier has identical hinge nodes, pivots and wheel points. Contact hull, wheel points, propeller disc and any contact-mark structure come from one tier-independent source in `geometry.json` and are hash-pinned. Physics never reads a render tier.

### Runtime model

Use the imported-model route ([imported_model.gd](../../app/aircraft/imported_model.gd), bindings in `assets/aircraft/model-bindings.json`, generated manifest in `app/data/aircraft_models/`).

- **Frame.** Metres, +X right, +Y up, nose −Z. Scale the master by 0.206 once in the generator and record the factor. Root at zero, unit scale. Define datum D0 and its offset to the wing leading edge. Do not bake the 6.17° ground attitude into the root.
- **Names.** Unique stable ASCII. The adapter supplies `airplane` and `propeller`. Control surfaces get `*_hinge` nodes with local +X on the measured hinge line. The Spanish master names map to stable IDs in the export map.
- **Sections.** `openrc_section` on every mesh and pivot: `core`, `wing_left`, `wing_right`, `horizontal_tail`, `vertical_tail`, `engine`, `propeller`, `gear`. Interior parts belong to the section they would leave with.
- **Control surfaces.** Two ailerons, two flaps, two elevator halves, rudder. Derive each hinge from the master's control empties and horn pins; verify by sweeping the master rig and comparing the surface pose at sampled angles.
- **Linkages.** Lift the Stik's crank-and-rod solve into a shared, data-driven solver: per surface a servo pivot, arm radius, rod end points and horn point from the manifest. First record a pose snapshot of every current consumer over a full-travel sweep (the glow and electric Stik models, the flight presenter, `verify_controls.gd` and `inspect_model.gd`); no such test exists today. The refactor must reproduce those poses within 1e-9 m and 1e-9 rad. The 0.25 mm figure in the Stik code is a verification target, so the shared solver reports closure error and the test enforces it. The Extra EP's separate solver stays as it is unless a later step adopts it. The sim remains the only source of the hinge pose. This step owns the solver; the exploration plan only consumes it ([XPL-08](aircraft-exploration-mode.md#delivery-sequence)).
- **Throttle.** Servo arm, pushrod and carburettor lever follow the sim's carburettor opening through `apply_throttle`.
- **Propeller.** Rotor separate from the engine, spin axis and sense recorded, blur through the existing propeller-blur path with a measured disc.
- **Gear.** Wheel spin and tail-wheel steering helpers, contact landmarks and radii from the mesh. Strap flex only if the ground model supplies it. Retract variants export the stowed pose at frame 100 with all 101 samples, per the delivery contract.
- **Fuel level.** This plan owns a shared render component ([XPL-11](aircraft-exploration-mode.md#delivery-sequence) consumes it) that draws the liquid in the tank from sim fuel quantity and the body-frame specific force: a level plane clipped by the tank interior, with plane height from a precomputed fill-to-height table so volume is conserved. Slosh is a render-side damped response, clearly not a physical law; the [fuel plan](fuel-mass-balance.md) states that slosh needs its own law before it can affect flight. The component is shared with the exploration mode and available to any aircraft with a bound tank.
- **Lights, pilot.** None in the delivery; none added.

### Physics data

All values carry `{value, unit, kind, source}`. The model supplies geometry only.

| Block | Source and method |
| --- | --- |
| Geometry | Measured from the game scene: span, chords, areas, tail arms, dihedral, incidence, hinge lines, thrust line, wheel points. The author's area note (84.2 dm² modelled, 87.8 dm² in the kit manual) is recorded as a discrepancy, not corrected by scaling |
| Mass and balance | Inventory build-up from sourced component masses (kit manual range, published engine, servo, battery and propeller masses), positions from the model. Mesh volume and the engine's inherited part masses are not evidence. Balance point from the kit manual's range, recorded with its page |
| Inertia | From the inventory, cross-checked against the fleet's scaling relations |
| Aerodynamics | The shared fixed-wing law and the Stik-family coefficients as the first estimate, adopted in the order of the [physics baseline](fixed-wing-physics-unification.md). A thick symmetrical constant-chord wing with large surfaces; no aircraft-specific law |
| Controls | Travels from the kit manual, checked against rig clearance. Rates and expo through the existing profiles. Servo timing from the [servo plan](servo-dynamics.md) defaults |
| Propulsion | One coherent engine and propeller pair ([MGS-D3](#owner-decisions)). `glow_prop` solver with the gasoline installation used by the Big Gasser; its estimated engine block is the starting point, with the same "not validated" status |
| Fuel | `finite_liquid_fuel` with one bound tank. Capacity from the closed inner tank volume of the game scene, source "mesh volume, interpretive model". Pickup at the clunk |
| Ground | Wheel profiles and a contact hull from the drawn model; propeller ground clearance checked in level and three-point attitudes |
| Damage | `terminal_hull` first |
| Plausibility | Wing loading, power loading, static thrust to weight and stall speed stated in the data and in the catalog note |

The data loads only if valid. It runs on the qualified native backend with the GDScript reference kept for parity.

### Audio, smoke, cost

- Gasoline twin audio from the Big Gasser installation, retimed to this engine speed range ([audio plan](audio-realism.md)). No new recording is claimed.
- Exhaust smoke only if the existing system supports this outlet layout without a special case.
- Economy and damage dossier entries through their generators.

## Delivery sequence

| Step | Output | Exit |
| --- | --- | --- |
| MGS-00 | Remaining owner decisions; source custody record with hashes and acquisition recipe | First variant, installation, finishes and rights recorded (the name is decided) |
| MGS-01 | Tracked inventory generator and committed `inventory.json` for the first variant; evidence register for kit, engine, propeller, servo and fuel facts | Inventory reproduces from the pinned file hash |
| MGS-02 | Game scene: metres, datum, pivots, hinges, sections, cleaned export set; `geometry.json` | Measurements within declared tolerances; rig sweep comparison passes; propeller clearance known |
| MGS-03 | Export map and the **Low** tier GLB | Contract verifier passes; imports in the pinned Godot; winding and culling correct |
| MGS-04 | Material bake and atlases | Close views at 1080p compared with the master under the same light: thresholds for colour difference and silhouette deviation are declared in the step record before baking; owner review of the image pairs |
| MGS-05 | Model bindings, manifest, catalog entry hidden from players; Home and Workshop previews build; registration dry run | Every fleet-enumerating test in the [checklist](#fleet-registration-checklist) runs with the hidden entry and the failures are listed and fixed or assigned |
| MGS-06 | Physics data v2 for the chosen installation; native build lists and hash pins; trim, runway start, airborne start; native and reference parity | Valid data; trims; exact native and reference agreement on the standard cards; the actual backend confirmed as native |
| MGS-07 | Pose-snapshot test of current consumers, then the shared linkage solver; visible servo arms, pushrods, horns, throttle linkage | Existing consumers within 1e-9 of their snapshots; closure error at most 0.25 mm over full travel on this aircraft |
| MGS-08 | **Balanced** and **Full** tiers; cull and shadow tags in the shared detail code | Extra captures and frame cost unchanged within noise; interior shadows present under clear film; tier switch leaves no stale nodes |
| MGS-09 | Fuel-level component on the bound tank | Volume conserved over an attitude sweep; no cost when the tank is not visible |
| MGS-10 | Flight cards, God Test scenario, first engineering flights | The standard card completes without a terminal event; trim, stall, roll and climb figures fall inside the plausibility block or the difference is explained; open handling items listed |
| MGS-11 | Sound, wheel profiles, contact hull, economy and damage entries | Ground handling and crash cards pass |
| MGS-12 | Default finish and agreed additional finishes | Per-finish parity and rights recorded |
| MGS-13 | Performance and memory qualification per tier and host | Measured frame cost, draw calls, memory, VRAM, load time and package size; tiers accepted or revised |
| MGS-14 | Final fleet registration: the remaining lists, pins and tests from the dry run | Required CI green |
| MGS-15 | Experimental exposure decision | Catalog note states the limits; owner review and a recorded pilot flight, reported as acceptance and not as validation |
| MGS-16 | The other five variants: low wing, 5° forward sweep, 7.5° aft sweep, extended wing, biplane, behind the Variants button | Per-variant repeat of MGS-01 to MGS-15 where affected |
| MGS-17 | Assembly, mechanism and visual audit of every master against the manual, the plan and photos; repairs through the derivation generators | [Audit record](../research/mega-stick/2026-12-17-assembly-audit.md); no buried part, broken linkage or crank collision left unexplained |

**First useful build:** MGS-00 to MGS-06 with the Low tier: the aircraft flies privately. **Feature complete for one variant:** through MGS-15.

MGS-03 to MGS-05 can proceed while MGS-06 research runs. MGS-07 and MGS-09 own the two components shared with the exploration plan. If the exploration slice is scheduled first, do these two steps early under their MGS IDs; they depend only on the Stik and a bound tank, not on this aircraft flying.

## Fleet registration checklist

Compiled from the Big Gasser and Corsair integrations. Verify each item against current source before relying on it; there is no single canonical list.

- **Generated per aircraft:** `app/data/aircraft/<id>.json`, `app/data/workshop/<id>.json`, `app/data/aircraft_models/<family>.json`, `app/data/aircraft_customization.json` (through `assets/aircraft/customization-bindings.json`), `app/data/ground/<id>/wheel_profiles.json` and its map in `app/physics/wheel_profiles.gd`, economy catalog and cost profiles with their research sources.
- **Generator registration:** `research/aircraft-standardization/build_models.py`; the `--check` lists in `tools/ci/check-sources.sh` and `tools/ci/test_phases.py`; generator order from the [model packages guide](../aircraft/model-packages.md).
- **Catalog and lists:** `app/app_state/aircraft_catalog.gd`, telemetry contract and its generator, statistics profiles, stock FPV mounts, parked club models (opt in or exclude), audio installation tables, per-family hooks in `app/render/aircraft_detail.gd` (removed by the tag change in MGS-08).
- **Native and fleet:** `research/native-kernel/build.py` lists including liquid-fuel IDs, fleet hash pins, campaign lists, macOS domain pins, the fixed-wing fleet profile.
- **Paint:** `app/data/vehicle_paints.json`, paint assets and their build script and source note.
- **God Test:** `tools/godtest/catalog.py` and its tests.
- **Tests that enumerate the fleet:** catalog, crash energy, economy, powertrain audio, Workshop descriptor and experiments, trace metadata, render contract, UI aircraft, club pits, native start guard, telemetry contract, vehicle paint, scuff cache, statistics detector, FPV mounts, crash cost coverage.
- **Check separately:** AI companion pins, Home preview costs and caches, package and export filters, `.gitattributes` line-ending rules. Natural Random keeps its own versioned aircraft list and is not updated.

## Verification

- **Asset.** The delivery contract's checklist on every GLB and tier: clean open, export, re-import, units, datum, names, rest poses, sections, motion sweeps, clearance, counts, deviation from the master (maximum and 95th percentile), silhouette overlays front, side and top. The verifier must fail on a removed node, a missing section tag and a missing texture, on disposable copies.
- **Physics.** Data conformance; trim and standard flight cards; the [numerical checks](../tools/physics.md#numerical-change-checks) for any shared-law change; native and reference parity; replay of a preserved tape. Exact replay alone does not establish numerical correctness.
- **Shared changes.** The linkage solver, the enclosed tag and the fuel-level component each prove an unchanged result on the existing consumer (Stik, Extra) before the new aircraft uses them.
- **Graphics independence.** The same command tape gives identical simulation state on every detail tier. The hash of the contact hull, wheel points and propeller disc is equal across tiers, and a test fails if any of them is read from a tier mesh.
- **Performance.** On real hardware at 1920×1080 first, then higher resolutions, 1280×720 last; Apple Silicon at native Retina pixels. Hosts: the integrated-GPU test hosts for the low end, a mid-range machine, the RTX desktop and an M1, following [host limits](../tools/test-hosts.md). Record output, drawable and internal 3D pixels, frame cost, draw calls, primitives, memory, VRAM, import and load time, Home switch time and package bytes. Each result qualifies only its configuration.
- **Claims.** Software checks, physical validation, pilot acceptance and target-hardware performance are reported separately. Physical validation is not available: there is no flight data for this airframe with this engine.

## Low-end outlook

Realistic expectation before measurement, to be confirmed or corrected in MGS-13:

- **High-end and mid-range:** Full or Balanced. Triangle counts of several hundred thousand are within what the fleet already draws when draw calls stay near 100.
- **Low-end integrated GPUs:** the Low tier, opaque finish, should cost about what the Timber and X8 cost today. The clear-covering look does not reach this class at 1080p without the dithered film, and that needs measuring.
- **What is lost on Low:** the see-through structure and visible linkages. What is kept: silhouette, moving surfaces, engine exterior, finish, sound, and identical flight.

## Risks

| Risk | Mitigation |
| --- | --- |
| Reduction effort is large and manual review is needed | Export map by collection and name pattern first; review by section; ship Low before the interior tiers |
| Modifier evaluation changes materials or breaks manifold surfaces | Verify materials on evaluated meshes; per-object deviation report |
| Pivots and hinges are implied by drivers, not stored | Derive from control empties and horn pins; sweep comparison against the master rig |
| Memory during authoring (7.4 GB for one evaluated pass) | Run heavy steps on a larger host; process per section |
| Engine and propeller mismatch produces an implausible aircraft | MGS-D3 before any physics data |
| Estimated mass and balance on a model without them | Inventory with sources, plausibility block, experimental status and note |
| Transparency cost and sorting | Three film treatments by tier; measured before acceptance |
| Package growth: tiers × variants × finishes | Shared interior add-on GLBs per section; size report per variant; limit finishes per variant |
| Third-party marks | Rights review; neutral default finish and generic labels until cleared |
| Disk on the development VM (7 GB free after the download) | Scratch on the larger hosts; delete working copies after each step |

## Owner decisions

| ID | Decision | Options | Recommendation |
| --- | --- | --- | --- |
| MGS-D1 | Catalog name and ID | **Decided by the owner, 17 December 2026** | **Mega Stick**, ID `mega-stick`. The source delivery keeps its own name in custody records only |
| MGS-D2 | First variant | Any of the six | 01 High wing: fits the contract without new capabilities |
| MGS-D3 | Installation the physics models | **Decided by the owner, 17 December 2026** | **GP123 with a 26×12 three-blade propeller**, main gear raised 70 mm for ground clearance, tail ballast for balance. The drawn propeller is scaled about its hub in the derived mesh; the GP123 curve reuses the Big Gasser's estimated installation. The catalog note states the estimate |
| MGS-D4 | Hardware target for the first release | High and mid-range only; or all three tiers | Build Low first because it is the quickest path to flight, then decide exposure per tier from MGS-13 |
| MGS-D5 | Finishes and marks | Which of the 59 finishes to port; whether brand names stay | A neutral clear-film default plus owner-original finishes; hold finishes with third-party marks for a rights review |
| MGS-D6 | Where the master lives | Drive only; a release asset; external storage with hashes | Hashes and recipe in the repository, files outside Git |
| MGS-D7 | Variant ambition | Stop at conventional variants; or fund sweep and biplane capabilities | Conventional variants first; treat sweep and biplane as separate physics work with their own gates |
