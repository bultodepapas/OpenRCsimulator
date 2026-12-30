# Mega Stick · Experimental ultra-detailed aircraft

The owner's Ultra Stick Blender delivery as a flyable aircraft: an Ultra Stick 30cc-class airframe with a GP123 twin and a 26×12 three-blade propeller. Steps MGS-00…17. The Ugly Stik stays the flight reference.

**Status.** Six wing variants fly, marked experimental, with stock finishes, working detail settings and native physics. Mass, balance, power and handling are estimates, and no real aircraft of this kind has been tested. Still open: linkages and fuel level on the flying model, a control clearance sweep, custom-paint shell defects, rights review, performance and pilot acceptance.

**Try it.** Home → **Mega Stick** → **Variants** for the wing, **Change skin** for the finish, **Explore This Model** for the parts. [Asset guide and finishes](../../assets/aircraft/mega-stick/README.md) · [Exploration mode](aircraft-exploration-mode.md) · [Blender delivery contract](../aircraft/BLENDER-AIRCRAFT-DELIVERY.md)

## What exists

| Area | Now | Owner |
| --- | --- | --- |
| Variants | High wing, low wing, 5° forward sweep, 7.5° aft sweep, extended wing and biplane. Each has its own ID, data, geometry, wheel profile and paint kit. All use fixed taildragger gear and no simulated flaps | [Catalog](../../app/app_state/aircraft_catalog.gd) · [data](../../app/data/aircraft/mega_stick.json) · [variant record](../research/mega-stick/2026-12-18-variants.md) |
| Physics estimate | Ugly Stik family coefficients at geometric similarity, with planform, sweep, tail and ballast changes per variant. The biplane is an equivalent monoplane. The engine reuses the Big Gasser's estimated GP123 | [Generator](../../research/mega-stick/build_aircraft.py) · [evidence](../research/mega-stick/2026-12-17-evidence.md) |
| Ground | Main legs 70 mm longer, raked forward on three variants, idle at 1,250 rpm so parked wheels hold the propeller | [Ground checks](../../app/tests/test_mega_stick_variants_ground.gd) |
| Visual layers | Film, timber and Revision B hardware as mesh libraries over each variant's compact GLB | [Binding](../../app/aircraft/mega_stick_covering.gd) · [mechanical audit](../research/mega-stick/2026-12-21-mechanical-audit.md) |
| Finishes | Ruby Film by default, plus the [paint registry](../../app/data/vehicle_paints.json) entries for every variant | [Skin guide](../../assets/aircraft/mega-stick/SKINS.md) |
| Fleet | Native rosters, telemetry, economy, wheel profiles, FPV mounts, God Test and Workshop | [Generators](../../research/mega-stick/README.md) |

**Aircraft detail** decides what the stock model loads:

| Setting | Film | Timber | Engine, gear and wheels |
| --- | --- | --- | --- |
| Low | Opaque | Not loaded | Compact, from the GLB |
| Balanced | Translucent where the finish allows | Within 18 m | Revision B |
| Full | Same | At every distance | Revision B |

Solid finishes never load timber. Physics is the same at every setting. Custom paint kits keep the original shell and its atlas.

## Open work

| Step | Remaining |
| --- | --- |
| **MGS-04** | The remeshed shell used by custom kits still shows [streaks and gaps](../research/mega-stick/2026-12-17-low-tier.md#open-skin-defect-mgs-04). The stock layers avoid it but have no player atlas. Owner review of finishes against the masters |
| **MGS-06** | Clearance sweep of every moving surface, and pilot flights on the swept wings. Their aileron travel was corrected on 30 December 2026: [build_visual.py](../../research/mega-stick/build_visual.py) measured the chord from a hinge line that ignored the sweep, which gave 16.9° (aft) and 58.5° (forward). Measured along the swept hinge the chords are 100 and 101 mm, so both now get 38°, like the other variants. In the flight-test card, full-aileron roll at 1.3 times the stall speed went from about 145 to 280°/s (aft) and from 410 to 287°/s (forward); the straight high wing rolls at 262°/s |
| **MGS-07** | One shared, data-driven linkage solver, then visible servo arms, pushrods, horns and throttle linkage in flight. Today the [Stik](../../app/aircraft/ugly_stik_controls.gd) and [electric Extra](../../app/aircraft/extra_300_electric_linkage.gd) each have their own, and the flying Mega Stick has none |
| **MGS-08** | Shared cull and shadow tags in [aircraft_detail.gd](../../app/render/aircraft_detail.gd), which still uses a material list for the Extra. A detail change after a wreck is prepared can keep the earlier hardware |
| **MGS-09** | Fuel-level component on a bound tank |
| **MGS-10** | Pilot flights and the open handling items. Fleet-check exceptions: `Cnp` on four variants and `CYβ` on the extended wing and biplane, all [recorded](../research/mega-stick/2026-12-18-variants.md#what-a-variant-changes) |
| **MGS-11** | Ordinary exhaust: show smoke exists since SM-28 (wingtips, tail and both mufflers), but the engine has no exhaust source. Check sound at this engine speed |
| **MGS-12** | Rights review per finish |
| **MGS-13** | Frame cost, draw calls, memory, VRAM, load time and package size per setting and host |
| **MGS-15** | Owner and pilot acceptance, reported as acceptance and not as validation |
| **MGS-16** | Simulated flaps, retracting gear on the low, swept and biplane wings, and a true two-wing biplane model, including the [measured shelter of the upper wing above 60°](../research/flight-dynamics/wings-past-the-stall.md#two-wings). Each is a separate capability |

Known runway limits: some paved Phoenix strips and native test conditions refuse a start because idle thrust exceeds what the wheels hold. [Details](../research/mega-stick/2026-12-18-variants.md#runway-starts)

## Contracts

- The delivered `.blend` files stay unchanged and outside Git. Record hash and recipe in [custody](../../assets/source-deliveries/ultra-stick-delivery/README.md). Keep working copies on `F:` on the Windows workstation.
- A shape change is a configuration with its own ID and data, never a skin.
- Contact hull, wheel points and propeller disc come from one source that no visual setting changes. Physics never reads a render mesh.
- Metres, +X right, +Y up, nose −Z, 0.206 m per model unit, applied once. Every mesh has an `openrc_section`, and interior parts leave with their section.
- The simulation is the only source of hinge pose. Presentation follows it.
- Each variant exports its own GLB, below 50 MiB. Godot makes the LODs.
- Under clear film, interior parts must keep their shadows.

### Geometry and materials

Rules for new exports from the masters, shared with the exploration packs:

1. Evaluate all modifiers first, then check materials. Remove archives, cutters, studio and diagnostic objects.
2. Merge by section, motion group and material. Object and material count cost more than triangles. The [Corsair study](../research/f4u-corsair/F4U-18/README.md) went from 15–22 ms to about 1 ms after merging.
3. Instance repeated fasteners. Bake bevels, threads and grain.
4. Dissolve coplanar faces on flat wood and keep outlines and lightening holes. Never use global decimation: it dents skins and moves hinge lines.
5. Rebuild film as a sparse grid in its own meshes, separate from timber.
6. Remove a hidden face only after checking every pose, hatch and crash separation.
7. Keep engine internals for the exploration asset.

Proposed ceilings until MGS-13 measures them: Low 60–90 k triangles, Balanced 250–350 k, Full 600–900 k, with at most 110 mesh nodes and 24 materials.

### Shared components

**Linkage solver (MGS-07).** Record a pose snapshot of every current consumer over full travel first. The shared solver must reproduce them within 1e-9 m and 1e-9 rad, report closure error, and stay within 0.25 mm on this aircraft. Inputs per surface are servo pivot, arm radius, rod ends and horn point. The throttle linkage follows the simulated opening. The [exploration mode](aircraft-exploration-mode.md) consumes it and adds no second solver.

**Fuel level (MGS-09).** A level plane clipped by the tank interior, with height from a fill table so volume is conserved, driven by simulated quantity and body specific force. Slosh is a render-side response only. A physical slosh needs its own law in the [fuel plan](fuel-mass-balance.md). A hidden tank costs nothing.

Both must leave the Stik and Extra unchanged before this aircraft uses them.

## Acceptance

- **Asset:** clean export and re-import, names, datum, pivots, sections, motion sweeps, clearance, deviation from the master and silhouettes. The verifier must fail on a removed node, a missing section or a missing texture.
- **Physics:** valid data, trim, standard cards, native and reference parity, and preserved replay. The same command tape gives the same state at every detail setting.
- **Performance:** real hardware at 1920×1080 first, then higher, then 1280×720, and native Retina on Apple Silicon. Cover integrated graphics, a mid-range machine, the RTX desktop and an M1. [Hosts](../tools/test-hosts.md) Each result qualifies only its configuration.
- Report software checks, physical validation, pilot acceptance and performance separately. There is no flight data for this airframe with this engine.

## Owner decisions

| ID | Decision | State |
| --- | --- | --- |
| MGS-D1 | Name and ID | **Decided, 17 December 2026.** Mega Stick, `mega-stick`. The delivery keeps its own name in custody records |
| MGS-D2 | First variant | High wing, now the reference installation |
| MGS-D3 | Installation | **Decided, 17 December 2026.** GP123 with a 26×12 three-blade, main gear 70 mm longer, tail ballast |
| MGS-D4 | Hardware target of the first release | Pending. Decide exposure per detail setting from MGS-13 |
| MGS-D5 | Finishes and third-party marks | Pending. Keep Ruby Film as default and use neutral labels until marks are cleared |
| MGS-D6 | Where the masters live | Recommended and in use: hashes and recipe in the repository, files outside Git |
| MGS-D7 | Variant ambition | All six fly as estimates. A dedicated sweep or biplane law remains separate work with its own gates |

## Delivery sequence

| Step | Delivered |
| --- | --- |
| MGS-00…01 | Custody record, inventory and evidence register |
| MGS-02…03 | Geometry, pivots, sections and the compact GLB for each variant |
| MGS-04, MGS-08, MGS-12 | Stock covering, timber, detail settings and finishes. [48 combinations checked](../research/mega-stick/2026-12-20-covering.md) on 20 December, before the later finishes |
| MGS-05, MGS-14 | Bindings, manifests, catalog, costing and native registration |
| MGS-06, MGS-10 | [First flight data and cards](../research/mega-stick/2026-12-17-low-tier.md) |
| MGS-11 | Wheel profiles, contact hull, gasoline audio and economy |
| MGS-16 | [Five more variants](../research/mega-stick/2026-12-18-variants.md) with corrected gear, hull and biplane height |
| MGS-17 | [Assembly audit](../research/mega-stick/2026-12-17-assembly-audit.md), [mechanical Revision B](../research/mega-stick/2026-12-21-mechanical-audit.md) and its game integration |

Sources: [delivery review](../research/mega-stick/2026-12-17-delivery.md) · [model packages and generator order](../aircraft/model-packages.md) · [aircraft contract](../AIRCRAFT_CONTRACT.md) · [physics baseline](fixed-wing-physics-unification.md)

## Fleet registration checklist

There is no single canonical list. Confirm each item in current source when adding an aircraft or variant.

- **Per aircraft:** aircraft, Workshop, model, customization, wheel-profile, economy and cost records, each through its generator.
- **Generators and CI:** `research/aircraft-standardization/build_models.py`, the check lists in `tools/ci/check-sources.sh` and `tools/ci/test_phases.py`.
- **App lists:** catalog, telemetry contract, statistics profiles, FPV mounts, parked club models, audio tables, vehicle paints and detail hooks.
- **Native:** rosters and pins in `research/native-kernel/build.py`, fleet hashes, campaign lists and the macOS domain.
- **Tests that list the fleet:** catalog, crash energy and cost, economy, powertrain audio, Workshop, trace metadata, render contract, UI aircraft, club pits, native start guard, telemetry, paint, scuff cache, statistics and FPV mounts.
- **Also check:** God Test catalog, AI companion pins, Home preview costs, package filters and `.gitattributes`. Natural Random keeps its own list.
