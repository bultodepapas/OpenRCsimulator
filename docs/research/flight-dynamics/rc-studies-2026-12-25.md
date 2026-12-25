# Model-aircraft studies for calibration

2026-12-25. This page lists 26 studies of model airplanes, small unmanned airplanes and their parts, and what each can calibrate here. Every one was opened and checked for usable content; long theses were searched, not read end to end. None has changed the simulator yet, except the Yak-54 comparison and the two wing tests [added later](#added-later).

Local copies, URLs and hashes are in [rc-aero-data-sources.json](rc-aero-data-sources.json). The [validation library](rc-validation-library-2026-10-18/README.md) holds the earlier sources. Of these 26, it had only a catalog record of Watkiss, and this registry had an unread link to Padayachee.

## Changes waiting to be applied

The studies support these changes. **None is in the simulator.** On 2026-12-25 the owner asked to keep them for later. The order puts the largest effect with the least risk first.

| Order | Change | Where | Expected effect |
| ---: | --- | --- | --- |
| 1 | [Drone thrust falls with speed](../drone-racing/propeller-speed-loss-2026-12-25.md#what-to-do) | A new rotor law beside `quadratic-static-v1`; DR-04 | Full-throttle speed from about 270 to about 200 km/h. Hover does not change |
| 2 | [Stronger blimp fins](../rc-airship/akron-tunnel-data-2026-12-25.md#what-to-do): `lift_slope_scale` from 0.85 to about 1.4 | `research/rc-airship/design/rc-blimp-5m.json`, then `build_data.py`; BL-04 | A third less turning moment in a sideslip; stronger rudder and elevator |
| 3 | [Weaker glow Stiks](../glow-engines/published-bench-tests.md#proposed-change): cambered blades, installed 61FX profile, 46AX-shaped curve for the 55AX | The 55AX and 61FX Stiks; NITRO-2T, NITRO-61FX | Static thrust from 41 to 34 N (55AX) and from 56 to 34 N (61FX). Longer take-off, weaker climb |
| 4 | [Drone loses thrust in a fast descent](../drone-racing/propeller-speed-loss-2026-12-25.md#descent) | Same new rotor law, after 1 | Up to 20 % less thrust near 7.7 m/s of descent |
| 5 | [Lower biplane wing shelters the upper one](wings-past-the-stall.md#two-wings) | Two-wing model of the Mega Stick; MGS-16 | About half the drag in a flat descent |
| 6 | [More force past the stall](wings-past-the-stall.md#one-wing) | All airplanes except the Extra 300S and the Avanti; D8b-R2d | About 1.6 times the force at 30°. **Not on its own:** it stops the Stik from spinning |

**Change 6 has a trial on the Big Gasser** ([BG-14](../big-gasser/2026-12-25-post-stall-trial.md)). Together with the sideslip and rotation terms measured on NASA's FASER, the stronger wing starts a spin instead of stopping it. Try the same set on the Stik and the Extras.

**Flight card:** the test pilot's angle-of-attack integrator adds a long dive to every stall recovery ([evidence](../big-gasser/2026-12-25-post-stall-trial.md#before-and-after)). Repair it in the next card version and fly the fleet again before comparing height lost.

For each one: work in a copy, fly the same tests before and after, show the owner the result, and only then change the simulator. Then renew the references and the native library that the change affects, and ask for a pilot's opinion. Changes 1 and 4 need a new law name so that old recordings still replay.

## Use first

1. **Roll and aileron: Yak-54** (studies 1–3). Already used to check the [aileron and dihedral repair](../fixed-wing-unification/FWU-38-step3-aileron-dihedral.md#against-a-flight-tested-rc-airplane). Its Dutch-roll and short-period tests are still unused.
2. **Sideslip: FROG and Pioneer** (5, 11, 12). They give the rudder, aileron and bank needed to hold a steady sideslip. Our flight card can fly the same test.
3. **Electric power: ESC and motor losses** (18, 19). They can check the ESC loss at part throttle.
4. **Failures: Twinstar** (14). It gives the flight response to a frozen surface, a dead engine and a lost tail.
5. **Inertia** (5, 6, 17, 21). The comparison is [below](#first-comparison-inertia).

## Whole airplanes

| # | Study | Airplane | What it gives | Limits |
| ---: | --- | --- | --- | --- |
| 1 | [Leong 2008](https://kuscholarworks.ku.edu/entities/publication/b0f2f081-04f2-49f7-8714-987158fcfe4f), Kansas | Aerobatic Yak-54, 75 cc, 2.41 m, 12.8 kg | Flight: aileron steps, Dutch roll, short period, phugoid | Speed during the steps is not stated. Inertia summed from weighed parts |
| 2 | [Jager 2008](https://kuscholarworks.ku.edu/entities/publication/6c9fedba-924c-4150-bc41-79a47b6d34da), Kansas | Same Yak-54 | Measured geometry; handbook and vortex-lattice derivatives against flight | The lattice input has the wrong span |
| 3 | [Sweeten 2010](https://kuscholarworks.ku.edu/handle/1808/6292), Kansas | Yak-54 | Panel-code derivatives | Calculated |
| 4 | Chai 2007, Minnesota: tunnel [part 1](https://dept.aem.umn.edu/~uav/repository/export/wtpart1.pdf), [part 2](https://dept.aem.umn.edu/~uav/repository/export/wtpart2.pdf) | Yardstik, 1.07 m, 0.56 kg | Tunnel test of the full model: CLα 0.078/deg, CLmax 1.1 at 13°, Cnβ 0.25/rad, rudder power | 6 m/s only. Clβ −0.69 is not credible |
| 5 | [Papageorgiou 1997](https://calhoun.nps.edu/entities/publication/4537048a-18bb-4c9f-b373-feb75ba07b93), NPS | FROG, 3.22 m, 30.7 kg | Pendulum inertias; steady sideslips. Yaw damping had to be doubled to match flight | Bank in the sideslip differs threefold from theory |
| 6 | [Watkiss 1994](https://calhoun.nps.edu/entities/publication/a6c2995a-29ba-4114-b8f0-2b5652c9a542), NPS | Bluebird, 3.79 m, 26.2 kg | Pendulum inertias; neutral point in flight | Modes are calculated |
| 7 | [Bamichas 1989](https://calhoun.nps.edu/entities/publication/1349ce30-9dcd-4771-bcc6-8f2b1231698f), NPS | Quarter-scale airplane, 40 cc | Engine torque, propeller tunnel test and flight drag of one airplane: e 0.84, L/D 9.3 | Simple instruments |
| 8 | [Tanner 1989](https://calhoun.nps.edu/entities/publication/c11b5300-4a73-4977-93fc-64153bc3172e), NPS | Half-scale Pioneer | Flight drag, CD0 0.052 | Large scatter; its e of 0.22 is not usable |
| 9 | [Kee 1989](https://calhoun.nps.edu/entities/publication/9c98ed8e-698d-49dd-b8d3-5957232aef55), NPS | Half-scale Pioneer | Parasite drag 20–25 % above the panel prediction | Early flights |
| 10 | [Koch 1992](https://calhoun.nps.edu/entities/publication/daee8063-df92-487c-bbc0-8b6d2942ace1), NPS | Half-scale Pioneer | Neutral point 41.2 % of chord, within 13 % of theory | One quantity |
| 11 | [Aitcheson 1991](https://calhoun.nps.edu/entities/publication/5fcb9d91-66a8-4388-8bfd-5f164b16792d), NPS | Half-scale Pioneer | Rudder and aileron against sideslip | Twin-boom pusher |
| 12 | [Salmons 1990](https://calhoun.nps.edu/entities/publication/c158f081-6fa0-47dc-862a-9aeaa2dffc88), NPS | Half-scale Pioneer | Earlier steady sideslips | Superseded in part by 11 |
| 13 | [Padayachee 2016](http://hdl.handle.net/10539/21154), Witwatersrand | Electric twin-boom, 4.13 m, 26.4 kg | Derivatives from 3-2-1-1 inputs, with error analysis | Pitch damping could not be identified |
| 14 | [Shore, Bodson](https://my.ece.utah.edu/~bodson/pdf/Flight%20testing%20of%20a%20reconfigurable%20control%20system%20on%20an%20unmanned%20aircraft.pdf), Utah | Hobbico Twinstar RC twin | Frozen aileron, frozen elevator, engine failure and lost tail in flight; servo lag 0.05 s | Noisy, low-cost sensors |
| 15 | [Woollands 2010](https://conservancy.umn.edu/items/4e788c18-e6ca-4c84-8830-ae8dafcfe36f), Minnesota | Indoor gliders, 2–3 g | Coefficients from tracked flights, stalls included | Far smaller than the fleet; large spread |
| 16 | [Basescu, Moore 2021](https://www.jhuapl.edu/sites/default/files/2024-09/35-04-Basescu.pdf), Johns Hopkins | Small aerobatic airplane | Shows tight turns flown past the stall | No coefficients |
| 17 | [Thomas 2020](https://kb.osu.edu/items/10d6e24b-2f07-4e23-9105-7f1283f8a643), Ohio State | Mentor-G gas trainer | Inertias 0.656, 1.258 and 1.661 kg·m²; pendulum error near 1 % on reference bodies | The flight check was cancelled |

## Engines, motors, servos, tires and methods

| # | Study | Part | What it gives | Limits |
| ---: | --- | --- | --- | --- |
| 18 | [Brown 2019](https://drum.lib.umd.edu/handle/1903/25410), Maryland | Hobby motors, 920–2500 KV; ESCs, 18–40 A | Dynamometer losses. ESC efficiency falls to 65 % in the worst case and is best at full throttle | Its KE uses RMS voltage, so do not compare it directly with a KV rating |
| 19 | [Lee, Pan, Rouse](https://par.nsf.gov/servlets/purl/10297861), Michigan | T-Motor U8 KV100 | Torque constant, efficiency map, heating | Robotics drive and low speed |
| 20 | [Menon 2006](https://drum.lib.umd.edu/items/c68d281a-2fab-48f4-96eb-b4f2b235982d), Maryland | 150 g hobby two-stroke, plus two others | 159 W at 12,000 rpm, 15 % below the maker's figure; about 6 % efficiency; effect of leaning | Power is uncertain by 9 % |
| 21 | [Habeck, Seiler](https://conservancy.umn.edu/items/93c40732-5e50-4c4b-97dd-23a7ab4c05c2), Minnesota | Inertia by two-wire pendulum | 3.6 % bias over ten trials | Tested on a pipe cross, not an airplane |
| 22 | [Brogueira 2016](https://fenix.tecnico.ulisboa.pt/downloadFile/282093452024270/HugoBrogueira_Thesis.pdf), Lisbon | 3.5 cc glow engine | Inertia-dynamometer method | Clutch slip caused a 64 % error; do not use its power |
| 23 | [Maree 2020](https://repository.nwu.ac.za/bitstreams/a93f4bd6-03e5-4c76-ba25-76fe6cfef2a0/download), North-West | Two-stroke UAV engine | 8.6 kW at 2500 rpm to 25.8 kW at 5500 rpm | Far larger than fleet engines |
| 24 | [Guglieri, Sartori 2011](https://staff.polito.it/giorgio.guglieri/Flight_Mechanics_Research_Team/Papers_files/11_01-Exp-Guglieri.pdf), Turin | Micro servo under air load | Frequency response from 0.1 to 4 Hz; accuracy falls under fast loads, partly from the pushrod | One very small servo |
| 25 | [Dodge, Clark 1981](https://ntrs.nasa.gov/citations/19810021561), NASA CR-165720 | Aircraft tires and 12:1 models | Stiffness, relaxation length and side force; speed matters little | Not RC foam or rubber wheels |
| 26 | [Pytka 2017](https://doi.org/10.20858/sjsutst.2017.95.16), Lublin | Grass runways | Rolling resistance against soil and moisture | Full-size wheels |

## First comparison: inertia

The radius of gyration divided by span lets airplanes of different size be compared. Fleet values come from each aircraft's parts list.

| Airplane | Roll | Pitch | Yaw |
| --- | ---: | ---: | ---: |
| Ultra Stick 25e, measured | 0.150 | 0.165 | 0.221 |
| Extra 260 35 %, published | 0.112 | 0.200 | 0.224 |
| Yak-54, weighed parts | 0.141 | 0.196 | 0.236 |
| FROG, measured | 0.231 | 0.189 | 0.281 |
| Bluebird, measured | 0.213 | 0.218 | 0.269 |
| Extra 300S | 0.129 | 0.176 | 0.213 |
| Extra 300 EP | 0.137 | 0.188 | 0.226 |
| Big Gasser | 0.140 | 0.180 | 0.221 |
| P-51D | 0.150 | 0.200 | 0.241 |
| F4U Corsair | 0.156 | 0.200 | 0.243 |
| Avanti S | 0.123 | 0.220 | 0.248 |
| Twin Porter | 0.155 | 0.161 | 0.216 |
| Turbo Lumber | 0.133 | 0.166 | 0.204 |
| Mega Stick, aft sweep | 0.117 | 0.284 | 0.302 |

- **The aerobatic fleet agrees.** Its roll and pitch values lie among the three sport airplanes, so inertia does not explain the excess roll rate repaired in FWU-38.
- **The two unmanned airplanes are not a target.** They carry more of their mass away from the center line.
- **The Mega Stick is high in pitch.** Its parts list has a 2.3 kg engine at the nose and 1.4 kg of ballast at the tail. The [Mega Stick record](../mega-stick/2026-12-17-low-tier.md) already explains this.

## Added later

Two wind-tunnel tests of wings at the Reynolds number of small electric models. Both supported the [Extra 300 EP post-stall change](../extra-300-electric/2026-12-25-post-stall.md).

- [Ananda, Sukumar and Selig 2015](https://m-selig.web.engr.illinois.edu/pubs/AnandaSukumarSelig-2015-AeroSciTech-LowReWings.pdf), Illinois: ten wings, mostly flat plates, aspect ratio 2 to 5, with lift, drag and pitching moment up to 30°. Fuller figures are in the [2012 paper](https://m-selig.web.engr.illinois.edu/pubs/AnandaSukumarSelig-2012-AIAA-2012-3026.pdf).
- [Martinez-Aranda and others](https://riuma.uma.es/bitstreams/3007c79a-979a-4202-b9ef-a3b3ee773d92/download), Málaga: a NACA 0012 wing of aspect ratio 2, with lift and drag from −35° to +35°.

## Second round

Found while the FWU-44a fleet campaign was flying. Each answers a question that was open here.

| Question | Source | Result |
| --- | --- | --- |
| How much drag does a stopped model propeller have? | [Heide 2019](https://conservancy.umn.edu/items/48158192-f845-47b2-a96b-836ac9ac4503), Minnesota: APC 12×6E on a braked motor | [Agrees with FWU-44a](../fixed-wing-unification/FWU-44a-stopped-propeller.md#the-values) above 24 m/s |
| How strong are the glow engines with a muffler, and how hard do they pull? | Model Airplane News 2003 and 2004, RC Sport Flyer 2011 and other [bench tests](../glow-engines/published-bench-tests.md) | The glow Stiks have too much static thrust and too much power at high rpm |
| Is the carburettor law right at part throttle? | RC Sport Flyer 2011, 65AX in throttle steps | [Yes above 40 % stick](../glow-engines/published-bench-tests.md#throttle-stick), low near idle |
| Does slow flight really use so little fuel? | AIAA 2016-5011; Granelli's 46AX flights | [Plausible](../glow-engines/published-bench-tests.md#fuel-in-ordinary-flying) |
| What is the drag of a large Ugly Stik type in flight, and in a sideslip? | [Jaeger and others 2026](https://dept.aem.umn.edu/~./faculty/mhemati/documents/JaThGeHeAIAA2026.pdf), Minnesota: Ultra Stick 120 electric | CD0 0.038; sideslip drag six times the panel-code value. Not yet compared with our Stiks |
| What does a propeller do in reversed flow? | [Shetty, Selig 2011](https://m-selig.web.engr.illinois.edu/pubs/ShettySelig-2011-AIAA-2011-1254-LRN-VSR-Props.pdf), Illinois: 26 propellers of 9 to 11 inches | Data for tail slides and descending hover, the open part of FWU-44 |
| How should propeller side force and slipstream be simulated? | [Selig 2010](https://m-selig.web.engr.illinois.edu/pubs/Selig-2010-AIAA-2010-7638-PropAeroSim.pdf), Illinois | A full-envelope real-time method. Read in part |
| Which wing drops in a crossed stall? | [NACA TN 1573](https://ntrs.nasa.gov/citations/19930082385), five light airplanes, 1948 | The trailing wing drops first. The flight card could check this sign |

## Third round: other airplanes and topics

| Question | Source | Result |
| --- | --- | --- |
| How hard does a wing push far past the stall? | [NACA Report 317](https://ntrs.nasa.gov/citations/19930091387) and [TU Delft open data](https://doi.org/10.4121/16620226) | [More than our law](wings-past-the-stall.md#one-wing): about 1.0 against 0.6 at 30° |
| Is the Mega Stick biplane right? | NACA Report 317, almost the same gap and stagger | [Lift slope and maximum lift agree](wings-past-the-stall.md#two-wings). Above 60° the lower wing should shelter the upper one |
| What does propeller wash do to a small wing? | [Ananda, Deters, Selig 2014](https://m-selig.web.engr.illinois.edu/pubs/AnandaDetersSelig-2014-AIAA-2014-2152.pdf), flat wings at Re 60,000–90,000 | Maximum lift rises 46 % at aspect ratio 2, 41 % at 3 and 20 % at 4, with the propeller 0.71, 0.48 and 0.36 of the span and J near 0.6 |
| And at the angles of a hover or harrier? | [NACA Report 1263](https://ntrs.nasa.gov/citations/19930092264), wing with two propellers up to 90° | Thrust delays the stall and almost removes the lift loss after it. A check for the blown wing of FWU-23 and FWU-43 |
| Does a helicopter servo reach its command under load? | [Gladysz, Wang 2014](https://skoge.folk.ntnu.no/prost/proceedings/ifac2014/media/files/1137.pdf): T-Rex 700E cyclic servo, 1400 rpm | A model fitted on the bench overstates the loaded travel by 22 %. For the HX 700 [servo work](../../plans/helicopter.md) |
| Is there open flight data of a trainer our size? | [Avistar Elite 2023](https://cs-people.bu.edu/rmancuso/files/papers/ExtTestingAvistar_AIAA23.pdf): 1.59 m, 3.70 kg, 51 automated maneuvers | The logs are said to be on uavdb.org, whose security certificate has expired. Not downloaded. In the 2020 paper it mushes at about 12 m/s with full elevator, and drops its nose near 14 m/s with 250 g more |

**Searched, nothing usable found:** measured snap rolls, engine failure on small twins, landing-gear drop tests of models, model wheels rolling on grass, warbird models identified in flight, and small airplanes with slats.

## Fourth round: airships, drones and helicopters

| Question | Source | Result |
| --- | --- | --- |
| Is the blimp's hull right? | [NACA Report 432](https://ntrs.nasa.gov/citations/19930091505), 6 m model of the Akron | [Yes](../rc-airship/akron-tunnel-data-2026-12-25.md#hull-alone): the turning moment agrees within 13 % up to 20° |
| And its fins? | Same report | [About half as strong as measured](../rc-airship/akron-tunnel-data-2026-12-25.md#fins) |
| Does a drone propeller keep its thrust at speed? | [UIUC propeller data](https://m-selig.ae.illinois.edu/props/volume-2/propDB-volume-2.html), 5-inch propellers | [No, but ours does](../drone-racing/propeller-speed-loss-2026-12-25.md): about 270 km/h at full throttle instead of about 200 |
| What happens in a fast descent? | [Veismann and others 2021](https://rotorcraft.arc.nasa.gov/Publications/files/77-2021-0193_Veismann.pdf) | Up to 20 % less thrust, and shaking. Our drone has neither |
| How much power does a small rotor need to hover? | [Bohorquez 2007](https://drum.lib.umd.edu/bitstreams/feb13886-ad0b-4d3d-ba7a-a5e5ee3569e3/download), rotors far smaller than a 700 | Efficiency (figure of merit) up to 0.65. An upper guide for micro rotors, not a target for the HX 700 |

**Helicopters: nothing usable found for a 700-size rotor.** The searches covered thrust, torque and power on a stand, hover current and autorotation. The rotor values of the HX 700 stay estimates. The nearest test, a [1 m rotor on a stand](https://www.matec-conferences.org/articles/matecconf/pdf/2018/93/matecconf_bultrans2018_01002.pdf) (Todorov 2018), refuses automated downloads. An owner's log of current, rotor speed and collective in hover would be worth more than any of these papers.

## Found but not opened

These sites refuse automated downloads. A person can open them in a browser:

- [Khan 2016](https://escholarship.mcgill.ca/downloads/dj52w7317), McGill: a small aerobatic Yak-54 modeled over ±180°, with propeller slipstream. **It is the most useful missing source** for hovering, harriers and snap rolls.
- [Bulka 2021](https://escholarship.mcgill.ca/downloads/ks65hh89k), McGill: automatic aerobatics with the same kind of airplane.
- [Abdulrahim and others 2010](https://eng-web77-v02.ocio.monash.edu/publications/pdfs/Abdulrahim_etal_AIAA2010_v47_iss6.pdf): a foam aerobatic airplane in wind-tunnel turbulence.

Kimathi and Lantos 2023 also identify a Yak-54, but from simulated flights. It is not evidence.
