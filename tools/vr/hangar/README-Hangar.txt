OpenRC Simulator VR | XR Hangar 02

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
Use Ctrl+Page Down to shrink the screen or Ctrl+Page Up to enlarge it.
The four sizes last for this session. Start with the whole panel in view.

Use the mouse or keyboard. Press Ctrl+G to point with your head instead of
moving the mouse. Look at a button, then use the left mouse button to
select. Use the wheel to scroll. Press Ctrl+G again to return to the mouse.
Use a keyboard for text and the desktop for external file or OS dialogs.

Optional XR controller trial
----------------------------
The default setup leaves XR controller profiles off. To try them, close
the game. In a separate Pilot 01 + Hangar 02 copy, replace only Hangar's
override.cfg beside the executable with controllers/override.cfg. This
affects every launch in that folder. Restore the original Hangar override
from this ZIP to switch back. The optional mode replaces Ctrl+G. On Linux
the pinned engine reported three leaked interaction profile resources at
process exit with this map. Physical controller behavior is unverified.

Use either XR controller. Look at a button, lightly pull the trigger
to see the pointer, then squeeze and release to select. Move the stick up or down to scroll, left or right to resize.
Return to neutral before switching hands or changing size again.
A switches views or recalls the menu. B goes back or pauses. On the left
Touch or PICO 4 controller use X and Y instead. Index uses A and B on both
hands. These experimental bindings do not fly the model.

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

The original shortcuts still select the original modes. For an unmodified
pilot trial use a fresh Pilot 01 folder. To disable the add-on, close the
game and move this add-on's override.cfg outside the game folder. Settings are shared
with Pilot 01. No system OpenXR settings or desktop installation are changed.
