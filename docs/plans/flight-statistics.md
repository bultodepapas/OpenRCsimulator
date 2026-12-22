# Flight statistics requirements and acceptance

**Status:** recording, history, counter resets, history deletion, the Statistics screen and the optional HUD widget are implemented (UI-FS-00…06). Qualification is open (UI-FS-08). Optional practice goals and saved-variant recording are not built (UI-FS-07).

| Need | Home |
| --- | --- |
| Player behavior, eligibility, storage and limits | [Flight statistics guide](../FLIGHT-STATISTICS.md) |
| Checks, measurements and design references | [UI-FS evidence](../research/flight-statistics/UI-FS-08-R1/README.md) |
| Classifier thresholds | [`rules.gd`](../../app/statistics/rules.gd), [`fixed_wing_adapter.gd`](../../app/statistics/fixed_wing_adapter.gd) and [`profiles.gd`](../../app/statistics/profiles.gd) |
| Record schema, codec and limits | [`schema.gd`](../../app/statistics/schema.gd) and [`store.gd`](../../app/statistics/store.gd) |

This page owns the metric definitions, the event rules, the open work and acceptance. Menus/product shell owns the track, with physics, contact, Workshop and HUD owners.

## 1. Open work

| Item | What is missing |
| --- | --- |
| Large history (A10) | **Not passed.** Final saves, resets, deletion, the first read and full-history queries still cost time proportional to history. The guide keeps the measurements. Incremental indexing, pagination and asynchronous management are the next steps |
| Target-hardware cost (A10) | Detector plus adapter cost at 1080p on named hardware |
| Comprehension (A8) | One beginner and one experienced RC pilot explain the touchdown rate, streak breaks and reset windows |
| Widget readability (A9) | In-flight review by a person; higher resolutions, then 720p; formal contrast |
| Packaged upgrade (A12) | `user://` history survives supported upgrades |
| Full test run (A12) | A successful complete `app/test.sh` run or equivalent required CI for this feature is not recorded in the evidence |
| Landing validation | Annotated fleet replays for the classifier thresholds; real pilot or measurement review stays separate |
| Restart and streaks | The plan says a ground restart before any flight does not break a streak. [`reducer.gd`](../../app/statistics/reducer.gd) resets both streaks on every restart record, including a restart after a completed flight. Decide the rule, then align the code or M11 |
| Unexpected exit | The original offer to continue or start a new session was not built. The service keeps the previous session; the player can reset it from Home. Decide whether that is enough |
| Unreviewed aircraft | The electric Stik 6S, Twin Porter and MoonRunner X99 have neither a reviewed entry in `profiles.gd` nor an authored hull-support binding in their data, so they earn no landing credit. Add reviewed support roles before claiming coverage |
| UI-FS-07, optional | Goals, milestones and saved-variant recording ([section 7](#7-interface-acceptance)) |

## 2. Prioritized requirements

P0 is the essential release. P1 is optional and cannot weaken P0.

| ID | Requirement | Steps | Checks |
| --- | --- | --- | --- |
| R1 | P0: session and lifetime views for one aircraft or all; persistent local pilot identity; explicit eligibility | UI-FS-00, 01, 03 | A1, A4 |
| R2 | P0: all metrics in section 3 with units, empty-denominator states and invariants | UI-FS-01, 03 | A2, A3 |
| R3 | P0: aircraft-aware detector on accepted ticks, with bounce, crash and restart deduplication | UI-FS-00, 02, 04 | A2, A5 |
| R4 | P0: committed lifecycle receipts, pause exclusion, rollback, interruption and replay isolation | UI-FS-02, 04 | A1, A5, A6 |
| R5 | P0: valid TAS and groundspeed maxima with outlier rejection | UI-FS-01, 02 | A3, A5 |
| R6 | P0: bounded, versioned, durable history with recovery and migrations | UI-FS-03, 04 | A6, A7, A10 |
| R7 | P0: independent session, aircraft and pilot resets; separate deletion | UI-FS-03, 06 | A4, A7 |
| R8 | P0: Statistics screen, summaries, paged history and clear empty or error states | UI-FS-05 | A8, A10 |
| R9 | P0: optional session widget; counting never depends on it | UI-FS-05 | A8, A9 |
| R10 | P0: shared screen stack, EN/ES, keyboard and controller; 1080p first, then higher, then 720p | UI-FS-05, 06, 08 | A8, A9 |
| R11 | P1: opt-in goals and personal bests without risky incentives | UI-FS-07 | A11 |
| R12 | P0: no effect on physics; bounded runtime and storage; reproducible evidence | UI-FS-08 | A5, A10, A12 |

**Scope.** The store records interactive flights of stock fixed-wing catalog aircraft, including Natural Random and failure practice with their tags. Workshop trials, automation, debug-driven flights, checkpoint experiments, replay, companions and capture routes never write player history. Rotorcraft and ground vehicles need their own profiles and acceptance.

## 3. Metric dictionary

### Scope and periods

- **Pilot total** combines all supported recorded aircraft under one local pilot ID. There is no online account or sync.
- **Session** starts at the first eligible activity after a clean launch, and spans sorties, crashes, restarts, Home and aircraft switches. Dates and pauses are not boundaries.
- **Aircraft** uses the stable catalog ID. Different propulsion IDs stay distinct; liveries do not. Removed aircraft keep their stored name and are never remapped to a fallback.
- **Periods:** this session, lifetime history, and since counter reset. A flight belongs to the session, aircraft and counter windows captured when it started.
- An aircraft breakdown inside the Pilot view uses the pilot's window, so its rows add up. A dedicated aircraft view may show a different reset window, and its heading says so.

Let `Q` be the matching records. Use float64 seconds and m/s, and round only for display. Show `—` with a reason for an unknown value or empty denominator, never 0%.

| Metric | Definition | Notes |
| --- | --- | --- |
| M1 Airborne time | Sum of accepted unsupported time in confirmed flights, including active, crashed and abandoned ones | Excludes ground support, pauses, crash presentation and unobserved gaps. Bounce time inside a flight counts |
| M2 Flights started | One per confirmed takeoff or validated air start | Taxi, Fly clicks and rejected launches do not count. Air starts earn no takeoff credit |
| M3 Flights completed | One clean, controlled full stop per started flight | Ending a flight is not completion |
| M4 Average flight duration | Airborne seconds of closed, fully observed flights ÷ their number | Includes every closed outcome; excludes active and partial flights. Never divide all time by completed flights |
| M5 Successful landings | `L = full stops + touch-and-goes` | A later crash does not erase an earlier valid touch-and-go |
| M6 Touch-and-go | A successful contact episode followed by confirmed re-ascent before a full stop | A subset of M5, not a new flight |
| M7 Total crashes | First accepted accident per activity generation | Rules v3 include gear-up hull contact and qualifying component failure; the guide explains older records. Ground accidents count |
| M8 Restarts | Successful reinitializations of an existing eligible activity, by cause | Setup, failed resets, checkpoint inspection and state-preserving reload do not count |
| M9 Maximum valid speed | Largest 0.25 s median TAS that passes the filter; groundspeed is kept separately | Never summed or averaged across aircraft; earns no reward |
| M10 Touchdown success | `100 × L / (L + F)`, where F is failed resolved contact episodes of a started flight | A bounce sequence is one episode. Unknown contacts, go-arounds and obstacle strikes aloft are outside the denominator. Not a whole-flight safety rate |
| M11 Crash-free completed streak | Consecutive completed flights in event order, current and best | An M7 accident, a flight restarted, abandoned, damaged or interrupted, or a deletion gap breaks it. A touch-and-go does not extend it. See the restart question in section 1 |
| M12 Crash-free airborne time | M1 since the last streak break, current and best | Same breaks as M11; no countdown or pressure to keep flying |

Invariants:

- `started = active + completed + crashed + restarted + abandoned + damaged_stop + failed_stop + interrupted`, with exclusive outcomes. Ground-only crashes stay outside it.
- `successful landings = full stops + touch-and-goes`, and full stops equal completed flights.
- Aircraft totals add up to the pilot total only under the same window. Recompute ratios from summed counts, averages from sums, and streaks from event order.
- Show "Flights brought to a clean stop" beside touchdown success, so a perfect touchdown rate cannot hide en-route crashes.

## 4. Flight-event rules

### Observation boundary

The detector is pure float64 code outside the kernel. It reads accepted ticks and committed contact evidence, never render transforms, effects, sounds or key presses. A repeated contact report may add an unseen incident but never adds time twice. The classifier does not run force solvers or read repair costs.

Thresholds are product choices tested in software, not RC physical limits. Changing one needs a new rules version; old history is not retallied.

| Rule | Policy and reason |
| --- | --- |
| Physical support | Any wheel compression over `1e-5 m`, or hull or surface contact. Nose, tail and belly support stop airborne time even though they earn no landing |
| Intended support | Reviewed main and stop supports by stable ID. Never infer a role from a name. A missing or changed mapping removes landing credit, not time |
| Liftoff | All supports clear and datum O above its resting height by `max(0.25 m, 0.1 × span)` for 1 s. No climb requirement, because level flight after departure is real |
| Control envelope | Bank within ±15° and pitch within ±20° of rest relative to the surface, body rate ≤1 rad/s, retractable gear ≥0.95 extended, gear not collapsed |
| Stable support | 0.5 s of continuous controlled support |
| Full stop | Then 2 s on the stop supports at ≤0.5 m/s and ≤0.10 rad/s. Engine-off is not required |
| Rearm | 2 s clear above liftoff height; earlier contact rejoins the same episode |
| Clean evidence | No accident, strike or unintended contact since the last clean reinitialization. Unknown evidence earns neither success nor failure |

The support and rearm windows deliberately miss some very short real touch-and-goes, so that bounces cannot be farmed. There is no ground-roll time limit for a long touch-and-go. Launch speed is not a landing reference speed.

### State rules

The phases are `ground_ready → takeoff_pending → airborne → contact_pending`, and `terminal` until a new generation.

- **Takeoff pending:** on confirmation, count one start and backfill the whole observed unsupported run. Contact before confirmation discards the tentative flight and its time.
- **Contact pending:** the first surface contact of any kind opens one episode, so a belly crash is a failed touchdown. Bounces stay in it. Losing support resets the 0.5 s timer but keeps an earned support window. A later disqualifying incident overrides it.
- **Full stop:** a clean episode records the landing and completes the flight together. A damaged one records a failure and `damaged_stop`. Ending the flight afterward adds nothing.
- **Re-ascent:** a clean, supported episode becomes one touch-and-go in the same flight; otherwise it fails or stays unknown.
- **Accident:** count M7 once per generation. A survivable accident keeps the flight running, and a later escalation updates the same accident. An obstacle strike aloft is a crash without a touchdown.
- **Restart, end, switch or quit during an episode:** close it as unknown. Keep the observed time and earlier landings.
- **Fault or unexplained tick jump:** stop accumulating and mark the gap. Never infer time, a flight or a crash from it.

On one accepted tick the order is terminal evidence, disqualifying contact, episode resolution, then takeoff. A go-around without contact is neutral.

### Restarts, reloads and time

Lifecycle receipts are emitted only after a reset or reload commits. A failed reload restores the previous detector with no counter change. A state-preserving code reload keeps the generation. A successful data reload closes the flight as restarted and counts once.

Time is the sum of `dt` over accepted unsupported ticks, with at most one tick of uncertainty per boundary. Paused, held, faulted and crash-countdown time adds nothing. UTC is for chronology only.

### Valid speed policy

TAS is `|velocity_O − wind|` and groundspeed is the horizontal NED speed, both at datum O, matching the session air data. With moving fuel mass, O is not the CG; keep that convention without inventing a correction.

Accept only continuous, valid airborne samples. Exclude the first second after activation and samples within 0.25 s of contact. Reject a position jump beyond `max(0.05 m, 0.1 × speed × dt)`, a speed change above 30 g, or a value over `max(100 m/s, 4 × reference start speed)`. That cap filters corruption; it is not VNE. A 0.25 s window counts when its values stay within `max(2 m/s, 5%)` of the median. Never clamp and publish a fabricated maximum.

## 5. Data model

The running service uses one bounded, checksummed snapshot in two slots, described in the [guide](../FLIGHT-STATISTICS.md#storage-and-implementation-boundaries). These rules bind any later format:

- IDs are unique and idempotent. A flight has one terminal outcome; a restart after a crash is a separate event.
- Keep facts and classifications under their original rules version. A new metric is null with a coverage start, not a manufactured zero.
- Large aircraft or configuration files are referenced by hash.
- Future schemas are read-only. Migrations are pure `vN → vN+1` steps on a copy, validated before commit, with the last compatible backup kept.

Segmented journals or an index remain design options for A10. Choose them from measurements, and avoid a database dependency unless they justify one.

## 6. Persistence, migrations and resets

- One writer owns the store; a second process reads only. Never steal a lock because of its age.
- No file access runs inside a tick callback. Automatic checkpoints are requested every five simulated seconds. That schedule is not a loss guarantee, so report the real durable position.
- A physics-only or older checkpoint is a sandbox branch and cannot credit ticks again. Replays never import into lifetime totals.
- Recovery never invents a completion, a crash or missing time. Keep corrupt data for diagnosis and explain the lost coverage.
- The store never drops old history to stay within limits.

| Action | Effect |
| --- | --- |
| New session / reset session counters | Closes the session and starts another. Lifetime, aircraft and pilot windows are unchanged |
| Reset aircraft counters | Moves only that aircraft's window |
| Reset pilot counters | Moves only the combined window. Never call it "delete account" |
| Delete aircraft history | Removes that aircraft's records and rebuilds totals. A gap in the pilot order prevents a joined streak. Other aircraft are unchanged |
| Delete all history | Starts a new baseline under the same pilot. Preferences, aircraft, Workshop builds, calibration, accident archive and recordings stay |

A reset moves a window; it never subtracts from history. Previews use the same reducer as the action and refresh if the store changes. Management needs Home with no active flight, so windows never split a flight.

Deletion commits a durable fence first, then publishes survivors, then purges old copies. Before the fence, failure leaves history intact. After it, recovery only moves forward, or shows statistics as unavailable; it never restores deleted records. This is application-level deletion, not secure erasure, and user-made backups are outside it.

## 7. Interface acceptance

- Distinguish zero, unavailable, partial coverage, unsupported aircraft and save errors.
- Label M10 "Touchdown success" with its count, beside the clean-stop fraction. Never show "Success 100%" alone. Example: two touch-and-goes then a tree crash show `2/2`, `0/1` and one crash together.
- Pause → Statistics → Back returns to Pause, not to a running aircraft.
- The widget shows all three counters even when compact. It has no crash animation or surprise popup, and hiding or moving it never changes counts.
- "Elapsed simulation time" and "Airborne time" stay separate labels.
- Destructive dialogs focus Cancel first and need no typed phrase.

### Optional practice and recognition (P1)

UI-FS-07 may offer one selected goal at a time: a clean takeoff, circuit and full stop; three controlled full stops; three touch-and-goes then a full stop; or a repeated landing in the same conditions. The existing [Landing practice](../FIRST-LAUNCH.md#landing-practice-current-source) lesson is separate and does not close this step.

- A circuit goal needs its own tested route and altitude envelope. Precision, crosswind, engine-out and approach goals need validated aircraft-specific references.
- Personal bests keep aircraft, configuration, conditions, assistance and date. Milestones at 3, 5 and 10 clean flights get one modest acknowledgement.
- No XP, currency, unlocks, rankings or daily pressure. Speed, low passes, quick hops and crashes earn nothing. Acknowledgements can be disabled without disabling statistics. Failure practice stays visible and is never shamed.
- Saved-variant recording first needs a launch receipt proving that the frozen aircraft matches the saved UUID and revision. An ancestor ID is not proof. It also needs reviewed contact profiles and separate parent and child lifecycles.

These are simulator practice records, not proof of real-world proficiency.

## 8. Implementation phases

| Step | Outcome | Status |
| --- | --- | --- |
| UI-FS-00 | Ownership, eligibility and support-role review | Code delivered; full qualification open |
| UI-FS-01 | Schema, rules and reducer | Code delivered; full qualification open |
| UI-FS-02 | Detector, adapter and lifecycle receipts | Code delivered; full qualification open |
| UI-FS-03 | Store, recovery, resets and deletion ([UI-FS-03-R1](../research/flight-statistics/UI-FS-08-R1/README.md#ui-fs-03-r1--deletion-commit-and-recovery-2026-11-07)) | Code delivered; full qualification open |
| UI-FS-04 | App ownership, attachment and holds | Code delivered; full qualification open |
| UI-FS-05 | Screen, widget and labels | Code delivered; full qualification open |
| UI-FS-06 | Counter and history management ([UI-FS-06-R1](../research/flight-statistics/UI-FS-08-R1/README.md#ui-fs-06-r1--admission-context-and-history-2026-11-07)) | Code delivered; full qualification open |
| UI-FS-07 | Goals, milestones and saved variants | Optional, pending; after the P0 gates |
| UI-FS-08 | Combined verification, cost, packaging and human review | Pending |

Consolidate this plan into the guide when UI-FS-08 closes.

## 9. Decisions to keep

- The observer stays outside physics, so statistics can never change a flight.
- Aircraft and pilot resets are independent because they are requested features. Clear window labels solve the confusion.
- Unknown damage stays unknown. There is no generic landing-quality score, because aircraft-specific references are not validated.
- Statistics use physical contact evidence, not repair costs, so economics changes cannot rewrite history.
- Records are a local practice tool. Checksums detect accidental corruption, not cheating.
- Floats, skids and rotorcraft wait for their own profiles.

## 10. Edge-case tests

Integer events must match exactly. Durations allow one tick per boundary.

| Case | Expected result |
| --- | --- |
| E01 Rejected Fly, taxi, short hop | No flight, landing or airborne time |
| E02 Takeoff, 60 s, full stop, End | One start, completion and landing; 60 s; End adds nothing |
| E03 Air start, normal landing | One start without takeoff credit; one completion |
| E04 Two touch-and-goes, final stop | One flight, three landings, 3/3 |
| E05 Ten wheel contacts with recontact under 2 s | One episode, at most one landing; a hard impact while settling makes it fail |
| E06 Go-around without contact | No landing event; time kept |
| E07 Taxi collision with repeated messages | One ground crash, no flight, no hold time |
| E08 Tree crash; belly crash | One crash each; only the belly crash is a failed touchdown |
| E09 Prop strike or fence hit, later stop | No crash unless accepted as an accident; `damaged_stop`, or unknown without provenance |
| E10 Any restart route after a crash | One crash and one restart per successful operation |
| E11 Restart in the air; rejected restart; failed and successful F5 | Accepted actions add one restart; failed ones change nothing |
| E12 Ten minutes of holds | No time or events; timers unchanged |
| E13 Quit or switch while pending | Qualified time kept; no invented success |
| E14 A completes, B crashes, A completes | A streak 2, pilot streak 1; totals reconcile |
| E15 Hide the HUD; reopen the screen 100 times | Same counters; no extra observers |
| E16 Tailwind, spike, teleport, NaN, impulse | Correct TAS and groundspeed; invalid windows excluded |
| E17 Short, active and partial flights; empty denominators | Exact means; exclusions shown; no false 0% |
| E18 Kill at each write stage | Old or new complete state, never mixed |
| E19 Older checkpoint, repeated replay, hot reload | No duplicate or replayed contribution |
| E20 Reset each scope, cancel, relaunch | Only the chosen window moves |
| E21 Delete A, keep B, interrupt the purge | B unchanged; no joined streak; deleted data never returns |
| E22 Old, corrupt or future schema; full disk; two writers | Known data kept, future data untouched, visible errors |
| E23 Changed livery or configuration; removed aircraft; P1 variant rename or delete | Stable identity and old names; no fallback merge |
| E24 Natural Random, failure, companion, Workshop, helicopter | Eligible flights tagged; excluded ones write nothing |
| E25 EN/ES, 200% text, keyboard, gamepad, Back, Cancel | Controls reachable; focus returns; preview matches effect |
| E26 10,000 flights and 100,000 events | A10 and A12 pass; no unbounded samples |
| E27 Nose, tail or belly support; slow 10 s climb; level departure | Supported time adds nothing; takeoff backfills the full run |
| E28 Missing support mapping; moving fuel CG; 0.5 s support then takeoff | Landing credit unavailable; datum-O speed; exactly one touch-and-go after rearm |
| E29 Prop strike, damaged stop, takeoff without reset | The incident persists; only a clean restart clears it |
| E30 Slow writer; crash after the deletion fence | Real durable position shown; recovery moves forward |
| E31 Aircraft reset, later pilot reset; touch-and-goes then crash | Windows labelled; 2/2, 0/1 and one crash shown together |
| E32 Workshop trial from a paused flight | Trial writes nothing; the parent flight resumes unchanged |

## 11. Measurable acceptance criteria

| ID | Pass criterion |
| --- | --- |
| A1 Scope and lifecycle | E01, E03, E12–E14, E24 and E32 pass. The session survives Home and aircraft switches, and a clean relaunch starts a new one. Excluded launches write zero bytes; a Workshop trial may only flush its parent |
| A2 Metric correctness | Section 3 formulas and invariants pass E02–E06, E08, E09, E17, E27 and E29. Partial exclusions are visible |
| A3 Speeds | E16 and E28 at 240 Hz in calm, tailwind and crosswind: within `1e-6 m/s` before rounding, no spike accepted |
| A4 Aggregates and resets | E14, E20, E21, E23 and E31. Rebuilt and incremental results match; deletion creates no streak |
| A5 Events and noninterference | E05, E07–E13, E16 and E27–E29 at different render rates. 100 repeated notifications add nothing. Checkpoints and replay are byte-identical with the observer on or off |
| A6 Recovery and upgrades | E11, E18, E19 and E22. Acknowledged saves survive a process interruption; recovered time never exceeds them |
| A7 Fault safety | Failure at every write, migration, reset and deletion stage, including E30, shows complete old or new state, or unavailable after a committed fence |
| A8 Screen and comprehension | Every flow works by keyboard and controller in EN/ES. For E31, at least one beginner and one experienced RC pilot explain what touchdown success excludes, what breaks a streak and which window each total uses. A misreading requires a change and a repeat |
| A9 Widget and readability | Counters match the screen within 100 ms. 1080p at 100% and 200% text has no clipping and ≥4.5:1 secondary contrast. Then higher resolutions, then 720p. In-flight readability needs a person |
| A10 Bounded cost | On named hardware at 1080p: detector plus adapter p95 ≤50 µs per tick, no tick file access. With 10,000 flights and 100,000 events: first history page ≤200 ms, next pages ≤100 ms, and no main-thread stall over 2 ms from saving. Report host, build, storage and p50/p95/p99 |
| A11 Optional goals (P1) | Off by default. Restart, deletion, hops, speed and low passes cannot advance milestones. One beginner and one experienced pilot complete a goal |
| A12 Integration | Focused suites, affected regressions, the debug smoke and the full suite pass. 100 attach/detach cycles leave counts at baseline. Upgrades keep `user://` history. No golden or solver change, and tests never touch private settings |

Use the [checked runner](../tools/shared.md#one-godot-script) with the `test_flight_statistics_*`, `test_statistics_*` and `test_ui_statistics` suites, and the [debug scenario](../../tools/debug/scenarios/flight_statistics.txt).
