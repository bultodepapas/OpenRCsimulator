# Radio, dongle and gamepad compatibility audit

2026-12-31. Base commit `1501295f4` plus the changes described here. Engine: Godot 4.8-beta2 (`cafc17a19`) with SDL 3.4.16. The [controller plan](../../plans/controller-support.md) owns the contract and the hardware matrix; this record owns the dated findings, the measurements and the device research.

## Summary

Standard gamepads worked well before this audit. RC radios and old simulator dongles did not: a radio plugged in and left alone could **never** finish its first calibration, and several ordinary events (a crash while saving, a firmware update, a second saved profile) left the player without a usable controller.

One engine behaviour causes most of it: **an axis reads 0.0 until it moves**. A throttle resting at LOW therefore looks like half throttle, and a switch resting at OFF looks centred.

| | Result |
| --- | --- |
| Fixed and tested here | 15 defects ([list](#fixed-in-this-audit)). The first calibration of an untouched radio now completes in 100 % of simulated runs, from 0 %. |
| Still open | 1 safety finding, 5 that block a device or a vehicle, and smaller ones ([list](#open-findings)). |
| Devices identified | 25 radio and dongle families and 10 groups of gamepads, sticks and wheels ([matrix](#compatibility-matrix)). |
| **Not done** | **No physical radio, dongle or gamepad was connected.** Every compatibility row is a prediction from source code, manuals and user reports. |

The most valuable next step is hardware: test the [five devices listed below](#hardware-to-test-first).

## How a device reaches the game

| System | Path for radios and dongles | Consequence |
| --- | --- | --- |
| Windows | DirectInput 8 | At most 8 axes. The saved Windows calibration probably still applies, so a bad one distorts the radio. |
| Linux | evdev | A device that declares itself a "Game Pad" is converted to a gamepad. A dongle with axes and no buttons can be taken for an accelerometer and never appear. |
| macOS | IOKit | Raw axes; no gamepad conversion. |

Facts that apply everywhere, checked in the pinned engine and SDL source:

- **Silent axes.** SDL sends nothing until an axis moves 1.25 % from its first value, and Godot never asks for that first value ([godot#105676](https://github.com/godotengine/godot/issues/105676), open). When the axis finally moves, the resting value is sent first. A raw axis at true centre reads 0.0000153, so an exact 0.0 means "no data yet".
- **Limits.** 10 axes, 128 buttons and 16 devices. Every hat switch shares buttons 11–14.
- **Gamepad conversion loses channels.** Once SDL maps a device as a gamepad, Godot discards its raw axes. A script cannot undo this in this version.
- **Identity.** The GUID contains the USB release number, which many radios use for their firmware version. It changes on Linux and macOS after an update, but not on Windows.
- **Disconnection** sets every axis to 0.0 and releases the buttons.

## Fixed in this audit

Step IDs: D6-GP-07 (calibration), D6-GP-08 (identity and storage), D6-GP-09 (silent axes and recovery), D6-GP-10 (switch positions).

| # | Problem before | Now | Check |
| --- | --- | --- | --- |
| 1 | A radio or dongle not touched since it was plugged in repeated "Return throttle to LOW" forever | Calibrates at the first attempt. A throttle confirmed at FULL by mistake is refused and measured again | [test_rc_calibration](../../../app/tests/test_rc_calibration.gd) |
| 2 | 8-bit dongles with two steps of jitter, and sticks that recentre 2–4 % off, failed often or always | Tolerances match that hardware ([measurements](#calibration-measurements)) | same |
| 3 | An unconnected channel that floats blocked the wizard | Ignored at the second confirmation, if four other axes are steady | same |
| 4 | A thumb dragging the other axis of the same gimbal by an eighth of its range was rejected as "more than one axis moved" | The limit is 30 % of the requested stick's own travel | same |
| 5 | A crash while saving left a lock that disabled **every** controller at each launch, even an Xbox pad | A lock older than 30 s no longer blocks reading. Saving stays refused until it is cleared, as before | [test_controller_compatibility](../../../app/tests/test_controller_compatibility.gd) |
| 6 | A radio firmware update lost its calibration on Linux and macOS | The profile, with its verified menu controls, still matches when only the USB release number changed. Another bus or driver does not match | same, [test_radio_menu_service](../../../app/tests/test_radio_menu_service.gd) |
| 7 | On Linux most EdgeTX radios report the same serial number, so one radio's calibration was applied to another model | That serial number is ignored | same |
| 8 | Two saved profiles for one controller: neither loaded, at every launch | The last one saved loads | same |
| 9 | PhoenixRC, KMODEL, Reflex, Spektrum, AeroSIM, ELRS and similar devices appeared as unknown joysticks. vJoy flew as a ready Mode 2 gamepad with the channels misplaced | [Recognised as radios](#recognised-devices) and asked to calibrate | same |
| 10 | Remapping an action to a switch that had not moved stored it backwards (active at OFF). "Move the control" timed out on the first try. **Detect** reversed a throttle lever pushed slowly | All three use the resting value sent with the first movement | [test_controller_silent_axes](../../../app/tests/test_controller_silent_axes.gd) |
| 11 | Pause showed "Current throttle: 50 %" and "Lower the throttle" to a pilot who already had it at LOW | Asks to raise it a little and lower it, and hides the percentage until the radio reports. Translated into the eight other languages | same |
| 12 | After losing window focus, a helicopter flown by radio could only resume at full-down collective | LOW proves the stick is live; the pilot then matches the held collective, as the [helicopter guide](../../HELICOPTER.md) describes | [test_rc_fault_boundaries](../../../app/tests/test_rc_fault_boundaries.gd), [test_heli_mode_confirmation](../../../app/tests/test_heli_mode_confirmation.gd) |
| 13 | One stick held away while the wizard read the rest position blocked a later step until the player cancelled | After a second refusal, or as soon as a better reading exists, the wizard asks for the rest position again and then continues where it was | [test_rc_calibration](../../../app/tests/test_rc_calibration.gd) |
| 14 | Throttle cut on a radio switch was lost after Pause: with the stick at 80 %, the engine came back while the switch still said cut. A cut already on at the start was ignored | The switch counts where it stands, also when it was moved in Pause. Pause says that the cut is on, and a flight started with it on opens there | [test_radio_switch_positions](../../../app/tests/test_radio_switch_positions.gd), [test_controller_audit_shell](../../../app/tests/test_controller_audit_shell.gd) |
| 15 | Helicopter arm, hold, idle-up and trainer counted movements of a radio switch, so hold could be released while the switch said hold | They follow the switch. [Behaviour and limits](../../HELICOPTER.md#radio-switches) | [test_radio_switch_positions](../../../app/tests/test_radio_switch_positions.gd) |

### Calibration measurements

Share of simulated pilots who finish the wizard within three attempts per step; 60 runs per row. The [script](../../../research/input/D6-GP-07/calibration_matrix.gd) runs the real wizard behind a copy of SDL's silent-axis rule.

| Device condition | Before | After |
| --- | ---: | ---: |
| 11-bit radio, sticks moved before the wizard | 100 % | 100 % |
| 11-bit radio or 8-bit dongle, **nothing touched** | **0 %** | **100 %** |
| Sticks return within ±2 % (11-bit / 8-bit) | 95 / 82 % | 100 / 100 % |
| ±3 % | 67 / 60 % | 98 / 98 % |
| ±4 % | 50 / 47 % | 92 / 95 % |
| ±5 % (11-bit) | 33 % | 83 % |
| 8-bit jitter of ±2 steps | 7 % | 100 % |
| ±3 steps | 0 % | 100 % |
| ±4 steps | 0 % | 78 % |
| Unconnected channel floating by ±0.05 or more | 0–2 % | 100 % |
| Stick travel only ±0.25 of the range | 87 % | 97 % |
| Travel ±0.20 or less | 0 % | 0 % |

The last row is deliberate: the wizard needs half of the range. The player should raise the weights on the radio. Simulated jitter and return errors are assumptions, not measurements of real devices.

A [second script](../../../research/input/D6-GP-07/pilot_mistakes.gd) makes up to four random mistakes (Next pressed too early, with a stick held away, or while it moves) and then follows every prompt. It counts the pilots, out of 800, who still cannot finish.

| Before the wizard opens | Before | After |
| --- | ---: | ---: |
| Nothing touched | 800 | 0 |
| Sticks already moved | 209 | 0 |
| Throttle left at FULL, prompt overlooked, sticks moved or not | 800 | 0 |

Every pilot who finished had LOW as idle.

## Compatibility matrix

**Expected** is what should happen in this build: *Ready* (flies without setup), *Calibrate* (works after the radio wizard), *Partial* (some channels are missing), *Unknown*. **Evidence:** S = source code, M = manual or vendor page, U = user report.

### Radios

| Radio | USB identity | Expected | Notes | Evidence |
| --- | --- | --- | --- | --- |
| EdgeTX, Classic mode: RadioMaster, Jumper, FlySky, iFlight, Fatfish | `1209:4F54`, "… Joystick" | Calibrate on Windows and macOS; **Partial on Linux** | 8 axes (CH1–8) and 24 buttons (CH9–32). On Linux CH7, CH8 and 13 buttons are lost; use Advanced → Joystick | S [usb_joystick.cpp](https://github.com/EdgeTX/edgetx/blob/main/radio/src/usb_joystick.cpp), [QGroundControl#15550](https://github.com/mavlink/qgroundcontrol/pull/15550) |
| EdgeTX, Advanced mode | same | Calibrate | The layout belongs to each radio model: use one profile per layout | S, U [#6434](https://github.com/EdgeTX/edgetx/issues/6434) |
| OpenTX 2.3, FreedomTX (Tango 2) | `1209:4F54` | As EdgeTX Classic | | S |
| OpenTX 2.2 and older (Taranis) | `0483:5710` | Calibrate | Recognised by name | S |
| FrSky Ethos (X18, X20, Twin) | `0483:5750` | Calibrate | Only channels with a mix send data. CH7/CH8 reported swapped | M, U [#604](https://github.com/FrSkyRC/ETHOS-Feedback-Community/issues/604), [#5904](https://github.com/FrSkyRC/ETHOS-Feedback-Community/issues/5904) |
| BetaFPV LiteRadio | `0483:5750`, "BETAFPV Joystick" | Calibrate | No buttons: every switch is an axis. Unusual axis order | S [repository](https://github.com/BETAFPV/LiteRadio_PLUS) |
| RadioMaster AX12 | `2E3C:5750`, "FLYSHARK …" | Calibrate; Linux as EdgeTX | | S |
| Spektrum NX, iX by USB | not published | Calibrate | Radio menu: USB Settings → Game Controller. The guide puts throttle on CH1 | M [NX10 guide](https://fsone.com/manual/controllers/howto-spektrum-nx10.html) |
| JETI DC/DS | `0483:A07C` | Calibrate, with its own preset | [JETI plan](../../plans/jeti-support.md) | M, one tester |
| Futaba 16IZ, Graupner MZ-12 Pro, Radiolink T12D/T16D | not published | Calibrate, if the name matches | Joystick mode is in each radio's menu | M |
| DJI FPV Remote Controller | `2CA3:1021` | Calibrate | Linux needs a udev rule | U |
| ELRS module over Bluetooth | "ELRS Joystick" | Calibrate | Order CH1, 2, 5, 6, 3, 4, 7, 8 | S [devBLE.cpp](https://github.com/ExpressLRS/ExpressLRS/blob/master/src/lib/BLE/devBLE.cpp) |

### Dongles and adapters from older simulators

| Device | USB identity | Expected | Notes | Evidence |
| --- | --- | --- | --- | --- |
| PhoenixRC and FeiYing, Gold Warrior, KHOBBY clones | `1781:0898` | Calibrate on Windows; Linux needs the `hid-pxrc` driver (6.1 or later) | 8 channels of 8 bits and **no buttons**, so pause and menus need the keyboard. Two different layouts share this ID | S [hid-pxrc.c](https://github.com/torvalds/linux/blob/master/drivers/hid/hid-pxrc.c), [SDL#12397](https://github.com/libsdl-org/SDL/issues/12397) |
| KMODEL / FeiYing "G4–G7 and Above" | `1781:0E56` | Calibrate | 6 axes of 8 bits | U, S [kernel patch](https://patchwork.kernel.org/project/linux-input/patch/20220804161041.4147310-1-marcus.folkesson@gmail.com/mbox) |
| Reflex XTR and "XTR+G2+FMS" clones | `0B9B:4012` | Calibrate | May appear as **two** devices; choose the one that moves | U, S |
| RealFlight InterLink (Elite, X, DX) | not found | Calibrate | Axis order changes between generations | M [InterLink DX](https://fsone.com/manual/controllers/howto-interlink-dx.html) |
| Spektrum WS1000 / WS2000 | "SPEKTRUM RECEIVER" | Calibrate | Needs a bound transmitter | M, U |
| AeroSIM RC cable | "AeroSIM RC v2" | Calibrate | 8 channels by PPM | M |
| Ikarus aerofly interfaces | not found | Calibrate, if the name matches | | M |
| FlySky SM600 and "22-in-1" cables | "PengFei Model RC Simulator …" | Calibrate | Trainer cables often carry only CH1, 2, 3 and 6 | U |
| FlySky SM100, i6X cable | `0401:0401` (one report) | Unknown joystick: choose **Radio transmitter** | Identity too weak to recognise | U |
| Dongles built on a cheap gamepad chip | `0079:0006`, `0079:0011`, `0810:0001`, `0E8F:0003` | **Partial** | Taken for a gamepad; the throttle channel may be lost | S |
| Audio or PPM cable through SmartPropoPlus and vJoy | `1234:BEAD` | Calibrate, **Partial on Windows** | Only X, Y, Rx and Ry reach the game: put the four flight channels there | S |
| VRC-2 car controller | `07C0:1125` | Not supported | Two axes; cars accept only gamepads | S |
| Arduino or STM32 PPM/SBUS/CRSF adapters | any | Unknown joystick: choose **Radio transmitter** | | M |

Nothing usable was found for ClearView, MULTIPLEX, Hitec, Futaba WSC-1, Dynam or HobbyKing cables. No source states what any dongle sends while its transmitter is off.

### Gamepads, sticks and wheels

| Device | Expected | Notes |
| --- | --- | --- |
| Xbox 360, One, Series, Elite, Adaptive | Ready | USB and Bluetooth have different identities, so a customised profile does not follow the cable |
| DualShock 4, DualSense, DualSense Edge | Ready | With DS4Windows the pad can appear twice; hide the real one with [HidHide](https://docs.nefarius.at/projects/HidHide/Simple-Setup-Guide/) |
| Switch Pro, Joy-Con | Ready | ZL and ZR are on/off, so they cannot be a proportional throttle |
| Switch 2 Pro | Unknown | SDL's driver needs libusb, which Godot does not include |
| 8BitDo, GameSir, Flydigi, PowerA, Logitech F310/F710 | Ready | Each mode switch position is a different device |
| Generic DragonRise pads (`0079:0006`) | Ready, may be wrong | Clones share one ID with different layouts |
| Steam Deck, Steam virtual pad | Ready | Steam Input can show the same pad twice or take over a radio: disable it for the game |
| Logitech Extreme 3D, T.16000M | Assign axes | One device owns the flight |
| Separate stick, throttle and pedals (Warthog, X56, VKB, VIRPIL) | **Partial** | Several devices cannot be combined |
| Steering wheels | Not supported | Cars accept only standard gamepads |

Identities come from SDL's [usb_ids.h](https://github.com/libsdl-org/SDL/blob/main/src/joystick/usb_ids.h) and the [community mapping database](https://github.com/mdqinc/SDL_GameControllerDB).

### Recognised devices

[sim_adapter.gd](../../../app/input/sim_adapter.gd) lists the USB pairs and names that mark a device as a radio. Recognition offers calibration; it never supplies a mapping. An adapter that is not calibrated does not displace a ready gamepad in automatic selection, because many adapters stay plugged in. Chip makers' example pairs (`0483:5750`, `0483:5710`, `2E3C:5750`) are recognised only by name, since unrelated boards use them.

A false match is a dead end today, because a device recognised as a radio cannot be saved as a joystick. Add an entry only with a source.

## Vehicles and controllers

| Vehicle | Gamepad | Radio or dongle | Generic joystick |
| --- | --- | --- | --- |
| Airplanes, floatplane | Yes | Yes | Yes, assigned by hand |
| Helicopter | Yes, except trigger throttle | Yes | Yes, assigned by hand |
| FPV quad | Yes | Yes | Yes, assigned by hand |
| Blimp | Yes | Yes | Yes, assigned by hand |
| Speedboat | Yes, but arming needs the keyboard | Same | Same |
| Cars, trucks, tracked | Yes; remaps and dead zone are ignored | **No** | **No** |
| Gliders, solo and tow | **No** | **No** | **No** |

Roll, pitch and yaw have the same sign in every vehicle that reads a profile. Unplugging pauses or idles all of them.

## Open findings

Ordered by priority. *Run* means a headless script reproduced it with synthetic input; *read* means the code was traced. None was seen on a real device.

### Safety

1. **A worn gamepad stick adds throttle by itself** (run). The default dead zone is 0.08. A stick resting at 0.15 reaches 27 % throttle in 10 s; at 0.24, 62 %. Microsoft suggests [0.24 for the left stick and 0.27 for the right](https://learn.microsoft.com/en-us/windows/win32/xinput/getting-started-with-xinput). *Recommended:* measure the resting position when the pad connects, and use a wider dead zone for rate throttle only.

### Device or vehicle blocked

2. **Gliders ignore every controller** (read). `glider_scene.gd` wires only the keyboard. Gliders are a natural activity for radio pilots.
3. **Cars, trucks and tracked vehicles accept only standard gamepads** (run). Radios, wheels and joysticks are refused without an explanation, and Home still names them as the flight input. Remaps, inversion and dead zone have no effect. `ground_scene.gd`, `_registry_joy_controls`.
4. **An unknown joystick takes the flight role at every launch** (run). With pedals or a wheel plugged in, a keyboard pilot sees "Configure the selected controller before flying" and must choose Keyboard again each time. *Recommended:* remember the Keyboard choice.
5. **A dongle taken for a gamepad cannot be changed to a radio** (run). `setup_assistant_bridge.gd`. Lifting the block is not enough: SDL has already dropped some channels. The full solution is a native raw reader, or SDL 3.6's joystick-only list once Godot includes it.
6. **EdgeTX Classic on Linux loses CH7, CH8 and 13 buttons** (run with a simulated device). Same root cause as 5. *Recommended now:* detect `1209:4F54` reported as a gamepad and tell the player to use Advanced → Joystick. `EdgeTxRadio.classic_channel()` is also wrong in that state.

### Confusing or minor

7. Saving after a crash still asks the player to delete a folder by hand. Add a **Clear lock** button; [the statistics store](../../../app/statistics/store.gd) already proves when an owner is dead.
8. Quad **Arm** and **Flight mode** cannot be assigned from the assistant on a radio that is not EdgeTX: "Assignment could not start" (run).
9. Skipping calibration on a new radio says "the current calibration is kept" when none exists, and Save then refuses (run).
10. A generic joystick has no range calibration. A lever whose LOW reads above −0.89 never arms (run).
11. The first flip of a switch after Pause or restart is ignored, and nothing on screen says so (run). It is a deliberate rule for safety.
12. After replugging, a gamepad resting at 0.10 flies in some activities and is refused in others, because the neutral check is stricter than the dead zone (run).
13. A radio whose transmitter is switched off can keep its last values. The game cannot tell this from steady sticks; a "no input for N seconds" notice would help.
14. Two identical gamepads with one saved profile leave both without a profile, instead of falling back to Mode 2 (run).

## What other simulators do

| Practice | Seen in | OpenRC |
| --- | --- | --- |
| Move-the-stick assignment with inversion | RealFlight, aerofly, SkyDive, EdgeTX Companion | Yes |
| Separate range and centre steps, then a check | AeroSIM, neXt, Companion | Yes |
| Live monitor of raw axes and buttons | neXt, AeroSIM, RealFlight | Yes, in Controls and the export |
| Dead zone of zero for radios, wider for gamepads | RealFlight, neXt, PicaSim | Yes |
| Choose the device by hand, never switch in flight | RealFlight, aerofly, Heli-X | Yes |
| Switches as two or three positions, from an axis or a button | RealFlight, Heli-X | Yes |
| Correction so a round stick gate reaches full aileron and elevator together | PicaSim | No: 45° gives 57 % on each axis |
| Presets for specific radios | PicaSim, RealFlight | EdgeTX and JETI only |

No simulator whose code was read demands a minimum sweep, and none documents what happens when a radio is unplugged. OpenRC is stricter on both.

**Most repeated complaints about other simulators**, from about 40 distinct reports (this counts reports collected, not how common the problem is): device not recognised (9), throttle at half range or starting in the middle (7), missing or swapped channels (6), Steam Input taking over (5), a second controller interfering (4), inverted throttle (4), calibration lost (4). Examples: [Liftoff with a TX16S](https://steamcommunity.com/app/410340/discussions/1/601911348839878521/), [Liftoff 1.7.2 dropping calibrations](https://steamcommunity.com/app/410340/discussions/0/797842031906002526/), [EdgeTX TX15](https://github.com/EdgeTX/edgetx/discussions/6717), [notes on specific radios](https://github.com/CurryKitten/CurryKitten-Sim/wiki/Notes-on-connecting-specific-radios). In OpenRC, fixes 5 and 9 address the first group, 1 and 11 the second, and 6–8 the last. Missing channels remain open (findings 5 and 6).

## Hardware to test first

Each covers a different path. Use the [acceptance procedure](../../plans/controller-support.md#physical-acceptance-procedure) and keep a Controls export for each.

1. An **EdgeTX radio on Windows**, Classic mode: axis order, GUID, first calibration untouched.
2. The **same radio on Linux**, in Classic and in Advanced → Joystick.
3. A **PhoenixRC-type dongle** (`1781:0898`): 8 bits, no buttons.
4. A **"22-in-1" cable**: which identity it reports and which channels arrive.
5. An **Xbox controller**, USB then Bluetooth, with a customised profile.

## Corrections to earlier notes

- [Joypad identity](../menu-investigations/12-identidad-joypads-sdl3.md): the bundled SDL is now 3.4.16. A firmware update changes the GUID on Linux and macOS only. EdgeTX Classic becoming a gamepad on Linux was an inference; a run with a simulated device confirmed it.
- [Radio input and latency](../roadmap-investigations/06-radio-input-servos-latency.md): on Windows, radios arrive through DirectInput 8. Godot returns the vendor and product IDs as text, not integers.

## Method and limits

- **Research:** seven parallel investigations covered dongles, radios, other simulators, gamepads, the engine, our setup screens and our vehicles. They read EdgeTX, OpenTX, ExpressLRS, LiteRadio, Linux, systemd, SDL, Godot, PicaSim, CRRCSim and FlightGear source, plus manuals, issues and forums. Searches returned no Reddit threads. Some forum entries were seen only as search extracts.
- **Interpretation:** the request mentioned "HTX" radios; this was read as EdgeTX.
- **Checks:** the 120 test suites selected because they touch input, controller storage, setup, pause or vehicle controls all pass on the development machine (Linux, headless). `test_input_report_cli` needed about three minutes there, so it ran separately with a longer limit. The rest of the repository's suite was not run.
- **Review:** an independent review of the changes found seven faults in the first version, three of them serious: a refused wizard step could block the next attempt or accept a reversed throttle. All seven were corrected and have tests, and the second simulation above was written because of them. A second review, of the switch positions (D6-GP-10), found four more, among them a disconnected radio that still owned the helicopter keys. All four were corrected; the crash-report case has no test of its own.
- **Not checked:** physical devices, Windows, macOS and exported packages. A virtual Linux joystick needs administrator rights on the development machine, so the kernel path was simulated.
