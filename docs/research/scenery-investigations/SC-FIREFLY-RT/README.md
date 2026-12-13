# SC-FIREFLY-RT: fireflies near and far, with ray-traced light — 13 December 2026

[Firefly plan](../../../plans/fireflies.md#sc-firefly-rt-runtime-population) · [Earlier study SC-FIREFLY-00](../SC-FIREFLY-00/README.md) · [Ray-tracing lane patches](../../../../tools/graphics/raytracing/README.md#patches)

**Request (owner, 13 December 2026):** review the firefly code, build realistic fireflies on it (few, sporadic, near and far, as in real life) and put them in ray tracing.

**Result:** a native, deterministic population now flies over the field's real habitat at dusk and night in every flight where its native class exists. The nearest flashes lend real lights that the ray-tracing lane traces. The population and its placement are verified in-game on the RTX 3090; the light is physically faint, as a real firefly's is (see [What the pictures show](#what-the-pictures-show)).

## What existed

`scenery/ambient/habitat.gd` and `research/native-kernel/src/ambient_habitat.hpp` (SC-FIREFLY / SC-SKY-01) model Photinus courtship well: a J-stroke flash of about 0.44 s every 5.4–6.9 s and a female reply about 2 s later. They have three limits:
- At most 24 insects, in four surveyed pockets, drawn within 70 m.
- Only behind the developer argument `--ambient-study=fireflies`, on native-physics Club flights with the meadow at High quality.
- Unshaded additive points: no light reaches anything, so ray tracing cannot see them.

## What was built

| Part | Where | Language |
| --- | --- | --- |
| Population model: habitat sites, sporadic bouts, J-stroke flights, female replies, activity by sun elevation, wind and rain fades, nearest-first output | [`ambient_fireflies.hpp`](../../../../research/native-kernel/src/ambient_fireflies.hpp) | C++ |
| Binding for the official engine (native kernel) | [`nk_fireflies_binding.cpp`](../../../../research/native-kernel/src/nk_fireflies_binding.cpp) | C++ |
| Binding for the ray-tracing lane (engine module, lane patch 0020) | [`0020-openrc-fireflies-module.patch`](../../../../tools/graphics/raytracing/patches/0020-openrc-fireflies-module.patch) | C++ |
| Header drift check between the two | [`check_firefly_header.py`](../../../../tools/graphics/raytracing/check_firefly_header.py) | Python |
| One-time habitat survey, lantern draw, pool of 4 real lights | [`fireflies.gd`](../../../../app/scenery/ambient/fireflies.gd), [`fireflies.gdshader`](../../../../app/scenery/ambient/fireflies.gdshader) | GDScript, GLSL |
| Ray tracing: the `Fireflies` node is a field lamp owner; family `firefly` stops shadow rays 5 mm from the lantern | [`controller.gd`](../../../../app/render/ray_tracing/controller.gd), [`light_selection.gd`](../../../../app/render/ray_tracing/light_selection.gd) | GDScript |
| Install and per-frame call | [`main.gd`](../../../../app/main.gd) (`--fireflies=off` disables) | GDScript |

**Why two bindings.** The native kernel loads only under the exact verified official executable ([`native_stage.gd`](../../../../app/sim/native_stage.gd) 1333–1335), which protects physics determinism. It therefore never loads under the ray-tracing lane. The lane gets the same class from a small engine module built from the same header, so one model serves both engines.

**Behaviour.**
- Males patrol a habitat site at walking pace (0.35–0.7 m/s) in slow incommensurate loops, at 0.45–0.95 m over meadow and reeds, 0.9–2.5 m at edges and 2.2–4.6 m in tree crowns. Each flash is a J-stroke: a short dip, then a 0.37 m climb while lit.
- Calls come every 5.4–6.9 s with ±0.15 s jitter, and about one in seven is skipped. Perched females at meadow and reed sites answer about one call in three, 2.0–2.2 s later.
- Every insect signals in bouts: active for 25–60 % of a 70–240 s cycle, silent for the rest.
- Activity rises after sunset (sun −1° to −4°) and falls between −10° and −16°. A late tail remains: 6 % at meadows, 15 % at reeds, 25–30 % at edges and in crowns.
- Wind above about 2.5 m/s, rain and the reduced-flashes setting all suppress it.

**Light.**
- Peak 0.0025 cd per flash (Coblentz 1912), a 4 mm lantern, converted with the field lights' 100,000 lux per scene unit. A 2026 photon count suggests up to 100 times less; this record keeps the classical figure ([sources](#sources)).
- The four nearest flashes within 30 m become omni lights with a 1.2 m range.
- The lantern is drawn flux-conserving like the field's light sprites, with one correction for unresolved points: the flux is concentrated over the eye's one-arcminute footprint, not the drawn pixels, as for a star. Without it, a flash 25 m away showed one level above its background at blue hour.

**Habitat survey.** Read once at flight start:
- Sources: meadow tussocks, hedge and woodland-edge meshes, tree-crown batches and lake reeds.
- Instances are merged on a grid per kind.
- Ground sites must pass the grass rules (runway, paths, structures, lamp pools), and nothing comes within 6 m of the pilot.
- Sites are chosen per distance band: up to 10 within 60 m, 12 to 150 m, 14 to 300 m and 12 to 450 m.

On Club the survey found 41 sites: 19 meadow (24–67 m), 16 tree crowns (34–412 m) and 6 reed sites (158–205 m). The hedge was not found under the names the survey reads; see [open items](#open).

## Checks

| Check | Result |
| --- | --- |
| Native model test (`ambient_fireflies_test.cpp`, with sanitizers, in `research/scenery/verify.sh`) | Pass. Ten minutes of dusk over eight sites: a light in 43 % of frames, 0.54 lit on average, at most 5; near, far and female flashes occur; none in daylight, a gale, rain or with reduced flashes; positions inside the patrol discs; nearest first; deterministic |
| Linux native kernel rebuild after the change | Every oracle identical (for example stage 140,771 states, electric stage 100,638), mutant control rejected, installed |
| `test_fireflies.gd` | 24 checks, 0 failures |
| `test_rt_lights`, `test_rt_light_priority`, `test_rt_flight_session` | 149, 76 and 47 checks, 0 failures |
| Lane patch 0020 on Windows (MinGW, incremental) | Built, exit 0; a headless probe instantiates `OpenRCNativeFireflies` and evaluates a population |
| In-game placement, RTX 3090, lane | The predicted flash appears at the predicted pixel (843–845, 498–500), and the female's reply at (861, 505) |
| Ray tracing | `FireflyLight0` is in the lane's traced light list (stop 0.005 m, 25.8 m from the observer) |

## What the pictures show

Windows, RTX 3090, the ray-tracing lane (patches 0001–0011, 0013–0020) on its default Full High route, 1920×1080, 4× MSAA, wind 1 m/s.
- Run 29: three views at instants chosen offline from the surveyed sites with the same C++ model ([`find_views.cpp`](../../../../research/scenery/fireflies/find_views.cpp)). The pictures show what the game shows at those instants; nothing was staged.
- Each view was captured with Full and with `--rt=off`, each with and without fireflies. 12 steps, all passed, no shader or script errors.

![Run 29. Left: the view, flashes circled. Right: enlarged, with fireflies, then the --fireflies=off control](fireflies-run29-2026-12-13.jpg)

| View | Flashes found by the control difference | Peak change |
| --- | --- | ---: |
| Blue hour (sun −4°), west, t = 6.35 s | 25 m male at (843, 498), and the female's reply 64 m away at (861, 504): the predicted pixels | 26 levels |
| Dark night, north, t = 10.24 s | 38 m at (156, 499), and one 404 m away in tree crowns at (1108, 471) | 216 levels |
| Dark night, north, t = 65.38 s | Four tree-crown flashes 264–404 m away at the four predicted pixels | 76 levels |

- **Near and far both read as real fireflies.** At blue hour a 25 m flash is a small, dim yellow point, because the sky still sets a low exposure. In the dark it is a bright yellow-green spark, and flashes 400 m away are faint points.
- Before the eye-acuity correction, the same blue-hour flash changed the picture by 1 level and the far night flashes not at all.
- **Ray tracing.** The nearest flash's light is in the lane's traced list in every view, and its shadow ray is traced. The pictures with Full and with `--rt=off` change by exactly the same pixels, so the flash's light on the grass stays below 3 levels at these distances. That is physical, not a defect: 0.0025 cd gives about 0.25 lx at 10 cm and 0.002 lx at 1.2 m. Like a real one, a firefly lights only the leaves within a hand's breadth of it. Seeing that light, and its traced occlusion, needs a camera within a metre of an insect: an FPV or close-up flight through the meadow, not the pilot's eye, which stays at least 6 m from every site.
- Blue hour at −4° is the start of activity. The model keeps it full to −10° and then lets it fall; darker dusk views (−6° to −10°) will show more contrast.

## Flagpole beacon

**Request (owner, 13 December 2026):** the red light at the top of the flagpole should switch on and fade out slowly, realistically, with ray tracing.

The beacon already existed: [`club_fixtures.gd`](../../../../app/render/landscape_upgrade/club_fixtures.gd) `_flag_beacon` hangs a 9 cm red lens 8 m up with a red omni light of 2.3 m reach, and the ray-tracing lane traces it (family `flag_beacon`, stop 0.08 m, [S9](../../ray-tracing/VQ-RT-S9/README.md)). Its waveform was a hard switch-on, 0.35 s full and a 0.2 s cut every 2 s.

**Research** (one Sonnet helper; FAA and ICAO primary documents were blocked, so the figures are from summaries and secondary copies):
- A pole under 10 m needs no 2,000 cd L-864. A low-intensity red marker (ICAO low-intensity A 10 cd, B 32 cd) is the right class.
- Flashing obstruction lights run at 30 per minute.
- An incandescent filament rises and falls in about 0.1–0.3 s *(unverified)*, and LED "soft-flash" units emulate that ramp.

**Change.** `beacon_pulse` is a soft flash on the same 2 s period, slower than a filament at the owner's request:
- swells over 0.35 s;
- holds full for 0.25 s;
- fades over 0.5 s;
- rests dark for 0.9 s.

The lens emission follows the light. Reduced flashes keep the steady dim glow. The output keeps the lighting track's exposure-bounded energy and its activation at night. The waveform stays in GDScript: one function per frame, and native code would add a kernel rebuild and a lane patch for no gain (plan design decision 9).

**Checks.** `test_landscape_lighting.gd` 118 checks: the old phase checks now use the waveform's constants, and new checks cover the monotonic swell, the hold, the gradual fade, the dark rest and the period. `test_club_fixture_receivers.gd` passes, with its pixel checks skipped headless as before. `test_rt_lights` 149.

**Captures.** Uranio, RTX 3060 Ti, the ray-tracing lane (`godot-p18`, Full High), 1920×1080, dark night with the club lights on, wind 1 m/s. The camera sits 8 m up looking at the pole top (azimuth 158°). The Windows workstation was reserved by another session; the owner chose Uranio. Every step exited by itself.

![One beacon cycle at the pole top, brightened 2× for print: dark, swelling, full, fading, resting, and the full phase with --rt=off](flag-beacon-cycle-2026-12-13.jpg)

| Phase | Red added to the frame against the dark phase (sum of red levels) |
| --- | ---: |
| 0.00 s, start of the flash | 389 |
| 0.18 s, swelling | 5,740 |
| 0.45 s, full | 9,473 |
| 0.85 s, fading | 5,401 |
| 1.50 s, rest | 0 |
| 0.45 s with `--rt=off` | 11,055 |

- The lens saturates on screen from the swell on; the ramp reads in the red light on the flag cloth below it, which swells, holds, fades and goes dark.
- With ray tracing the full phase adds 14 % less red than with it off: the pole, bracket and cloth now shadow the beacon's own light, which passes through them in the normal renderer.

**Found on the way:** a runway start with 2 m/s of wind is refused by the ground-start solver (1 m/s works). Recorded as a found defect in the [ground physics plan](../../../plans/advanced-ground-flight-physics.md#123-p1--realistic-support-and-flight-transitions); these captures start airborne.

## Runway lamps

**Request (owner, 13 December 2026):** give the lights around the runway the same treatment as the flagpole beacon: real lamps the ray-tracing lane traces, beacon effects, more than one colour, from photo references.

**Research** (one Sonnet helper; FAA AIM 2-1, AC 150/5345-12C and ICAO Annex 14 as summarised by secondary copies, *unverified* against the primary texts):

| Light | Colour and behaviour | Used here |
| --- | --- | --- |
| Runway edge | White (or yellow near the end), steady | Every edge stake: warm white, steady |
| Threshold / end | Green toward the approach, red toward the runway, steady | Threshold stakes: a green face outward and a red face inward, steady |
| Runway end identifier (REIL) | White, a pair per threshold, synchronised, 60–120 flashes a minute | Four heads, 60 a minute, a short LED strobe |
| Aerodrome beacon | White and green alternating, 24–30 flashes a minute, a rotating beam sweeping the field | Two opposed spots on the field mast, 15 rpm (30 flashes a minute) |
| Small grass strips | Mostly steady low lights; strobes and beacons at larger fields | Kept: steady stakes are the base; REIL and beacon add the accents |

Photo references (Wikimedia Commons; licences as listed there): [Runway lights](https://commons.wikimedia.org/wiki/File:Runway_lights_(16304931130).jpg) (public domain), [Orlovka airfield at night](https://commons.wikimedia.org/wiki/File:Night.Airfield_Orlovka._(10983255796).jpg) (CC BY-SA 2.0), [Landing lights](https://commons.wikimedia.org/wiki/File:Day_58_Landing_lights_(8133741312).jpg) (CC BY 2.0). The photos set the look: small, saturated points along the edges, a green bar at the end, a pool of light on the turf around each lamp only, and a beacon beam seen as a moving shaft in haze and as a flash when it faces the eye.

**What was built** ([`runway_lamps.gd`](../../../../app/render/landscape_upgrade/runway_lamps.gd), node `RunwayLamps`, built from [`lights.json`](../../../../app/data/fields/lights.json)):
- one small omni light per edge stake (12 on Club, 5 cd, 2,850 K: the warm "aviation white" of an incandescent edge light; the data said 4,000 K until the owner's review), and two half-space spots per threshold stake (6): green toward the approach and red toward the runway, as a real threshold/end light and as the stake optics already drew it. Reach 1.6 m. They replace the helper's painted pools and approach marker while they are on (`AirfieldLighting.set_real_stake_lamps`);
- four REIL heads, 40 cd, 0.35 m up, 1.2 m outboard of the edge rows and 1.5 m before each runway end, with lens points drawn by [`runway_lamp_point.gdshader`](../../../../app/render/landscape_upgrade/runway_lamp_point.gdshader) (the firefly point physics: flux conserved over the eye's one-arcminute footprint, capped after exposure);
- an aerodrome beacon 0.35 m above the 12 m field mast: two opposed spots, white and green, 15,000 cd, 5° half-angle aimed 5° above the horizon (real beacons keep their beam above it; a first capture aimed 3° down painted a bright pool on the turf 200 m out), reach 420 m, turning at 15 rpm. The lens flashes the colour of whichever beam faces the eye (a Gaussian lobe, σ 7° in azimuth).

The lamps follow the club's night factor (profile, activation, dusk curve). Low lighting quality keeps the painted pools. Reduced flashes: no REIL, no sweeping beams, a steady dim lens. `--runway-lamps=off` removes them. The ray-tracing controller reads `RunwayLamps` as a field-lamp owner, with lens stops `runway_lamp` 0.04 m, `reil` 0.06 m and `beacon` 0.2 m ([`light_selection.gd`](../../../../app/render/ray_tracing/light_selection.gd)). Per frame the presenter sets about 24 energies and two rotations: GDScript, measured trivial (plan design decision 9).

**Checks.** [`test_runway_lamps.gd`](../../../../app/tests/test_runway_lamps.gd) 96 checks: counts and colours from the data, threshold faces green outward and red inward, REIL placement, height and flash waveform, beacon rate, lobe and colour alternation, day/night switching and the hand-over of the pools, reduced flashes, ray-tracing owner and families. Unchanged and passing: `test_landscape_lighting` 118, `test_club_fixture_receivers`, `test_rt_lights` 149, `test_rt_light_priority` 76, `test_fireflies` 24, `test_rt_flight_session` 47.

**Captures.** RTX 3090 workstation, ray-tracing lane (Full High), 1920×1080, dark night with the club lights on, 30 m up, wind 1 m/s. Runs 32–36; every step exited by itself, except one hung run-32 start that broke on another session's half-edited scenery scripts; it was closed by hand and rerun.
- The runway view (camera 5 m up at the pilot, looking north-east along the runway) shows each stake's own pool on the turf.
- The REIL pair flashes at the far end; they are dark at 8.50 s and lit at 8.09 s.
- With `--runway-lamps=off`, the stakes are bare points.
- The beacon lens flashes white at 8.00 s and green at 10.00 s, with the eye at the pilot station, and is dark with the beams side-on.


## Aircraft anti-collision beacon

**Request (owner, 13 December 2026):** a realistic beacon flash on the aircraft lights, with ray tracing, tried on the airplanes.

**Research** (one Sonnet helper): 14 CFR 25.1401 asks for an anti-collision system flashing 40 to 100 times a minute, aviation red or white, at least 400 cd effective intensity near the horizontal ([eCFR text](https://www.law.cornell.edu/cfr/text/14/25.1401), primary). A Whelen Orion LED beacon flashes 45 ± 4 times a minute ([retailer listing](https://www.aircraftspruce.ca/catalog/pnpages/11-16641.php), secondary). Hobby emulations of the rotating beacon agree on a smooth ramp up and down with a pause ([PICAXE mini beacon](https://www.laureanno.com/RC/picaxe-minibeacon.htm), secondary). No licence-verified night photo was found.

**What was built** ([`aircraft_lights.gd`](../../../../app/render/world/aircraft_lights.gd)):
- `BEACON`: a soft flash, a 0.2 s swell and a 0.35 s fade, 45 times a minute (period 1365/1024 s, so the clock wrap stays seamless). It runs free of the white tip double flash, as real systems do. A new flash kind (`w = 2`) carries it through [`light_sprite.gdshader`](../../../../app/render/world/light_sprite.gdshader), [`rgb_lamp.gdshader`](../../../../app/render/lighting/rgb_lamp.gdshader) and [`LampWash.flash_on`](../../../../app/render/lighting/lamp_wash.gd). That one gate drives the lens, the traced strobe slot (`strobe_spill`, a real red light that dims with the fade) and the emissive casters. Reduced flashes hold it steady.
- Without an authored `strobe_dorsal`, the kit seats a red beacon on the fin top: `fin_top` takes the highest point where the skin crosses the symmetry plane in the aft 30 %. On the MoonRunner, which has no centre fin, that is the aft fuselage top. Authored dorsal and ventral seats now flash the same way.

**Checks.** [`test_aircraft_beacon.gd`](../../../../app/tests/test_aircraft_beacon.gd) 89 checks:
- the waveform (rate inside 25.1401, swell, fade, dark rest, repeat, reduced flashes);
- the fin finder;
- a red, upright beacon on all 14 catalog aircraft;
- the traced slot at the peak, dimming on the fade and dark between sweeps.

Unchanged and passing: `test_lighting_lamp_wash` 109, `test_rt_lights` 149, `test_night_kit` 44, `test_lighting_fleet_attachment` 292, `test_aircraft_light_control` 267 and the other aircraft-lighting suites. `test_rt_lights` hides the fin beacon in its tip-strobe timing case. The customization registry was regenerated for the new presentation-source hashes.

**Captures** (run 33, RTX 3090, ray-tracing lane, Full High, 1920×1080, dark night, 30 m up): Stik and P-51, chase and close-up.
- At the beacon peak (9.53 s) a red point stands on the fin top above the white tail light, with the tip strobes dark.
- At 10.02 s the tip strobes fire with the beacon dark.
- The close-up shows the red dome lens.

![Stik at night, chase and close-up: the red fin beacon at its peak over the white tail light; the white tip strobes firing with the beacon dark; the beacon's dome lens](aircraft-beacon-2026-12-13.jpg)

- Its light falls on little of its own airframe, because it sits above it, as on a real fin-top beacon.

## Owner review: tone and strength

**Request (owner, 13 December 2026):** the lamps and white lights are too strong and too white; the aircraft's front light too; check where the runway lamps stand and what they indicate.

| Light | Before | After | Why |
| --- | --- | --- | --- |
| Mast floods (4) | 8,000 cd, 4,000 K, display cap 800 | 4,000 cd, 3,500 K, display cap 400 | The data's own sweep is 4,000–8,000 cd; its upper end washed the whole field. At night exposure the art-directed cap (`RUNWAY_SPOT_DISPLAY_CAP`), not the candela, set the brightness: halving the candela alone left the field as bright (run 35), so the cap was halved too. The windsock flood is also 3,500 K. |
| Runway edge stakes | 4,000 K | 2,850 K | The warm "aviation white" of an incandescent edge light. |
| Threshold stakes | Green omni light | Green face toward the approach, red face toward the runway | How a real threshold/end light indicates; the stake optics already drew it. |
| Landing light (airplanes, helicopter) | 2,000 cd (1,800 cd), about 5,700 K | 700 cd, about 4,800 K | A 3 W LED, about 150 lm, behind a 15° lens; neutral white. |
| REIL and beacon lenses | Flat squares up close | Round glow | The display cap now limits the peak and keeps the profile. |
| Aerodrome beacon beam | 3° down | 5° up, 5° half-angle | Real beacons keep the beam above the horizon; the old one painted a pool on the turf 200 m out. |

Placement checked against the field data: the edge stakes stand 0.4 m outside the 12 m runway, at 20 m spacing along its 100 m. The threshold rows stand 1 m beyond each end. The REIL heads stand 1.2 m outboard of the edge rows and 1.5 m before the thresholds.

Captures (runs 33 → 36, same view and frame, REIL lit): the floodlit field reads about a third darker and warmer (mean red level over the field 79 → 52, blue 22 → 4.5); the edge stakes stand out as warm points with their own pools; the threshold rows read green outward and red inward; the REIL heads are round.

![Runway view before (run 33, left) and after the review (run 36, right), with the far runway end enlarged below](runway-lamps-review-2026-12-13.jpg)

![Aerodrome beacon lens at the white flash, before (square) and after (round glow)](aerodrome-beacon-lens-2026-12-13.jpg)

## Sources

- Coblentz (1912) via a later review: flash intensity 1/400 to 1/50 cd. [archive](https://archive.org/download/biostor-8523/biostor-8523.pdf)
- Silver (2026), Am. J. Phys., doi 10.1119/5.0325834: 10¹⁰–10¹¹ photons per flash. [AIP Scilight](https://www.aip.org/scilights/how-much-light-comes-from-a-firefly)
- Activity onset after sunset and habitat at edges. [Review](https://pmc.ncbi.nlm.nih.gov/articles/PMC9364009)
- Flash periods and courtship. [Fallon et al., eLife](https://doi.org/10.7554/eLife.36495.004) and [SC-FIREFLY-00](../SC-FIREFLY-00/README.md)

## Open

- The pilot-protection and acceptance gates of the [firefly plan](../../../plans/fireflies.md) (F0c pilot identification, F0d landing-light control, F4 cost and reproducibility) are not yet run for this population; owner flight review is owed.
- The hedge and woodland edges were not found by name on Club; check their node names.
- Cost not yet measured. Expected small: one native call, at most 64 quads and 4 lights per frame.
- A close-range view (FPV or close-up through a meadow site at night) to show the flash's light on leaves and its traced occlusion.
- The official engine shows fireflies only on native-physics flights, because the class comes from the native kernel; other flights have none.
- Runway lamps, aircraft beacon and the tone review: owner flight review owed. Values stay estimates: floods 4,000 cd behind an art-directed display cap, landing light 700 cd, beacon 15,000 cd per beam, stake 5 cd, REIL 40 cd.
- The fin beacon does not follow rudder deflection. It is seated on the fixed fin skin, and a model whose fin top is the rudder horn would show it beside the moving part.
- Cost of the 34 runway lamps is not measured; the ray-tracing controller already selects the 16 it traces.
