# Local lights with ray tracing off

**Purpose.** Real local light on the aircraft, vehicles, people and ground in the normal renderer: a lamp must light what it points at, with the right colour, from the right aperture. Most sources below are in the code. Exposure calibration, occlusion gates and device cost are open.

Field World owns allocation, vehicle and scenery owners supply installations and state, VQ qualifies each renderer. The work extends FW-RGB-17/18, FW-23, FW-35, FW-91–94, RCV-38, DR-32, SC-09, L15c and FW-84. [Owners](../TRACKS.md) · [Light budget](adaptive-lighting-budget.md) · [Night-flight qualification](night-flight-lighting.md) · [Ray tracing](optional-ray-tracing.md)

## Implementation and verification

The lens or halo shader is unshaded and additive, so it lights nothing. Each visible source needs a native light bound to the same optical state.

| Source | In the code | Evidence |
| --- | --- | --- |
| Removable LED kit | Workshop **None / Fit automatically**, separate from power, saved with the build; factory lamps stay independent. 5 mm lens, or 3 mm where the seat is narrow. A rejected seat gets no lamp and no light. [Fitter](../../app/render/world/aircraft_lights.gd) · [Profile](../../app/render/lighting/lighting_profile.gd) | [Daylight comparison](../research/night-flight-lighting/fitted-wingtip-2026-12-12.jpg) · [Geometry checks](../../app/tests/test_lighting_physical_geometry.gd) · [Player guide](../AIRCRAFT-LIGHTING.md#fit-or-remove-bulbs) |
| Wingtip, tail and strobe | One spot per aperture, driven by the lens material and the displayed clock. The [wash](../../app/render/lighting/lamp_wash.gd) remains for tape that leaves a grant free and as the lamp the RT selector knows. [Aperture lights](../../app/render/lighting/lighting_vfx.gd) | [Receiver fixture](../../app/tests/test_lighting_spill_receivers.gd) |
| Landing beams (FW-35) | 16° half-angle, inverse-square, 80 m, aimed 6° down; 700 cd shared between the accepted apertures. The spot starts at the lens apex. | [Falloff and integration](../research/night-flight-lighting/landing-beam-2026-12-12.json) · [Approach readbacks](../research/night-flight-lighting/landing-approach-2026-12-12.json) |
| Helicopter and electronics | A real spot per navigation lamp and [equipment indicators](../../app/render/lighting/equipment_indicator.gd) for the HX-700 and ION. [Helicopter](../../app/render/rotor/heli_night_lights.gd) | [Fixture](../../app/tests/test_heli_night_lights.gd) |
| Trucks (RCV-38) | Night weight follows the World's sun, also in legacy mode. MT8 head, brake and reverse lamps are bound to its lens surfaces; Monster Car 2 keeps its beams, neon and rear spill. Dust, exhaust and wet effects use lit materials. [Activity](../../app/vehicles/ground/ground_scene.gd) · [MT8](../../app/vehicles/ground/ground_effects.gd) · [Monster Car 2](../../app/vehicles/ground/monster_car_2_lights.gd) | [Road receivers](../../app/tests/test_rcv_ground_effects.gd) · [Paint and neon](../../app/tests/test_rcv38_lights.gd) |
| Race course (DR-32) | A light on the next gate's top rail and a spot per start lamp, on the accepted race clock. [Course](../../app/vehicles/multirotor/race_course_visual.gd) | [Race fixture](../../app/tests/test_mr_activity_race.gd) |
| Runway | Real edge, threshold and REIL lamps and an aerodrome beacon; `--runway-lamps=off`. The nearest powered stake replaces its painted pool. [Lamps](../../app/render/landscape_upgrade/runway_lamps.gd) | [Runway fixture](../../app/tests/test_landscape_lighting.gd) |
| Club (SC-09, FW-92, L15c) | Two work lights per pit shelter, and a red flagpole beacon with a 2 s cycle and a steady dim state for reduced flashes. On High with native shadows nearby parked aircraft, shelter and cloth cast. [Fixtures](../../app/render/landscape_upgrade/club_fixtures.gd) | [Receivers and occlusion](../../app/tests/test_club_fixture_receivers.gd) |
| Home hangar | The selected aircraft uses the same navigation lights at Home's held time. [Home](../../app/ui/home_scene.gd) | [Cache tests](../../app/tests/test_ui_home_preview_cache.gd) |

**Measured so far** on software renderers and an Intel UHD 630 at 1920×1080: colour separation of both tips, MT8 brake and reverse spill, runway falloff (22.8% of the red increment at twice the distance against 23.1% predicted) and occlusion behind a wing and a flag. These are functional results, not frame-time or realism evidence. [Satellite results](../research/night-flight-lighting/raster-receivers-2026-12-12.json)

## Open work

### Next: exposure milestone

The lamp signal reaches the turf, but the display does not always show it. On Forward+ at 2 m the landing light measured the same scene-linear peak with the field on and off (0.00075) while adapted exposure moved from 49,131 to 5,881, and at fixed-SDR night the footprint stayed black. [Readbacks](../research/night-flight-lighting/landing-footprint-hdr-2026-12-12.json) · [Probe](../../app/tests/probe_landing_approach_hdr.gd)

- Calibrate the selector's sky, field fixtures and landing spot together, with one neutral card and the pilot view at noon, blue hour and night. Log pre-display ON−OFF, exposure and 8-bit output per source.
- Hold beam power, the paired-aperture budget and falloff fixed.
- Require a resolved turf signal at 5 m at night. Check near-footprint peak, p99 and newly saturated area. Rerun the seven [approach comparisons](../../app/tests/test_landing_approach_lighting.gd) on both renderers.
- Then migrate one source at a time from capped energy to uncapped contribution with a single adaptation model. Receiver irradiance before exposure must stay constant across the exposure sweep.

**Absolute photometry.** 700 cd is an estimate for a 3 W LED behind a 15° lens. It needs a documented peak intensity and angular distribution from a representative RC lamp.

### Aircraft

- **Strobe grant.** One separate grant represents one of several simultaneous flashes. The tail marker gets a slot only after tips and tape.
- **Tape.** Sample by arc length, normal and pattern; split at bends and colours. On High compare a native area light with the spot approximation ([limits](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/AreaLight3D.xml)); no area light is used today.
- **Creator imports.** A model without a registered customization companion needs a binding provider that pins source, scale and axes, host IDs, fitter revision and accepted layout, used in preview, save, reload and trial. Show unsupported deformation or an ambiguous seat in Workshop's support details. [Import contract](night-flight-lighting.md#performance-reuse-and-import-delivery) · [Preflight](../../app/workshop/creator/glb_preflight.gd)
- **Player evidence.** Record the wingtip at noon with the kit absent, fitted and off, on, and removed again, through the real controls; then dusk under AUTO, night, and two independent copies. Verify Home, Workshop, trial, flight and reload.
- **Distance.** Drive the unresolved halo from directional intensity: equal candela with different diameters must agree within 10% in the far field. An unpowered lamp gets no halo.
- **Factory apertures.** Verify Turbo Lumber's navigation and paired cowl beams under OFF and ALL with both kit choices: one light contribution per aperture.
- **Helicopter and airship.** Test NAV, the armed beacon, and stopped and fast rotors. Replace the warm fill where coloured sources explain it. Cover the airship's inherited and preset profiles.
- **Clear optics.** On Compatibility, Mobile and Forward+ orbit the lens against canopy glass and an opaque blocker with bloom off. Reject sorting flicker and any lens seen through the blocker.

### Vehicles, weather and effects

- **Night drive.** Drive a painted truck past a fixed lamp and brake beside a wall. The highlight crosses the clearcoat, tyres stay matte and the wall picks up red: linear increment > 0.01 and ≥ 2× green and blue, back to the running-lamp baseline after release. Exercise Home → drive with legacy night, evening, explicit night and noon.
- **Wet driving in motion**, with overdraw and GPU time.
- **Paint.** Repeat the unlit-pigment check with wet grime, Low detail and two differently painted instances, and compare lamps-off paint in Home's full-moon and moonless presets.
- **MT8 shell.** Remove it in the garage and check every lens and light against its body or chassis mount.
- **Monster Car 2 underglow.** Split the single centred source only if the near-side target or chassis occlusion fails.
- **Storm lightning (FW-84).** Capture one event before, during and after on matte ground and a wet target. Full lights the world by direction, Reduced shows only the reduced flash, Off shows none. Rain streaks now only brighten what is behind them; confirm dark rain between flashes.

### Field and hangars

- **Regional lights.** Façades and distant beacons have no local sources. Admit approachable ones by distance and fade each painted pool as its light gains power. A photographic panorama cannot be relit.
- **Powered parked aircraft.** Placements are unpowered. For one ready-bay example, record equipment and power on the placement, export its aperture through the [baker](../../tools/scenery/bake_parked_aircraft.gd), use a small overlay and a pooled grant, and keep shared paint immutable. An energized copy must leave its neighbour's lenses dark.
- **Shelter and flag in motion.** Require > 0.01 linear at wing and bench height, no spill above the roof and preserved spill through open sides. View both flag faces in wind, with another country texture, on pause, with reduced flashes and with field lights off.
- **Overlap on shared ground.** Mobile and Compatibility allow eight spots and eight omnis per mesh. Reserve landing, head and brake lights first. If runway coverage fails, split the rendered ground and measure the draws.

## Contracts

- **Installation is not power.** Time of day, a flash's dark interval, reduced flashes and quality never install or remove hardware. A fitted, unpowered lamp stays visible and reflects light. None means no bulb, tape, halo or grant. Saves without the choice keep legacy behaviour until the player changes it. [State contract](night-flight-lighting.md#installation-state-and-attachment-contracts)
- **Real parts.** 5 mm and 3 mm round lamps ([RC sets](https://www.davesrce.com/navigation-lights), [3 mm drawing](https://www.kingbrightusa.com/images/catalog/spec/WP710A10ID.pdf), [5 mm variants](https://www.kingbrightusa.com/webimages/2021/ecatalog/files/basic-html/page28.html), [strobe module](https://flytron.com/products/strobon-v2-navigation-light)). Keep part dimensions through import scale and zoom.
- **Seating.** Prefer builder sockets and authored overrides, then derived candidates on rigid skin. Project the contact pad onto the mesh and require full coverage: ≤ 0.5 mm gap, ≤ 0.15 mm unintended penetration. If neither package fits, omit the zone and show why. Beam pose within 0.5 mm and 2° through articulation.
- **One state for lens and light.** Same pattern, pulse and displayed pose, on the accepted flight clock or Workshop's isolated clock. Combine colours in linear RGB; normalize chromaticity to unit luminance before applying candela measured on a coloured source. One light contribution per aperture.
- **Passive finishes stay passive.** Pigment, vinyl and livery maps are not light sources. Exclude 2D widgets and passive markings from source discovery.
- **Grants.** Levels, caps and priorities belong to the [light budget](adaptive-lighting-budget.md). Revoke before granting, darken lost sources at once, reuse nodes, and hold a strobe's assignment between pulses. A disabled feature allocates nothing per frame.
- **RT handoff.** The [controller](../../app/render/ray_tracing/controller.gd) scans `NightKit` and named field roots and rescans every 120 frames. Before sharing a new light agree its ID, role, node, aperture pose and release notice with the RT owner. Test move, role change, teardown and fallback for stale or duplicate light.

## Acceptance

- **Receiver.** Matched OFF, lens-only and light-only captures at one tick and exposure, linear tone curve, matte targets, no bloom, GI or reflections. On axis, the increment ratio at two distances is within 10% of the windowed inverse-square law; outside the cone or range it stays within readback noise. A saturated lamp gives its channel ≥ 2× the others and > 0.01. A swapped colour or reversed axis must fail.
- **Opaque blockers.** Blocked increment ≤ 5% of exposed; exposed within 10% of unobstructed. If an unshadowed fallback leaks above that, the configuration stays unqualified. For a proven Standard failure try one bounded shadow-map grant under S08. [Rejected shadow trials](shadows.md#rendering-ownership-and-limits)
- **Cost on hardware.** Three interleaved runs each of stock, candidate and OFF, ≥ 30 s warmup and ≥ 60 s collection. Test Club solo and the maximum roster with smoke, truck and pit, and night race. Against OFF at p95: ≤ 0.25 ms main thread; GPU ≤ 1.0 ms on Standard, ≤ 1.5 ms with Show, ≤ 2.0 ms on High; whole frame 16.67 ms. Cold fitting ≤ 20 ms p95 on the main thread. Start at 1080p on integrated Compatibility and discrete Forward+, and at native pixels on Apple Silicon. [Budgets](night-flight-lighting.md#renderer-and-whole-scene-cost-fw-rgb-0613) · [Timing director](../../tools/trailer/README.md#real-time-lighting-measurements) · [Apple targets](apple-silicon-performance.md)
- **Delivery.** Day, dusk and night motion on paint, metal, rough ground and film; LOD and slot handoffs; two worlds; Home → Workshop → trial → flight; reset; 30, 60 and 144 FPS at equal ticks. Regenerate affected proofs, check stale-companion copies, and verify that physics records match with lights on and off. [Package gates](night-flight-lighting.md#verification-and-delivery)
