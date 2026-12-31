OpenRC Simulator VR | Windows pilot trial
Highly experimental. Headset behavior is unverified. Stop if uncomfortable.

Extract the entire ZIP to a new writable local folder. Keep the files
together. No installation or other edition of OpenRC is required.
Use a standard Windows account and quit one session before starting
another. Setup, headset flight and simulated VR share calibration and
settings in %APPDATA%\OpenRC Simulator VR. The launchers disable telemetry.
To check the files without starting the game, open Command Prompt in
the extracted folder and run "VR Setup.cmd" check.

1. Connect only the transmitter you intend to fly with. Double-click
   VR Setup.cmd. In Controls, select and calibrate the transmitter.
   Verify it in a desktop flight, then quit. For keyboard flight,
   disconnect all flight devices.
2. Connect the headset and start its PC software. The first target is
   Windows 11 x64, Quest 3 over wired Meta Horizon Link and the Meta PC
   OpenXR runtime. The launcher uses the active runtime without changing it.
3. Double-click Experimental VR.cmd to start headset flight and save a
   numbered trial log. OpenRC Simulator VR.exe also starts VR. Keep the game
   window focused. Face forward and wait for tracking. Verify the selected
   controller on the panel each time you launch.
   Check both eyes, scale, sound and menu access before taking off.
4. Lower throttle and center the sticks. Use Up and Down to select Start
   flight, then Enter. The Ugly Stik starts on the Club Field runway.
   W adds throttle, Down pulls back and Right banks right. The optional
   spotting inset hides itself when the plane approaches it in either eye.
   Esc pauses. While paused, End brings the menu into view without moving
   the station. Recenter in Stage space or use system recenter in Local.
   Restart flight returns to the runway. Choose Quit to close.

Recovery
Restore focus and tracking, give fresh input and choose Resume. For a
disconnect, reconnect the original radio, select Reconnect controller,
lower throttle and center the sticks before Resume. If the menu is
unreachable or startup fails, remove the headset, close OpenRC on the PC
and double-click VR Setup.cmd. Setup works without a headset. If a log
folder error appears, extract the ZIP into a new writable folder.

Pilot notes
Print PILOT-CARD.md or fill in a copy with a text editor. No Python is
needed. Use a fresh card for each launch. Copy the source commit from
BUILD.json into the build identity field.

Experimental VR.cmd writes a new numbered log in pilot-profile beside
the executable. Direct launches skip this numbered log. Keep raw logs
private. To fill in logged observations automatically with Python 3,
open Command Prompt in the extracted folder after quitting. Use the
matching log number and a new output name for each run.

    python pilot_trial.py pilot-profile\pilot-1.log --out trial-1.md

Record the build, headset, radio, timing and any failures. Compare direction
and bank recognition at 50, 100 and 200 m with desktop flight. Note comfort
and whether you would fly again. Repeat from a cold launch if comfortable.
Review the card before sharing. Omit personal details and device IDs.
Report the exact headset, runtime and PC connection, including SteamVR
or other PC OpenXR setups. Each combination needs a separate trial.
https://github.com/bultodepapas/OpenRCsimulator/issues
