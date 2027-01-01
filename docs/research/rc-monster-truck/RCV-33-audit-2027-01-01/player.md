# RCV-33 through an RC player's eyes

2027-01-01 · Astra 6.3 · Independent external RC simulator player

Revision `1f6383d4c95ed85bf22a91534e756cc452f5ec6f`

**Verdict — partial match.** I can pick out the muddy wheel or track immediately on all four rigs. I would keep the one-sided buildup and the choice to clean the vehicle by hand. I would hold off promising deformable terrain or a satisfying drive-through wash. The ground cannot steer me back into a rut I made, and the first rinse already looks close to clean at this scale.

I inspected all 12 supplied 576×324 PNGs and read the source and tests. These are fixed views against grey. I did not drive the vehicles, rerun Godot or measure performance. The images show neither the course nor spray in flight.

## What I could see

| Rig | After coating the front left | Pixels changed from clean, coated → rinsed |
| --- | --- | --- |
| MT8 Bisonte | Brown tread, spokes and hub. Spots reach the lower orange panel and the edge of the 08 graphics. The rear wheel stays bright. | 19,306 → 1,579 |
| Monster Car 2 | Brown tread and flecks above the front arch. The gold rim, yellow frame and pale tank still stand out as clean. | 8,453 → 637 |
| Sendero 318 | Muddy wheel and subtle brown on the exposed lower frame. The shell is absent in this view, so I cannot judge its inner arches. | 3,381 → 9 |
| Névé 360 | A broad brown band on the visible track with little change to the cab. I cannot distinguish individual pockets of packed mud. | 4,150 → 134 |

I counted a pixel once if any 8-bit RGB channel differed from the same clean pixel by at least 16. I chose that threshold to exclude small shifts. It includes wet sheen and shading, so the counts describe contrast within each view. They cannot measure mud mass or establish what a player sees at driving distance.

## Findings ranked by player impact

1. **A second pass cannot follow a groove.** The [course](../../../../app/physics/ground_vehicle/airfield_course.gd) changes friction and rolling resistance near mud. [Water](../../../../app/physics/ground_vehicle/vehicle_environment.gd) adds drag and buoyancy. Those are useful cues. [Impressions](../../../../app/render/wheel_impressions.gdshaderinc) change colour, roughness and normals on soil and bend grass geometry. Wheel contact still samples the original ground. Describe these as visual impressions. If digging in is a handling goal, make the simulation own persistent soil depth and resistance, identical across graphics levels.

2. **The most interesting part of the wash is easy to miss.** The [capture test](../../../../app/tests/test_rcv_surface_interaction.gd) feeds one loaded wheel mud for one second, then zero mud and 72% immersion for a quarter second. The near-clean result is striking on Sendero. The [transport model](../../../../research/rc-monster-truck/native/src/surface_transport.hpp) washes the tread faster than sheltered deposits. Yet on the actual lake bed the course supplies full mud fraction, so a loaded wheel can pick up more mud while wading. Check that route before tuning rates. Show the sheltered residue inside the arch and on suspension links from a low angle. The current [3D clods](../../../../app/vehicles/ground/surface_interaction.gd) attach to arms. The [liner coating](../../../../app/vehicles/ground/surface_coat.gdshader) uses distance from a hub. I cannot verify thick packed wheel wells in these images.

3. **A trail may vanish while I turn to inspect it.** [Tracks](../../../../app/vehicles/ground/surface_tracks.gd) use a moving square 8, 12 or 16 metres across, with up to 1,024 sections shared by all wheels and secondary stains on the ground. A straight run on High puts a mark roughly eight metres behind the car near the edge. The [30-second fade and six-second grass recovery](../../../../app/vehicles/ground/tread_stamp.gdshader) only apply while marks remain available. Check for abrupt loss in orbit and on tight return passes. Prioritize a continuous path behind the vehicle over extra flecks.

4. **A sideways slide could give away the spray effect.** [Spray](../../../../app/vehicles/ground/ground_wet_effects.gd) accounts for signed spin, steering and gravity, then lets drops travel independently. Its launch calculation carries only forward chassis speed and assumes a horizontal landing plane. Check a broadside slide along a sloping shore for a fan that falls behind sideways or crosses the bank. If visible, carry each hub's world velocity into release and check the landing height against local ground.

5. **Easy to miss on a first drive.** [Vehicle dirt and tracks](../../../../app/ui/settings_screen.gd) sits behind Graphics → Details and [defaults to Off](../../../../app/app_state/display_preferences.gd). A short garage hint beside [Clean vehicle](../../../../app/vehicles/ground/ground_dashboard.gd) would help. Low retains coating, tracks and spray. Medium adds attached clods and landing stains. High increases detail and capacity. [Off](../../../../app/vehicles/ground/ground_scene.gd) discards the accumulated effects. Lens grime and splash audio have separate controls.

## Playtest I would require

Use daylight at 1920×1080. Record the device, renderer, backend, settings and inputs. Start with Bisonte on High, then repeat with a bodied Sendero and pivot the Névé. Use [Chase and orbit](../../../../research/rc-monster-truck/README.md#drive-and-experiment). These are proposed pass criteria.

- **Lake · Shallow shore.** Skim the muddy edge on one side, accelerate, reverse, then wade. Pass if a viewer can identify the loaded side, see the throw reverse and distinguish dirty tread, rinsed tread with sheltered residue, and manual cleaning. Film the same arch before entry, after 0.25 and 1 second in water, and on exit. Log immersion and wheel load to separate rinsing from fresh pickup.
- **Grass and circuit.** Roll, brake hard, circle back and jump. Pass if rolling grass rises again, the skid leaves a longer scar, each track follows its contact patch and the airborne gap stays clear. Check a low side view for any claimed soil displacement. Compare a second pass over the same line with fresh ground before claiming physical rutting.
- **Quality and recovery.** Repeat identical commands at Off, Low, Medium and High. Require identical vehicle and damage states at each tick, no vehicle dirt or ground tracks on Off, and visible spray on every enabled level. Recovery should retain dirt. Clean vehicle should remove it while leaving existing ground marks. Record frame times separately before recommending a preset.

## Reproduce the stills

On a [suitable host](../../../tools/test-hosts.md), use the [checked runner](../../../tools/shared.md#one-godot-script) with the pinned engine and the [four-rig test](../../../../app/tests/test_rcv_surface_interaction.gd). Set `RCV_CAPTURE_DIR` to an existing fresh absolute directory. Use a rendered window at `--resolution 576x324` and omit `--headless`. Confirm `rendered=true failures=0` and compare each rig's clean, coat and rinse PNGs. This test switches to Low for the rinse steps and back to High for the picture. The [track](../../../../app/tests/test_rcv_surface_tracks.gd) and [spray](../../../../app/tests/test_rcv_wheel_spray.gd) checks exercise separate fixtures.
