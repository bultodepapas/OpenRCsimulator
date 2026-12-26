# Local lights in the normal renderer

This page covers real lamps with ray tracing off: which lamps light their surroundings, how many are drawn, and what is left to do. A lamp must light what it points at, with the right colour, from the right place.

[How lighting works](../LIGHTING.md) · [Plan and order (Phase E)](dynamic-lighting.md#phase-e--night-and-lamps) · [Pilot controls](../AIRCRAFT-LIGHTING.md) · [Night-flight qualification](night-flight-lighting.md) · [Ray tracing](optional-ray-tracing.md)

**State.** Most lamps below work. Brightness calibration, blocking by solid parts and cost on real devices are open. Field World owns the shared budget, vehicle and scenery owners supply lamps and their state, and VQ checks each renderer. The work extends FW-RGB-17/18, FW-23, FW-35, FW-91–94, RCV-38, DR-32, SC-09, L15c and FW-84. [Owners](../TRACKS.md)

## Levels and budget

**Settings → Graphics → Scene lights** sets how many local lights are drawn, for the normal renderer and for ray tracing.

| Level | Adds |
| --- | --- |
| 1 · Essential | The fitted landing or guidance light. No optional lights |
| 2 · Nearby | Useful lights near the player |
| 3 · Balanced | Local scenery lights |
| 4 · Decorative | Accents |
| 5 · Maximum | Every installed, powered light, up to the renderer's limits |

- A level adds capacity. It never changes how bright a lamp is, or the player's switches.
- **Manual** keeps the chosen level, even below 60 FPS.
- **Automatic** should pick the highest level that holds 60 FPS at 1920×1080 (16.67 ms per frame) in the full scene. If even Essential misses that, it should use Essential and report the measured FPS. **Today Automatic keeps the original light allocation**, because no recommendation has been measured. `-- --managed-scene-lights` tests the experimental one.

- [Policy](../../app/render/lighting/scene_light_policy.gd): levels, **provisional count caps** per renderer and light type, and the experimental recommendation. That recommendation only maps the graphics detail level to a lighting level; it measures nothing.
- [Selector](../../app/render/lighting/scene_light_selector.gd): ranks **field** fixtures by reservation, importance, visible contribution and coverage, and keeps current lights when tied. Its only reservation is for runway markers. A refused lamp can keep its visible lens or marker. Aircraft spill has a [separate budget](../../app/render/lighting/lighting_scene_budget.gd), and every other lamp is only [counted](../../app/render/lighting/scene_light_occupancy.gd), so nothing yet protects landing, head or brake lights ([LGT-52](dynamic-lighting.md#e2--one-budget)). In Automatic the selector and the count do not run; aircraft spill is still ranked, and limited by aircraft lighting quality.
- [RT selection](../../app/render/ray_tracing/light_selection.gd) uses the lights actually admitted. At Maximum it offers all of them.
- Level changes were verified on an [RTX 3060 Ti](../research/night-flight-lighting/adaptive-uranio.json) and an [Intel UHD 630](../research/night-flight-lighting/adaptive-primis.json)

**Maximum at 1080p**, dark Club scene with 17 powered local lights, 60 s of active simulation. P95 is whole-frame time.

| Device and renderer | Active lights | Mean FPS | P95 |
| --- | ---: | ---: | ---: |
| RTX 3090, normal | 17 | 372.92 | 3.19 ms |
| RTX 3090, Full RT | 17 | 164.04 | 7.14 ms |
| Apple M1, Forward+ Metal | 17 | 29.49 | 36.23 ms |
| Apple M1, Mobile Metal | 13 | 54.67 | 20.15 ms |

The normal Windows row used production physics and the RT package reference physics, so the two rows are not a pair. On the RT package itself, Full added 0.55 ms at p95. On Mobile, four shelter spots hit the per-surface limit. [Windows, with receiver checks to 32 lights](../research/night-flight-lighting/adaptive-windows-maximum.json) · [M1, including Retina](../research/night-flight-lighting/adaptive-angela.json)

## What each lamp lights

The lens or halo shader adds light to the picture but lights nothing. Each visible source needs a real light that follows the same state.

| Source | In the code | Evidence |
| --- | --- | --- |
| Removable LED kit | Workshop **None / Fit automatically**, separate from power, saved with the build; factory lamps stay independent. 5 mm lens, or 3 mm where the seat is narrow. A rejected seat gets no lamp and no light. [Fitter](../../app/render/world/aircraft_lights.gd) · [Profile](../../app/render/lighting/lighting_profile.gd) | [Daylight comparison](../research/night-flight-lighting/fitted-wingtip-2026-12-12.jpg) · [Geometry checks](../../app/tests/test_lighting_physical_geometry.gd) · [Player guide](../AIRCRAFT-LIGHTING.md#fit-or-remove-bulbs) |
| Wingtip, tail and strobe | One spot per aperture, driven by the lens material and the displayed clock. The [wash](../../app/render/lighting/lamp_wash.gd) remains for tape that leaves a grant free and as the lamp the RT selector knows. [Aperture lights](../../app/render/lighting/lighting_vfx.gd) | [Receiver fixture](../../app/tests/test_lighting_spill_receivers.gd) |
| Landing beams (FW-35) | 16° half-angle, inverse-square, 80 m, aimed 6° down; 700 cd shared between the accepted apertures. The spot starts at the lens apex. | [Falloff and integration](../research/night-flight-lighting/landing-beam-2026-12-12.json) · [Approach readbacks](../research/night-flight-lighting/landing-approach-2026-12-12.json) |
| Helicopter and electronics | A real spot per navigation lamp and [equipment indicators](../../app/render/lighting/equipment_indicator.gd) for the HX-700 and ION. [Helicopter](../../app/render/rotor/heli_night_lights.gd) | [Fixture](../../app/tests/test_heli_night_lights.gd) |
| Trucks (RCV-38) | Beams have estimated candela values and inverse-square falloff ([results](../research/dynamic-lighting/phase-0-2026-12-22.md#trucks-and-crash-fire-lgt-02-lgt-03)). A faint sky-coloured fill (`NightSkyFill`) still follows the truck at night; LGT-12 removes it. Night weight follows the World's sun, also in legacy mode. MT8 head, brake and reverse lamps are bound to its lens surfaces. Monster Car 2 has beams, neon and brake light on every renderer, and a faint tail pool only on High. On Mobile it would pass the limit of eight spots per mesh; Compatibility allows 16 and could show it (LGT-52). Dust, exhaust and wet effects use lit materials. [Lamp values](../../app/vehicles/ground/ground_lamps.gd) · [Activity](../../app/vehicles/ground/ground_scene.gd) · [MT8](../../app/vehicles/ground/ground_effects.gd) · [Monster Car 2](../../app/vehicles/ground/monster_car_2_lights.gd) | [Road receivers](../../app/tests/test_rcv_ground_effects.gd) · [Paint and neon](../../app/tests/test_rcv38_lights.gd) |
| Race course (DR-32) | A light on the next gate's top rail and a spot per start lamp, on the accepted race clock. [Course](../../app/vehicles/multirotor/race_course_visual.gd) | [Race fixture](../../app/tests/test_mr_activity_race.gd) |
| Runway | Real edge, threshold and REIL lamps and an aerodrome beacon; `--runway-lamps=off`. In airplane flights every stake has its own lamp and the painted pools are hidden. In other sessions, or with aircraft lighting quality at Low, only the nearest powered stake gets a real light in place of its painted pool. Their light reaches the turf on Standard and Mobile since the [turf was cut into pieces](../research/dynamic-lighting/phase-1-2026-12-23.md#lamps-that-never-reached-the-ground-lgt-12). [Lamps](../../app/render/landscape_upgrade/runway_lamps.gd) | [Runway fixture](../../app/tests/test_landscape_lighting.gd) |
| Club (SC-09, FW-92, L15c) | Two work lights per pit shelter, and a red flagpole beacon with a 2 s cycle and a steady dim state for reduced flashes. On High with native shadows nearby parked aircraft, shelter and cloth cast. [Fixtures](../../app/render/landscape_upgrade/club_fixtures.gd) | [Receivers and occlusion](../../app/tests/test_club_fixture_receivers.gd) |
| Home hangar | The selected aircraft uses the same navigation lights at Home's held time. [Home](../../app/ui/home_scene.gd) | [Cache tests](../../app/tests/test_ui_home_preview_cache.gd) |

**Measured so far** on software renderers and an Intel UHD 630 at 1920×1080: colour separation of both tips, MT8 brake and reverse spill, runway falloff (22.8% of the red increment at twice the distance against 23.1% predicted) and occlusion behind a wing and a flag. These are functional results, not frame-time or realism evidence. [Satellite results](../research/night-flight-lighting/raster-receivers-2026-12-12.json)

## Open work

### Brightness and exposure

The [dynamic lighting plan](dynamic-lighting.md) owns scale and exposure. Lamp data, one limit for light pools and exposure that follows the floods are in the game. One rule for lenses and halos is open (LGT-12). These tests still apply:

- Repeat the [landing-light readings](../../app/tests/probe_landing_approach_hdr.gd): the [December values](../research/night-flight-lighting/landing-footprint-hdr-2026-12-12.json) predate the present exposure rule. Calibrate sky, field fixtures and landing spot together, with one neutral card and the pilot view, at noon, blue hour and night. Log light on minus light off, exposure and the 8-bit result for each source. Hold beam power, the paired-aperture budget and falloff fixed.
- Require a visible turf signal at 5 m at night. Check near-footprint peak, p99 and newly clipped area. Rerun the seven [approach comparisons](../../app/tests/test_landing_approach_lighting.gd) on both renderers.
- Light arriving at a surface, before exposure, must stay constant while exposure changes.
- 700 cd is an estimate for a 3 W LED behind a 15° lens. It needs a documented peak and beam shape from a real RC lamp. [Published lumens](../research/dynamic-lighting/night-lamps-2026-12-25.md#what-real-lamps-for-models-give) support it for a narrow beam only: a 60° spotlight gives 120 cd.

### Lens and halo limits to replace

**LGT-12.** A lens is drawn by a shader with a limit on screen. Each family chose its own, so lamps differ by habit, not by power. The [new rule](dynamic-lighting.md#lenses-as-strong-as-their-lamp) replaces them. [What each lens stands for today](../research/dynamic-lighting/night-lamps-2026-12-25.md#how-bright-a-lens-is-drawn)

| Family | Limit on screen now |
| --- | --- |
| Aircraft [sprite](../../app/render/world/light_sprite.gdshader) · navigation · [strip](../../app/render/world/led_strip.gdshader) · fitted lens | 1.5 · 2.5 · 2.0 · 0.9 |
| Programmable [lamp](../../app/render/lighting/rgb_lamp.gdshader) · [strip](../../app/render/lighting/rgb_strip.gdshader) · [film](../../app/render/lighting/lighting_skins.gd) | 1.5 · 2.0 · 0.15 |
| Helicopter [lamps](../../app/render/rotor/heli_night_lights.gd) · [blade tips](../../app/render/rotor/heli_night_rotor.gd) | 0.65 · 1.35 |
| Field [flood head](../../app/render/landscape_upgrade/field_lamp.gdshader) (set per lamp) · [stake](../../app/render/landscape_upgrade/runway_marker.gdshader) · [REIL and beacon](../../app/render/landscape_upgrade/runway_lamp_point.gdshader) · [window](../../app/render/landscape_upgrade/window_glow.gdshader) | 2.0 default · 1.0 · 2.0 · 0.55 |
| [Lightning](../../app/render/weather/lightning.gd) · [fireflies](../../app/scenery/ambient/fireflies.gdshader) | 2.0 · 1.6 |
| [Truck lenses](../../app/vehicles/ground/ground_effects.gd), through `Exposure.lens_energy()` | Day level 1.15 to 4.0 |
| [Race ground](../../app/render/race_venue/race_venue_view.gd) · [race course](../../app/vehicles/multirotor/race_course_visual.gd) | By material · scaled by exposure^−0.5 |

### Measure cost against light count

**LGT-51.** Use a fixed 1920×1080 night scene with the same camera, exposure and settings on every device.

1. Start at zero local lights, add one, then double. Add samples where cost jumps or crosses the target. Continue past the target to measure Maximum.
2. Stop when fixtures run out, the renderer admits no more, or a resource or thermal limit is reached. Record the reason. Running out of fixtures gives only a lower bound.
3. Test lights overlapping on one surface and lights spread out, to separate per-surface limits from scene capacity.
4. Measure unshadowed spots, then omnis, then the shadowed classes the game uses.

| Hardware | Runs |
| --- | --- |
| RTX 3090 (Windows) and RTX 3060 Ti (Linux) | Normal and RT, each with its own zero-light baseline |
| Intel UHD 630 and other Intel GPUs | Each supported renderer. Mark thermal interruptions as incomplete. |

Record requested, rendered and traced counts, GPU ms, frame p50 and p95, and repeat variation. Marginal cost is the change in GPU time divided by the change in active lights. Publish the highest count that meets the target and the highest count actually drawn or traced. Label any projection to an untested GPU as an estimate and name its benchmark.

### Cost classes and budgets

**LGT-52.** Fixture groups already declare importance, minimum level and reservation. **Missing: a cost class**, meaning native type, shadow mode and expected screen coverage. One shared lookup maps it to a normal and an RT cost from LGT-51. Measure a new class when no sample represents it.

Set five increasing budgets per renderer from those costs. Admit powered lights in priority order while they fit. Keep the current selector and the hard device limits. Until then the count caps stay provisional.

**Then verify and ship.** On each measured renderer switch between Automatic, Essential and Maximum in the loaded Club. Confirm real light counts, GPU cost and frame p95; that a decorative light yields to a functional one; and that manual Maximum survives low FPS and a restart. Publish the budget table with the settings change. Keep the original allocation for unsupported configurations.

### Aircraft

- **Strobe grant.** One separate grant represents one of several simultaneous flashes. The tail marker gets a slot only after tips and tape.
- **Tape.** Sample by arc length, normal and pattern; split at bends and colours. On High compare a native area light with the spot approximation ([limits](https://github.com/godotengine/godot/blob/cafc17a192acf67903910a68aeb3c076c0907a4b/doc/classes/AreaLight3D.xml)); no area light is used today.
- **Creator imports.** A model without a registered customization companion needs a binding provider that pins source, scale and axes, host IDs, fitter revision and accepted layout, used in preview, save, reload and trial. Show unsupported deformation or an ambiguous seat in Workshop's support details. [Import contract](night-flight-lighting.md#performance-reuse-and-import-delivery) · [Preflight](../../app/workshop/creator/glb_preflight.gd)
- **Player evidence.** Record the wingtip at noon with the kit absent, fitted and off, on, and removed again, through the real controls; then dusk under AUTO, night, and two independent copies. Verify Home, Workshop, trial, flight and reload.
- **Distance (LGT-56).** Drive the unresolved halo from directional intensity: equal candela with different diameters must agree within 10% in the far field. An unpowered lamp gets no halo.
- **Factory apertures.** Verify Turbo Lumber's navigation and paired cowl beams under OFF and ALL with both kit choices: one light contribution per aperture.
- **Helicopter and airship.** Test NAV, the armed beacon, and stopped and fast rotors. On the helicopter only the port and starboard lamps cast light: add the tail and the beacon. Cover the airship's inherited and preset profiles.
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
- **Overlap on shared ground.** Mobile allows eight spots and eight omnis per mesh, and Compatibility [16 of each](../LIGHTING.md#what-each-renderer-can-draw). Some lamps [take a place on turf they never light](dynamic-lighting.md#room-for-every-lamp-on-the-turf). Reserve landing, head and brake lights first.

Physics records must stay identical with lights on and off. [Replay independence test](../../app/tests/test_lighting_flight_independence.gd)

## Contracts

- **Installation is not power.** Time of day, a flash's dark interval, reduced flashes and quality never install or remove hardware. A fitted, unpowered lamp stays visible and reflects light. None means no bulb, tape, halo or grant. Saves without the choice keep legacy behaviour until the player changes it. [State contract](night-flight-lighting.md#installation-state-and-attachment-contracts)
- **Real parts.** 5 mm and 3 mm round lamps ([RC sets](https://www.davesrce.com/navigation-lights), [3 mm drawing](https://www.kingbrightusa.com/images/catalog/spec/WP710A10ID.pdf), [5 mm variants](https://www.kingbrightusa.com/webimages/2021/ecatalog/files/basic-html/page28.html), [strobe module](https://flytron.com/products/strobon-v2-navigation-light)). Keep part dimensions through import scale and zoom.
- **Seating.** Prefer builder sockets and authored overrides, then derived candidates on rigid skin. Project the contact pad onto the mesh and require full coverage: ≤ 0.5 mm gap, ≤ 0.15 mm unintended penetration. If neither package fits, omit the zone and show why. Beam pose within 0.5 mm and 2° through articulation.
- **One state for lens and light.** Same pattern, pulse and displayed pose, on the accepted flight clock or Workshop's isolated clock. Combine colours in linear RGB; normalize chromaticity to unit luminance before applying candela measured on a coloured source. One light contribution per aperture.
- **Passive finishes stay passive.** Pigment, vinyl and livery maps are not light sources. Exclude 2D widgets and passive markings from source discovery.
- **Grants.** Levels, caps and priorities belong to the [policy](#levels-and-budget). Revoke before granting, darken lost sources at once, reuse nodes, and hold a strobe's assignment between pulses. A disabled feature allocates nothing per frame.
- **RT handoff.** The [controller](../../app/render/ray_tracing/controller.gd) scans `NightKit` and named field roots and rescans every 120 frames. Before sharing a new light agree its ID, role, node, aperture pose and release notice with the RT owner. Test move, role change, teardown and fallback for stale or duplicate light.

## Acceptance

- **Receiver.** Matched OFF, lens-only and light-only captures at one tick and exposure, linear tone curve, matte targets, no bloom, GI or reflections. On axis, the increment ratio at two distances is within 10% of the windowed inverse-square law; outside the cone or range it stays within readback noise. A saturated lamp gives its channel ≥ 2× the others and > 0.01. A swapped colour or reversed axis must fail.
- **Opaque blockers.** Blocked increment ≤ 5% of exposed; exposed within 10% of unobstructed. If an unshadowed fallback leaks above that, the configuration stays unqualified. For a proven Standard failure try one bounded shadow-map grant under S08. [Rejected shadow trials](shadows.md#rendering-ownership-and-limits)
- **Cost on hardware.** Three interleaved runs each of stock, candidate and OFF, ≥ 30 s warmup and ≥ 60 s collection. Test Club solo and the maximum roster with smoke, truck and pit, and night race. Against OFF at p95: ≤ 0.25 ms main thread; GPU ≤ 1.0 ms on Standard, ≤ 1.5 ms with Show, ≤ 2.0 ms on High; whole frame 16.67 ms. Cold fitting ≤ 20 ms p95 on the main thread. Start at 1080p on integrated Compatibility and discrete Forward+, and at native pixels on Apple Silicon. [Budgets](night-flight-lighting.md#renderer-and-whole-scene-cost-fw-rgb-0613) · [Timing director](../../tools/trailer/README.md#real-time-lighting-measurements) · [Apple targets](apple-silicon-performance.md)
- **Delivery.** Day, dusk and night motion on paint, metal, rough ground and film; LOD and slot handoffs; two worlds; Home → Workshop → trial → flight; reset; 30, 60 and 144 FPS at equal ticks. Regenerate affected proofs, check stale-companion copies, and verify that physics records match with lights on and off. [Package gates](night-flight-lighting.md#verification-and-delivery)
