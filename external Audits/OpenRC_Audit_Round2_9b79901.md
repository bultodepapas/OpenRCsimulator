# OpenRC Simulator | Second code audit and release priorities

**12 December 2026** · [bultodepapas/OpenRCsimulator at 9b799013e0f00c6990315db069e6df25b2936f14](https://github.com/bultodepapas/OpenRCsimulator/tree/9b799013e0f00c6990315db069e6df25b2936f14)

Source links point to the version tested. Run logs, probes and experimental patches are in OpenRC_Evidence_Round2_9b79901.zip.

## 01. Release decision

**Fix control recovery first. In two different aircraft, the simulator could advance while the pilot’s selected controller was unavailable. A pilot could reasonably blame the aircraft for ignoring the transmitter.**

The helicopter rejected an incompatible profile and explained why. Continue still started the flight. In a fixed-wing flight, a live input fault stopped the simulation correctly until F5 reset the aircraft and let the keyboard steer it. Both paths bypassed an explicit choice of controls.

| Priority | What the pilot experiences | What engineering can verify |
| --- | --- | --- |
| 1 · Controls | A rejected device can leave the pilot with a different input source. | Both trial guards held tick zero. Selecting a compatible profile restored roll after explicit Continue. |
| 2 · Aircraft and progress | Changing axes after reopening can alter a saved model’s size. A retried FPV save can lose a personal best. | The same axis change produced 1.20 m and 1.80 m. A 60 s race survived as a file while its record went missing. |
| 3 · Responsiveness | A long flight history can delay the Home cards. An unused ambience generator can hold up immediate teardown. | At 5,000 records the median uncached refresh fell from 448 ms to 276 ms in a trial. Both are too slow for an interactive menu. |

### What to ship next

Keep one playable goal for the next feature. A pilot should fly the trainer, land, see one useful correction and try again with the same controls, model and field. Fix the paths that invalidate that lesson first.

> First add both input failures to the automated test suite. Then make every start, resume and reload enforce the same condition for control readiness.

12 December 2026  /  GitHub main at 9b79901. Three independent reviewers and a second pass through the executable paths. Measurements use a Linux headless build. The repository is unchanged.

**Source code**

- [app/sim/helicopter_flight_session.gd:980-984](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/helicopter_flight_session.gd#L980-L984)
- [app/sim/flight_session.gd:1267-1280](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/flight_session.gd#L1267-L1280)
- [app/ui/aircraft_creator.gd:1834-1886](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/aircraft_creator.gd#L1834-L1886)
- [app/ui/home.gd:1765-1795](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/home.gd#L1765-L1795)

## 02. One path to a repeatable landing

**Work in this order. Each step ends with a player action the team can repeat. A green build alone cannot establish that the pilot got the outcome they chose.**

| Order | Change and expected return | Exit condition |
| --- | --- | --- |
| 01 · Input | Close the helicopter and F5 bypasses. Small local guards protect the entire flight. Repair the recovery test alongside them. | No advance on rejected profiles, device loss or reload. Compatible selection, neutral controls and Continue are the only route back for a pad. |
| 02 · Save | Track every unfinished Creator edit. Fix FPV record retry in the same release. Restore Phoenix setup after resize. | Save, crash recovery, switching drafts and retry after a failed write preserve intent. No false success indication. |
| 03 · Return | Deliver Change aircraft to the Hangar, show Help for the active vehicle and explain the effective scene-light setting beside its selector. | Cold and warm returns focus the right aircraft. Normal and overridden launches tell the pilot which settings apply. |
| 04 · Flight | Restore replay time and confirm physical water contact. Give the field mixer sole control over shoreline sound. | Identical contact tick from three recording offsets. Clear passes remain clear. Pausing silences the measured channels. |
| 05 · Frame time | Move statistics preparation off the first usable Home frame. Skip redundant ambience work. Verify visual detail at physical output size. | Instrument packaged builds. Compare the same pilot history, rapid exits and low approaches before accepting a performance change. |
| 06 · Practice | Ship a single trainer landing with a reason to retry. Reuse the existing detector, reset and statistics systems. | Pilots can explain the last result and start the next approach in one action. A failed save remains recoverable. |

> Keep Godot, GDScript and the existing native kernel. These failures occur at handoffs between systems. A new renderer, a larger aircraft catalog or a general C++ rewrite would leave those handoffs in place.

Order reflects observed loss of control or data, the number of affected actions and the cost of proving a fix. Player frequency and revenue impact were not measured.

**Source code**

- [app/app_root.gd:5294-5304](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/app_root.gd#L5294-L5304)
- [app/sim/multirotor/session.gd:527-589](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/multirotor/session.gd#L527-L589)
- [app/tests/test_crosswind_landing.gd:162-190](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/tests/test_crosswind_landing.gd#L162-L190)
- [app/statistics/service.gd:661-683](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/statistics/service.gd#L661-L683)

## 03. A rejected profile can start a flight

**In Home, save a gamepad with absolute trigger throttle. Choose the X-Cell research helicopter with the HX-700 visual. The simulator requests a different profile for collective control, then lets the pilot fly anyway.**

The staged launch used the real Controls save flow and a synthetic device numbered 15. The role stayed assigned to 15. The session had no connected radio. The loss flag stayed off and the recovery shortcut stayed hidden. The message identified the problem, but Continue still worked.

| Probe | Pinned code | Trial guard |
| --- | --- | --- |
| Staged launch | After Continue, 51 ticks elapsed with zero roll from the stick. | The menu stayed open at tick 0. The recovery shortcut appeared. |
| Corrected profile | A Mode 2 control run produced 0.564 roll from a +0.7 stick request. | Saving Mode 2 held the pause. Explicit Continue advanced 33 ticks with 0.564 roll. |
| Unconfigured radio | A helicopter accepted Continue. The equivalent fixed-wing setup kept the menu open. | The helicopter held the pause. Explicit keyboard selection restored the intended fallback. |

### Why this matters

In another run, keyboard input produced 0.70 roll. The rejected pad still toggled the trainer and changed the simulated motor’s armed state. The pilot can therefore receive feedback from buttons while the stick fails to move the aircraft.

### Smallest defensible fix

On initial rejection with no working radio, set the recovery flag before returning. Preserve the specific profile error on Pause. Suppress rejected flight buttons as well as axes. Keep menu navigation independent. Retest a failed profile replacement with an already working radio.

> A separate button test rose from 4/11 to 11/11 passing checks with the combined patches. All four presses preserved tick zero, trainer mode and motor state. The generic recovery wording still needs work.

Evidence · staged, guard, button_hold and launch_control. The staged probe went from 3/4 to 7/7 checks and the broader probe from 17/19 to 25/25. Recovery unlocks extra checks.

**Source code**

- [app/input/controller_service.gd:206-225](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/input/controller_service.gd#L206-L225)
- [app/helicopter_main.gd:627-640](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/helicopter_main.gd#L627-L640)
- [app/sim/helicopter_flight_session.gd:887-894](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/helicopter_flight_session.gd#L887-L894)
- [app/sim/helicopter_flight_session.gd:980-984](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/helicopter_flight_session.gd#L980-L984)
- [app/sim/helicopter_flight_session.gd:1031-1050](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/helicopter_flight_session.gd#L1031-L1050)
- [app/app_root.gd:5220-5242](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/app_root.gd#L5220-L5242)
- [app/tests/test_heli_state_audit.gd:198-223](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/tests/test_heli_state_audit.gd#L198-L223)

## 04. F5 bypasses a controller loss

**The same pilot could press P and stay safely paused, then press F5 and fly from the keyboard. At that moment the fixed-wing session still reported a lost controller.**

### How to reproduce

Start the default trainer with a verified synthetic gamepad. Make the live connection check fail while leaving its device in the registry. Wait for the pause. Restore the verifier without reselecting the device, press P, then F5 and hold Right for 250 ms.

| Action | Pinned code | Trial guard |
| --- | --- | --- |
| Live verification fails | Paused at tick 37. The pad remains selected, disconnected and lost. | The simulator also pauses on input loss. |
| Verifier recovers, then P | Still paused with an input error. No menu hold exists. | Recovery is still required. |
| F5, then Right | Runway reload clears the reason. Tick 74, roll 0.833, lost still true. | Tick 0, roll 0, original reason preserved, lost still true. |
| Control paths | R after verifier loss and F5 after registry removal both stay paused. | Both paths stay paused. |

### The fault is in reset completion

The normal resume path checks controller loss. The reset transaction only consulted its list of holds. Failed verification can set loss without creating a menu hold. When the transaction clears the reason and unpauses, disconnected radio input gives way to keyboard commands.

> Preserve loss and the original reason through reset. Show the recovery action immediately. Use a shared readiness check for every exit from pause and preserve existing fault, calibration and menu holds.

Evidence · reload_guard exercised three paths. The guard changed 11/12 checks to 12/12. The F5 trial still leaves the menu closed. A closed menu needs a visible way to recover before this is release-ready. Tick counts after a timed wait can vary.

**Source code**

- [app/main.gd:2517-2523](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/main.gd#L2517-L2523)
- [app/sim/flight_session.gd:1267-1280](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/flight_session.gd#L1267-L1280)
- [app/sim/flight_session.gd:3233-3240](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/flight_session.gd#L3233-L3240)
- [app/sim/flight_session.gd:3282-3286](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/flight_session.gd#L3282-L3286)
- [app/sim/flight_session.gd:2343-2364](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/flight_session.gd#L2343-L2364)
- [app/sim/flight_session.gd:4891-4896](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/flight_session.gd#L4891-L4896)
- [app/tests/test_controller_verifier_loss.gd:63-83](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/tests/test_controller_verifier_loss.gd#L63-L83)

## 05. Why the focus test failed twice

**The only failing stock script reported two errors in 75 checks. Both concerned an intermediate focus state. The selected replacement, final focus and frozen aircraft were correct in the instrumented run.**

The fixture turns off per-frame processing to delay a refresh. When Controls closes, Pause also receives a visibility change. Its callback can hide the recovery shortcut and move focus to Continue before the assertion expects that to happen.

| Ordering | What the test should exercise | What the new fixture checks |
| --- | --- | --- |
| Before close | The profile is saved while Controls still covers Pause. | The recovery shortcut disappears and Continue receives focus on return. |
| On show | The production visibility callback runs when Pause becomes visible. | Focus is already on Continue by the time the save action returns. |
| After return | Delay the callback only in this test case, then reconnect it. | First prove the opener holds focus. Refresh, check Continue, then verify the aircraft remains frozen. |

### What to change in the test suite

Run all three orderings with keyboard and replacement gamepad. Keep the assertions that the menu role survives, another pad cannot resume flight and the physical state stays unchanged. Add the two controller-loss reproductions on the preceding pages as separate launch and reset tests.

> The test-only patch passed 99 checks. Retain the real visibility callback in the normal case. A runtime delay introduced to satisfy the old test would make recovery less predictable.

Evidence · controller_recovery_focus in the stock and trial logs, plus the focus probe. Both failing assertions saw Continue already focused. The original script failed on a separate rerun as well.

**Source code**

- [app/tests/test_controller_recovery_focus.gd:60-88](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/tests/test_controller_recovery_focus.gd#L60-L88)
- [app/ui/pause_menu.gd:490-496](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/pause_menu.gd#L490-L496)
- [app/ui/pause_menu.gd:543-563](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/pause_menu.gd#L543-L563)
- [app/ui/pause_menu.gd:579-589](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/pause_menu.gd#L579-L589)
- [app/ui/screen.gd:115-124](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/screen.gd#L115-L124)
- [app/ui/screen_stack.gd:67-79](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/screen_stack.gd#L67-L79)

## 06. A saved draft can lose its dimensions

**Type a known wingspan of 1.2 m, set two of three datum coordinates and save. Creator says “All changes saved.” Reopen the same draft. Both coordinates and the known wingspan field are empty.**

The numeric scale survives. The editor loses the fact that the pilot specified a wingspan. With +Y up, the same change of nose axis from +Z to +X therefore produces two different aircraft widths.

| Case | Observed result | Required behavior |
| --- | --- | --- |
| Known span | Width stayed 1.20 m before reopening. After reopening it became 1.80 m, a 50% change. | Preserve the dimension the user chose to hold constant. Recompute scale on an axis change. |
| Explicit metres | The control draft kept scale 1.0. Its widths were 2.40 m and 3.60 m on both runs. | Keep a fixed unit scale when the pilot picked units. Reorientation can legitimately change width. |
| Incomplete datum | X = 0.5 and Y = 0.25 vanished. Completing Z = −1 preserved all three. | Save the unfinished text separately from the accepted coordinates. |
| Invalid span | “1..3” blocked Test fly. Reopening removed the error and emitted one flight request at the previous scale. | Keep the draft invalid until the pilot corrects or explicitly discards the edit. |

### Switching and automatic recovery

Two drafts shared identical model bytes and distinct IDs. Leaving the incomplete draft skipped the warning. Both saved records retained their original hashes. The other draft stayed intact. Completing Z triggered the expected warning. After 2.6 seconds, partial coordinates alone produced no backup. A rename triggered a backup that restored the name alone among these edits.

> Persist each draft’s input text and sizing mode in its own snapshot. Include them in change detection, undo and recovery. Older drafts should retain their accepted scale until the pilot explicitly chooses a sizing mode.

Evidence · orientation, orientation_switch and recovery. This is a reproducible open defect. The probe observed a Test fly request only. It did not launch or publish the aircraft.

**Source code**

- [app/ui/aircraft_creator.gd:390-391](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/aircraft_creator.gd#L390-L391)
- [app/ui/aircraft_creator.gd:1903-1911](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/aircraft_creator.gd#L1903-L1911)
- [app/ui/aircraft_creator.gd:1823-1886](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/aircraft_creator.gd#L1823-L1886)
- [app/ui/aircraft_creator.gd:2124-2133](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/aircraft_creator.gd#L2124-L2133)
- [app/ui/aircraft_creator.gd:3089-3095](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/aircraft_creator.gd#L3089-L3095)
- [app/ui/aircraft_creator.gd:3264-3277](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/aircraft_creator.gd#L3264-L3277)
- [app/ui/aircraft_creator.gd:3375-3389](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/aircraft_creator.gd#L3375-L3389)
- [app/workshop/creator/authoring.gd:727-743](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/workshop/creator/authoring.gd#L727-L743)
- [app/workshop/creator/authoring.gd:1044-1053](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/workshop/creator/authoring.gd#L1044-L1053)
- [app/workshop/creator/authoring.gd:1192-1219](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/workshop/creator/authoring.gd#L1192-L1219)

## 07. Resizing hides the required repair

**Creator correctly refuses an imported Phoenix aircraft when its derived flight data belongs to a different size. It tells the pilot to run setup again, then hides the only action that can do it.**

The probe used a synthetic GLB carrying the Phoenix marker and exercised the production setup controls. Initial confirmation produced a 1.50 m estimated span. A 2% increase in scale was enough to make the configuration stale.

| Step | Pinned code | Trial patch |
| --- | --- | --- |
| Set scale to 1.02 | Test fly disabled. The message requests setup. The button is hidden. | Test fly remains disabled. Setup is available for review. |
| Confirm setup | No dialog. A direct setup call reports success while the old power package remains. | Review opens. Confirmation recalculates derived data and updates the span to 1.53 m. |
| Save and reopen | The same draft still refuses to compile. Returning to the original size clears the mismatch. | The resized draft compiles and Test fly is enabled. The previous package has changed. |

### What a production fix must preserve

The installation check answers whether a setup was accepted. A separate check answers whether its scale is still current. Feed both answers to the action and its handler. Rebuild estimates after a fresh confirmation. Reject stale requests if the draft changes during review.

The patched tests retained a manually entered 3.25° dihedral and a measured inventory item. The Phoenix suite passed 235 checks, including six added checks. ClearView setup passed all 56 existing checks.

> Keep user measurements and estimates distinct. Before merging, test a change across a size class, a canceled review, repeated resizing, and a real converted model with known dimensions.

Evidence · phoenix, phoenix_ui and phoenix-resize.patch. Compiling a model and enabling its button do not establish that its flight dynamics are accurate.

**Source code**

- [app/ui/aircraft_creator.gd:2290-2294](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/aircraft_creator.gd#L2290-L2294)
- [app/ui/aircraft_creator_installation.gd:46-52](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/aircraft_creator_installation.gd#L46-L52)
- [app/ui/aircraft_creator_installation.gd:85-90](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/aircraft_creator_installation.gd#L85-L90)
- [app/workshop/creator/authoring.gd:246-247](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/workshop/creator/authoring.gd#L246-L247)
- [app/workshop/creator/authoring.gd:309-320](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/workshop/creator/authoring.gd#L309-L320)
- [app/workshop/creator/authoring.gd:355-366](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/workshop/creator/authoring.gd#L355-L366)
- [app/workshop/creator/authoring.gd:1532-1555](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/workshop/creator/authoring.gd#L1532-L1555)
- [app/tests/test_creator_phoenix_readers.gd:1136-1162](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/tests/test_creator_phoenix_readers.gd#L1136-L1162)

## 08. Two totals scan the same history

**At 1,000 records, the Home screen spent a median 82 ms refreshing two uncached statistics cards. A second refresh with the results cached took 0.095 ms. Protect the first refresh after a history change.**

Home requests the aircraft lifetime total and the pilot lifetime total. Each cache miss invokes the reducer, which normally validates the entire record set. The trial calculates both answers from the same validated data while the service is idle.

| Records | Original cold | Trial cold | Original cached | Validation alone |
| --- | --- | --- | --- | --- |
| 0 | 0.131 ms | 0.089 ms | 0.026 ms | 0.037 ms |
| 100 | 7.638 ms | 4.226 ms | 0.037 ms | 3.228 ms |
| 1,000 | 82.237 ms | 51.113 ms | 0.095 ms | 33.588 ms |
| 5,000 | 448.179 ms | 276.410 ms | 0.071 ms | 172.706 ms |

### How to read the numbers

Each cell is the median of 15 observations across three processes per version. Each process made five pairs of uncached and immediate cached calls at each size. The last column times a separate original validator call. Synthetic completed flights lasted 20 seconds, evenly split between two aircraft. Timing excludes disk load and rendering.

At 5,000 records the trial saved 171.8 ms, or 38.3%. The labels matched. Deliberately duplicating a sequence number still made both cards report unavailable. Even after the improvement, 276 ms is too long to block input.

> Prepare both totals from an immutable history revision and publish them only if that revision still matches. Show the last valid result with a refresh indicator. Keep the existing live-flight adjustment and invalidate on reset, recovery or aircraft change.

Evidence · history_b1–b3 and history_c1–c3. The cold measurement clears the summary cache only. These timings describe this host and workload. They do not measure launch time, frame rate or the distribution of player histories.

**Source code**

- [app/ui/home.gd:1765-1795](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/home.gd#L1765-L1795)
- [app/statistics/service.gd:661-683](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/statistics/service.gd#L661-L683)
- [app/statistics/service.gd:405-410](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/statistics/service.gd#L405-L410)
- [app/statistics/service.gd:535-548](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/statistics/service.gd#L535-L548)
- [app/statistics/reducer.gd:9-29](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/statistics/reducer.gd#L9-L29)
- [app/statistics/schema.gd:110-145](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/statistics/schema.gd#L110-L145)
- [app/tests/test_ui_home_statistics_summary.gd:19-59](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/tests/test_ui_home_statistics_summary.gd#L19-L59)

## 09. The lake keeps playing on Pause

**The HX-700’s rotor and environment channels went quiet, yet the master output still carried a shoreline recording. Stopping just the legacy lake player eliminated the residual signal on the original build.**

The probe placed the helicopter near the lake, reset it into hover and let physics advance. It used the FPV camera, the actual Pause menu and the screen stack. The camera was 36.18 m from the legacy source and 9.47 m from shore.

| State | Original master | Trial master | Trial outcome |
| --- | --- | --- | --- |
| First pause | −48.07 dBFS | Floor | Silent |
| Second pause | −48.77 dBFS | Floor | Silent |
| Restart held at tick 0 | −47.71 dBFS | Floor | Silent |
| Resume after pause | −10.49 dBFS | −10.56 dBFS | Both buses live |
| Resume after restart | −10.09 dBFS | −10.09 dBFS | Both buses live |

### Two players own the same part of the soundscape

The field creates a local lake player. The flight mixer also supplies shoreline recordings. Fixed-wing startup stops the legacy player when the mixer is active. Helicopter startup binds the site mixer but leaves the old player free to continue.

Give the mixer ownership when present. Stop the old player on binding and bus release. Protect standalone scenery with a test where the site mixer is deliberately absent. Verify the second pause and resumed restart so an always-muted implementation fails.

> Make the audio test inspect the master output as well as individual buses. A test of the two managed buses alone would have passed all three faulty pauses.

Evidence · test_heli_lake_audio, heli_lake_results.csv. Digital peaks from the Dummy driver, with 350 ms settling and a 360 ms capture window. Floor denotes the probe’s −200 dBFS reading. The proposed regression limit is −95 dBFS. Speaker audibility remains untested.

**Source code**

- [app/render/field.gd:329-331](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/render/field.gd#L329-L331)
- [app/render/lake/water_effects.gd:318-334](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/render/lake/water_effects.gd#L318-L334)
- [app/helicopter_main.gd:229-232](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/helicopter_main.gd#L229-L232)
- [app/audio/helicopter_audio.gd:34-45](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/audio/helicopter_audio.gd#L34-L45)
- [app/main.gd:1385-1396](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/main.gd#L1385-L1396)
- [app/audio/field_site_audio.gd:169-174](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/audio/field_site_audio.gd#L169-L174)

## 10. A disabled player still builds a WAV

**The default trainer created a second scenery audio player. It was disabled, had no stream assigned for playback and still owned 1,058,400 bytes of generated audio. The worker had already finished when the flight became available.**

### What happens if the player leaves early

A second fixture creates the same player inside a minimal scene, suppresses it with the flight mixer’s function and immediately removes the scene. The worker starts in the ready callback. Removal waits for the worker to finish, even when playback has been disabled.

| Time inside scene removal | Cold seed | Repeated seed | Player omitted |
| --- | --- | --- | --- |
| Seed 1253 | 319.43 ms | 1.16 ms | 0.001 ms |
| Seed 1254 | 293.75 ms | 6.71 ms | 0.001 ms |
| Seed 1255 | 289.94 ms | 1.31 ms | 0.001 ms |

A separate worker probe found 280–401 ms of elapsed cold synthesis and 1.24–2.05 ms when repeated. Work can overlap the rest of loading. Adding these numbers to a frame budget would double count that overlap.

### Recommendation

Decide who owns ambience before building scenery. Where the flight mixer already supplies the bed, skip the old player at creation. Keep the lake, wind cues and standalone scenery independently configurable. Preserve the lifetime protection that waits for a worker already in flight.

> Instrument Home → Fly → immediate Back in a packaged build. Log task start, completion, removal time and listener ownership. Count an improvement only if the visible transition or CPU budget improves.

Evidence · field_worker confirms the redundant buffer in the default trainer. workergate and teardown isolate the mechanism across three seeds. Each teardown condition was run once per seed. A 300 ms delay in ordinary gameplay remains unproven.

**Source code**

- [app/scenery/scenery.gd:71-80](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/scenery/scenery.gd#L71-L80)
- [app/scenery/scenery.gd:939-946](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/scenery/scenery.gd#L939-L946)
- [app/scenery/ambience_player.gd:23-40](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/scenery/ambience_player.gd#L23-L40)
- [app/scenery/ambience_player.gd:46-62](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/scenery/ambience_player.gd#L46-L62)
- [app/audio/flight_audio.gd:85-95](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/audio/flight_audio.gd#L85-L95)
- [app/audio/flight_audio.gd:272-277](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/audio/flight_audio.gd#L272-L277)
- [app/scenery/ambience.gd:84-107](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/scenery/ambience.gd#L84-L107)
- [app/main.gd:1373-1386](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/main.gd#L1373-L1386)

## 11. A saved light setting can be inactive

**The new Scene lights selector accepts changes on an ordinary launch. The preference is saved, yet the scene continues using its original lighting. The explanation appears only after expanding the details panel.**

The probe opened Graphics, selected levels 1, 5 and 1, pressed Keep each time and reloaded the preferences. It bound the field lighting controller to the default field and activated the lamps. Counts below include visible floodlight nodes with positive energy.

| Launch conditions | Saved values | Active policy | Active floods |
| --- | --- | --- | --- |
| No user flags | 1 → 5 → 1 | Original throughout | 5 → 5 → 5 |
| Managed lights enabled | 1 → 5 → 1 | 1 → 5 → 1 | 0 → 5 → 0 |
| Managed, forced level 3 | 1 → 5 → 1 | 3 → 3 → 3 | 5 → 5 → 5 |

### The application honors its policy

The managed path requires --managed-scene-lights. With that switch, --scene-lights=3 can override the saved request. Level zero selects the existing lighting path. All twelve selected lighting and graphics scripts in the first batch passed. The gap concerns what the pilot is told while changing an inactive setting.

### What to change

Place the active mode beside the control. Explain when the preference is saved for a future managed session or overridden at launch. Explain that the preview will keep its current lighting. Retain the existing policy until field, aircraft and vehicle lights have been tested together on screen.

> Before enabling managed lights by default, record the same dusk approach at both budget extremes. Check runway legibility, aircraft visibility, GPU time and the settings label after a restart.

Evidence · light, light_managed and light_forced. The test checks settings and light nodes. Screen pixels, exposure, shadows and performance on a real GPU were outside the measurement.

**Source code**

- [app/ui/settings_screen.gd:405-406](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/settings_screen.gd#L405-L406)
- [app/ui/settings_screen.gd:539-549](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/settings_screen.gd#L539-L549)
- [app/ui/settings_screen.gd:1324-1338](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/settings_screen.gd#L1324-L1338)
- [app/render/lighting/scene_light_policy.gd:32-49](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/render/lighting/scene_light_policy.gd#L32-L49)
- [app/app_root.gd:365-375](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/app_root.gd#L365-L375)
- [app/app_root.gd:2442-2460](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/app_root.gd#L2442-L2460)
- [app/render/landscape_upgrade/airfield_lighting.gd:447-452](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/render/landscape_upgrade/airfield_lighting.gd#L447-L452)

## 12. Six earlier probes still reproduce

**These cases ran again on 9b79901. They remain part of the release order because each failure can change what the pilot sees, saves or learns from a flight.**

| Probe | Observation on this revision | What should pass |
| --- | --- | --- |
| Catalog and Help | Immediate return focused the trainer. Staged Change aircraft focused Fly. After selecting a helicopter, Help still said rotorcraft for the FPV quad, truck and blimp. | Open the requested page after Home finishes building. Derive Help from the active vehicle. Repeat both return paths with focus assertions. |
| FPV record book | A temporary write failure left a 60 s best in memory. Removing the blocker and leaving saved the attempt, cleared the queue and lost the best on disk. | Track an unsaved record book separately. Retry the write without counting the same race twice. Reload from disk before declaring success. |
| Airship replay | Recording began at ticks 0, 60 and 120. All live impacts occurred at 202. Replays hit at 202, 201 and 199. | Restore simulation time with the state. Keep absolute contact tick and reason identical for all three offsets. |
| Helicopter water | The step was refused at tick 0 with the lowest sampled body point 0.4502 m above the maximum wave bound. | Follow a conservative proximity check with a swept test for body and rotor contact. Keep genuine contact protected. |
| Quad water | A bounding sphere triggered a crash at tick 1 with 9 cm of frame clearance above the maximum wave. At 10 cm the step was clear. | Test actual frame and rotor geometry against local water. Sweep the boundary in both directions. |
| Aircraft detail | At 4K, the calculated metres per pixel doubled relative to physical height. The fixture selected the simplified shell too early. | Use the effective 3D render height for each view. Test 1080p, 1440p, 4K and scaled rendering separately. |

One mixed catalog run also logged a null material in the dummy renderer between the truck and blimp selections. It exited successfully. The same diagnostic now appears on unmodified code. Its cause and visible impact remain open.

**Source code**

- [app/app_root.gd:5294-5304](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/app_root.gd#L5294-L5304)
- [app/app_root.gd:779-793](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/app_root.gd#L779-L793)
- [app/app_root.gd:3976-3986](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/app_root.gd#L3976-L3986)
- [app/vehicles/multirotor/multirotor_scene.gd:1515-1568](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/vehicles/multirotor/multirotor_scene.gd#L1515-L1568)
- [app/sim/airship/flight_log.gd:293-310](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/airship/flight_log.gd#L293-L310)
- [app/sim/airship/session.gd:599-627](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/airship/session.gd#L599-L627)
- [app/sim/helicopter_flight_session.gd:470-520](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/helicopter_flight_session.gd#L470-L520)
- [app/sim/multirotor/session.gd:396-403](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/sim/multirotor/session.gd#L396-L403)
- [app/physics/multirotor/controlled_plant.gd:766-784](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/physics/multirotor/controlled_plant.gd#L766-L784)
- [app/physics/multirotor/controlled_plant.gd:1080-1129](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/physics/multirotor/controlled_plant.gd#L1080-L1129)
- [app/render/aircraft_flight_shell.gd:515-523](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/render/aircraft_flight_shell.gd#L515-L523)
- [app/render/aircraft_flight_shell.gd:480-488](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/render/aircraft_flight_shell.gd#L480-L488)

## 13. Build one useful landing lesson

**Give the pilot a way to answer one question after a bad landing. What should I change on the next approach? The code already exposes contact events, velocity, position and a full-stop decision.**

### A single flight from Home to retry

Add Landing to the existing Practice page. Start with the default trainer, one runway direction and a fixed approach. Show the selected controls and require a valid, neutral input source. Keep the pilot in control. Use the automated landing driver to test the scenario.

| Phase | Use the existing code | Add only what the lesson needs |
| --- | --- | --- |
| Approach | Read accepted position and velocity from the fixed-wing adapter at the simulation tick. | Store a short window of centerline error and descent speed. Retain the last airborne sample before contact. |
| Touchdown | Wait for the detector to resolve full stop, incident, bounce or missing data. | Keep a bounce in the same attempt. Suppress scores when the record is incomplete. Separate a go-around from a crash. |
| Debrief | Show the detector verdict. Use runway geometry and recorded samples for context. | Give one specific correction when supported. For example, “You touched down left of center. Line up earlier on final.” |
| Retry | Use the normal reset and save paths. Keep the same aircraft, controls, view, field and wind. | Offer one Retry action. Preserve unresolved writes and controller loss through every restart. |

### Where to spend the technology budget

Use Godot’s existing test driver and audio capture for behavior checks. Keep draft validation and menus in the current application layer. Use a revisioned worker for high-volume statistics if a packaged trace still shows blocking. Reserve native changes for measured simulation or geometry costs with matching reference tests.

> Proposed playtest · Five new and five experienced RC pilots. At least eight should explain the last result and retry without help. Reject any build that switches control source, loses an attempt or awards a landing on incomplete evidence.

**Source code**

- [app/ui/home.gd:701-741](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/ui/home.gd#L701-L741)
- [app/statistics/fixed_wing_adapter.gd:151-191](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/statistics/fixed_wing_adapter.gd#L151-L191)
- [app/statistics/detector.gd:352-370](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/statistics/detector.gd#L352-L370)
- [app/statistics/detector.gd:427-446](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/statistics/detector.gd#L427-L446)
- [app/tests/landing_test_driver.gd:24-54](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/tests/landing_test_driver.gd#L24-L54)
- [app/tests/test_crosswind_landing.gd:162-190](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/tests/test_crosswind_landing.gd#L162-L190)

## 14. What the evidence supports

**This is a focused second pass through the game. The file inventory verifies the revision under test. Test coverage is limited to the routes listed in the evidence bundle.**

| Layer | What ran | How to interpret it |
| --- | --- | --- |
| Revision | Five commits after 1b04096 changed 60 paths. The 47 changed app paths added 1,866 lines and removed 121. | All 7,073 tracked app files outside Markdown matched Git. Of those, 7,040 matched byte for byte and 33 differed only in line endings. |
| Stock scripts | 82 of 83 selected scripts passed on the pin. One focus script failed twice within 75 checks. | The logs preserve warnings and the failed assertions. This is a targeted suite. The count excludes all custom probes. |
| Trial changes | Two input guards, Phoenix repair, lake ownership, statistics reuse and a test-only change. | All 83 selected scripts and seven probes completed successfully on the combined copy. Two test scripts were expanded. The draft text loss remains open. |
| New evidence | 23 custom scripts, six candidate patches, a 16-item work queue, logs and two verification tools. | A probe can exit successfully while recording a defect. Compare its observations with the report, particularly save recovery, Help and water contact. |

### How to verify

Start with verify.py and data/release_queue.csv in the bundle. The verifier checks file hashes, recomputes the timing medians and verifies specific observations in the saved logs. Use replay.py on an imported, disposable checkout to run the selected cases. Compare the pinned and patched copies in separate output folders.

### What still needs a real machine

Use a packaged build with the native backend identified in the log. Repeat with a physical transmitter, gamepad and keyboard. Check rapid exits and menu responsiveness on Windows with the RTX 3090, Apple Silicon and the Intel integrated GPU. Record first input latency, the slowest one percent of frames, audio after pause and the last successful save.

Environment · Godot 4.8.beta2.official.cafc17a19, Linux x86-64, headless, Dummy audio, isolated user profiles. Simulation probes used the GDScript reference where shown in the logs. No physical device or GPU performance result is claimed. No changes were pushed to GitHub.

**Source code**

- [app/project.godot:5-17](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/project.godot#L5-L17)
- [app/tests/ui_driver.gd:12-55](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/tests/ui_driver.gd#L12-L55)
- [app/tests/test_controller_recovery_focus.gd:60-88](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/tests/test_controller_recovery_focus.gd#L60-L88)
- [app/tests/test_creator_phoenix_readers.gd:1136-1162](https://github.com/bultodepapas/OpenRCsimulator/blob/9b799013e0f00c6990315db069e6df25b2936f14/app/tests/test_creator_phoenix_readers.gd#L1136-L1162)

