# RCV-53 • Névé 360 Trail | Tracked RC utility vehicle

**R4 is an articulated Blender prototype with a [20.25:1 gearbox](#r4-gearbox) and a [hardware and wiring audit](#hardware-and-installation).** This is a civilian snow and trail vehicle with two independently driven tracks. The revised brief removes the front blade and outboard dampers. Keep the elevated red cab, short overhangs, open crossbars and load deck of the Blizzard family. Keep all suspension parts inside the lateral track envelope. The [generator and inspection guide](../../tools/ground/README.md#rcv-53-articulated-blender-study) explains how to rebuild both Blender files. The game uses the R4 geometry. Physical calibration and hardware testing remain open.

## RCV-53b in OpenRC

Choose **Névé 360 Trail** in Home, select a finish or body and open the garage. Release the driving controls and press Enter. W and S request forward and reverse. A and D turn, including a pivot with the throttle released. Space brakes, C cycles cameras, R requests recovery and Escape opens the garage. The regular ground controller bindings also work. The model shares the airfield, garage, body switch, light controls, damage, recovery, checkpoint and replay paths with the trucks.

Hold Shift for fine keyboard control. It requests 45% throttle and 35% steering and keeps the full brake. The signed speeds in the lower corner show belt travel. A stationary pivot has opposite signs and almost zero vehicle speed. Pilot and Overview can show a heading arrow. Turn it off or dismiss the driving tips in the garage.

Watch the amber notes next to each belt. **Front only** or **Rear only** identifies the end still carrying load. **No load** means both bogies on that side have lost support. **Slip** means a loaded station has reached the model's scrub speed (0.38 m/s). This can happen during a deliberate pivot as well as on a loose climb. Ease off the throttle if the belts spin without making progress. Use Contacts to compare all four bogies over the last two seconds of simulation. The dashed lines mark the nominal suspension stops.

### Pivoting and independent tracks

With the standard controls, stop and release the throttle and brake. Hold A or D, or move the left stick sideways, to spin in place. The circular gauge measures how far the chassis has turned with the belts running in opposite directions. It turns green at 360°. Release early to allow for coast. The gauge reads the simulated heading, so a full turn depends on the surface.

For separate speed and direction on each side, open the Névé garage and enable **Independent tracks** under the controller selector. Centre both sticks and release the triggers, reverse button and driving keys before pressing Drive. The layout stays active through restarts and the precision trail in this driving session. Clear the checkbox to restore conventional steering. Flight bindings and wheeled vehicles are unaffected.

| Manoeuvre | Gamepad | Keyboard |
| --- | --- | --- |
| Left belt forward / reverse | RT / hold B and RT, or push / pull the left stick | W / S |
| Right belt forward / reverse | Push / pull the right stick | ↑ / ↓ |
| Drive straight | Match both sticks or match RT with the right stick | W + ↑ |
| Pivot right | RT and pull the right stick back | W + ↓ |
| Pivot left | Hold B and RT and push the right stick forward | S + ↑ |
| Brake both belts | LT | Space |

The first left-side control you move keeps control of that track. Release the trigger and centre the left stick to switch between them. If both move on the same sample, the larger normalized demand wins, with a tie going to the trigger. The two vertical sticks work together, following the [Kyosho Blizzard FR twin-stick layout](https://rc.kyosho.com/en/34901.html). The HUD uses the selected gamepad's button names. A raw RC transmitter without a recognized gamepad mapping is outside this layout. Shift scales both keyboard requests to 40% in independent mode.

The signed percentages show driver requests. The adjacent m/s readings show actual belt speeds. The [input sampler](../../app/input/ground_vehicle_input.gd) scales both requests proportionally at the differential limit. During one-sided driving it matches the average drive demand to the filtered steering state, accounting for drive damage even when you slow down. A passive belt can roll with the ground. The existing direction interlock, brake and four-channel control tape still apply. The [driving test](../../app/tests/test_rcv_track_controls.gd) checks both turn directions, drift, replay, mode changes and controller loss.

### Precision trail

Choose **Precision trail · Bridge** in the garage. If you have already driven, confirm the restart or keep the existing run, even when you started at Bridge. Returning to the garage during a lesson lets you resume it. Switching to Free drive ends the lesson. A fresh lesson opens a raised orbit when entering from Chase. The camera holds its compass direction while the vehicle turns. Drag with the right mouse button to adjust it. If you chose FPV, the guide shows where the reverse gate lies and which button cycles views.

Start facing the bridge. Pivot 90° right using Shift+D with conventional steering or Shift+W+↓ with independent tracks. On a gamepad use partial steering or opposing vertical sticks. Release at the cue and let the tracks settle. The guide estimates coast from the current turn rate. If you overshoot, correct gently. The lesson checks the signed turn inside the box and a settled finish for 0.25 seconds.

Reverse through the amber gate and drive through two offset gates. Aim back toward the centre of the uphill box and straighten before braking. Hold the brake there for 0.75 seconds and cross the crest. Blue shows the next target. A missed gate can be retried. Recovery starts the attempt again and adds one assist to the run. The score shows clean gates, stop error and time for the last attempt alongside total recoveries for the run. Restart clears both. Restoring a vehicle checkpoint leaves the lesson because checkpoint state does not contain a score.

### Interchangeable bodies

The eight finishes use seven [Blender bodies](../../tools/ground/README.md#rcv-53-interchangeable-bodies). Vermilion and Glacier share the utility cab and load deck. Selecting either colour on that cab preserves its geometry. The remaining entries replace the entire upper assembly.

| Body | Design | Equipment |
| --- | --- | --- |
| Vermilion / Glacier | Red or blue alpine utility cab | Roof number, radio aerial, removable deck and field case |
| Titán 900 | Long-bonnet highway tractor in burgundy and ivory | Twin exhaust stacks, saddle tanks, air lines and fifth wheel |
| Veloce GT | Blue touring coupé with swept wings | Brightwork, fluted lamps, mirrors and a side filler cap |
| Khepri | Scarab-inspired field robot with split emerald wing cases | Twin compound lamp clusters, brass ribs and paired feelers |
| Apex 86 | Low competition wedge with a wraparound canopy | Twin light blades, rear extractors and a raised wing |
| Páramo | Two-tone expedition van with a split windscreen | Round lamps, ladder, roof basket, trunks and bedrolls |
| Selene | Lunar survey concept with a gold visor | Separate instrument pod, radiator panels, scanner and dish |

Removing the body takes the front lights with it and exposes the original drivetrain. The rear lamps stay on the bumper. All designs share the same mass, collision envelope and driving model. The fifth wheel, roof equipment and sensor props are decorative. A physical build would need fresh measurements of mass distribution, rollover stability and mount loads.

### Two driven belts and four contact patches

The [vehicle data](../../app/data/vehicles/ground/neve_360.json) use a 3.2 kg estimated operating mass. At 240 Hz the ground solver samples one front and one rear contact per belt. They can carry different loads, but share a single spin rate and phase per side. Projecting the free accelerations and the friction response onto each common spin preserves the existing session state layout. A single contact per side would lose the opposing lateral forces at the ends of the footprint in a pivot. Revisit this approximation with instrumented turn, slope and obstacle tests.

The four effective support points sit 76 mm forward and aft of the datum, inside the outer rollers at 82 mm. The visible rocker centres remain at 56 mm. This estimated footprint keeps front support on steep slopes and leaves separate left and right forces. The [driving audit and follow-up](../research/rc-monster-truck/RCV-53/README.md) record the limits on short obstacles. A narrow gap can still unload a simulated point while the real belt would bridge it.

The filtered steering state commands a speed difference with fixed axle directions. The mixer divides both signed commands by `max(1, abs(drive) + abs(turn))`. Full steering at rest requests 47% of nominal free speed in opposite directions. At full steering and throttle the inside motor requests about 36% of free speed. With a proportional gain of 2.7, its initial torque demand stays below the cap at full lock. At 7.4 V, 3000 rpm/V and 20.25:1, the nominal no-load limit is 1,096 sprocket rpm or 3.07 m/s at the belt. Surface grip, load, slip and rolling loss determine simulated travel. Neither that limit nor an in-game speed is a measured vehicle speed.

On level ground with no slip, the nominal 3.2 kg mass and a rolling multiplier of 1 give about 2.67 N of rolling resistance. With two 0.36 N·m outputs and linear torque fade, the steady speed estimate is `3.0696 × (1 − 2.67 × 0.026738 / 0.72)`, about 2.77 m/s or 10 km/h. The [driving test](../../app/tests/test_rcv_neve_drive.gd) compares chassis speed with this estimate and the belt pitch speed. Grass, inclines and turns change the result.

Centring both sticks applies a drag brake of up to 0.07 N·m per side. The brake input increases that limit to 0.28 N·m and centres the mixer. Holding position on a slope depends on available torque and grip. When a moving belt exceeds a nonzero speed request, its controller limits opposing torque separately. Driving the stick through neutral adds reverse torque. Near rest, rolling loss decreases linearly below 25 mm/s. At higher surface resistance or contact load, this transition widens to keep the free rotor decay from rolling alone at or below 240 per second.

The four protected torsion cartridges use estimated vertical damping of 30 N·s/m in compression and 43 N·s/m in rebound. A progressive elastomer adds force over the final 3.5 mm before the 9 mm stop. The [touchdown tests](../../app/tests/test_rcv_touchdown.gd) compare the normal load law with equivalent aircraft wheel contacts and check a 40 mm drop at 240, 480 and 960 Hz. The simulation runs at 240 Hz.

The [visual adapter](../../app/vehicles/ground/neve_360_model.gd) takes each pivot height from accepted travel. The two rollers on a loaded beam sample a 52 mm terrain chord, rotating the beam up to ±0.15 rad. An unloaded beam returns to neutral. The visual arms can follow 1 mm of elastic stop deflection beyond the nominal 4 mm droop and 9 mm bump limits. The rear tensioner and the lower support envelope determine the closed 728 mm belt path, with 52 shoes at 14 mm intervals. Soil impressions fade over two seconds of driving time. The effects do not change surface grip.

The [audio adapter](../../app/vehicles/ground/neve_360_voice.gd) synthesizes each belt separately. Motor speed sets the 16-tooth pinion frequency. Each output turn produces 72 gear tooth passes and 12 shoe strikes. The voice distinguishes uneven support, coasting under drag, service braking and sliding with a locked belt. Impact decay varies independently of the mechanical cadence. The [audio tests](../../app/tests/test_rcv_car_audio.gd) check the generated samples before the game's spatial mixer. No per-link collision, track shedding, snow compaction, motor temperature, battery sag or gear tooth stress is simulated.

See the [export and verification steps](../../tools/ground/README.md#rcv-53d-game-export) and the [native capability decision](../decisions/native-execution.md#track-drives-require-an-explicit-native-capability).

## Mechanical audit

The dimensions below are design estimates from the generated geometry, in millimetres. The table records the R1 to R2 changes. R3 revises the powertrain, bearing pockets and battery installation as described below. R4 revises the gears and axial stack.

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

### R4 gearbox

Use the **20.25:1 assembly** for the first instrumented bench trial. R3 used two identical 4:1 spur stages. R4 preserves the shaft centres and replaces the fast mesh with an opposed pair of helices. Its two spur output gears are 7.6 mm wide, up from 6 mm. Both gears on the countershaft rotate together. The output gear, axle and sprocket share one pivot.

| Parameter | Input pair | Output pair |
| --- | --- | --- |
| Teeth and ratio | 16 driving 81, 5.0625:1 | 18 driving 72, 4:1 |
| Normal module, normal pressure angle | 0.6 mm, 20° | 0.7 mm, 20° |
| Helix, face | ±22.5105°, two 3 mm bands and a 0.8 mm centre relief | 0°, 7.6 mm |
| Pitch diameters and centres | 10.392 / 52.608 mm, 31.5 mm | 12.6 / 50.4 mm, 31.5 mm |
| Theoretical contact ratio | 1.489 transverse + 0.609 overlap **per band** | 1.671 transverse |

The [gear calculations](../../tools/ground/neve360_drive.py) use [KG's normal-system geometry](https://www.kggear.co.jp/en/wp-content/themes/bizvektor-global-edition/pdf/9.3_Calculation-for-the-Normal-standard-helical-gear_TechnicalData_KGSTOCKGEARS.pdf) and the [transverse and overlap equations](https://www.drivetrainhub.com/notebooks/gears/geometry/Chapter%203%20-%20Helical%20Gears.html). The helix angle follows from `cos β = mn × (z1 + z2) / (2a)`. Each flank uses a sampled involute with a simplified radial root transition. Each gear loses 0.05 mm of transverse tooth thickness for 0.10 mm nominal tangential backlash per pair. The odd 81-tooth wheel needs the half-turn included in the assembly phase. Its teeth encounter every pinion tooth over a full repeat cycle.

| Option | Engineering decision |
| --- | --- |
| R3 straight teeth | Simple to make and inspect. Keep R3 as the physical comparison if lead accuracy or end play prevents consistent load sharing. |
| Single helix | At 22.51° the axial load is about 0.414 times tangential load. The motor shaft would see reversing thrust. Its axial rating is unknown. |
| R4 double helix | Opposite hands balance thrust when both carry equal force. With a 60/40 split the residual is about 0.083 times total tangential load. Confirm the contact pattern on both bands. The central relief requires a manufacturing review. |
| Continuous herringbone | No centre gap, more difficult tool access and apex control at this size. See [KHK's distinction](https://khkgears.net/new/gear_knowledge/gear-nomenclature/double-helical-gears.html). |
| Wide spur output | The high-torque stage retains its larger module and avoids added thrust. Average tangential load per unit width falls 21% at equal output torque and uniform contact. At equal motor torque the new ratio nearly consumes that benefit. |

The [KHK mounting guide](https://khkgears.net/pdf/helical-tech.pdf) covers helical thrust. Positive retention of the motor pinion, torque transfer at the 7 mm hubs, bearing location, tool-generated fillets, contact fatigue, material and lubrication still need design work. Increased reduction alone does not establish strength. At nominal no-load speed the fast pitch line runs at about 12.08 m/s and passes 5,920 teeth per second.

### Axial stack

The countershaft has two shims (0.81 and 0.46 mm) and a 2.35 mm inter-gear sleeve. Its nominal end clearance is 0.04 mm on each side when centred. The output uses a 10.39 mm sleeve and a 0.39 mm shim. All five spacers per side bear on the 7 mm shaft inside the inner race outline. These dimensions are design targets. Select shims against measured shoulder spacing and bearing widths.

At the nominal centre distance, a relative axial shift of 0.05 mm changes flank phase by about 0.021 mm at the pitch circle. At 0.15 mm the shift exceeds half the nominal backlash. The [profile checks](../../tools/ground/test_neve360_drive.py) include both signs of these offsets. The large offsets deliberately fail to mesh. Measure **combined** motor, gear and countershaft axial motion during reversal, including bearing float and thermal growth. A nominal 0.04 mm clearance at one shoulder leaves little margin elsewhere. Require a verified contact pattern without binding in either direction before use.

### Speed and load

Use `belt speed = motor rpm × 0.168 / (60 × total reduction)` in m/s for each track. The two motors increase available tractive effort. Their speeds do not add. The following estimates assume nominal KV, no losses in speed under load and zero slip. They are kinematic comparisons only.

| Configuration | Ideal belt at 7.4 V, 22,200 rpm | Ideal belt at 8.4 V, 25,200 rpm | Motor rpm needed for 2 m/s without slip |
| --- | ---: | ---: | ---: |
| R3, 16:1 | 13.99 km/h | 15.88 km/h | 11,429 |
| R4, 20.25:1 | 11.05 km/h | 12.54 km/h | 14,464 |
| Hypothetical extra 3:1 stage, 60.75:1 | 3.68 km/h | 4.18 km/h | 43,393 |

At the same input speed R4 lowers belt speed by 21.0%. At equal input torque and equal efficiency it increases sprocket torque by 26.6%. A 0.05 m/s crawl requires about 362 motor rpm. The 2 m/s target requires 2,857 countershaft rpm and 714 sprocket rpm. With 10% slip it would take 16,071 motor rpm. No loaded speed has been measured.

[Hobbywing](https://www.hobbywing.com/en/products/quicrunfusionmini16.html) cites a minimum 60:1 ratio for certain larger lightweight single-speed models up to 1.8 kg. This application example cannot qualify a 3.2 kg twin-drive track vehicle. The 60.75:1 comparison would sacrifice the 2 m/s goal on 2S. The extra stage is a calculation only. Revisit the motor or reduction if current or temperatures are excessive.

A steady 30° climb at an illustrative 3.2 kg requires about 15.7 N just to oppose gravity. With equal traction and a 26.74 mm pitch radius, each output needs about 0.21 N·m. Assuming 80% overall drivetrain efficiency this corresponds to 0.01295 N·m per motor. This lower bound excludes rolling resistance, track bending and steering scrub.

For a speed trial record loaded pack voltage, current per side, temperatures and mechanical rpm over the same timed straight section. Use a flying start and repeat in both directions on each surface. Report distance divided by time separately from track speed. Apparent slip is `1 − ground speed / belt speed`. Compare R3 and R4 at matching mass, state of charge, surface and control calibration. Test pivot turns separately. Check for one-sided cutoff, binding, temperature rise and uneven tooth wear. The available motor specification gives no loaded speed curve.

The Blender test stand prescribes both track travels at inspection speed. A physical controller still needs to ramp reversals through neutral, apply current and temperature limits and bound hill hold by available grip.

## Hardware and installation

Use the [parts list](../../tools/ground/neve360_bom.csv) for a bench prototype. The vehicle uses separate left and right drives and a shared 2S pack. Each motor contains its own controller. The model uses catalog envelopes, estimated connectors and simplified housings. It does not establish power capacity, sealing or manufacturability. The selected onboard motors, pack and receiver total approximately 266.5 g before mounts, bearings and distribution wiring.

| Quantity | Selected hardware | Installation decision |
| --- | --- | --- |
| 2 | [Hobbywing QuicRun Fusion Mini16, 30120403](https://www.hobbywing.com/en/products/quicrunfusionmini16.html) | Sensored four-pole brushless motor, 3000 KV, integrated FOC ESC, 2–3S, 72 g with leads per side. The maker lists 30 A continuous and 80 A peak for the controller. The intended application is a 1/16 or 1/18 crawler. Trial one track under load before committing to both. |
| 1 | [RadioMaster ER6, HP0157.RX-ER6](https://radiomasterrc.com/products/er6-2-4ghz-elrs-pwm-receiver) | 43 × 25 × 15, 14.5 g, six PWM outputs, 4.5–8.4 V. Mount on the centre pad. The two short paths in Blender indicate antenna placement. Allow for both full 200 mm assemblies and test range with the cab fitted. |
| 1 | [RadioMaster TX12 Mark II](https://radiomasterrc.com/products/tx12-mark-ii-radio-controller) | Choose the 2.4 GHz ELRS version. Use the self-centering stick for combined speed and steering. Match receiver and transmitter firmware and regional settings. The transmitter stays off the vehicle. |
| 1 | [Gens ace G-Tech GRP-76, GEA222S60X76GT](https://gensace.de/collections/2s-lipo-battery/products/gens-ace-g-tech-2200mah-7-4v-2s1p-60c-grp-76-hardcase-lipo-b) | Hardcase LiPo, 2S, 2200 mAh, 7.4 V nominal, 16.28 Wh, XT60, about 108 g. The maker lists about 92 × 31 × 17. [OZRC](https://ozrc.com.au/products/gens-ace-2200mah-2s-60c-g-tech-hardcase-lipo-xt60-gea222s60x76gt) lists 92.8 × 31.8 × 17.6. Reserve 93 × 32 × 18 on the low sled and route both main and balance leads separately. |
| 8 | [Avid RC Halo 687-2RS](https://www.avidrc.com/product/p/556/7x14x5-Rubber) | Two sealed 7 × 14 × 5 bearings on each countershaft and output shaft. The original 15 mm pockets need resizing. A [7 × 15 × 5 thrust bearing](https://www.avidrc.com/product/p/196/7x15x5-Thrust-Bearing) serves a different load direction. The inner races rotate with the shafts. Verify radial capacity, speed, plate stiffness, fits and axial retention. |

### Mounts and reduction

Opposing 42 mm cans on faces 86 mm apart leave only 2 mm between tails. Stagger the axes longitudinally by 30.72 mm so leads can exit at the rear. Flip the right input mesh about the countershaft while keeping both 31.5 mm centres and phasing the teeth to the new centre line. Two 24 mm diameter envelopes have 6.72 mm of separation in longitudinal projection. Check lead boots and fin cooling in the actual enclosure.

The [Mini16 drawing and manual](https://www.hobbywing.com/en/uploads/file/20241111/031bc0e6cc83ba4421688cf50c880d57.pdf) give a 2.3 mm shaft projecting 13.5 mm, with an 8.5 mm flat and 2.0 mm across the flat. The custom 6.8 mm D-bore pinion spans 5.6–12.4 mm from the motor face and leaves 1.1 mm of shaft beyond it. Specify tolerances and axial retention before cutting gears. The two M3 screw centres are 17 mm apart. Verify head clearance, tapped hole positions and engagement against the 4 mm thread depth. The illustration shows the heads only.

### Wiring and acceptance

1. Feed both drives from one custom XT60 to twin EC2 harness. Reserve a disconnect accessible with the cab closed and size source and branch protection for the measured loads. The Blender splitter is a routing envelope. The switches provide separate controller access under the cab. They do not isolate the pack.
2. Verify connector identity on the actual units. The [AMASS EC2 V1.2 drawing](https://cdn.promelec.ru/upload/items/2025/03/25/EC2-M%28F%29_Amass_.pdf) specifies 15 A rated and 30 A momentary with 18 AWG recommended. The [XT60H-M 2025 V0 example](https://www.marutsu.co.jp/contents/shop/marutsu/datasheet/XT60H-M.pdf) specifies 35 A with 12 AWG under its stated test condition. Neither vendor identifies every fitted contact. Do not infer allowable harness current by adding the two ESC ratings or multiplying pack capacity by its C label. Check the 150 mm input leads against the routed lengths in `assembly.json`. Allow additional room for bends, service loops, abrasion protection and strain relief.
3. Set the left BEC to 6 V for the ER6. Keep signal, ground and positive on PWM output 1. On output 2 retain signal and ground and insulate the detached right positive separately as shown in the scene. Keep the BEC outputs separate. The [Mini16 manual](https://www.hobbywing.com/en/uploads/file/20241111/031bc0e6cc83ba4421688cf50c880d57.pdf) warns against a second receiver feed. Park both yellow AUX leads unless programming or deliberately assigning drag brake.
4. Remove the pinions for initial setup. Use a compatible [Hobbywing LED Program Box](https://www.hobbywing.com/en/products/quicrunfusionmini16.html) on each drive separately. Select 2S, retain voltage and thermal protection, verify forward/reverse RPM matching, set opposite motor directions for the mirrored shafts and match reverse limits. Calibrate neutral and both endpoints independently. A single mix should give straight travel, a stationary pivot and reverse. Verify the sense of each shaft before installing pinions.
5. Set both [ExpressLRS PWM failsafes](https://www.expresslrs.org/hardware/pwm-receivers/) to the calibrated neutral pulse, typically 1500 µs. Output 3 defaults low and could request reverse with a bidirectional ESC. Verify startup, link loss, recovery, receiver brownout and loss of either controller with the pinions removed. A fault on just one side can still yaw the vehicle. Require a demonstrated stop of both tracks before unrestricted operation.
6. With guards installed on a restrained stand, measure each supply branch and total pack current, voltage sag, case and connector temperatures and actual speed. Progress from unloaded rotation to single-track drag, straight driving and short high-grip turns. Stop on unexpected motion, overheating, supply interruption or unequal cutoff. Revisit gearing, protection and cooling from those measurements before snow trials.

### Alternatives considered

The [Furitek Torpedo UTB18 FUR-2340](https://furitek.com/collections/axial-utb18-motors-combo/products/furitek-torpedo-utb18-brushless-power-system-for-axial-utb18-capra) pairs a 2500 KV Komodo 2208 motor (Ø28 × 23) with a separate Python ESC (26 × 15.5 × 9, 40 A continuous and 70 A burst). Its rotating bell needs clearance around the saddle and the manufacturer lists the ESC as non-waterproof. The [Holmes Revolver V2 380](https://holmeshobbies.com/products/revolver-v2-380-2000kv) is a sensorless 2000 KV option with a 30 mm mounting face, 39 mm body and 3.175 mm shaft. It needs a different mount and pinion plus an external controller. The Mini16 keeps the outside of the motor stationary and eliminates two separate ESC mounting locations.

The local R4 package in `~/OpenRC-evidence/rcv53-neve360-trail-r4/` contains the full vehicle, isolated gearbox and exploded scenes, renders, wiring routes, product photos, drawings and checks. Keep the reference media outside Git and out of the vehicle assets.

## Reference record

The [Kyosho Blizzard 2.0](https://rc.kyosho.com/en/34902d.html) is the styling and RC packaging reference. Its [manual](https://www.kyosho.com/jpn/support/instructionmanual/beltvehicles/pdf/34902-T03_BLIZZARD_2_0-im.pdf) shows the suspension parts on pages 18–20, gearing on 21 and tension adjustment on 27. Keep the original gallery in `~/OpenRC-evidence/rcv53-blizzard-20261228/`. The R2 evidence directory is `~/OpenRC-evidence/rcv53-neve360-trail-r2/`. Its References folder is for private study. Keep source imagery and PDFs out of the repository, textures and shipped builds.

| Evidence | Use in this design |
| --- | --- |
| [PistenBully 600 E+](https://www.pistenbully.com/en/snow-groomers/pistenbully-600-e-plus) and [ProAcademy training manual, PDF pages 11–13](https://skicatcompany.com/wp-content/uploads/2023/10/Handout_EN_Level_1.0_Session_1_2019_09_02_fp_291467-1.pdf#page=11) | Compare rocker and bushing layouts, reinforced belts, transverse cleats, wheel guides and tension wheels. |
| [RENK suspension products](https://www.renk.com/en/products/vehicles/suspension-systems) and [Horstman arm sections](https://patents.google.com/patent/US8757303B2/en) | Study how to protect a suspension element at the pivot. The RC concept uses passive elastomer bushings. It has no pressurized hydropneumatic system. |
| [AMCP 706-355, The Automotive Assembly, fig. 11-7](https://commons.wikimedia.org/wiki/File:AMCP_706-355_P_11-15_F_11-7_Tank_Suspensions.png) and [K2 suspension demonstration](https://commons.wikimedia.org/wiki/File:K2_Black_Panther_tank_demonstrating_the_posture_control_function_of_the_in-arm_suspension_unit_at_the_Gyeryong_Ground_Forces_Cultural_Festival_2016.webm) | Compare fixed and moving pivots, packaging and lateral protection. No active ride-height claim. |
| [Morooka crawler carriers](https://www.morooka.com/wpe/wp-content/uploads/2016/09/General_catalogue.pdf#page=3) and [Soucy tandem bogies](https://www.soucy-track.com/en/track-systems/s-tech-9110) | Compare a civilian short tub and load-sharing wheel pairs. |
| [KHK technical data, gear dimensions](https://d2t1xqejof9utc.cloudfront.net/files/227482/gear_guide1.pdf?1634738312=#page=14) and [J. Y. Wong, Theory of Ground Vehicles, 5th edition](https://doi.org/10.1002/9781119719984) | Use the standard spur reference geometry. Consult the book's off-road vehicle chapters for the future traction study. No dimensions or measured tyre laws were taken from the book. |

## Implementation and remaining trials

| Step | Current scope and next check |
| --- | --- |
| RCV-53a | Complete physical clearance and service trials. Sweep individual bumps, diagonal extremes, droop and belt side offsets. Check adjuster reserve and hard stops. Inspect a 30 mm step under load. |
| RCV-53b | The [ground session](../../app/sim/ground_vehicle/session.gd) runs the two-belt model at 240 Hz in float64. The [driving tests](../../app/tests/test_rcv_neve_drive.gd) cover crawl, reverse, pivot, split grip, slope and coast. Compare patch loads with distributed belt pressures before adding more contact stations. |
| RCV-53c | Calibrate bushing torque and damping, motor limits, steering effort, idler force and energy balance against measurements. Compare temperature, current, travel and track retention before tuning speed. |
| RCV-53d | The [game export](../../tools/ground/README.md#rcv-53d-game-export) preserves the moving pivots and batches shoes. The [manifest](../../app/assets/vehicles/neve-360/source-manifest.json) counts 144,374 triangles with all links at full detail. This exceeds the provisional [LOD0 budget](rc-monster-truck.md#133-materials-geometry-and-performance). Review the underside and measure imported LOD switching and cost on target devices. |
| RCV-53e | The [activity tests](../../app/tests/test_rcv_neve.gd) cover Home, garage controls, articulation, pivot, drive, brake and return to Home. The session test restores and replays mixed belt commands. Still check injected rollback failures, graphics-independent state across renderers and performance on target hardware. Keep deformable snow as a separate follow-up. |
