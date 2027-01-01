OpenRC Simulator VR | Linux x86-64 pilot trial
Highly experimental. Headset behavior is unverified. Stop if uncomfortable.

This unsigned debug build includes readable scripts. It uses Vulkan and an
existing PC OpenXR runtime. It does not install a runtime or change its
selection. A headset running Android cannot launch this package directly.

1. Extract the ZIP to a new local folder. Keep the files together. Open a
   terminal there as a regular user. If the extractor lost permissions, run
   chmod +x openrc-vr.sh openrc-simulator-vr.x86_64
   Run ./openrc-vr.sh check to check for the game and library.
2. Connect only the transmitter you want to fly with. Run ./openrc-vr.sh setup
   without a headset. Select and calibrate it under Controls, verify in a
   desktop flight and quit. Disconnect flight devices for keyboard flight.
3. Start the headset's OpenXR runtime. Run ./openrc-vr.sh and keep the game
   window focused. Face forward. Wait for tracking and check the controller
   on the panel. Check both eyes, scale, sound and menu access before launch.
4. Lower throttle and center the sticks. Use Up and Down to highlight Start
   flight and Enter to select. The Ugly Stik starts on the Club Field runway.
   W adds throttle, Down pulls back and Right banks right. Esc pauses.
   The optional spotting inset can hide itself when the plane approaches it.
5. While paused, End brings the menu into view without moving the station.
   In Stage, select Recenter to return to the pilot station. In Local, use
   system recenter. After an interruption restore tracking and window focus,
   provide fresh input and select Resume. After a disconnect, reconnect the
   same radio and select Reconnect controller. Lower throttle and center
   sticks before resuming. Restart flight returns to the runway. Quit exits.

If startup fails or the panel is unreachable, remove the headset, close the
game and return to ./openrc-vr.sh setup. The VR profile is separate from
desktop OpenRC, under $XDG_DATA_HOME/OpenRC Simulator VR (normally
~/.local/share/OpenRC Simulator VR). Each launcher flight prints its log path.

Fill in a fresh copy of PILOT-CARD.md for each launch. Use BUILD.json for
the commit. To fill in limited observations offline with Python 3.9+, run
python3 pilot_trial.py "/path/to/pilot.log" --out trial-1.md

Include the headset model, PC connection, runtime, controls and first problem.
If comfortable, repeat from a cold launch. Review the card before posting to
https://github.com/bultodepapas/OpenRCsimulator/issues
Keep raw logs, personal details, file paths and device IDs private.
