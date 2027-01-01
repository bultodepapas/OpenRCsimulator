OpenRC Simulator VR | XR Hangar 01

Highly experimental. Headset behavior is unverified. Stop if uncomfortable.
Use the separate XR Pilot 01 PC edition from
https://github.com/bultodepapas/OpenRCsimulator/releases/tag/xr-pilot-01

1. Extract XR Pilot 01 into a fresh writable folder. Extract this entire
   add-on beside its executable. Do not replace an existing override.cfg.
   Keep app_state beside the executable. Keep the original license files.
2. For a radio, calibrate with VR Setup.cmd or ./openrc-vr.sh setup.
   Check that the intended device is selected before flying. The keyboard
   and mouse also work. Leave other controllers disconnected.
3. On Windows run VR Hangar.cmd as a standard user. Without a headset,
   extract the Pilot 01 Windows simulator add-on here too, then run
   Simulated Hangar.cmd. Right-drag looks around. Home resets the pose.
   On Linux run ./openrc-vr-hangar.sh with an active OpenXR runtime.
   Restore executable permissions if needed with
   chmod +x openrc-vr*.sh openrc-simulator-vr.x86_64

Start seated, facing ahead. Keep the OpenRC window focused. The Home screen
stays in place as you look around. Ctrl+End brings it in front of you.
Use the mouse or keyboard to navigate. On a compatible right XR controller,
look at a button, lightly pull the trigger to see the pointer, then squeeze
and release to select. Scroll with the stick. B sends Esc. A recalls the
menu or switches views. These experimental bindings do not fly the model.
Use a keyboard for text and the desktop for any external file or OS dialogs.

Use the arrows or catalog to choose a model. Click Landscape to cycle fields.
Choose Fly. The simulator's normal restrictions apply. Preview aircraft
cannot fly. Use Club field or Green paradise for cars and the FPV quad.
Boats use the Club lake. Space arms the boat, W accelerates, A/D steer,
P pauses and Esc returns home. See Help for the selected vehicle.

Every normal camera and dashboard is available on the virtual screen.
While playing, F12 switches between that screen and a fixed stereo station
for planes, helicopters, the FPV quad, cars and boats. Open a menu or pause
to return to the screen. Press F12 again after resuming. Use the screen for
FPV, chase, photographic sites and vehicle instruments. The station has
no automatic zoom or spotting inset. Audio follows the normal game camera.

If tracking or focus drops, restore both and check neutral controls before
continuing. Report the headset, runtime, connection, controls, model, field,
view, exact steps and what each eye showed. No hardware or comfort result
is implied. The first load may stall while resources and shaders are built.

The original shortcuts still select the original modes. This add-on sets
the OpenXR action map for this copy. For an unmodified pilot trial use
a fresh Pilot 01 folder. To disable the add-on, close the game and move
this add-on's override.cfg outside the game folder. Settings are shared
with Pilot 01. No system OpenXR settings or desktop installation are changed.
