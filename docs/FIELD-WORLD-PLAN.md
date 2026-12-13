# Field world: current composition and open work

Scope: shared world composition and player-facing field controls. Step prefix: **FW**. Gates **FW-U** and **FW-N** remain open; the [roadmap](../ROADMAP.md) owns project priority.

**Status:** FW-01/02 deliver the shared world composer and byte-stable parity. The conditions resolver, Home time choice, dusk flow, night sky, sky profiles and FW-66–74 field-lighting runtime are present. FW-75 owner acceptance, target-hardware cost and flight readability remain open.

**Owns:** app/render/world, sky data, field-light data, world tools and world tests listed in the [track registry](TRACKS.md#graphics-world-and-sound). It coordinates shared shader, field, scenery, UI and aircraft-light hooks with their owners.

## Try the current time controls

Home saves a time choice. The Evening choice starts at golden hour and advances the world at 20× simulation time; Day selects the calibrated fixed-sun scene. Technical launch arguments take precedence over environment values and Home preferences.

    "$(app/get-godot.sh)" --path app -- --quick-flight --time_of_day=golden_hour
    "$(app/get-godot.sh)" --path app -- --quick-flight --time_of_day=golden_hour --time_scale=20
    "$(app/get-godot.sh)" --path app -- --quick-flight --time=18:30 --date=2026-06-21 --lat=40 --lon=-3.7 --utc_offset=2

The Home choice **Northern winter noon** (`--time_of_day=winter_noon`) lights the Club with the low southern Sun of a northern winter day. Look north for a [passing mountain rainbow](plans/solar-rainbows.md#a-classic-rainbow-over-the-mountains). Other named presets include dawn, sunrise, morning, noon, afternoon, golden_hour, sunset, blue_hour, night and night_dark. Without a resolved time, direct technical launches preserve the calibrated 225° azimuth / 45° fixed sun for parity. That fixed reference is not described as astronomical noon.

## Night field and campfire

Aircraft controls, the 17:30 local default, manual override lifecycle and reusable bindings are defined in the [aircraft lighting standard](AIRCRAFT-LIGHTING.md) (FW-35c).

Sky, time and aircraft lighting apply to both selectable landscapes. Field-light fixtures and the campfire belong to Club field; Green paradise has neither. [Landscape selection and authoring](LANDSCAPES.md).

The Conditions time controls select **Soft club**, **Airfield** or **Field lights off** and toggle **Campfire** independently. Home remembers these choices; the default is Soft club with the fire off. The field mode changes lamp/marker appearance without removing the installed mast or hearth. Four heads share one 12 m mast; a separate low light continues to illuminate the windsock. Both profiles use low white edge markers 0.4 m into the grass beside the 100 × 12 m runway; their 0.12 m housings remain visible by day with optical emission off. The threshold markers match their height and keep the red/green direction cues. Airfield uses cooler floods. These are visual aids for this RC field, not airport certification. [Low-marker refinement and evidence](research/landscape-upgrade/LU-09-R1/README.md).

Technical launch options use explicit defaults independently of saved Home preferences:

```sh
"$(app/get-godot.sh)" --path app -- --quick-flight --time_of_day=night --field-lighting=airfield --campfire=on
```

The [asset pipeline](../tools/night-lighting/README.md) documents the CC0 downloads, reproducible derivatives and shipped licenses. The fire follows the presentation clock and wind; pausing time holds its animation. Its log-base collision remains present with the flame switched off. Renderer selection follows the [current graphics policy](VISUAL-QUALITY-PLAN.md); field lighting remains presentation state.

## Sky and cloud controls

Home → **Conditions → Sky & clouds** selects the appearance for the next airplane flight. In flight, **Pause → Time & sky → Sky & clouds** changes it while the simulation is held. Both editors use the same nine-card gallery and detached draft: Apply saves the choice; Cancel leaves the world and preferences unchanged. Spanish labels are **Condiciones → Cielo y nubes** and **Hora y cielo**.

Home starts with **Random sky at startup** enabled. Each launch draws a profile other than the previous draw and carries it into ordinary flights. Choose a card and apply to keep that profile on future launches. Enable the checkbox again to resume random selection.

The profiles are Classic clouds, Clear blue, High Cirrus, Fair-Weather Cumulus, Broken Cloud, Overcast, Building Storm, Distant Storm and Electrical Storm. Classic uses the calibrated original appearance. Clear removes every cloud layer and its ground shadow. Distant Storm and Electrical Storm add a world-anchored cloud tower northwest of the field, with a broad cap, dark base and distant rain shafts. They follow the selected cloud motion and the scene's day/night lighting. Their depth-separated cloud images are intended for distant views; they are not traversable cloud volumes. Other profiles retain their projected procedural decks.

Cloud motion offers **Still**, **Follow wind**, **Wind aloft**, and the original **Classic motion**. Follow wind uses the legacy configured mean; calm holds translation. It currently also holds for all valid v5 physical weather because that adapter reads the required-zero legacy speed. [Transport contract and v5 repair](plans/sky-clouds-weather.md#cloud-transport-and-restore). It does not follow instantaneous turbulence or multiply speed by the astronomical clock. Wind aloft is independently editable from 0 to 50 m/s with meteorological FROM direction. The current update quantum is one simulation second; very fast winds can show stepping.

Electrical Storm lights the cloud tower from within and briefly reveals its rain shafts, with seeded branched lightning and distance-delayed CC0 thunder. Emitted channels keep their world position through camera changes. **Full / Reduced / Off** controls flashes, and thunder volume is independent. Full adds a brief shadowless scene light; Reduced keeps only dim cloud/rain pulses; Off removes lightning illumination. **View at night** explicitly requests the solar minimum for the selected date/place and can be unavailable when the Sun does not reach astronomical night. Every paused Field World time route disables this shortcut, including Evening, Moonrise and frozen Night. Selecting a sky card alone preserves time and physical weather. Pause suppresses transient peaks and holds thunder. The effects cannot change aerodynamic forces, trim, turbulence RNG or aircraft checkpoint bytes.

Technical launches ignore Home preferences, for example:

```sh
"$(app/get-godot.sh)" --path app -- --quick-flight --sky=clear
"$(app/get-godot.sh)" --path app -- --quick-flight --sky=broken --cloud-motion=aloft --cloud-wind-speed=8 --cloud-wind-from=270
"$(app/get-godot.sh)" --path app -- --quick-flight --sky=electrical_storm --time_of_day=night --storm-flashes=reduced --thunder-volume=0.5
```

`--cloud-seed` accepts 0–2147483647; `--cloud-motion` accepts `legacy`, `still`, `follow_wind`, or `aloft`; flash values are `full`, `reduced`, `off`; thunder volume is 0–1. Invalid explicit sky options refuse startup. Older preferences with missing or stock Classic settings adopt random startup. Customized skies stay fixed. Old checkpoints with missing sky data restore Classic. Eligible fixed-time technical checkpoints freeze profile, transport and edit history; incompatible catalog retunes are rejected. Every Field World time selection, even a frozen Night preset, refuses paired checkpoint save/restore. Retained scene state is a separate in-memory mechanism. [Sky checkpoint boundaries](plans/sky-clouds-weather.md#cloud-transport-and-restore) · [Time-of-day progression and checkpoint work](TIME-OF-DAY-PLAN.md#open-steps-and-acceptance).

Ordinary airplane flights remember accepted sky choices. Natural Random launches classic but allows a session-only paused sky edit. Helicopter resets cloud appearance to classic and has no sky editor or storm consumer; its shared world can still inherit a Field World Moon. Tropical bands, tornadoes, storm-specific physical airflow, precipitation forces and volumetric traversal remain proposed. [Lens rain](plans/lens-screen-effects.md) and local rain audio already exist as presentation. The separate opt-in physical wind v5 already provides bounded spatial airflow; see the [wind reference](WIND-ATMOSPHERE-REFERENCE.md). [Implementation evidence](research/field-world/FW-78/README.md), [native gallery](research/field-world/FW-79/README.md), [distant bank and rain captures](research/field-world/FW-83/README.md), [electrical effects and licenses](research/field-world/FW-84/README.md).

## Current implementation

- FW-01/02 use the same World.build/update path for flight, Home, scenery views and the runway scenario. The parity tool covers 89 views plus trace content; two runs match. See [FW-02 evidence](research/field-world/FW-02/README.md).
- FW-20–24 provide float64 sun/moon ephemeris, an offline sky table, shared sky/ground/grass haze, time-dependent light and exposure, and geometry-based stars. See [FW-20](research/field-world/FW-20/README.md), [FW-23](research/field-world/FW-23/README.md) and [FW-24](research/field-world/FW-24/README.md).
- FW-24-R1 reuses intrinsic star-catalogue data by source contents while preserving current sky rotation and independent render resources. [Repeated construction and exact native parity](research/visual-quality-implementation/VQ-01c/loading/stars/README.md); cold/full-loading and FPS acceptance remain open.
- FW-27's saved Home choice is implemented. FW-61's named Evening flow is implemented in the world and has a focused deterministic test; its full clock/checkpoint lifecycle remains under TOD-09c2.
- FW-31/33/34 provide validated field-light data, lamp sprites, club floods and a lit windsock. Aircraft navigation lights, strobes and landing lights are in the first slice. Wing underside strips are now derived from model triangles (FW-62); a fuselage belly strip still needs model anchors. [FW-35 evidence](research/field-world/FW-35/README.md).
- A model may publish optional `light_anchors` (lens positions, a node to follow, a gear gate). The kit then lights from them and `update_dynamic()` moves followed lights and gates a gear-mounted lamp; automatic physical installations also bind their inferred hosts, including the gearless update path (FW-RGB-17). First user: the P-51 ([P51-V13](research/p51-realism/P51-V13/README.md), owner review requested).
- FW-62-R1 fixes dark wing blocks in zoomed dusk flights. Strip and point-light sizes use the current projection and viewport; the distant strip halo adds light without opaque coverage and uses outward-facing visibility. FW-RGB-17 adds physical tape/package geometry beneath that halo; the [lighting guide](AIRCRAFT-LIGHTING.md#physical-bulbs-tape-and-attachment-fw-rgb-17) owns its current contact and visibility policy. The rendered regression covers the fleet, zoom, resolution and foreground occlusion; [diagnosis and proof](research/field-world/FW-35/README.md#2026-10-13--fw-62-r1-distant-wing-blocks).
- No chosen-time request keeps the fixed legacy sky. Explicit time changes are visual state and do not alter flight physics.

## Remaining work

| ID | Work remaining | Status |
| --- | --- | --- |
| FW-03 | Fold visibility, scenery selection and other world conditions into one resolver. | Partial: time/date/place and presets resolve; flags and data layer remain outside it. |
| FW-04–09 | Consolidate field layers, shader/hash utilities, contact-shadow and palette decisions, and scenery quality controls. | Open; keep existing field layouts and byte-parity contracts while each owning track is coordinated. |
| FW-25/26 | Finish cloud behavior below the horizon and evaluate credible dark adaptation without harming lit objects. | Partial; night cloud shadows and per-pixel scotopic response remain incomplete. |
| FW-30 | Measure local-light cost on the supported target GPU. | Open; llvmpipe proves repeatability, not hardware performance. |
| FW-35 | Complete and review the aircraft night kit. | Core kit, crash-wreck mounting and bindable press action `lights_cycle` are implemented. The [lighting guide](AIRCRAFT-LIGHTING.md#pilot-controls-and-defaults) owns current modes and lifecycle. Actual radio/owner night-flight review remains open; a maintained multiposition selector is not established by the press action. [Original kit evidence](research/field-world/FW-35b/README.md) |
| FW-36 | Blinded readability review at dusk, moonlight and dark night, with and without the kit. | Open; Gate FW-N evidence. |
| FW-MOON | Qualify the rendered Field World Moon and complete missing routes, saved-state integration and controls. | Disc, phases, earthshine, eclipses, aureole/glare and in-view presets exist. Astronomical TOD snapshots remain moonless; distinct night looks, ice halo/corona, further controls and owner/device acceptance remain open. The [moon task](plans/moon.md) owns each step, decision and evidence scope. |
| FW-61 | Complete evening-flow lifecycle and moving-scene qualification. | Runtime flow and focused tests exist; TOD-09c2 retains the full anchored checkpoint/UI contract. FW-MOON-06d introduced frame interpolation for twilight and low light. Current [field projections](../app/render/field_projected_shadows.gd) refresh from Atmosphere; the October build-time-only shadow finding is historical. Qualify moving shadows and cost under the [current shadow contract](plans/shadows.md), including its independent native/projected paths. |

FW-32 light pools were not needed for the first slice. Additional village, traffic, wind-turbine and club lighting is parked behind Gate FW-N; it is not required to review the current night kit.

FW-66–74 deliver the night-field runtime: one mast with four downloaded lamp heads, Club/Airfield/Off profiles, and an optional clock-driven campfire. The [FW-66 research](research/field-world/FW-66/README.md) retains source and selection evidence; [FW-67–74](research/field-world/FW-67-74/README.md) records implementation results and limits. FW-75 remains open; Gate FW-N remains open. Unrelated village and traffic lighting is parked.

### Night light review (FW-91–96)

Added 2026-12-11 at the owner's request, from the [night light audit](research/night-flight-lighting/night-light-audit-2026-12-11.md). It opens club lighting that was parked behind Gate FW-N. Each step is small, improves the normal renderer where it can, and ends with matched night captures. New lights stay inside the existing per-mesh light limits, are off in daylight and do no work while off.

| ID | Renderer | Work | Proof |
| --- | --- | --- | --- |
| FW-91 | Both | Night review captures of the Club field on the official engine and on the ray-tracing lane: pavilion from the pilot station, pilot station with an aircraft at the pilot's feet, campfire from the side, runway with the floods. Before picture for the steps below. | Captures with identities; a defect list checked against the audit |
| FW-92 | Normal first | Window spill: warm light on the porch floor and the ground below each lit pavilion window and sconce. Painted pools in one batch where no object needs lighting; the two veranda lights retuned, and created for every pavilion. | FW-91 pavilion view; light counts in the landscape-lighting test |
| FW-93 | Normal first | The pilot-station lamp becomes a real small light, so the pilot, the table and an aircraft on the ground beside them are lit. | FW-91 pilot-station view; field-light contract test updated with the new count |
| FW-94 | Normal first | Campfire: irregular flicker in energy, colour and a few centimetres of position, on the presentation clock; the light lifted above the logs. No new light. | Side view over several seconds; campfire test; pause holds it |
| FW-95 | Ray-traced | The traced light list picks by contribution near the pilot: landing light, aircraft lamps, then the nearest of veranda, pilot-station lamp and fire, then floods. | Light-selection test; night capture with all sources on |
| FW-96 | Ray-traced | Pavilion roof and posts, shelters and the hearth cast shadows from the floods, veranda lights and fire at night. Depends on the [static world casters](research/ray-tracing/VQ-RT-S5/README.md). | FW-91 views with the world traced and untraced |

State on 2026-12-11: FW-93 and FW-94 are implemented with headless checks (`test_world_field_lights`, `test_field_light_contract`, `test_landscape_lighting`, `test_campfire`). A first [night capture](research/night-flight-lighting/night-light-audit-2026-12-11.md#first-captures-same-day) shows the pilot-station lamp lighting the station; the fire's flicker still needs a sequence. After that capture the lamp was corrected on 2026-12-12: it takes the red marker fixture's colour, mixed a quarter toward white, and sits 0.35 m above its stake so it clears the station's slatted barrier ([cause](research/night-flight-lighting/night-light-audit-2026-12-11.md#grain-in-traced-lamp-light)); not captured again yet. FW-91 has two views so far. FW-92 is implemented the same day with headless checks (`test_landscape_lighting` 83): one painted spill batch of ten pools per pavilion, and veranda lights for up to two pavilions; Club has one pavilion. A [first capture](research/night-flight-lighting/window-spill-2026-12-11.jpg) from the pilot station shows warm pools on the porch floor under the windows and sconces; the ground in front of the porch stays almost black, so the outside pools need more brightness or the veranda lights more reach. FW-95 is implemented with headless checks (`test_rt_light_priority` 21): landing lights and up to three aircraft lights keep reserved places, the rest of the eight go by estimated contribution at the pilot or the aircraft, with a 25 % margin before a light is swapped. Not yet run on the GPU.

Distant houses, the runway edge pools and the edge markers stay painted. Shadow maps for positional lights stay off in the normal renderer, as decided in FW-67.

### FW-75 acceptance

- Owner flight/art review: fly both field-light styles and assess the optional fire separately for aircraft and runway readability. Engineering captures do not substitute for this review.
- Performance: record an uncontended low-end-device result or a paired ABBA run. The existing RTX 3090 captures are not target-hardware acceptance.
- Integration and export: qualify the full shared application after the concurrent sky work is settled and the aircraft-manifest gate clears. The focused results and known full-suite/export limits are in [FW-67–74 evidence](research/field-world/FW-67-74/README.md).

Keep the detailed dated observations in the linked evidence; this guide owns current behavior and the remaining acceptance gates. Additional village and traffic lighting remains parked.

The active [sky, clouds and storm plan](plans/sky-clouds-weather.md) owns FW-76–90 and the remaining art/flight/performance gates. Nine sky profiles, transport controls and the electrical-effects slice are present as described above. [FW-76 research](research/field-world/FW-76/README.md) retains Godot/GitHub/Reddit/tutorial, free VFX/audio and meteorology sources. Storm-preset integration with physical spatial weather and distributed aircraft response remains separate work coordinated with M5-W05/W07. The [wind reference](WIND-ATMOSPHERE-REFERENCE.md) owns the already implemented opt-in spatial law.

## Acceptance and research

Gate FW-U asks whether one field can be composed without changing existing visuals or traces. Gate FW-N asks whether a pilot can fly a complete dusk/night session and read the aircraft. Engineering captures do not close either owner decision.

The principal retained evidence is [FW-02 parity](research/field-world/FW-02/README.md), [ephemeris](research/field-world/FW-20/README.md), [night rendering](research/field-world/FW-23/README.md), [stars](research/field-world/FW-24/README.md), [field lights/night kit](research/field-world/FW-35/README.md), and the [2026-10-10 source research](research/field-world/web-research-2026-10-10.md). Current implementation is in app/render/world and app/tests/test_world_*.
