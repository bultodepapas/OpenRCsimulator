# OpenRC Simulator: first launch

Use [Download and fly](../README.md#download-and-fly) for the published build, checksums and release notes. This guide covers first launch and flight controls. Versioned examples identify the package they describe; current-source controls can differ from a published package. Aircraft models and experimental activities still require independent physical and pilot validation; automated checks do not establish flight accuracy. Start with the [Ugly Stik](UGLY-STIK-PLAN.md).

## 1. Download and check

Download the ZIP for your platform and `SHA256SUMS` from the same [release](../README.md#download-and-fly). Compare the ZIP’s SHA-256 with the matching checksum entry, then extract it before launching.

- Linux: `sha256sum -c SHA256SUMS --ignore-missing`
- macOS: `shasum -a 256 openrc-simulator-*.zip`
- Windows PowerShell: `Get-FileHash .\openrc-simulator-*.zip -Algorithm SHA256`

## 2. First launch

| Platform | Launch |
| --- | --- |
| Windows x86_64 | Run `OpenRC Simulator.exe` from the extracted folder |
| macOS Apple Silicon / Intel | [Copy the whole game folder to Applications](#install-on-macos), then open the app |
| Linux x86_64 | Run `chmod +x openrc-simulator.x86_64`, then `./openrc-simulator.x86_64`; requires OpenGL 3.3 graphics |

### Install on macOS

**ZIP → 📁 OpenRC Simulator → Applications → OpenRC Simulator.app**

1. Download the Mac Universal ZIP and check it as described above. If Safari automatically expands it, turn off automatic opening of safe downloads in Safari settings and download the ZIP again for verification.
2. Double-click the verified ZIP in Finder. Keep the app, `legal/` and `OpenRC Simulator.app.openrc-reference-receipt` together when supplied. The receipt lets you record and replay flights. If Finder extracted loose files, put them in one folder named **OpenRC Simulator**.
3. Drag that folder to **Applications**. If you lack write access, use an Applications folder inside your home folder. Open the installed folder and double-click **OpenRC Simulator.app**.
   Prefer the keyboard? In Finder, use **⌥⌘L** for Downloads, select the whole extracted folder, press **⌘C**, then **⇧⌘A** for Applications and **⌘V** to paste. See [Apple’s Finder shortcuts](https://support.apple.com/en-us/102650).
4. To update, quit the game, move the old folder aside and copy the new one. Keep the previous version until you have checked your radio settings. To undo the update, quit and put the old folder back.

**If macOS cannot verify the developer**, the app has an ad-hoc signature and lacks Apple notarization. Only if you trust the official source and verified the download, follow [Apple’s illustrated instructions](https://support.apple.com/en-us/102445). After trying to open the app, go to **System Settings → Privacy & Security → Open Anyway** and confirm only for OpenRC. If the option is missing or a device policy blocks the app, stop. For a checksum mismatch, damage or malware warning, do not open the app. Report the version, macOS version and exact message.

### Other platform warnings

Windows may show a reputation warning; platform policy can prevent launch. Native-platform and graphics acceptance remain separate from package checks.

## 3. Fly

On **Home → Flight**, choose an aircraft with the arrows or open **Hangar** to search the collection. When visible, **Change aircraft** on the flight card opens the same list. Review **Start**, then choose **Fly**.

**Field & weather** groups Landscape, Wind, Time of day, Conditions and Import scenery on the right. From **Start**, press Right to reach Landscape and Left to return. With limited space, enlarged text or an update notice, look for the field controls below the aircraft on the Flight page.

**Esc** or controller **Back** returns from Hangar or Practice to Flight with your selection intact. While you are typing in Hangar, the first Esc ends the edit. From a field selector, Back moves focus to the launch action. Starting a flight still takes a separate press. Back also closes expanded flight details.

Menus support keyboard/mouse and a selected gamepad. Current source also offers opt-in menu control with a verified radio. English is the default, and the other interface languages appear in Settings. Valid settings are remembered.

**Inspect the model** on Home or in Change skin. Hold the left mouse button on the model and drag sideways to orbit or vertically to look above and below it. Scroll over the model to zoom. Release to hold the angle while comparing skins. Double-click the model or choose **Reset view** on Home to return to the configured camera. Selecting another aircraft also resets the view.

Current source offers the basic Ugly Stick and experimental Electric 6S as the two stock Stiks. Existing finite-glow Stik builds and explicit technical launches remain available; a hidden saved Home selection is explained and retained until an explicit successful selection/Fly save. See the [Stik configurations](UGLY-STIK-PLAN.md#stock-configurations). Protected or unavailable settings apply only to the session; [settings recovery](TOOLS.md#preference-file-recovery) preserves the accepted file and backup.

**Fly** starts the airplane directly when its controls are ready; no extra **Continue** is needed. Unready or unavailable controls open Pause for recovery.

Fresh settings select the Ugly Stik on the Club field runway: stopped near the threshold, landing gear down and throttle closed. Other airplanes with landing gear offer the same runway start. In current source, the gearless MoonRunner X99 offers a simulated hand launch instead; its release speed is an estimate, and the pilot must fly it after release ([details](research/skywalker-x8/X8-07/README.md)). **Start: in the air** is the other option: level flight at half throttle. Every airplane is trimmed the way a pilot trims a model, for level flight at 50% throttle, and the trim stays where it is until you move it ([why](research/flight-dynamics/power-climb-2026-10-19/README.md#d6e-r4-every-launch-trimmed-for-50--throttle)). Saved explicit choices take precedence, and Restart repeats the selected launch. Finite-glow aircraft, including the Extra, need **F7** to start; see the [engine guide](GLOW-ENGINES.md) and [flight options](#4-settings-and-flight-options).

Choose **Change skin** to preview available paint schemes. Each aircraft remembers its own selection. Paint leaves the flight model unchanged.

**Landscape** cycles between **Club field**, with its runway and scenery, and **Green paradise**, a flat grass surface without scenery objects or a lake. The backdrop updates immediately and the choice is remembered. To switch during a session, use **Pause → Return to Home**, select the other landscape, then Fly. At Green, geared airplanes start airborne, the X8 offers hand launch or airborne starts, and the helicopter starts at hover. Natural Random requires Club field. RC-car courses are separate. [Landscape details and authoring](LANDSCAPES.md).

Other experimental activities have their own controls. See [helicopter start and controls](HELICOPTER.md#historical-playable-reference-start-and-controls), [truck garage and driving](../research/rc-monster-truck/README.md#drive-and-experiment), and [FPV racing and the RC blimp](../README.md#fpv-racing-and-rc-blimp).

**Esc** opens Pause. Losing window focus also pauses. Choose **Resume** to keep flying or **Restart flight** to repeat the launch. **Esc** backs out of an open page or closes **More options** before it resumes the flight.

Under **End flight**, **Change aircraft** ends this flight and opens Hangar with the current aircraft selected. **Return to Home** ends the flight and opens the Flight page. **Quit to desktop** closes the simulator. A Workshop trial offers **Return to Workshop** below Restart. Direct command-line flights have no Home destinations.

Current source records local fixed-wing flight statistics. Open **Home → Practice → Statistics · Pilot total**, **Hangar → Aircraft statistics**, or **Pause → More options → Statistics** for session/lifetime history and independent counter windows. The optional **Session statistics** flight overlay shows landings, crashes and restarts. Counter resets preserve history; history deletion is a separate confirmed action. See [Flight statistics](FLIGHT-STATISTICS.md) for counting rules, recovery and current limits.

| Key | Action |
| --- | --- |
| ← / → | Aileron / roll |
| ↓ / ↑ | Elevator / pitch; ↓ pulls the stick back |
| A / D | Rudder |
| W / S | Increase / decrease throttle |
| `[` / `]` | Aileron trim left / right |
| Page Up / Page Down | Elevator trim nose down / nose up, 0.1° per press |
| `,` / `.` | Rudder trim left / right, 0.5 % of the rudder throw per press (airplanes with a rudder) |
| Esc | Pause; cancel radio calibration |
| R | Restart flight |
| P | Resume after a radio failsafe |
| C · Shift+C | Next / previous view: pilot, chase, fly-by, orbit, close-up |
| 1 · 2 · 4 · 5 | Pilot · chase · fly-by · orbit view (2 again: 3D chase that leans with the model, for aerobatics; fly-by: a spectator ahead of the model, sun behind; orbit: drag with the right mouse button) |
| = · − · Backspace | Zoom in · out · reset (also the mouse wheel); in chase and orbit it moves the camera |
| Z | Toggle auto-zoom |
| V / L | Cycle ground-shadow aid / aircraft night lights |
| K · Enter | Start calibration · advance its step |
| F · Shift+F | Move equipped aircraft's flaps: next / previous |
| G / B | Toggle retractable gear / hold its wheel brakes |
| O | Fold or spread folding wings (F4U Corsair), on the ground and stopped; the throttle stays at idle until spread and locked |
| U · Y | Open or close the sliding canopy · lower or raise the tailhook (F4U Corsair); on the ground the hook rests on the runway |
| H | Toggle available smoke with keyboard controls |
| J · Enter | Assign the active radio's smoke AUX · advance its step |
| T | Start / save a flight trace |
| F10 / F11 | Start/stop flight log / mark a maneuver while recording |
| F3 | Toggle developer overlays |
| F2 | Cycle flight overlays. See the [current-source presets and order](plans/flight-overlays.md#presets-and-settings). |
| F5 | Reload the aircraft data file |

**Flying with the keyboard.** Tap an arrow or A/D for a small correction. Hold for half a second to reach full stick travel. Releasing the key centres the stick in at most 0.15 seconds. The Vantage Jet has a slower elevator response in Sport and Normal. W/S change the throttle, which stays where you leave it.

Gear, brake, flap, smoke and glow shortcuts are limited to aircraft with those systems. Keys refer to physical QWERTY positions; in-game Help shows your keyboard's labels. At startup and on Home, a connected controller is selected automatically; with no devices, flight uses the keyboard. Controller settings can override that choice.

On airplanes with manual rates, keyboard and gamepad flights use OpenRC's rates. A configured joystick defaults to OpenRC rates, and a radio transmitter defaults to its own. Radio and joystick profiles can choose either owner in **Controls → Extra channels → Dual rates and expo**. With OpenRC rates and no bound rate switch, ordinary flights start in **sport**, with full aileron travel and the normal elevator/rudder response. Gamepads apply their own deadzone/expo once; calibrated joysticks and radios using OpenRC rates use the aircraft expo once. **N**, the **left stick press (L3)** on a standard gamepad, or a remapped *Dual rates: normal / high* action switches between the selected high profile and normal low rates. The default pair is **sport ↔ normal**.

With simulator-owned rates and no bound rate switch, open **Pause → Rates** (under **More options** on short windows). Choose **Full** for all-axis travel without aircraft expo, or **Sport** for full roll with reduced tail travel. Choosing **Normal** retains the last high profile for the next press of N or L3. This choice applies to the current flight. On the [Big Gasser](plans/big-gasser.md), Full enables 35° of elevator and rudder travel. Centre the sticks before resuming to avoid a step in demand.

For a direct launch, `--rates=full` selects **full ↔ normal**, with full aircraft travel; gamepad deadzone/expo still applies. `--rates=normal` retains the legacy low-start/full-high pair. Near stall, full aileron can stall one wing: unload with the elevator and use normal rates when appropriate. [Handling evidence](research/aero-consistency/D11-R1/README.md).

In **Controls → Buttons**, remap *Dual rates: normal / high* to an unused joystick button or auxiliary axis, then Save. Unknown joysticks receive no guessed dual-rate button. Existing assignments and explicit Clear take priority over the gamepad default. The press action toggles once per press or axis threshold crossing. Release it before toggling again. To select rates by switch position, bind a rates AUX in **Extra channels**. That switch owns selection, so **N** and the Dual rates action cannot override it, including while it waits for fresh OFF evidence. The Control guide shows the assignment and active simulator profile, or identifies the transmitter as rate owner. L3 retains its separate menu shortcut and helicopter trainer function. If your USB transmitter is unidentified, select **Radio transmitter · custom** so its own rates are preserved.

**EdgeTX radios.** Set the model to **USB Joystick (Classic)** and turn RF off. For a newly recognized radio in an airplane, Controls proposes the **EdgeTX airplane** starter with AETR on CH1–CH4 and restart on CH9 (raw button 0). Extra-channel assignments start empty; a matching saved profile takes precedence over this starter. The recommended mixer uses CH5 for gear (SD), CH6 for flaps (SA: up / take-off / landing), CH9 for momentary restart (SH) and CH10 for smoke (SE). Throttle cut (SF) stays on the radio. Program those channels in the radio's mixer; other physical switches can serve the same functions.

Calibrate, then open **Set up this device… → Switches** and move each assigned control through its check. OpenRC learns the observed axis or button; a three-position flap axis selects the flown aircraft's detents. One profile also serves the FPV quad: the recommended CH5 arms and CH6 selects flight mode. Press **F1** in airplane flight to toggle the guide. A label such as **CH5 · SD** uses the suggested switch letter for a matching raw Classic index. An off-layout axis or button shows its observed index. Follow the OFF cue to take control.

Rates and expo stay on the radio by default. For **Simulated by OpenRC**, use 100% input weights, zero expo, no radio D/R or flight-mode lines, and Outputs ±100%. An optional rates switch (suggested CH7/SC) owns selection once bound. After fresh OFF evidence, low/middle/high select normal/sport/full, or normal/full for a two-position switch. [Layout, ownership and qualification](plans/edgetx-airplane-controls.md).

Vantage Jet keyboard pitch builds gradually over one second and returns promptly when released. Use short pulls and release as the flight path levels out. Holding Down still reaches the full normal elevator travel and can produce an accelerated stall, even at high speed. [Flight-response audit](research/avanti-realism/AV-17-R1/README.md).

Vantage Jet in **Normal** mode uses reduced gamepad elevator travel (±6° before trim) for short sticks. The revised wing polar gives a more gradual stall transition. Pull progressively and add power for a sustained climb; low energy or excessive angle of attack can still cause a stall. **Full** mode retains the maximum ±30° elevator travel and is very sensitive. Radios and joysticks set to **Transmitter** use their incoming elevator curve. The extra short-stick elevator reduction applies only to gamepads. [Gamepad flight correction](research/avanti-realism/AV-17-R2/README.md).

Its Normal gamepad rudder uses ±12° travel before trim and a brief progressive response (about 0.3 s to reach 95% of a held target or return). This softens the nose's swing when the stick centers; some aerodynamic return remains normal. The setting also reduces the coupled nosewheel steering command. The short-stick rudder reduction and progressive response apply only to gamepads in normal or sport. Full bypasses both. A radio or joystick set to **Simulator** uses the aircraft's ordinary rudder rates and expo. [Rudder-release evidence](research/avanti-realism/AV-17-R3/README.md).

Adjust elevator trim with **Page Up / Page Down** (Spanish keyboards: **RePág / AvPág**). Establish the desired speed and flight path with the sticks and throttle, then adjust trim to relieve the held elevator command. This is a fixed surface offset, not altitude hold; changes in power or speed may need another adjustment. The transmitter overlay shows the resulting trim. **R** restores the starting trim, unless trim practice keeps your trims (below). Trim keys are ignored while paused or replaying recorded inputs.

### Landing practice (current source)

On Home, open **Practice → Landing practice**, choose a runway direction, then select **Resume** when your controls are ready. The stock Ugly Stik starts on final at Club field in calm air, 94 m before the runway, 6 m high and trimmed for 12 m/s. Your normal aircraft and field choices stay saved.

Aim for a controlled full stop on the runway. After the landing episode resolves, Pause shows the outcome and the first observed touchdown position when available. Positive lateral distance means right of the centerline in the selected direction. Choose **Retry same conditions** for another approach, **Free flight** to fly your usual setup, or **Return to Home** to leave practice.

### Trim practice (current source)

**Home → Practice → Trim practice** starts airplanes naturally out of trim, as a newly built model is: it rolls, climbs, dives or turns with the sticks centred until you trim it out. Tick **Start with a naturally out-of-trim airplane** and choose the **intensity**: 0 % is perfectly trimmed, 100 % gives noticeable but realistic tendencies. Each airplane reacts with its own aerodynamics, so a sensitive aerobatic or jet model shows the same rigging error more than a stable trainer. The simulator never moves your trims.

- **First flight only:** the airplane starts out of trim on its first flight of the session. Your trims stay after crashes and restarts, and when you fly the same airplane again before quitting.
- **Every flight:** every new flight, restart or crash brings new tendencies, and the trims return to the starting trim. A radio keeps its own trims, so re-centre them yourself.

Trim with your radio's trim switches, the aileron/elevator/rudder trim keys above, or a gamepad's D-pad (aileron and elevator). Gamepad rudder trim has no default button; assign *Rudder trim left / right* under **Controls → Buttons**. Trim practice applies to Home airplane flights; Natural Random, helicopters and cars are unchanged. Technical routes accept `--out-of-trim=<0–100>`, `--out-of-trim-mode=first-flight|every-flight` and `--out-of-trim-seed=<n>`. [Model and evidence](research/radio-input/D6-TRIM-01/README.md).

### Controller settings (current source)

At startup and on Home, flight prefers a device with one matching saved profile, then a recognized radio, a mapped gamepad, or another joystick. Ties use the lowest current connection ID. A saved menu preference selects **Keyboard + mouse** or a uniquely matched eligible controller profile. Without a restorable preference, menus use the selected flight gamepad when eligible, then the first eligible gamepad. A radio needs the separate [menu verification](#radio-menu-control-current-source); an unconfigured joystick cannot navigate menus. With no devices, flight uses **Keyboard** and menus use **Keyboard + mouse**. Recognized gamepads work with the Mode 2 preset without opening settings; unknown joysticks still need their axes configured before flight. A/Cross activates the focused menu button normally.

Open **Radio & controls** on Home or Pause (**Controls** on compact Home layouts) to override the automatic choices, then **Save**. This saves the profile and activates both controller choices together. A successful manual choice, including keyboard, remains in effect for this application run; unplugging that chosen device releases its role for automatic selection on Home. Selection waits while settings or another activity is open. A new connection never takes over an active flight. Keyboard and mouse remain available for menus.

Controls fills the screen at 1080p and above: a device list on the left (each controller and Keyboard, with Connected, Calibrated, Needs setup, Flight and Menus marks; choosing one selects it as the flight controller), a live picture of the selected gamepad, radio or keyboard in the centre (moving a stick or pressing a button lights it here and on its action; focusing an action highlights its control), and the sections on the right. Smaller windows and large text keep the compact layout. **Set up this device…** on Devices runs an assistant for type, stick mode, radio calibration, live testing, switches and Save. Generic joysticks use **Open Flight axes** to leave the assistant with their draft intact: assign each axis with **Detect**, verify its assumed endpoint range and direction, then explicitly enable **Use this custom mapping for flight** in Profile before Save. Radios keep their measured directions. Back steps back and Cancel restores the previous draft. A controller that still needs setup is announced once per run; the assistant never opens by itself.

Use the five sections: **Devices**, **Profile**, **Flight axes**, **Extra channels**, and **Buttons**. The selected devices, section navigation, validation messages and Save/Cancel stay visible while the section scrolls. Flight axes shows all four response previews alongside their settings. Buttons can filter **All**, **Flight**, **Camera**, **Auxiliary**, or **Menu** actions; filtering never changes assignments. Buttons and Extra channels list what the current vehicle uses (airplane, helicopter or FPV quad); **Show actions for all vehicles** and **Show channels for all vehicles** reveal the rest, and hidden rows keep their assignments. A **?** button opens any help text that does not fit, by keyboard or controller. D-pad/left stick and A/Cross operate the native controls. Switching sections or filters cancels an active remap and preserves the draft.

In **Profile**, choose **New profile** for a separate profile using the selected device's defaults, or **Duplicate profile** to copy the current mappings. Selecting a saved profile edits that profile. Returning to New restores its pending draft while settings remain open; after saving it, New starts another profile. Matching names do not replace another profile. Cancel leaves saved profiles unchanged.

Choose **Mode 2** (left throttle/rudder, right roll/pitch), **Mode 1** (right throttle/roll, left pitch/rudder), or **absolute trigger throttle** for fixed-wing flight. Mode 1/2 throttle is incremental: pushing the throttle stick changes engine power; releasing it holds that power. The absolute trigger preset maps RT/R2 directly from idle to full power. It requires an independent analog trigger; use a stick-rate preset when a device exposes combined or digital triggers. Helicopter collective uses a stick-rate or calibrated radio profile, not the fixed-wing trigger preset.

If Save finds an invalid mapping, the affected fields are highlighted with explanations and the first error receives focus. Hidden action rows are revealed when needed. Fixing one error clears its markers while keeping other errors visible. A remap onto a control that another action already uses asks Swap, Replace or Cancel; any other rejected remap or switch assignment keeps the previous assignment and names the conflicting actions in plain words.

Controller choices, mapping, inversion, gamepad deadzone/expo and action changes stay draft until **Save**. Switching profiles/devices keeps their drafts while this screen remains open. Any unsaved profile keeps **Controls •** and **Unsaved changes** visible. **Close**, Esc or controller Back asks **Save current**, **Discard** or **Keep editing**. Save current commits the displayed profile and device choices; other dirty profiles remain open for review. Discard and Cancel discard all unsaved edits. A changed controller connection blocks stale Save and preserves the draft; explicitly review the reconnected device, or use Duplicate to copy a mapping to different hardware. Saving checks the selected activity and devices; a rejection keeps the draft open and restores the previous configuration. Profiles and the menu preference are saved together in `user://controller_profiles.cfg`, with a transactional rollback copy and a lock shared by application instances. A busy or interrupted lock reports an error instead of acknowledging an overwritten save. An unreadable store prevents flight-profile activation instead of silently using a factory mapping; successful rollback recovery also shows a notice. Legacy recovery copies a radio profile or restores a gamepad preset without deleting `rc_calibration.cfg`. Unknown devices require an explicitly configured profile. A saved menu preference names keyboard or a profile, not a connection ID; on Home, a profile preference is restored only when an eligible profile matches uniquely. Flight selection is made again for each application run.

Choose automatic, Xbox, PlayStation, Nintendo or generic button prompts in the profile. A manual choice helps with emulated devices; it changes only labels and icons, never the bindings. The action list shows the actual remapped controls. Artwork is the free Kenney Input Prompts pack.

**JETI USB radios:** the app recognizes the DC/DS family from its complete USB identity plus a JETI name/descriptor, and offers a **JETI USB Mode 2** profile with absolute throttle. This starter uses the four axes supplied by JETI and leaves radio buttons unassigned. Existing saved profiles keep their calibration and assignments. In Profile, explicitly choose the **JETI Mode 2** preset or use **Use safe radio actions in draft** to remove inherited gamepad assignments from the draft, then Save. Cancel keeps the previous setup. A short family name identifies the radio; details/tooltips retain the backend name. Missing or contradictory identity data requires explicit configuration. Software support does not establish full model/firmware compatibility; see the [JETI evidence and remaining qualification](plans/jeti-support.md).

In Extra channels, choose **Switch positions** and two or three positions. Capture the actual Up, Middle (when installed) and Down buttons from the selected radio, or enter their observed indices. Add an optional physical name such as `Sa`; those configured positions then appear by name instead of gamepad glyphs. Changing a position to another button in the same group swaps them. Channels serving the same vehicle cannot share a group member; one airplane AUX and one quad AUX may use the same physical switch. No Sa–Sj button map is assumed automatically.

A switch produces a maintained request, including a half-travel middle detent, rather than repeatedly toggling an action. After saving, pause/focus recovery or reconnection, deliberately return it to its zero/OFF position before using it; if already OFF, move away and back. Invert reverses the zero/full endpoints. Invalid or contradictory switch states disable that request until fresh OFF evidence is received. This equipment arming is separate from the radio's fresh low-throttle gate and explicit Continue.

Recognized gamepads with standard mapped axes become ready on the first valid live sample. There is no stick-wiggling, centering, button-release or timed arming step. Select **Continue** to resume an ordinary pause; moving a stick in Pause does not disable it. **Restart flight** resets the airplane and resumes immediately when controls are ready. An already armed radio retains its low-throttle readiness under the same device/profile. Return the flight sticks to centre before starting or continuing, especially after using them in menus. Pause freezes incremental throttle and shows the value that Continue will use; a held throttle stick changes it only after resuming. Runway rate throttle starts at idle; airborne rate throttle uses the scenario power. Absolute-trigger throttle follows the current trigger value. Raw/nonstandard layouts still need configured channels and fresh input evidence. Radios retain their low-throttle arming requirement when selecting, reconnecting or recovering focus. Disconnects, uncertain continuity after suspension and profile changes pause and require explicit recovery; select **Keyboard** to return to keyboard flight.

Default buttons: **A/Cross** accept, **B/Circle** back, **Menu/Options** pause, **Y/Triangle** camera, right-stick click reset view, **X/Square** overlays, D-pad trims during flight, and held LB/L1 throttle cut for fixed-wing flight. D-pad/left stick navigate menus. Remaps are profile-specific. Ground driving keeps left-stick steering, RT drive, LT brake and B+RT reverse.

**Automatic aircraft controls:** on gamepad profiles, **A/Cross** cycles available flaps, **B/Circle** toggles retractable gear and **RB/R1** toggles available smoke. The P-51D and Vantage Jet receive flap and gear bindings; supported Stik, P-51D and stock Vantage Jet configurations receive the smoke binding. Automatic assignments use only free flight buttons, preserve explicit remaps and cleared actions, and yield to existing AUX assignments. A/Cross and B/Circle still mean Accept and Back in menus; release them before pressing again in flight. The Control guide shows this aircraft's equipment, actual binding, gear movement and smoke output. Unknown joysticks and RC radios keep their configured buttons; use **Remap** for their actual layout.

**Restart from the controller:** **View/Back** on Xbox or **Share/Create** on PlayStation restarts the selected flight, including from the accident report. Airplanes resume immediately when controls are ready; unready or unavailable controls keep Pause open for recovery. Helicopters retain explicit **Continue**. The flight controller owns this command even when another pad navigates menus. In Controller settings → Buttons → Flight, remap **Restart flight** to a button or an unused radio/joystick axis, then **Save**. An axis fires once when it crosses its threshold; return it toward OFF before restarting again. Settings/calibration cannot queue a restart from a held control. While an ordinary menu is open, use Pause's **Restart flight** action.

**Learn an axis switch:** for a radio or raw joystick flight shortcut (including Pause), choose **Learn axis** beside the action. A radio can also use a learned axis for its verified menu Accept or Back. Hold the chosen switch at OFF and confirm; hold ON until prompted, then return OFF. Reduced, reversed and offset ranges use those measured endpoints. Keep other switches and flight sticks still. Cancel, lost focus, disconnect or invalid samples preserve the previous binding. Save commits the draft. After Save, move the switch away from OFF and back to OFF to rearm the new assignment before use. Existing raw-axis remaps remain valid. Learned menu switches use the verified radio adapter; they do not become generic native GUI navigation axes.

**Assign by moving or pressing:** in Flight axes, **Detect** beside a channel asks you to move that stick fully in one direction and hold it; the axis that moves furthest wins, two moving axes or a still stick are rejected, and an opposite movement sets Invert. Axis numbers stay under **Advanced**. In Extra channels, **Move the control** measures OFF and ON by moving the switch or knob. **Remap**, **Detect** and **Move the control** show a capture panel with a countdown; Esc or Back cancels, except that the capturing controller’s own Back is ignored during **Confirm OFF**; use Esc or the panel’s Cancel there. If the control is already used, choose **Swap** (the other action takes your previous control), **Replace** (the other action becomes unassigned; never for Back or Pause) or **Cancel**. **Find control** shows which action a pressed control performs. **Reset** restores the shown category or all actions to their defaults in the draft. The keyboard map is shown read-only; keyboard keys cannot be remapped yet.

**Additional controls:** the action list also offers previous/direct pilot/chase/orbit cameras, zoom, auto zoom and lights. These remain unbound until assigned. Use **Clear** to free an existing assignment, then **Remap**, release the captured control and **Save**; Back and Pause must remain assigned. Disconnecting or changing the flight device cancels its pending capture. Primary flight axes cannot also trigger flight actions. The [helicopter defaults](HELICOPTER.md#historical-playable-reference-start-and-controls) assign arm, rotor hold, curve and trainer controls automatically, with the same saved remapping. [Cars](../research/rc-monster-truck/README.md#drive-and-experiment) use their own fixed driving scheme.

The **Extra channels** section maps smoke, flap requests and gear requests independently to an axis or a button. An axis uses calibrated OFF/ON endpoints; buttons can be maintained or toggle on each press. Available input slots are axes 0–9 and buttons 0–127, subject to what the device/backend actually exposes. Assign either an AUX source or semantic buttons to a function, not both. AUX channels serving the same vehicle cannot share a source, and no AUX may reuse a primary flight axis. One airplane AUX and one quad AUX may share a physical control. After selection, pause/focus recovery or profile changes, return an AUX axis to OFF or release its button before use. Paused input cannot queue an AUX toggle. Vantage Jet flap positions are 0° retracted, 20° takeoff and 50° landing; **F** advances and **Shift+F** moves back. The radio AUX axis can request any intermediate position.

For the experimental FPV quad, Extra channels adds **Arm (FPV quad)** and **Flight mode (FPV quad)**. Arm follows its switch level; the flight controller still requires OFF, then a fresh ON at low throttle. A bound Flight mode switch selects Angle (OFF/first position) or Acro (ON, or the other positions of a three-position switch) and replaces the M key/RB toggle. Profiles saved earlier that arm the quad from the **Landing gear** switch keep working; Controls shows a hint to assign Arm explicitly. Gamepads keep LB arm and RB mode.

Review the effective action list after assigning AUX: an inherited flight button on the same source becomes Unbound. For a radio/joystick AUX on the inherited Pause button, Pause uses **Escape**; an explicitly remapped Pause is preserved and conflicts must be resolved before saving.

**Aircraft limits:** Vantage Jet has simulated retractable gear, including deployment, wheel contacts, drag and a retraction interlock while on its wheels. Fixed-gear aircraft cannot retract. Vantage Jet flaps move through the positions recommended in the [SebArt Avanti S 2.2m manual](https://www.sebart.it/download/AVANTI%20S%20JET%202.2m-Manual%20Intro.pdf): 0°, 20° takeoff and 50° landing. Its down-elevator mix scales with actual flap travel, to 8% of full elevator travel at 20° and 20% at 50°. The simulator shows requested and actual angle and an estimated overspeed advisory; it does not retract flaps automatically. Flap lift and drag behavior remains experimental. The P-51D also has simulated retractable taildragger gear and flaps at 0°, 15° takeoff and 45° landing, with an estimated 2.5-second flap travel time. Its aerodynamic calibration remains experimental. Other aircraft report flaps as unavailable. Stock Vantage Jet flights offer optional white tailpipe show smoke with H or smoke AUX; it follows the accepted turbine running state. This display does not simulate smoke-fluid consumption.

In current source, **Controls → Extra channels → Flaps → Flap-to-elevator compensation** selects who adds the aircraft's compensation. **Simulator** follows actual simulated flap travel and preserves the behavior of all existing profiles. Choose **Transmitter** for a radio or joystick profile whose incoming elevator channel already includes that mix, then **Save**. This suppresses only the simulator's flap compensation; trim, failures and servo travel still apply. Gamepad, keyboard and scripted maneuvers retain simulator compensation. A transmitter setting does not create a mix in the physical radio. [Control ownership evidence](research/avanti-realism/AV-17-R5/README.md).

These are source features with automated checks, not a claim that any particular controller, radio, connection or exported build has been qualified. [Implementation and remaining qualification](research/controller-support-2026-10-14/README.md#radio-menus-and-diagnostics-2026-11-09).

### Radio menu control (current source)

Radio menu control is optional. First calibrate the radio's four flight channels as described below. In **Controller settings → Buttons**, assign distinct physical inputs for **Accept**, **Back** and **Pause**; each may be a button or an unused axis switch. An axis switch cannot reuse any primary flight axis, including throttle. Then open **Devices → Verify radio menus…**, follow the movement and press/release challenge, choose **Use verified menu controls**, and **Save** controller settings. Use the keyboard, mouse or an already eligible gamepad to navigate initial setup while operating the radio controls for the challenge. A radio name or starter mapping alone does not verify its controls.

The verified adapter uses the calibrated **roll** and **pitch** controls for menu movement; throttle never navigates menus. Accept, Back and Pause use the three chosen physical controls. The proof belongs to the saved profile and its device association, flight-axis calibration and menu bindings. Changing those inputs or recalibrating can invalidate it; verify again and save. Cancel leaves the previous settings in place. A saved radio menu preference is restored on Home only for a unique eligible match, not for an ambiguous duplicate or a persisted connection ID.

On a new connection or after application focus is lost, the adapter needs fresh physical centre and OFF evidence. If the hint appears, move **roll** and **pitch** away and back to centre, and cycle **Accept**, **Back** and **Pause** to OFF. Keyboard and mouse remain available. When the same verified radio controls flight and menus, launch, Continue and automatic resumption after Restart stay paused until roll and pitch have been observed at centre on that connection, even if Continue is chosen by keyboard or mouse. Calibration and its initial verification can require keyboard, mouse or a separate gamepad; text entry and native operating-system dialogs also require their usual inputs. The car activity keeps its separate fixed driving controls; radio menu software checks do not qualify every activity or physical radio.

### Controller diagnostics (current source)

In **Controller settings → Devices**, choose **Export diagnostics…** and a new JSON filename. The report describes the current draft, running build/engine/OS, available device metadata, profile and calibration, effective actions, and input observed for the selected connection while this screen is open. Device and profile identifiers are redacted by default. A reported last raw or normalized axis value is an independently observed event, not a simultaneous or age-qualified snapshot; unseen inputs remain unknown. Physical control counts and unreported firmware or transport are not inferred. The existing [standalone input report](TOOLS.md#radio-diagnostics) remains available for a timed event capture. Neither report qualifies hardware or measures physical latency.

### Radio setup

Current source requires several stable poll samples for rest, held directions and endpoints; repeated Next presses do not supply new samples. Hold the requested position still before continuing. The assistant's selected Mode 1/2 controls the calibration diagram independently of the HUD preference. Final LOW verification requires the calibrated idle within 1%.

Recalibration names every extra control removed because its axis became a flight axis. Conflicting action bindings retain the measured calibration in the draft: explicitly clear or remap each named action before Save. If this happens in flight, Pause → Controller settings restores the retained measurements for the same connection. Saving another profile keeps them pending; explicit Cancel or Discard discards them. A connection change requires a new calibration.

For direct USB, use the transmitter's joystick/HID mode and disable RF where its manual requires it. Start with EdgeTX Classic when available: its documented layout exports eight axes and 24 buttons, but your model determines which controls reach them. Advanced is optional and unavailable on black-and-white radios with less than 1 MB flash. Reconnect after descriptor changes and calibrate the actual observed mapping; no channel order is assumed to be verified. See the [EdgeTX setup manual](https://manual.edgetx.org/bw-radios/model-select/setup) and the [controller qualification plan](plans/controller-support.md).

If a USB radio does not appear on macOS, check that the radio is powered on, the cable carries data, and the radio selected **USB Joystick (HID)** rather than storage or serial. In **System Information → USB**, look for the radio; an EdgeTX/OpenTX joystick normally uses vendor `0x1209` and product `0x4F54`. If macOS lists it but OpenRC does not, capture the [macOS radio detection report](TOOLS.md#radio-diagnostics) from the same app package. If OpenRC lists the device under a different name or as a gamepad, include that name in the report before changing its profile.

Before flying, open **Home → Radio & controls**, select the radio, and choose **Calibrate selected radio**. If it appears as an unknown joystick, **Devices → Choose radio profile** opens Profile without changing or saving the draft; choose **Radio transmitter · custom**, then return to Devices to calibrate. The wizard draws both gimbals with the requested position, lists every raw axis in a channel monitor (the moving axis is highlighted and assigned axes are named) and starts with a short EdgeTX/OpenTX and JETI checklist; the in-flight card shows the same view. Keep other sticks still. For roll, pitch and yaw, hold the requested direction and press **Next**, then follow the opposite-direction prompt and return to centre before **Next** again. The wizard rejects competing axes and incomplete returns; if an already assigned axis moves, restart and check the transmitter's USB channel mapping or mixes. At the final review, move the physical throttle to FULL and back to LOW; check that the named throttle value moves from near 0% to 100% and back. **Use calibration** becomes available after that check; then **Save** controller settings. New recognized radios require this wizard before Save. A starter may show 50% at LOW when its assumed axis or endpoints do not match the radio; that reading is not a successful calibration. The wizard changes only the draft; cancelling, losing focus or disconnecting leaves the previous draft intact. Unsaved measurements require recalibration after a connection change. A saved mapping can be explicitly reselected for the same controller after reconnecting; fresh centre and OFF evidence is still required. After saving, move throttle away from low and back to low to arm.

During a flight, a new unverified radio uses the same draft wizard before Save. For an existing verified mapping, **Pause → Radio & controls → Save controller settings and calibrate** saves the profile and applies both device selections before starting the flight wizard. Cancelling calibration keeps those accepted settings; completion saves the calibration and leaves the flight paused. **K** outside menus opens the same flight wizard using the already active settings. Devices explains the commitment before activation, and Pause reports the retained settings after cancellation. Saved profiles persist between launches; flight device selection lasts for the current app session, while an eligible saved menu preference can be restored on Home. A separately selected menu gamepad can advance/cancel either wizard with A/B. The draft wizard includes the separate final FULL-to-LOW confirmation; the existing in-flight wizard retains its low-throttle arming gate. Calibration is saved per radio; the wizard requires a connected device with a Radio profile. Unplugging pauses with idle throttle. [Software checks and native review](research/menu-investigations/UI-32/README.md#startup-and-calibration-disclosure-ui-32-r7-2026-11-08) do not certify physical hardware.

With a connected radio and show smoke available, **J** opens a separate smoke-pump assignment outside calibration: keep the control OFF, turn exactly one unused axis/button ON, then return it OFF, using Enter at each step. Buttons offer held-level or press-edge toggle. AETR axes cannot be assigned. The profile is saved per device; after assignment/reconnection, report OFF again before using smoke and rearm throttle before resuming. **H** controls the pump during unpaused flight when no radio is connected. The [smoke guide](SMOKE.md#runtime-selection-and-fleet-coverage) lists supported installations, stock and Workshop effects, and source-running requirements.

## 4. Settings and flight options

**Pause → Flight overlays** previews the layout over the paused flight. On shorter windows, open **More options** first.
The [overlay guide](plans/flight-overlays.md#presets-and-settings) owns the current presets, tabs, instruments and alert controls; these may differ from the v0.2.3 download described above.

**Settings.** Home pins Fly and utility actions. Use the navigation above the aircraft for Workshop and Practice, and open Hangar to browse RC cars. Settings (Home or Pause) covers windowed/borderless display, themed text size, opaque panels, reduced motion, language, sound, Controls and Help/About. Game and menu-cue volume preview live. Display previews revert after 15 seconds unless kept; Back discards unkept display changes, while language saves immediately. Preferences are separate from aircraft and controller profiles.

Current source adds **Settings → Graphics**: unlimited or 30/60/90/120/144/165/240 FPS,
VSync on/off and main-view MSAA off/2×/4×/8×. **Display → Window resolution** offers
720p through 4K, including 16:10 and ultrawide sizes, fitted to the available desktop.
Automatic preserves the window size at the start of a settings transaction;
borderless fullscreen uses the desktop resolution. Graphics changes preview immediately
and share the 15-second Keep/Revert recovery. New installations start at 1080p or the
native display size. The simulator chooses scene detail, antialiasing and shadows for
the active GPU. On basic graphics, Home shows where to raise the quality. Kept manual
choices survive a GPU change. Restore graphics defaults reapplies the recommendation.
VSync's effective state is displayed because the driver/compositor may override it.

**Settings → Display → Dynamic resolution** adjusts the 3D image during flight while keeping menus and instruments at the output resolution. Choose **30 FPS** to favor detail or **60 FPS** to favor smoother motion. These are targets. The separate frame rate limit in Graphics caps the frame rate. The **3D render scale** above the selector sets the maximum. **Off (fixed scale)** keeps that scale throughout flight.

On a fresh installation with recognized low-end Compatibility hardware, start with the recommended **30 FPS and 75%**. Choose **Native (100%)** for a higher ceiling if the GPU has headroom. The first change can cause a pause. If a target is unavailable, check the explanation below the selector, the frame limit, VSync and Native reconstruction. Use **Keep changes** within 15 seconds to save your choice. [Supported configurations](plans/dynamic-resolution.md#current-controllers-and-player-controls)

**Scene detail** (Automatic, Low, Medium, High, Extreme) sets trees, props and model detail
from the next flight. With **Tree detail Full** in ordinary Club field views, Low and Medium draw field trees as cards with fewer props and simpler
parked-model engines, High
draws the trees in front of the pilot in 3D, and Extreme every nearby field tree. Automatic
(default) picks Low through Extreme from your GPU at each launch; its tooltip names the GPU. Tree
and scenery collision are the same at every level; collidable props remain visible. In multirotor flight,
nearby trees gain detail as you approach. The separate **Tree detail Off** choice hides trees without removing their obstacles.
High and Extreme also add field-textured walking-path edges. This ground effect can be
disabled independently with the [launch override](../tools/ground/README.md#l9b-r3-field-textured-path-shoulders).
[Presets and measured cost](research/visual-quality-implementation/VQ-06b-scene-detail/README.md).
**Birds** (Off, Few, Normal, Many) sets how many birds fly over the field: vultures and storks circling together,
kites, swallows and evening swifts, chosen by sunlight and cloud cover. Normal follows Scene detail, Few
halves it, Many keeps full flocks at every level and Off sends them all away. The change applies at once, also from
the Pause menu: in flight the birds fly off or arrive over a minute or two. [Birds plan](plans/birds-sky-life.md).
**Settings → Display → RC circuit** selects a physical dirt circuit for the next airplane flight.
Automatic leaves it off on every GPU and detail level; On includes its terrain and obstacles.
Workshop's separate preview images do not use the main-view MSAA setting.

**Graphics → Shadows** adds quality, technique, aircraft cue, distance and softness controls.
Changes preview live; **Keep changes** saves them, while **Revert** or Close restores the saved choices.
**Restore shadow defaults** affects only these controls. Current quality and Automatic technique preserve
the existing renderer behavior. Native is an experimental comparison with a bounded set of nearby opaque
casters; some people, foliage and other objects do not cast shadows in this mode. Projected uses the existing
flat-ground silhouettes; Off disables these direct-shadow routes. Ambient occlusion and cloud shading are separate.
Native suppresses the projected aircraft cue. **V** still cycles the flight-local cue; changing the saved cue
applies that choice again. Distance limits are 100/300/600 m, with shorter limits in close activities. Hard also
disables High's solar penumbra. These options change presentation only, and higher quality is not a performance
recommendation. [Implementation and remaining qualification](research/visual-quality-implementation/VQ-04b/S01-S03-2026-10-31/README.md).

**Settings → Camera** sets the **First view** of flights from Home (pilot, chase, fly-by, orbit or FPV when available), the **Pilot field of view**
(30–70°, default 50°; about 30° shows the model at its real size on a 24–27-inch screen at arm's length), **Auto zoom**,
**Chase distance**, **Orbit sensitivity** and **Invert orbit up/down**. Changes apply at once, also from Pause; first view
waits for the next flight, and auto zoom and chase distance apply only when they change, so a view or zoom chosen in
flight with the keys stays. Command-line flights keep `--view` and `--autozoom`. Three pilot-view aids are off until
you try them: **Auto zoom** offers *Keeps looming* (the model still shrinks as it flies away) and *Gentle* beside the
default *Constant size*; **Keep the horizon in view** tilts the view down so the ground stays visible under a high
model; **Smooth overhead passes** stops the picture flipping when the model passes overhead (both share the **Pilot view
aids** picker); **Magnifier** adds a small window at the top that shows the model up close in the pilot view (Auto shows it
when the model gets small). [Camera plan](plans/camera-views.md).

In every stock airplane, press **3** for the nose camera. Hold the right mouse button and drag to look up, down or sideways. Press **Backspace** to recenter the gimbal or **1** to return to pilot view.

From Home, **Graphics → Try High (restart)** starts a temporary experimental
Forward+ mode with ambient occlusion, soft sun shadows and sky reflections. Keep
display changes first. **Restart in Standard**, or close and launch normally, to
return to Standard. The restart action is unavailable during a flight or Workshop
session. [Trial scope, launch options and verified hardware](../tools/graphics/README.md).

**Pause → More options** groups Workshop, Statistics and next-flight settings when available. On shorter windows it also holds Radio appearance, Rates, Flight overlays and Review active alerts. Returning from Settings keeps the flight paused. Large text uses scrolling with focus following the selected action. The interactive UI scales automatically through native 4K without lowering 3D resolution. [Verification and remaining qualification](research/menu-investigations/UI-22-26-R1/README.md).

**Aircraft Workshop (Workbench).** Open it from Home or **Pause → More options** to create experimental local builds, save revisions and test them from an airborne start. Adjustments depend on the aircraft's supported capabilities. [Workflow, current limits and development plan](AIRCRAFT-WORKSHOP.md).

Fresh Home preferences select Club field, **Normal** wind (a light headwind from the left with gusts and turbulence), **Evening (time passing)**, scenery, birds, engine shadows and the live diagnostic marker. Saved choices take precedence. **Quick Flight** (`--quick-flight`) defaults to the Club field runway; add `--start=airborne` for airborne practice or `--landscape=green_paradise` for the flat grass landscape with an airborne start. Direct command-line flights ignore saved settings and use calm/reference weather and fixed daylight. Traces and captures retain their airborne reference start unless `--quick-flight` or `--start` is supplied.

**Flight overlays.** Home flights show data (speed, height, vertical speed, throttle, distance and time), transmitter sticks/trims, brief warnings, local wind and a **Control guide**. The guide opens by default with keyboard shortcuts or the selected controller's axes, remapped buttons and AUX assignments. Close overlays with ×. Choose units in **Pause → Flight overlays**. **F2** cycles presets and **F3** toggles the developer panels. Choices save under `[hud]` in `settings.cfg`. Direct command-line flights keep legacy text unless `--hud=overlays`. [Plan](plans/flight-overlays.md).

**Transmitter appearance.** Open **Pause → Radio appearance** to choose a JETI, RadioMaster or RadioLink model and stick Mode 1 or 2. **Screen page** switches between control positions, flight readings and aircraft power or fuel. **Test motion** previews gimbal travel and available lights. With reduced motion, use **Next position** to step through the preview. Back returns to Pause. Your controller assignment and calibration are independent of this selection. [Six models and their displays](plans/transmitter-faceplates.md)

**Player instruments.** Pause → Flight overlays → **Use player layout** enables four instruments: airspeed with recent trend, flight maximum and ground speed; height above terrain with climb/sink, pilot distance and flight time; battery estimate or finite fuel remaining; and wind speed, direction **from** which it blows (north up), and vertical air. The maximum uses 10 Hz samples and resets with the flight. Energy shows unavailable when the aircraft has no supported finite-energy reading. Drag each title to move it; × closes it. Individual switches reopen instruments, **Lock widget positions** prevents dragging, and **Reset widget positions** restores the four corners. Positions and visibility persist across launches; saved positions adapt to the viewport. Existing Pilot layouts remain unchanged.

Select **All instruments** to add **Fuel tank**, **Trims** and **Engine**, or enable them individually. Fuel shows accepted remaining percentage, mL and fuel mass in grams, with reserve warnings (including estimated reserves). Trims show signed aileron, elevator and rudder offsets as percentages of full travel, not degrees. Engine shows RPM, the simulation throttle command, and the aircraft's flight load in g. Unsupported readings remain unavailable. **Size** offers Small/Normal/Large; **Background** adjusts only the panel, preserving text opacity; **Compact instruments** reduces spacing and hides supplementary graphs while keeping values, warnings and trim bars. These choices save with the layout. At 720p, prefer compact instruments when showing all seven; arbitrary dragged layouts may overlap.

**Classic cockpit.** Select this preset in Flight overlays, or **Use cockpit layout**, for five optional round instruments: true airspeed, artificial horizon, altimeter, true heading and vertical speed. Individual switches allow mixing them with modern widgets. Drag the headers, close with ×, or use the shared size, background and position-lock options. Compact mode keeps the dials and numerical readout visible. The default 1080p layout raises the central horizon above bottom-centre notices. On narrow windows, show fewer dials or reposition them; custom layouts may overlap.

The horizon shows pitch and bank, including inverted flight. The altimeter reads height above the simulation datum, with a separate AGL readout; its long and short hands indicate hundreds and thousands of the selected unit. This is not a pressure altimeter. TAS is true airspeed, heading is true rather than magnetic, and the vario shows instantaneous vertical speed. A clipped needle is marked **Scale exceeded**, while its numerical value remains available. Missing telemetry suppresses the needle/horizon instead of implying zero.

When positions are unlocked, double-click a player widget's header to restore only that widget to its default position.
Hover an instrument's switch for its measurement description and missing-data behavior; the switch also reopens a closed widget.

**RC navigation.** In the Flight tools section, choose **Use RC navigation layout**, or enable its three widgets
individually. Pilot radar shows horizontal distance and aircraft position relative to the pilot, north up, with an
automatic range and recent position trail. Its centre is the pilot, not a recorded launch point. Wind & drift shows
ground track minus nose heading (positive to the right), plus heading-relative head/tailwind and wind blowing to
the left/right. Track is unavailable below 1 m/s. Cruise efficiency shows sampled electrical consumption per
ground distance in Wh/km or Wh/mi, power and a trend. It needs finite battery telemetry and at least two seconds
at 3 m/s or faster, using up to the last ten seconds. It measures consumption, not remaining range or return-home
reserve. Slow flight, missing readings, long sampling gaps and flight resets clear the estimate. Closing this
widget stops its sampling; reopening starts a fresh window. All three support dragging, ×, saved positions,
locking and shared size/background controls. Compact mode retains their navigation diagrams.

**Training instruments.** The Flight tools tab also offers **Use training layout** and three individual switches.
Maneuver meter shows signed body-axis load factor, bank, angle of attack, and sampled minimum/maximum load.
Its -4…+8 g arc clips with a **Scale exceeded** message while preserving the numerical value; it is not a
structural-limit warning. Glide monitor shows instantaneous vertical speed and a recent history. Its ground
glide ratio is horizontal ground speed divided by sink, shown only at >=3 m/s, <=5% throttle, <=20° bank and
more than 0.2 m/s descent. This is wind-dependent and is not aerodynamic L/D or an energy-compensated vario.
Flight summary shows simulation time since reset (including ground time), sampled maximum airspeed/AGL,
integrated ground-track distance and load extrema. Asterisked distance excludes missing or long sampling
intervals. Statistics continue while the widgets are closed and clear on flight reset. All three share the existing
drag, ×, lock, saved placement and appearance controls; compact mode keeps diagrams visible.

**Battery (experimental).** Turbo Lumber Evolution, Ugly Stick · Electric 6S and MoonRunner X99 start with a finite pack by default. Voltage sags under load and recovers at idle. If low cell voltage triggers **LVC · land now**, the speed controller limits the motor command. The overlay shows pack and cell voltage, current, power, temperature, mAh used and an estimate of the percentage remaining. To fly without depletion, select **More flight details → Battery → Ideal** on Home or add `--battery=ideal` to a direct launch. [Battery guide](plans/battery-realism.md#2-current-delivery)

**Weather** sets uniform wind, repeating gusts, seeded turbulence, field elevation, temperature, QNH and humidity. Apply validates and saves; Cancel/Esc keeps the prior settings. Wind direction is where it comes from; positive vertical gusts point up. Restart repeats the forcing. These are practice conditions, not measured club weather. [Wind](WIND-ATMOSPHERE-REFERENCE.md) · [Atmosphere](WIND-ATMOSPHERE-REFERENCE.md#atmosphere).

**Time of day** selects day/dawn/dusk/night or an evening that advances at 20× simulation time. Open **Pause → Time of day & sky**. When the Time of day tab is available, set the date, time, UTC offset and location, then choose **Apply**. When the first tab says **Field lighting**, the clock is set at launch. You can adjust lights and sky while paused. To change the clock, choose **End flight and choose time on Home**, select a preset, then **Fly**. The dialog explains which changes will carry over. Visual time does not affect weather or flight physics. Stars, moonlight and experimental aircraft lights support night practice; Club field also has field lamps and a campfire. Readability needs pilot testing. [Lighting](TIME-OF-DAY-PLAN.md).

Flight includes per-wheel spin/contact and approximate tree/prop collision proxies. Home and direct flights retain crash aftermath until **R** or Pause → Restart; `--crash-effects=off` restores timed recovery. Light wingtip, tail or belly touches continue the flight; hard impacts end it (`--soft-contacts=off` makes any airframe touch a crash). Scripted/capture routes keep their technical policy. Flyable structural damage is unimplemented; collision accuracy and takeoff/landing calibration remain open. [Ground model](research/ground-physics/GP-05/README.md) · [Crash scope](CRASH-DAMAGE-PLAN.md).

**Updates.** Exported builds check GitHub once a day while Home is open, sending the app version and OS name. A newer release shows a card with this system's download size; **Download** opens the release page, **Later** hides it until the next launch and **Skip this version** silences that version. Updates are manual: replace the extracted app folder; user settings and calibration remain. **Settings → Interface** turns automatic checks off, picks **Stable releases** or **Preview releases** (test versions; the default follows the installed build) and offers **Check now** with the last result. The same choices are `check` and `channel` under `[updates]` in `settings.cfg` (`%APPDATA%\Godot\app_userdata\OpenRC Simulator\` on Windows, `~/Library/Application Support/Godot/app_userdata/OpenRC Simulator/` on macOS, or `~/.local/share/godot/app_userdata/OpenRC Simulator/` on Linux). Source-tree builds do not check.

**Network use, telemetry and local data.** Update checks contact GitHub. An eligible release can also ask after the intro to share technical telemetry: performance summaries, broad hardware categories and built-in vehicle use. **Enable telemetry and continue** grants permission. **Continue without telemetry** or Esc keeps it off. In **Settings → Interface**, use **Share technical telemetry** to change the choice, **See exactly what we send** to inspect pending data, and **Privacy notice** to find the operator, contact and retention terms. Automatic telemetry excludes saved flight history, control inputs, files, raw logs and graphics calibration reports. [Consent and player controls](plans/telemetry/consent.md) · [Data and retention](plans/telemetry/data-contract.md)

The Extra, P-51, Vantage Jet and Turbo Lumber Evolution remain experimental. Vantage Jet starts with gear down on the runway; its optional airborne start uses gear and flaps up. Turbo Lumber Evolution uses fixed landing gear, flaps up and assists off. Its motor losses and borrowed propeller map still need matched hardware measurements. Synthetic electric development fixtures remain separate from the catalog.

## 5. Measure frame times (for the landscape work)

Run from the extracted application's folder:

- PowerShell: `& '.\OpenRC Simulator.exe' -- --frametimes=frametimes.json --t=20`
- Linux: `./openrc-simulator.x86_64 -- --frametimes=frametimes.json --t=20`
- macOS: `"OpenRC Simulator.app/Contents/MacOS/OpenRC Simulator" -- --frametimes=frametimes.json --t=20`

The app warms up for one second, records 20 seconds, writes the report and exits. Add `--disable-vsync` before `--` to measure beyond the display refresh cap. Include hardware, resolution and build identity when sharing results.

## 6. Tell us

Report build, aircraft, controller, operating system, maneuver, commanded input and expected/observed response. Identify any real RC model used for comparison. A **T** trace helps reproduce handling; visibility feedback benefits from distance, screenshot, resolution and auto-zoom state. [Pilot feedback](https://github.com/bultodepapas/OpenRCsimulator/issues/new?template=pilot_feedback.md).

## 7. Record a controller diagnostic (F1)

Replace the frame-time option above with `--input-report=input-report.json --t=20`. Move each stick through its full range. This standalone diagnostic writes a report and exits without starting flight or changing settings/calibration. The output folder must exist. With no output path, `--input-report` prints JSON; the default duration is 10 seconds.

The current source report records observed controllers, reconnects, axes/ranges, bounded button transitions and advertised capabilities. Press and release the buttons as well as moving the sticks. Unseen controls remain unknown. Event spacing measures Godot callbacks, not USB timing or stick-to-screen latency. Include firmware and USB/Bluetooth mode separately. [Diagnostic contract](TOOLS.md#radio-diagnostics).

## 8. Film stick-to-screen latency (F6a)

Home flights leave the camera marker off by default. Enable it in Pause → Flight overlays → **Latency camera marker**. Its × closes it and saves that choice, including across pauses and later flights. Existing saved choices are preserved. Hidden markers stop sampling.

Use `-- --latency-patch` for a direct flight with a raw-input marker: axis 0 below zero is black, at/above zero is white; gray means inactive (pause, calibration, crash or disconnection). `--latency-axis=0..9` and `--latency-threshold=0.5` can select another crossing.

A centred axis at exactly zero is white with the default threshold. A steady white square is a threshold state, not a latency value or an error. Move the selected raw axis across the threshold to produce a black/white transition.

Film stick and screen together at 240 fps and use the [F6 protocol](research/radio-input/F6a/README.md#owner-camera-protocol-f6-still-pending). The marker does not calculate latency; physical acceptance remains open.
