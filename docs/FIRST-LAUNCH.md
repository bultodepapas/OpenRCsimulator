# OpenRC Simulator: first launch

How to install the simulator, fly, set up a controller and change the settings. This page follows the current source, so a published build may lack some options. [Download and fly](../README.md#download-and-fly) has the builds and their release notes.

Start with the **Ugly Stick**, the reference aircraft. The other aircraft are experimental, and automated checks do not prove that any of them flies like the real model.

## 1. Download and check

Choose one download and `SHA256SUMS` from the same [release](../README.md#download-and-fly). Compare the SHA-256 for the exact filename before opening it. Stop if it differs. Extract ZIPs before launching.

- Linux: `sha256sum -c SHA256SUMS --ignore-missing`
- macOS: `shasum -a 256 openrc-simulator-*.zip`
- In Windows PowerShell, replace `FILE` with the downloaded filename and run `Get-FileHash -LiteralPath ".\FILE" -Algorithm SHA256`. Compare its Hash with the line for that file in `SHA256SUMS`.

## 2. First launch

| Platform | Launch |
| --- | --- |
| Windows x86_64 | [Install with Setup or extract the portable ZIP](#windows-setup-or-portable-zip) |
| macOS Apple Silicon / Intel | [Copy the whole game folder to Applications](#install-on-macos), then open the app |
| Linux x86_64 | Run `chmod +x openrc-simulator.x86_64`, then `./openrc-simulator.x86_64`; requires OpenGL 3.3 graphics |

**Multiplayer (Experimental)** appears on Home in builds that include the optional client on Windows x86-64, Linux x86-64 and Apple Silicon. Follow [the guide for two to four pilots](../services/multiplayer/PLAY.md) to host on Linux or join with your own invitation. Ordinary flights work offline.

### Windows Setup or portable ZIP

If the release includes both, choose **one**. Both run the same game. Setup is unsigned. A matching checksum checks the download against the published record and does not authenticate the publisher. If Windows blocks it or reports malware, stop and report the filename and warning. Keep your security protections enabled.

- **Install or update** with the file ending in `-windows-x86_64-setup.exe`. Save your flight and close every copy. Run Setup from your own account, choose an empty local folder on first install, then open **OpenRC Simulator** from Start. The desktop shortcut is optional. Keep room for the download and a full new game alongside the existing one until the update finishes.
- **Repair** by rerunning the same Setup offline. After an interruption use the same file and destination. If Setup reports a conflict, keep your existing folders and check the release and download hash. Use **Settings → Apps → Installed apps** to uninstall. Look for any extra files in the install folder and its `previous-saved-*` folders.
- **Portable** downloads end in `-windows-x86_64.zip`. Use **Extract All** to a new empty folder and run `OpenRC Simulator.exe`. Keep the other files with it. To update, extract beside the old folder. Never merge folders or extract over an installation. Verify the new version, radio and saved work before removing the old folder.

Both editions use `%APPDATA%\Godot\app_userdata\OpenRC Simulator\` on the same Windows account. Setup leaves this profile in place. Before switching versions, close the game and copy this folder and any external exports to a safe location. Avoid opening newer saves in older builds. Copying the portable ZIP to another PC leaves the profile behind.

### Install on macOS

**ZIP → 📁 OpenRC Simulator → Applications → OpenRC Simulator.app**

1. Download the Mac Universal ZIP and check it as described above. If Safari automatically expands it, turn off automatic opening of safe downloads in Safari settings and download the ZIP again for verification.
2. Double-click the verified ZIP in Finder. Keep the app, `experimental-club/`, `legal/` and `OpenRC Simulator.app.openrc-reference-receipt` together when supplied. The receipt lets you record and replay flights. If Finder extracted loose files, put them in one folder named **OpenRC Simulator**.
3. Drag that folder to **Applications**. If you lack write access, use an Applications folder inside your home folder. Open the installed folder and double-click **OpenRC Simulator.app**.
   Prefer the keyboard? In Finder, use **⌥⌘L** for Downloads, select the whole extracted folder, press **⌘C**, then **⇧⌘A** for Applications and **⌘V** to paste. See [Apple’s Finder shortcuts](https://support.apple.com/en-us/102650).
4. To update, quit the game, move the old folder aside and copy the new one. Keep the previous version until you have checked your radio settings. To undo the update, quit and put the old folder back.

**If macOS cannot verify the developer**, the app has an ad-hoc signature and lacks Apple notarization. Only if you trust the official source and verified the download, follow [Apple’s illustrated instructions](https://support.apple.com/en-us/102445). After trying to open the app, go to **System Settings → Privacy & Security → Open Anyway** and confirm only for OpenRC. If the option is missing or a device policy blocks the app, stop. For a checksum mismatch, damage or malware warning, do not open the app. Report the version, macOS version and exact message.

## 3. Fly

1. On **Home → Flight**, choose an aircraft with the arrows, or open **Hangar** to search the collection.
2. Choose the start and the field: **Landscape**, wind, conditions and time of day.
3. Press **Fly**. The flight starts directly when the controls are ready; otherwise Pause opens and explains what is missing.

A fresh installation starts the Ugly Stick stopped on the Club field runway, in light wind with gusts, on an evening that advances. Home remembers your choices.

- **Starts.** Airplanes with wheels offer the runway or **Start: in the air**, which is level flight at half throttle. The MoonRunner X99 has no wheels and offers a simulated hand launch. Every airplane is trimmed for level flight at 50% throttle.
- **Landscape.** **Club field** has the runway and scenery. **Green paradise** is flat grass, where airplanes with wheels start in the air. **Kyoto · Pontocho** is an experimental city riverbank with a runway start. [Landscapes](LANDSCAPES.md)
- **Glow engines** start stopped on the runway: press **F7**. [Engine guide](GLOW-ENGINES.md)
- **Change skin** previews the paint schemes. Paint never changes the flight model. Drag the model to orbit it, scroll to zoom and double-click to reset the view.
- **Pause.** **Esc** pauses, and so does losing window focus. **Resume** continues and **Restart flight** repeats the launch. Under **End flight**, **Change aircraft** opens Hangar and **Return to Home** opens the Flight page.
- **Statistics.** Home → Practice, Hangar and Pause → More options show your local flight history. [What is counted](FLIGHT-STATISTICS.md)

Other activities have their own controls: [helicopter](HELICOPTER.md#historical-playable-reference-start-and-controls), [RC trucks](../research/rc-monster-truck/README.md#drive-and-experiment), [FPV racing and blimp](../README.md#fpv-racing-and-rc-blimp).

### Toy fireworks

On **Home → Flight**, select an airplane, the X-Cell helicopter or the RC blimp and press **Add fireworks**. One press fits two bombs and four rockets. Pick either type on its own to change the load.

Use the arrows beside **Paint** to change the finish of the whole set. The close-up and vehicle preview update together. Home remembers the load and paint separately for each vehicle. **Remove** takes off the toys and their mounts and keeps the paint for next time.

Airplanes carry the toys under the wings, alongside optional [smoke](SMOKE.md#add-smoke-on-home-sm-27) and [toy parachutes](TOY-PARACHUTES.md). The helicopter carries them above the skids and the blimp carries them beside the gondola. Changing blimp paint during a flight preserves the remaining load.

Fly more than a metre above the surface. On the Corsair, spread the wings first. Press **X** to drop one toy bomb or **M** to launch one rocket. Each type starts on the left side and alternates independently. The flight message shows the remaining counts or explains why a release was blocked.

Use the [gamepad triggers](#gamepad) or assign a different control in **Settings → Controls** under **Drop toy bomb** or **Launch toy rocket**. Radio switches require an assignment. After connecting or resuming, move the switch to OFF before turning it on. Holding it on releases only one toy.

**Press 6 after release** to follow the most recent airborne toy. Use the wheel or **+ / −** to change the distance. Press **6** again to return, or select another flight view. The camera pulls back briefly for confetti and returns on its own. Pausing also ends tracking. Fixed pilot stations keep their locked view.

You still fly the aircraft during tracking. Launching leaves your current camera alone, so the toy may leave the frame. Later launches leave an active tracking view on the toy you chose.

Bombs whistle as they fall. Rockets launch with a whoosh, burn briefly and coast. Both inherit the motion of the rack and drift with the air sampled at release. Contact with terrain, water, scenery or a supported nearby companion produces a local confetti pop. The toys cause no damage and leave aircraft handling unchanged. Pausing holds the display and sound. A crash clears released toys. Restarting refills the racks.

For flame, smoke and confetti, turn on **Aircraft show effects**, set **Aircraft lighting** to Standard or High and leave **Reduce aircraft flashes** off. Switching between Standard and High changes the density of active effects. Disabling the visuals leaves the sounds on.

### Keyboard

Keys refer to physical QWERTY positions; in-game Help shows your keyboard's labels. A key for equipment does nothing on an aircraft without it.

| Key | Action |
| --- | --- |
| ← / → | Roll |
| ↓ / ↑ | Pitch; ↓ pulls the stick back |
| A / D | Rudder |
| W / S | Increase / decrease throttle, which stays where you leave it |
| `[` / `]` | Aileron trim left / right, 0.5% per press |
| Page Up / Page Down | Elevator trim nose down / nose up, 0.1° per press |
| `,` / `.` | Rudder trim left / right, 0.5% per press |
| N | Change [rates](#rates) |
| Esc · R | Pause · restart the flight |
| P | Resume after a radio failsafe |
| C · Shift+C | Next / previous view: pilot, chase, fly-by, orbit, close-up and, when fitted, nose camera |
| 1 · 2 · 3 · 4 · 5 | Pilot · chase (again: 3D chase that leans with the model) · nose camera · fly-by · orbit |
| = · − · Backspace | Zoom in · out · reset the view; the mouse wheel also zooms |
| Z | Toggle auto zoom |
| V · L | Cycle the ground-shadow aid · the aircraft lights |
| F · Shift+F | Next / previous flap position |
| G · B | Toggle retractable gear · hold the wheel brakes |
| O · U · Y | F4U Corsair: fold or spread the wings (stopped on the ground) · canopy · tailhook |
| H | Toggle show smoke while no radio is connected |
| I | Release a [toy parachute](TOY-PARACHUTES.md) |
| X · M | [Toy fireworks](#toy-fireworks) on an airplane, helicopter or blimp · drop a bomb / launch a rocket |
| 6 | Follow the newest airborne toy or return to your previous view |
| F6 · F7 · F8 · F9 | Glow engine: cut · start · lean mixture · rich mixture |
| K · Enter | Calibrate the radio in flight · next step |
| J · Enter | Assign the radio's smoke switch · next step |
| F1 · F2 · F3 | Control guide · next overlay preset · developer overlays |
| F5 | Reload the aircraft data file |
| F10 · F11 | Start or stop a [flight log](FLIGHT-LOGGING.md) · mark a maneuver |
| T | Start / save a flight trace |

Tap an arrow or A/D for a small correction. Holding it reaches full travel in half a second, and releasing it centres the stick in 0.15 seconds. The Vantage Jet builds elevator over one second, because a full pull can stall it even at high speed. In the orbit and nose-camera views, drag with the right mouse button to look around.

### Gamepad

Press **F1** in airplane flight to see your current assignments. Mode 2 uses the left stick for throttle and rudder and the right stick for pitch and roll. These defaults apply where the aircraft has the equipment. Saved assignments, cleared actions, flight axes and AUX channels take priority.

| Airplane action | Xbox | PlayStation | Nintendo | Keyboard |
| --- | --- | --- | --- | --- |
| Next flap position | A | Cross | B | F |
| Toggle retractable gear | B | Circle | A | G |
| Drop a parachute with a pod fitted | X | Square | Y | I |
| Cycle overlays without a pod | X | Square | Y | F2 |
| Next view | Y | Triangle | X | C |
| Drop a toy bomb | LT | L2 | ZL | X |
| Launch a toy rocket | RT | R2 | ZR | M |
| Toggle show smoke | RB | R1 | R | H (keyboard flight only) |
| Throttle cut (hold) | LB | L1 | L | — |
| Switch rates | Left stick press | L3 | Left stick press | N |
| Reset view | Right stick press | R3 | Right stick press | Backspace |
| Aileron and elevator trim | D-pad | D-pad | D-pad | [ / ] and PgUp / PgDn |
| Pause | Menu | Options | + | Esc |
| Restart flight | View / Back | Share / Create | − | R |

**F2** still cycles overlays with a pod fitted. With trigger throttle, the right trigger controls power. Use **M** or assign a free button for rockets. Release the trigger between shots.

In menus, the bottom face button accepts, the right face button goes back, and the D-pad or left stick moves. The helicopter, trucks and FPV quad use their own layouts. Airplane and helicopter buttons can be remapped.

### Rates

Open **Pause → Dual rates and expo** during a flight. The heading identifies the airplane and input type. Each tab edits a level without activating it. Adjust travel and expo with the sliders or enter percentages. The dot and value show the command at half of the calibrated, deadzone-adjusted input before trim. An elevon wing shows roll and pitch.

**Save** keeps edited pairs of travel and expo for this airplane and input type (keyboard, gamepad, joystick or simulator-managed radio). All gamepads share the airplane's gamepad settings. **Reset** removes this tab's overrides when saved, restoring the underlying device and airplane settings. **Cancel** discards the draft. Changing the level in Pause or in flight is separate from editing the curves.

**Gamepad.** Click the left stick (L3 on PlayStation, LS on Xbox) or press **N** to cycle **Low → Medium → High → Low**. Flight starts on Medium by default. Each press changes aileron, elevator and rudder together. The throttle and trims stay independent. Check the current D/R level in the F1 guide or select it directly in Pause. You can remap the button in **Controls → Buttons**. An assigned AUX rate switch takes priority.

**Travel** limits how far a full stick moves a surface. Low uses the airplane's reduced throws including its gamepad gains, capped at 80% of full travel. Medium is halfway between Low and High on each axis. High gives full travel. For example, on the Ugly Stik the elevator reaches 50%, 75% and 100% before trim.

**Gamepad defaults.** Expo softens the response near centre while keeping the same endpoints. To change defaults across airplanes, open **Controls → Flight axes** with the airplane and gamepad selected.

1. Choose the D/R level in the Expo selector. **Default** edits the base curve inherited by levels without an override.
2. Adjust **Roll** (ailerons), **Pitch** (elevator) and **Yaw** (rudder) independently. A value of 0.30 means 30% expo. Move the stick to preview its curve before the airplane's travel limit.
3. Choose another level to tune it, or use **Reset** beside the selector to restore the selected level to the base curves. **Save** keeps the settings in this controller profile across airplanes.

**Keyboard, joystick and simulator-managed radio.** Press **N** or a mapped button to cycle **Normal → Sport → Full → Normal**. By default Normal uses the airplane's reduced throws. Sport opens up roll travel. Full uses maximum travel without aircraft expo. Some axes can have identical values across levels.

**EdgeTX.** By default the transmitter owns the curves. To tune them in the game, select **Controls → Extra channels → Dual rates and expo → Simulated by OpenRC**. Use linear inputs at 100% and zero expo on the radio. In **Buttons**, remap **Dual rates and expo** to a momentary button. For a three-position switch instead, assign its AUX channel under **Extra channels** and leave the button unassigned. Save the profile. An assigned switch controls the level once seen at OFF, including after resuming.

- Near the stall, full aileron can stall one wing. Release some elevator first.
- On the Vantage Jet, gamepads get reduced elevator and rudder travel in Low, and a softer rudder in Low and Medium. [Evidence](research/avanti-realism/AV-17-R2/README.md)

### Trim

Fly at the speed you want, then trim until you no longer need to hold the stick. Trim is a fixed offset, so a change of power or speed may need another adjustment. **R** restores the starting trim, except in the first-flight trim practice below.

### Landing practice

**Home → Practice → Landing practice** starts the Ugly Stick on final at Club field: calm air, 94 m before the runway, 6 m high, trimmed for 12 m/s. Choose the runway direction and aim for a full stop on the runway. Pause then shows the result and the first touchdown point. Your usual aircraft and field stay saved.

### Trim practice

**Home → Practice → Trim practice** starts airplanes out of trim, like a newly built model. Set the intensity from 0% (perfect) to 100% (noticeable but realistic).

- **First flight only:** your trims stay after crashes and restarts for the rest of the session.
- **Every flight:** each start brings new tendencies and resets the trims. Re-centre a radio's own trims yourself.

Trim with the radio, the keys above or the D-pad. Gamepad rudder trim needs a button, assigned in **Controls → Buttons**. [Model and launch options](research/radio-input/D6-TRIM-01/README.md)

### Controller settings

Recognized gamepads work without setup. Unknown joysticks need their axes assigned, and radios need [calibration](#radio-setup). Without a controller, you fly with the keyboard.

At startup and on Home, the simulator picks a device with a saved profile first, then a recognized radio, a gamepad and any other joystick. Open **Radio & controls** on Home or in Pause to choose another. A controller connected during a flight never takes it over.

| Section | Use it to |
| --- | --- |
| **Devices** | Choose the flight and menu devices. **Set up this device…** walks through type, stick mode, calibration, switches and a live test |
| **Profile** | Create or duplicate a profile. Choose Mode 1, Mode 2 or absolute trigger throttle, the button symbols, and the presets for JETI and EdgeTX |
| **Flight axes** | Assign each stick with **Detect** and check its direction and response |
| **Extra channels** | Assign flaps, gear, smoke, rates and other equipment to switches, knobs or buttons |
| **Buttons** | Remap actions. **Find control** shows what a pressed control does |

- **Nothing changes until Save.** Closing with unsaved changes asks whether to save, discard or keep editing.
- **Throttle.** In Mode 1 and 2 on a gamepad, the stick changes the power and releasing it holds that power. The absolute trigger preset maps RT/R2 from idle to full.
- **Conflicts.** If a control is already in use, choose **Swap**, **Replace** or **Cancel**. Pause and Back must always have a control.
- **Switches start from OFF.** After saving, reconnecting or returning to the window, move an assigned switch to OFF before using it. This prevents a surprise gear or smoke command.
- **Learn axis** records the real OFF and ON positions of a radio switch, for example to restart the flight.
- **Flap compensation.** If your radio already mixes elevator with flaps, set **Flap-to-elevator compensation** to **Transmitter** so that it is not applied twice.
- **Keyboard keys** cannot be remapped.

Profiles are saved in `user://controller_profiles.cfg`; the choice of flight device lasts until you quit. Automated checks cover this software, not every radio and connection. [Controller status](plans/controller-support.md)

### Radio setup

1. Connect the radio by USB in joystick (HID) mode, with RF off if its manual requires it. On EdgeTX, choose **USB Joystick (Classic)**. On Linux, Classic hides CH7, CH8 and some switches: choose **Advanced**, with **Joystick** as the interface.
2. Open **Home → Radio & controls** and select the radio. If it appears as an unknown joystick, choose **Radio transmitter · custom** in Profile first.
3. Choose **Calibrate selected radio** and follow the pictures. Hold each position still before pressing **Next**, and keep the other sticks still. If a position is refused, you may be asked to centre the sticks and lower the throttle again before continuing.
4. At the end, move the throttle to full and back to low. When the value goes from 0% to 100% and back, choose **Use calibration**, then **Save**.
5. To arm, move the throttle away from low and back to low.

In flight, **K** or **Pause → Radio & controls** opens the same wizard. Unplugging the radio pauses with the throttle at idle.

**EdgeTX airplanes.** The starter profile expects AETR on CH1–CH4 and restart on CH9. Set the radio's mixer to match this layout, then check it in **Set up this device… → Switches**:

| Channel | Suggested switch | Function |
| --- | --- | --- |
| CH5 | SD | Gear |
| CH6 | SA | Flaps: up / take-off / landing |
| CH7 | SC | Rates, only when OpenRC simulates them |
| CH9 | SH (momentary) | Restart |
| CH10 | SE | Smoke |

Keep throttle cut on the radio, or assign it to a switch in OpenRC: the engine then stays cut for as long as the switch is on, also after Pause. If OpenRC simulates the rates, use 100% weights and no expo or dual rates on the radio. The same profile flies the FPV quad, with CH5 to arm and CH6 for the flight mode. [Layout details](plans/edgetx-airplane-controls.md)

**JETI DC/DS.** Choose the **JETI Mode 2** preset. Assign the switches in Extra channels; no button map is assumed. [JETI status](plans/jeti-support.md)

**Old simulator dongles.** PhoenixRC, KMODEL, Reflex, Spektrum, AeroSIM and similar adapters are set up like a radio. Calibrate them even if another simulator already did.

- **It appears as an unknown joystick:** choose **Radio transmitter · custom** in Profile, then calibrate.
- **It appears twice:** choose the one whose values move in Controller settings.
- **It has no buttons:** use the keyboard for Pause and menus.
- **A PhoenixRC dongle does not appear on Linux:** it needs the `hid-pxrc` driver (Linux 6.1 or later) and a recent systemd.
- **You use an audio or PPM cable through vJoy on Windows:** put aileron, elevator, throttle and rudder on X, Y, Rx and Ry. The other vJoy axes do not reach the game.

**The controller appears twice or behaves strangely.** Turn off Steam Input for OpenRC. With DS4Windows, hide the original controller. Unplug other joysticks while you calibrate. [Devices studied and known limits](research/controller-support-2026-12-31/README.md#compatibility-matrix)

**The radio does not appear on macOS.** Check that the cable carries data and that the radio is in joystick mode, not storage. **System Information → USB** should list it. If macOS sees it and OpenRC does not, capture a [radio detection report](TOOLS.md#radio-diagnostics).

### Radio menu control

A radio can also move through the menus. Calibrate it, assign **Accept**, **Back** and **Pause** in **Controller settings → Buttons**, then choose **Devices → Verify radio menus…** and **Save**. Roll and pitch move the selection; throttle never does. After reconnecting, centre the sticks and return the three controls to OFF when the hint appears.

### Controller diagnostics

**Controller settings → Devices → Export diagnostics…** writes a report of the device, profile and observed input. Identifiers are hidden by default. For a timed capture, see [section 7](#7-record-a-controller-diagnostic-f1).

## 4. Settings and flight options

Open **Settings** from Home or Pause. Display and graphics changes preview at once and revert after 15 seconds unless you choose **Keep changes**.

| Page | What it changes |
| --- | --- |
| **Display** | Window mode and resolution, 3D render scale, dynamic resolution, text size, the RC circuit on the airplane field |
| **Graphics** | Frame limit, vertical sync, antialiasing, reconstruction, detail and shadows |
| **Camera** | First view, pilot field of view, auto zoom, view aids, chase and orbit |
| **Lighting** | Aircraft lights, show effects and lens effects |
| **Interface** | Language, opaque panels, reduced motion, updates and telemetry |
| **Sound** | Game and menu volume |

### Graphics

The simulator chooses settings for your GPU. **Restore graphics defaults** returns to that recommendation and measures the GPU again on the next flight.

- **More speed:** lower **3D render scale**, or choose a **Dynamic resolution** target. Dynamic resolution lowers the 3D image under load and leaves menus and instruments sharp. On weak GPUs, start with 30 FPS and 75%. [Supported configurations](plans/dynamic-resolution.md#current-controllers-and-player-controls)
- **Scene detail** (Automatic, Low, Medium, High, Extreme) sets trees, props and model detail from the next flight. Obstacles are the same at every level.
- **Birds** (Off, Few, Normal, Many) changes at once, also in flight.
- **Shadows** and other fine controls are under the details button. **V** cycles the ground-shadow aid for the current flight.
- **Enable High (restart)** starts the Forward+ renderer, with ambient occlusion and soft sun shadows. **Restart in Standard** returns. Neither is available during a flight. [Renderer modes](../tools/graphics/README.md)

Graphics settings never change the physics.

### Camera

- **Pilot field of view** is 50° by default. About 30° shows the model at its real size on a 24–27-inch screen at arm's length.
- **Auto zoom** keeps a distant model the same size on screen. *Keeps looming* lets it shrink slowly, *Gentle* zooms less, and *Constant size ×1.5* helps with larger aircraft.
- **Pilot view aids** keep the horizon in view or smooth overhead passes. **Magnifier** adds a small close-up window. Both start off.

### Flight overlays

**F2** cycles the presets and **Pause → Flight overlays** previews and adjusts them. Drag an instrument by its title, close it with ×, and double-click its header to put it back.

| Preset | Shows |
| --- | --- |
| Pilot (default) | Flight data, transmitter sticks, warnings, wind, control guide and battery |
| Full · Developer | Pilot plus telemetry · plus diagnostics and performance |
| Player · All instruments | Speed, height, power and weather · plus fuel, trims and engine |
| Cockpit | Airspeed, horizon, altimeter, heading and vertical speed dials |
| Navigation | Pilot radar, wind and drift, cruise efficiency |
| Training | Maneuver meter, glide monitor and flight summary |

Some readings need care:

- Height and distance are measured from the terrain and the pilot. The altimeter dial is not a pressure altimeter, and heading is true, not magnetic.
- Glide ratio is ground distance over height lost, so wind changes it. It appears only in a real glide: throttle at or below 5% and bank at or below 20°.
- Cruise efficiency measures recent consumption. It does not predict the remaining range.
- An instrument without data shows it as unavailable instead of zero.

The [overlay guide](plans/flight-overlays.md#presets-and-settings) covers every instrument and alert. **Pause → Radio appearance** changes the [transmitter picture](plans/transmitter-faceplates.md); it does not affect your controller.

### Conditions

- **Weather** sets wind, gusts, turbulence, field elevation, temperature, pressure and humidity. The wind direction is where it comes from. Restart repeats the same conditions. [Wind and atmosphere](WIND-ATMOSPHERE-REFERENCE.md)
- **Time of day** changes only what you see. **Evening** advances at 20 times the flight clock. Adjust the sky in **Pause → Time of day & sky**. [Lighting](LIGHTING.md#choose-the-light)
- **Battery.** Electric airplanes fly on a finite pack: voltage sags under load, and the speed controller cuts power when a cell gets too low. To fly without depletion, choose **Battery: ideal** under **More flight details** on Home. [Battery guide](plans/battery-realism.md#2-current-delivery)
- **Crashes.** Light wingtip, tail or belly touches continue the flight and hard impacts end it. The wreck stays until you restart. [Crash scope](CRASH-DAMAGE-PLAN.md)
- **Aircraft Workshop** builds and tests your own variants. [Workshop guide](AIRCRAFT-WORKSHOP.md)

### Updates and privacy

While Home is open, exported builds check GitHub once a day, sending the app version and operating system name. A newer release shows a card that opens the download page; you replace the app folder yourself and your settings remain. Turn checks off or choose stable or preview releases in **Settings → Interface**.

Eligible releases may ask to share technical telemetry: performance summaries, hardware details including selected GPU models and graphics settings and use of built-in vehicles. Nothing is sent unless you accept, and **Share technical telemetry** changes the choice later. It never includes your flight history, control inputs or files. [Player controls](plans/telemetry/consent.md) · [Data and retention](plans/telemetry/data-contract.md)

Settings live in `settings.cfg` and `display.cfg` under `%APPDATA%\Godot\app_userdata\OpenRC Simulator\` on Windows, `~/Library/Application Support/Godot/app_userdata/OpenRC Simulator/` on macOS and `~/.local/share/godot/app_userdata/OpenRC Simulator/` on Linux. If a file is damaged, see [settings recovery](TOOLS.md#preference-file-recovery).

### Launch options

Put these after `--`. A direct flight ignores the saved Home settings and uses calm air and fixed daylight.

| Option | Effect |
| --- | --- |
| `--quick-flight` | Fly at once from the Club field runway |
| `--start=airborne` · `--landscape=green_paradise` | Start in the air · on flat grass |
| `--view=…` · `--autozoom=…` · `--hud=overlays` | First view · auto zoom · the Home overlays |
| `--rates=normal`, `sport` or `full` | Starting rates |
| `--battery=ideal` | Battery that never runs flat |
| `--soft-contacts=off` · `--crash-effects=off` | Any airframe touch is a crash · timed recovery instead of a wreck |

## 5. Measure frame times (for the landscape work)

Run from the extracted application's folder:

- PowerShell: `& '.\OpenRC Simulator.exe' -- --frametimes=frametimes.json --t=20`
- Linux: `./openrc-simulator.x86_64 -- --frametimes=frametimes.json --t=20`
- macOS: `"OpenRC Simulator.app/Contents/MacOS/OpenRC Simulator" -- --frametimes=frametimes.json --t=20`

The app warms up for one second, records 20 seconds, writes the report and exits. Add `--disable-vsync` before `--` to measure beyond the display refresh rate. Include the hardware, resolution and build when sharing results.

## 6. Tell us

Report the build, aircraft, controller, operating system and maneuver, what you commanded, and how the response differed from what you expected. Name any real model you compare with. A flight trace (**T**) helps reproduce handling problems. For visibility problems, add a screenshot, the distance and the resolution. [Pilot feedback](https://github.com/bultodepapas/OpenRCsimulator/issues/new?template=pilot_feedback.md)

## 7. Record a controller diagnostic (F1)

Replace the frame-time option above with `--input-report=input-report.json --t=20`. Move each stick through its full range and press every button. The app writes the report and exits without flying or changing your settings. The output folder must exist; without a path the report prints as JSON, and the default duration is 10 seconds.

The report describes what Godot received. It does not measure USB timing or latency. Add the radio's firmware and connection type yourself. [Report contents](TOOLS.md#radio-diagnostics)

## 8. Film stick-to-screen latency (F6a)

Turn on **Pause → Flight overlays → Latency camera marker**, or start a direct flight with `--latency-patch`. The square is black while axis 0 is below zero and white at or above it, so a centred stick shows white. Gray means that the flight is paused, crashed or without a controller. `--latency-axis=0..9` and `--latency-threshold=0.5` choose another axis or crossing.

Film the stick and the screen together at 240 fps, move the stick across the threshold and count the frames between the two. The marker does not calculate the latency. [Camera protocol](research/radio-input/F6a/README.md#owner-camera-protocol-f6-still-pending)
