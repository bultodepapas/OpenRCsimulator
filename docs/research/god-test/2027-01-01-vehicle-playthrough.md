# Vehicle playthrough on the Intel UHD 630, 1 January 2027

Status: done. All 33 vehicles and variants were flown, driven or sailed on a real Intel UHD 630, starting with the newest, in day, night,
storm, dawn and sunset, over the club field, Green Paradise and Kyoto.

## Summary

- **Stability:** the program never crashed in 45 automated runs on the graphics chip. Five of those runs logged one engine error, always the
  same one (P7), and the interface checks found another (P9). Both are fixed.
- **Speed:** every airplane holds 34 to 98 FPS at 1080p with Low detail. Ground vehicles hold 19 to 34. The slowest is the Heron 110 N120, which
  runs in slow motion at 15 FPS (P1).
- **Native physics:** every airplane, car, boat and helicopter used it. The three Herons, the FPV drone and the blimp have none yet.
- **Worst problem for players:** freezes the first time something is drawn. The first crash stopped the game for up to 6 s. That is
  fixed by day (P12). Long first loads (P5) and the Sendero's first metres (P6) remain.

| Finding | Severity | State |
| --- | --- | --- |
| [P12](#p12-the-first-crash-freezes-the-game-for-up-to-six-seconds) First crash freezes the game | High | **Fixed by day**, open at night |
| [P2](#p2-freezes-during-the-first-flight-of-an-airplane) First-flight freezes | High | Partly fixed |
| [P1](#p1-heron-110-n120-flies-in-slow-motion) Heron N120 in slow motion | High | Open |
| [P5](#p5-starting-the-game-takes-half-a-minute-even-the-second-time) Slow start and first load | High | Open |
| [P6](#p6-the-sendero-318-freezes-as-it-drives-off) Sendero freezes as it drives off | High | Open |
| [P8](#p8-a-player-cannot-reverse-a-channel-on-a-radio-that-already-works) Cannot reverse a radio channel | Medium | Open |
| [P10](#p10-a-landing-light-turns-the-tool-cloth-into-a-white-patch-on-home) White patch on the bench | Medium | Open |
| [P11](#p11-you-cannot-see-the-airplane-you-are-choosing-on-a-moonless-night) Dark Home screen | Medium | Open |
| [P4](#p4-the-main-working-copy-flies-on-the-slow-physics) Old native build in one working copy | Medium | Open |
| [P3](#p3-moonrunner-tumbles-for-14-seconds-after-a-spin), [P13](#p13-the-jet-can-tumble-for-300-metres-after-a-snap-roll) Long tumbles | Low | Needs a pilot |
| [P7](#p7-engine-error-when-a-crash-card-opens-as-the-player-leaves), [P9](#p9-engine-error-when-closing-controls-with-the-keyboard) Engine errors | Low | **Fixed** |

## Setup

| Item | Value |
| --- | --- |
| Game | commit `dea0572e7` (clean export) plus the GodTest changes described below |
| Machine | Primis test container: 6 CPU cores, 6 GB of memory, Intel UHD 630 |
| Display | 1920×1080 borderless, Compatibility renderer (OpenGL), the game's automatic graphics settings |
| Physics | native libraries built from this commit; all 22 flight-kernel parity checks passed on this machine |
| Engine | Godot 4.8 beta 2, the pinned build |

The run summaries, logs, play scripts and contact sheets are in `tmp/vehicle-playthrough-2027-01-01/` on the development machine, outside Git. Names
such as `fleet-day/014` are folders in its `runs.tgz`.

## Every vehicle

One run each at Low detail. FPS is the average of a phase: for airplanes, a full-throttle pass and then seven stunts. "Longest" is the longest
single frame while flying or driving.

| Vehicle | Physics | FPS | Longest | Conditions | Note |
| --- | --- | --- | ---: | --- | --- |
| A-10 Thunderbolt II | native | 57 / 65 | 0.13 s | day | 1.1 s freezes on its very first run (P2) |
| Impulso XL | native | 64 / 78 | 0.98 s | day | |
| Heron 110 N120 | **reference** | **15** | 0.08 s | day | slow motion (P1) |
| Heron 110 G30 / E6S | **reference** | 32 / 35 | 0.05 s | day | |
| Névé 360 | native | 26 | 0.05 s | day | |
| Manta 720 nitro / electric | native | 39 / 39 | 0.14 s | calm and waves | |
| Sprint 460 | native | 39 | 0.14 s | calm and waves | |
| Soaring Trainer | native | 86 | 0.03 s | day | |
| Sendero 318 | native | **19** | 0.61 s | day | freezes (P6) |
| Mega Stick XW / BP | native | 60 / 66, 61 / 72 | 0.13 s | day | |
| Big Gasser 123 | native | 59 / 69 | 0.03 s | day | |
| Twin Porter | native | 64 / 97 | 0.13 s | day | cannot hold inverted flight |
| Extra 300 EP | native | 67 / 82 | 0.13 s | day | |
| ION R5 drone | **reference** | 55 | 0.05 s | day | no native physics exists |
| Ugly Stick 6S | native | 65 / 91 | 0.12 s | day | |
| MoonRunner X99 | native | 72 / 80 | **1.07 s** | day | tumbles (P3) |
| Nitro monster truck | native | 34 | 0.05 s | day | |
| X-Cell .60 helicopter | native | 47 | 0.26 s | day | |
| Bisonte MT8 | native | 23 | **1.12 s** | track and ramp | the long freeze was on the ramp |
| Blimp | **reference** | 36 to 41 | **0.84 s** | day | |
| Mega Stick * | native | 45 / 48 | 0.04 s | golden hour, cumulus | |
| F4U Corsair * | native | 41 / 50 | 0.17 s | full moon, clear | |
| Turbo Lumber * | native | 44 / 49 | 0.12 s | day, gusts | |
| Avanti S jet * | native | 44 / 52 | 0.20 s | dawn, steady wind | needed the corrected pilot (T2, P13) |
| P-51D * | native | 35 / 34 | 0.48 s | sunset, turbulence | slowest airplane |
| Extra 300S * | native | 80 / 98 | 0.33 s | evening, Kyoto | |
| Ugly Stick 60 * | native | 35 / 40 | 0.21 s | storm, no moon | |
| Mega Stick LW * | native | 45 / 47 | **0.72 s** | moonrise | |
| Mega Stick FS * | native | 56 / 42 | 0.09 s | dawn, Green Paradise | |
| Mega Stick AS * | native | 41 / 40 | 0.21 s | blue hour, distant storm | |

\* Flown with a player's settings: 75 % scale and adaptive resolution with a 30 FPS target. These rows are not comparable with the others, which use
GodTest's own settings (T3). Every run starts with an empty game profile, so single long frames are first-time effects.

Also played by hand, with a player's settings and no engine errors: P-51 under the stars, Corsair in a storm, A-10 at sunset, electric Stik
in Kyoto, Impulso at dawn, MoonRunner at moonrise, Big Gasser at winter noon, a climb above 200 m with a dive into the trees, pause and resume,
crash and restart, and Home and Settings in five languages.

## Findings

### P1. Heron 110 N120 flies in slow motion

**Severity: high.** On the lake at Low detail, the glow-powered Heron runs at 15 FPS and 77 % of real speed. The gasoline and
electric versions run at 33 and 36 FPS with dips to 50 ms.

The cause is physics, not graphics. Floatplanes have no native physics, so they use the GDScript reference. Timed without a
display on the development machine, where the budget for one 240 Hz step is 4.17 ms:

| Version | Idle | 35 % power | Full power |
| --- | --- | --- | --- |
| N120 (glow) | **5.13 ms** | **5.53 ms** | **4.70 ms** |
| G30 (gasoline) | 3.65 ms | 3.25 ms | 2.88 ms |
| E6S (electric) | 2.90 ms | 3.60 ms | 2.83 ms |

The N120 cannot run in real time on that processor. Each slow frame then asks for more physics steps, up to the project limit of
12, and every frame becomes slow.

A script profile shows no single hot spot. The largest entries are the water hull (`physics/boat/model.gd:hull_loads`), the
propeller wash (`physics/slipstream.gd`) and the glow engine (`physics/glow/flight.gd`). Native floatplane support would remove
all three from GDScript.

Reproduce: `godtest run heron-taxi --vehicle heron-110-n120 --graphics automatic --scene-detail low`, then read `sim_wall` for
`floatplane_taxi` in `summary.json`. Evidence: `fleet-day/003` to `005`.

### P2. Freezes during the first flight of an airplane

**Severity: high for new players. Partly fixed.** The first time an airplane flies on a computer, the graphics driver compiles its
shaders. Some of that work happens in the air, where the picture stops. All times below are first flights of the A-10 on this
machine, starting from a shader cache that only knew the Home screen, with 23 s of flight and a climbing turn.

| Settings | Freezes over 200 ms in flight | Longest | Loading |
| --- | ---: | ---: | ---: |
| Adaptive resolution off, before the fix | 8 | 1.13 s | 37 s |
| Adaptive resolution off, after the fix | 2 | 0.43 s | 42 s |

Cause: before a flight the game draws the horizon three times behind the loading screen, so the driver compiles early. It
skipped that step when the airplane had no engine smoke, the lake had no reflection and adaptive resolution was off. Every electric
airplane and the jets with no smoke effect fell in that gap. In the fleet run the Big Gasser, which has smoke, had no stall, while the
airplanes that skipped the step had four to six each.

Fix: `app/render/flight_draw_warmup.gd` always draws the horizon. The new case in
`app/tests/test_activity_dynamic_resolution.gd` fails without it.

Players with the automatic settings on this graphics chip already had the step, because Automatic turns adaptive resolution on. They still
see two things, which the fix does not change:

- The first frame after loading lasts 1.25 to 1.5 s on the first flight (0.1 s on the second).
- A single freeze of 0.7 to 2.2 s later in the first flight.

Reproduce: start with an empty profile and an empty `MESA_SHADER_CACHE_DIR`, and fly the A-10 from Home. Each row is one run.

### P3. MoonRunner tumbles for 14 seconds after a spin

**Severity: low, needs a pilot's opinion.** After four seconds of full rudder and elevator with the motor off, releasing every
stick leaves the MoonRunner rotating flat, at 80 to 175 degrees to the airflow, for 14.3 s and 135 m. The electric Stik recovers
in 0.8 s and the Turbo Lumber in 1.3 s from the same inputs. Full down elevator recovers the MoonRunner in 1.4 s. In the longer
stunt sequence it fell from 208 m to the 35 m floor.

The MoonRunner is a tailless flying wing, and real flying wings can tumble. No flight data was checked here, so this is a question
about realism, not a proven error.

### P4. The main working copy flies on the slow physics

**Severity: medium, local only.** In the main working copy on the development machine, the installed native libraries are older than the code:

| Library | State |
| --- | --- |
| Flight kernel | Built 27 December. 37 physics source files changed since. |
| Ground vehicles | Solver v8; the code needs v9. |
| Boats | Built before the latest hull and impact changes. |

The game notices, prints one warning in the log and uses the GDScript reference, at about twice the processor cost. Nothing on the
screen tells the player. Reproduce: start the game and read the log for `Native physics is not running`. Rebuild with
`research/native-kernel/build.py`, which needs 6 GB of free disk; the machine had 3.8 GB.

### P5. Starting the game takes half a minute, even the second time

**Severity: high.** Time from launching the program to a usable Home screen on this machine:

| Launch | Time to Home | First flight loads in |
| --- | ---: | ---: |
| First ever, all shader caches empty | 109 s | not measured |
| Second | 32 s | 37 to 42 s for an airplane not flown before |
| Later | 27 to 32 s | 9 s for an airplane already flown |

The project's targets are 5 s and 2 s. During the first start the game says "Only the first start takes this long", but later starts
are still about six times over the target.

The window also looks dead for long stretches. Loading an airplane for the first time holds one frame on screen for 18 to 19 s, and
then two more for 6 to 7 s each. With a new profile but a warm driver cache, startup has one frame of 8 to 9 s. Windows marks a program that
stops for that long as "not responding".

The first start also needed about 2 GB more memory than later ones. On this 6 GB test container it pushed the host below its
safety limit. Memory was not profiled further.

### P6. The Sendero 318 freezes as it drives off

**Severity: high.** The crawler's first 1.7 s of driving hold freezes of 138, 466, 605, 327 and 128 ms. Physics loses about a
quarter of that time, so the truck also moves in slow motion. After that it runs at a steady 26 FPS, like the Névé 360. The Névé
has the same kind of heavy frames, but all of them happen behind the loading screen.

With a player's settings and a shader cache that only knew Home, the first drive had freezes of 459, 242, 369, 239 and 151 ms within 12 s and
then held about 31 FPS, after 34 s of loading. That points to shaders compiled on first use, as in P2 and P12. The exact materials
were not identified: other work on `app/vehicles/ground/ground_scene.gd`, which prepares the first drive, was in progress in this checkout.

Reproduce: `godtest run sendero-drive --graphics automatic --scene-detail low`. Evidence: `fleet-day/014`.

### P7. Engine error when a crash card opens as the player leaves

**Severity: low. Fixed.** After a crash the report card opens and puts the keyboard on Restart one moment later. If the player has
gone Home in that moment, the game tried to focus a button that no longer exists on screen and logged
`Condition "!is_inside_tree()" is true`. Nothing was visible, but every such error fails an automated run.

Fix: `app/ui/accident_report.gd` now checks first. The new case in `app/tests/test_accident_report.gd` fails without the fix.
Evidence: `fleet-day/015` to `017`.

### P8. A player cannot reverse a channel on a radio that already works

**Severity: medium.** In Controls, open a saved radio profile, tick **Invert** on Pitch and press Save. The game refuses with
"Calibrate this new radio before saving. A device name cannot verify its channel mapping." The radio is not new, and nothing on the
Flight axes page says that Invert or an axis number needs a full calibration. Reversing one channel is among the most common radio
adjustments.

Cause: `radio_mapping_verified()` in `app/ui/controller_setup.gd` compares the whole mapping, `invert` included, with the saved one.
The rule is there to stop wrong channel maps, so it was not changed. Two options: accept a change of `invert` alone on a saved
mapping, or say on the page that the change needs calibration and offer it there.

Reproduced with a simulated radio through the debug bridge. No physical radio was tested.

### P9. Engine error when closing Controls with the keyboard

**Severity: low. Fixed.** Changing something in Controls, closing it and choosing Discard with the keyboard logged
`Condition "!is_inside_tree()" is true`. The screen was removed while the engine was still delivering that key press.

Fix: `app/ui/controller_setup.gd` finishes the key event before it closes. The scenario
`tools/debug/scenarios/controller_preflight_calibration.txt` covers it.

### P10. A landing light turns the tool cloth into a white patch on Home

**Severity: medium, visible on the first screen.** At night, the Corsair and the A-10 stand on the Home workbench with a flat, glowing
white shape in front of them while everything around it is dark. It shows with a full moon, without a moon and in a storm.

Cause: the airplane's own landing light. Its beam leaves the nose almost level, misses the table top and just catches the folded tool
cloth, which sits 1 cm higher and about half a metre away. The light is about 20,000 times stronger than the lamps nearby, so at the night
exposure the cloth goes pure white. Hiding `NightKit/landing_light` on the displayed airplane removes the patch.

Not fixed: other work on the same bench and its night lights was in progress in this checkout. Dimming or
switching off landing lights on Home would solve it. Reproduce: choose the F4U Corsair and "Night, full moon" on Home.

### P11. You cannot see the airplane you are choosing on a moonless night

**Severity: medium.** With "Night, no moon", Home shows only the airplane's outline, or nothing under clouds, so the player picks an
airplane and a paint without seeing them. In flight, the pilot's view has the same problem: the Corsair is a few faint dots 400 m away
(storm, 9 s after an air start). Darkness is realistic in flight, but the Home screen needs a light on the bench.

### P12. The first crash freezes the game for up to six seconds

**Severity: high. Fixed by day, open at night.** The first time a player crashes, the picture stops at the moment of impact. Each row is one
P-51 dive into the ground at 1080p with a player's settings, on a shader cache that knew the field but had never drawn a crash.

| First crash | Before | After |
| --- | ---: | ---: |
| By day, new installation | **5,986 ms** | **28 ms** |
| By day, later launch | 507 ms | 29 ms |
| Night without a moon, new installation | not measured | 4,667 ms, with fixes 1 and 2 only |

The cost is 5 to 6 s more loading before the first flight of a new installation. Later loads take the same 9 to 10 s as before.

Hiding every crash effect and showing them one at a time found three causes:

1. **The fire's light, 1.2 to 4.2 s.** The first lamp that reaches a material makes this renderer compile a new version of it. By day the
   fire adds about 0.3 % to the sunlight on the ground and the ignition flash about 1 %, so nobody can see it. The light now stays off until the
   surroundings are dark enough for it to show. The flames, smoke and fireball are unchanged.
2. **Smoke, dust and flames, about 2 s.** They were already prepared during loading, but for a full-size picture. At 75 % scale the
   renderer uses other versions.
3. **The flying chips, 0.85 s.** They need the field's own light, so they are now prepared there and not in an isolated scene.

At night the fire does light the field, and its freeze remains. Lighting the whole view during loading was tried: it saved 0.9 s of the
freeze and added 10 s of loading, so it was removed.

Fix: `app/render/crash/effects.gd`, `app/render/crash/shader_warmup.gd` and `app/render/flight_draw_warmup.gd`. The rule for the light is tested at four
brightness levels in `app/tests/test_crash_energy.gd`. The freeze itself can only be measured on a real graphics chip.

Reproduce: use an empty profile and an empty `MESA_SHADER_CACHE_DIR`, fly once without crashing, restart the game, fly again and dive into
the ground. Read `debugctl frames`.

### P13. The jet can tumble for 300 metres after a snap roll

**Severity: low, needs a pilot's opinion.** One and a half seconds of full right roll, up elevator and rudder at cruise speed can leave the Avanti
rotating on all axes at 15 to 20 m/s. The outcome changes a lot with small differences: it recovered in 1.9 s and 41 m on one run, in 8 s and
155 m on another, and twice was still tumbling after 325 m. Holding full down elevator makes it worse. In a normal spin it
stops within about 3 s.

Reproduce without a display: fly `sebart-avanti-s-a200-p100rx stunts` with `research/performance/godtest/test_workout.gd`.

### T1. Three outdated interface scenarios hid twenty others

**Severity: medium, test tool. Repaired.** `debugctl.py smoke` runs 22 interface scenarios in order. When
`controller_capture_scroll` failed, the Controls screen stayed open and the scenarios after it could not start, so they were reported as
failed without running. Three scenarios were older than the current Controls screen, which hides fields when no controller is
connected and asks before it drops changes. With them updated, 21 of 22 passed in one session. The last one,
`workshop_discard_keyboard`, depended on the page the Workshop was left on; it now chooses its own page.

One failed scenario can still block the rest: `smoke` should close open screens between scenarios.

### T2. The test pilot sank into the trees on fast, wide turns

**Fixed.** Three Mega Stick variants and the Mega Stick hit trees on the 40 m pass in `fleet-day/015` to `017` and `020`. The fault
was in the GodTest pilot added for this campaign, not in the airplanes. It now corrects its height in steep turns and turns back at 60 m.

The same runs showed four more pilot faults, all corrected in `research/performance/godtest/workout.gd`: it started a jet's spin too low, pulled a loop
until the wing stalled, pushed inverted airplanes straight up, and fought a tumble that stops sooner with the sticks released. Before, the
Avanti failed its stunts. Now 17 of the 19 airplanes complete all seven without a display, and the Avanti completes them on the test machine.
The MoonRunner (P3) and, in some runs, the Avanti (P13) still fall too far.

### T3. GodTest's automatic settings differ from a player's

**Severity: low, by design.** With `--graphics automatic`, GodTest turns adaptive resolution off so that runs can be compared. On this graphics chip
a player gets 75 % scale with an adaptive target of 30 FPS. That difference hid the scope of P2 at first. Add
`--render-scale 75 --dynamic-resolution-fps 30 --dynamic-resolution-source rendered_frame_interval` to play with the player's settings.
Each case also starts with an empty profile, so its startup and loading times are those of a first launch.

### T4. GodTest marks healthy flights as failed

**Severity: low, test tool, open.** Six of the ten runs with adaptive resolution ended with `RESULT FAIL` although the flight, the pictures and
the engine were fine. One single long frame is enough for GodTest to call the adaptive resolution "not verified", and it reports that the same way as a
crash. Read the `CAUSE` line before trusting the verdict.

### T5. Smaller repairs to the test tools

**Repaired.** The bridge command `home` refused to leave cars, boats, floatplanes, the glider, the drone and the blimp. It now works for all, with the new
scenario `tools/debug/scenarios/boat_and_back.txt`. The last step of `debugctl smoke` failed when the random walk before it had left a car
selected. It now names its airplane.

## Limits

- Each number comes from one run unless the text says otherwise. Small FPS differences mean nothing.
- The test display refreshes at about 40 FPS with vertical sync: an empty window gets 40.5 FPS there. Hand-played frame rates of 39.6 FPS are that limit, not
  the game's.
- No sound, physical radio, NVIDIA card, Mac or Windows machine was tested.
- How an airplane should feel needs a pilot. P3 and P13 are questions, not proven errors.
- One checkout on the development machine still holds imports from before the Mega Sticks were regenerated on 30 December. There, the Mega Stick LW has no
  model and `test_crash_integration.gd` fails. On the test machine, with fresh imports, the same suite passes all 523 checks. Run the import step again there.
