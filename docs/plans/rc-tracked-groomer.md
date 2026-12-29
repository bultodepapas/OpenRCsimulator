# RCV-53 • Névé 360 Trail | Tracked RC utility vehicle

**R2 is an articulated Blender prototype.** This is a civilian snow and trail vehicle with two independently driven tracks. The revised brief removes the front blade and outboard dampers. Keep the elevated red cab, short overhangs, open crossbars and load deck of the Blizzard family. Keep all suspension parts inside the lateral track envelope. The [generator and inspection guide](../../tools/ground/README.md#rcv-53-articulated-blender-study) explains how to rebuild both Blender files. OpenRC driving and hardware tests are future work.

## Mechanical audit

The dimensions below are design estimates from the generated geometry, in millimetres. The former local R1 file is preserved for comparison. Its geometry is superseded.

| R1 finding | R2 change | Check or limitation |
| --- | --- | --- |
| An outboard spring could take the first side hit. Bridge plates also entered the cab skirt. | Delete towers, outer hangers, exposed springs and long outer rails. Put a torsion cartridge next to the tub at each arm pivot. | The crossbar edge is 164 from the centre plane. The equalizer pin caps reach 135.5 and the hub fasteners reach 41.2 beyond the 120 track centre. The nominal hub recess is only 2.8. Verify side loads and belt wander physically. |
| The long front assembly limited approach and occupied the track mouths. | Remove the tool, lift frame, actuators, wiring demand and control channels. Add a central bumper, lower skid and two recessed-in-width recovery bows. | The front stays clear of the belts in the sampled poses. The bows have no rated towing load. |
| The old tyre and web widths missed each other laterally by 0.5. Separate rectangular web pieces overlapped at bends. | Run two closed flexible webs at offsets ±32 from each track centre. Each is 12 wide under an 11 wide tyre. Use 52 cleats, paired guides at ±22 and two drive rows at ±14. | Each guide is 2.6 wide on either side of its centre at the base. Nominal lateral clearance to the tyre is 1.9. The tread blocks and rivets sit over the webs. Test side drift, ice packing and ejection next. |
| The old moving adjuster lacked a fixed reaction point. | Capture a sliding idler block between upper and lower rails. A moving stem enters a chassis-mounted sleeve. A spring pushes against the rear carriage. | Key the idler from belt length. The spring follows the motion. Preload, friction and retention under debris remain uncalibrated. |
| The former 12/44 trapezoids crossed in rotation. Actual centre distance was 33.541 against 33.600 nominal. The output crossed the floor. | Two 18/72 stages per side, 20° involute flanks, module 0.7, 31.5 centres. Split the pan around the final gear. Add bored bearing plates, rotating shafts, hubs and guards. | Both stages must mesh in the reopened scene. Check root form, backlash, bearings, lubrication and deflection before fabrication. |
| Pack straps entered the lid, leads crossed a hatch post and the old motor screws missed their saddles. | Drop the same nominal pack centre from 107 to 55 on a removable sled. Route leads through its open top below the sill. Locate motor feet, fasteners and cab seats on structure. | Measure the loaded centre of gravity and axle loads. Lowering one part by 52 does not lower the whole machine by 52. Check connector access and strain relief on a mock-up. |

### Suspension and belt geometry

The hull carries a fixed sleeve and a compliant torsion bushing. A transverse spindle turns the arm in the central gap between wheel rows. Each arm carries a rocking beam on a pin, with opposed stub axles instead of one solid axle across the path of the arm. The mounting flange and the approach to the wheel sit behind the track side face. The elastomer is shown as a sleeve. Its shear deformation and heat generation are not simulated.

Moving the front pivot away from the drive wheel and reducing housing diameter resolved interference in the earlier layout. The two pivots on each side are 107 forward and 5 aft of the datum at height 62. At rest the beam centre is 51 aft and 28 below its pivot. A 0.17 rad swing raises the centre by about 9.03. The rocking beam has 52 axle spacing. The upper belt is straight between the end wheels. The lower path follows the convex envelope of the supporting rollers. An unloaded roller can lift clear of the web. The animation shows imposed motion, not a terrain-driven step test.

At an illustrative 3.2 kg equally divided across four stations, the static reaction is 7.85 N per station and the initial moment about the pivot is about 0.40 N·m. With a hypothetical 0.12 rad static twist, a linear first estimate would be 3.34 N·m/rad. Recalculate for measured sprung loads, preload and angle. Test the stiffness and hysteresis of candidate bushings over temperature, creep after a sustained load, rebound, hard stops and full droop. Do not reuse the former coilover rate.

The pitch line is a flexible cord with 14 arc pitch and 12 drive positions. Its radius is 168/(2π) ≈ 26.738. The running surface is at radius 24. The line length is 728 per side, held by solving the rear idler position. The shorter chord around a wheel follows from the arc pitch. This distinction matters if a pinned chain is ever considered. An actual reinforced belt still needs bend-radius, tooth load, alignment and throw-off testing.

### Drive and controls

Both 4:1 stages share one rigid countershaft. The output gear, axle and sprocket share one pivot. Each flank uses a sampled involute above the base circle with a simplified radial root transition. The generator removes 0.05 of pitch-circle tooth thickness per wheel for a nominal 0.10 tangential allowance per mesh. The covers are removable in the inspection views. Visual recesses and fasteners are simplified.

The output advances 168 per turn. At a target of 2 m/s this means 714 rpm at the sprocket and about 11,430 rpm under load at the motor with the new 16:1 reduction. At 0.05 m/s the motor runs at about 286 rpm. The paired cans represent sensored motors with reversible speed controls. Verify the actual torque-speed curve, controller start quality, available battery voltage, efficiency, current and temperature during a sustained pivot before choosing hardware. Neither the 2S label nor a no-load motor constant establishes performance.

As a separate sizing exercise, a steady 30° climb at 3.2 kg would require about 15.7 N of drawbar effort just to oppose gravity. With equal traction and a 26.74 mm pitch radius, that is about 0.21 N·m per output or 0.0164 N·m per motor at an assumed 80% drivetrain efficiency. This lower bound excludes rolling resistance, track bending and steering scrub. It does not establish gradeability, stall safety or a continuous motor rating.

The animation runs at inspection speed. For the future model, support twin sticks or mix throttle plus steering on the left and throttle minus steering on the right. Normalize both demands by the maximum of one and their absolute values. Ramp reversals through neutral, apply current and temperature limits, and bound hill hold by available grip. The test stand prescribes both track travels directly.

## Reference record

The [Kyosho Blizzard 2.0](https://rc.kyosho.com/en/34902d.html) is the styling and RC packaging reference. Its [manual](https://www.kyosho.com/jpn/support/instructionmanual/beltvehicles/pdf/34902-T03_BLIZZARD_2_0-im.pdf) shows the suspension parts on pages 18–20, gearing on 21 and tension adjustment on 27. Keep the original gallery in `~/OpenRC-evidence/rcv53-blizzard-20261228/`. The R2 evidence directory is `~/OpenRC-evidence/rcv53-neve360-trail-r2/`. Its References folder is for private study. Keep source imagery and PDFs out of the repository, textures and shipped builds.

| Evidence | Use in this design |
| --- | --- |
| [PistenBully 600 E+](https://www.pistenbully.com/en/snow-groomers/pistenbully-600-e-plus) and [ProAcademy training manual, PDF pages 11–13](https://skicatcompany.com/wp-content/uploads/2023/10/Handout_EN_Level_1.0_Session_1_2019_09_02_fp_291467-1.pdf#page=11) | Compare rocker and bushing layouts, reinforced belts, transverse cleats, wheel guides and tension wheels. |
| [RENK suspension products](https://www.renk.com/en/products/vehicles/suspension-systems) and [Horstman arm sections](https://patents.google.com/patent/US8757303B2/en) | Study how to protect a suspension element at the pivot. The RC concept uses passive elastomer bushings. It has no pressurized hydropneumatic system. |
| [AMCP 706-355, The Automotive Assembly, fig. 11-7](https://commons.wikimedia.org/wiki/File:AMCP_706-355_P_11-15_F_11-7_Tank_Suspensions.png) and [K2 suspension demonstration](https://commons.wikimedia.org/wiki/File:K2_Black_Panther_tank_demonstrating_the_posture_control_function_of_the_in-arm_suspension_unit_at_the_Gyeryong_Ground_Forces_Cultural_Festival_2016.webm) | Compare fixed and moving pivots, packaging and lateral protection. No active ride-height claim. |
| [Morooka crawler carriers](https://www.morooka.com/wpe/wp-content/uploads/2016/09/General_catalogue.pdf#page=3) and [Soucy tandem bogies](https://www.soucy-track.com/en/track-systems/s-tech-9110) | Compare a civilian short tub and load-sharing wheel pairs. |
| [KHK technical data, gear dimensions](https://d2t1xqejof9utc.cloudfront.net/files/227482/gear_guide1.pdf?1634738312=#page=14) and [J. Y. Wong, Theory of Ground Vehicles, 5th edition](https://doi.org/10.1002/9781119719984) | Use the standard spur reference geometry. Consult the book's off-road vehicle chapters for the future traction study. No dimensions or measured tyre laws were taken from the book. |

## Remaining programme

| Step | Next decision and acceptance evidence |
| --- | --- |
| RCV-53a | Complete physical clearance and service trials. Sweep individual bumps, diagonal extremes, droop and belt side offsets. Check adjuster reserve and hard stops. Inspect a 30 mm step under load. |
| RCV-53b | Add a tracked VehicleModel behind the [ground session](../../app/sim/ground_vehicle/session.gd) and [shared runtime](one-engine.md). Record reference and native C++ runs at 240 Hz in float64. Load individual belt spans and apply traction and lateral scrub without double-counting roller contact. Test crawl, reverse, pivot, split grip, slope and coast. |
| RCV-53c | Calibrate bushing torque and damping, motor limits, steering effort, idler force and energy balance against measurements. Compare temperature, current, travel and track retention before tuning speed. |
| RCV-53d | Prepare a separate real-time export following the [vehicle delivery contract](rc-monster-truck.md#13-letter-and-delivery-contract-for-the-blender-developer). Batch shoes, preserve pivots, bake detail, inspect the underside, Home and chase at 1920×1080. |
| RCV-53e | Check checkpoint and rollback through a pivot, replay, vehicle changes, existing truck regressions and graphics-independent state. Measure cost on identified hardware. Keep deformable snow as a separate follow-up. |
