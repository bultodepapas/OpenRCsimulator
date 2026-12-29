OpenRC Simulator | Private Windows pilot trial
Highly experimental. Headset behavior is unverified. Stop if uncomfortable.

Extract the entire ZIP to a new writable local folder. Keep the files
together. Use the two command files as a standard user. Quit one session
before starting another. Both launchers use pilot-profile in this folder
for settings and disable product telemetry.
To check the launch files without starting the game, open Command Prompt
in the extracted folder and run Desktop.cmd check.

1. Double-click Desktop.cmd. In Controls, select and calibrate the PC
   transmitter. Verify the controls in a desktop flight, then quit.
2. Connect the headset and start its PC software. The first target is
   Windows 11 x64, Quest 3 over wired Meta Horizon Link and the Meta PC
   OpenXR runtime. The launcher uses the active runtime without changing it.
3. Double-click Experimental VR.cmd. Keep the OpenRC window focused. Face
   forward and wait for tracking. Verify the transmitter on the panel.
   Check both eyes, scale, sound and menu access before taking off.
4. Lower throttle and center the sticks. Use Up and Down to select Start
   flight, then Enter. The Ugly Stik starts on the Club Field runway.
   Esc pauses. Recenter in Stage space or use system recenter in Local.
   Restart flight returns to the runway. Choose Quit to close.

Recovery
Restore focus and tracking, give fresh input and choose Resume. For a
disconnect, reconnect the original radio, select Reconnect controller,
lower throttle and center the sticks before Resume. If the menu is
unreachable or startup fails, remove the headset, close OpenRC on the PC
and double-click Desktop.cmd. Desktop requires no headset. If the profile
cannot be opened, keep it for your records and extract a fresh copy.

Pilot notes
Print PILOT-CARD.md or fill in a copy with a text editor. No Python is
needed. Use a fresh card for each launch. Copy the source commit from
BUILD.json into the build identity field.

Each VR launch uses a new numbered log in pilot-profile. Keep raw logs
private. To fill in logged observations automatically with Python 3,
open Command Prompt in the extracted folder after quitting. Use the
matching log number and a new output name for each run.

    python pilot_trial.py pilot-profile\pilot-1.log --out trial-1.md

Record the build, headset, radio, timing and any failures. Compare direction
and bank recognition at 50, 100 and 200 m with desktop flight. Note comfort
and whether you would fly again. Repeat from a cold launch if comfortable.
Review the card before sharing. Omit personal details and device IDs.
