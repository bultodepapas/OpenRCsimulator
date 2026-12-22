# FPV settings: import rules, support states and cases

**Status:** partly built. [rates.gd](../app/physics/multirotor/rates.gd) holds two Betaflight 4.5.2 rate families, strict validation, a profile identity hash and a bounded CLI importer; tests are in [test_mr_rates.gd](../app/tests/test_mr_rates.gd). **Nothing in the app calls the importer yet:** there is no rates screen, profile storage, preview or apply action (DR-14/15). Code cites §5 by step number, so keep the numbering. Evidence per setting: [07](07_BETAFLIGHT_INAV_SETTINGS_RESEARCH.md).

## 1. Decision

Offer a familiar racing-drone settings workflow with truthful simulator behavior. A Betaflight or INAV control becomes active only when OpenRC has its algorithm, sampling, state and tests. Keep three things apart in data and UI: the **imported document**, the **OpenRC candidate**, and the **active accepted configuration**. Showing a value does not activate it.

Betaflight 4.5.2 rate math is the only compatibility target. Other versions and families need their own qualification, even when an equation is unchanged.

## 2. Support states

| State | Meaning | What the player sees |
| --- | --- | --- |
| supported_math | A pure transform with independent reference evidence | Family, source pin and scope |
| supported_simulator | An OpenRC law with its own parameters and tests; not the firmware's | The law and its values |
| retained_metadata | Kept with its source, no effect | Why it is inactive |
| unsupported_active_request | Outside the admitted capability | Apply is blocked; a narrower import is offered |
| invalid_or_unresolved | Unknown source, unit, default, scope or mapping | Line, reason and what is missing; no guess |

Recognized, parsed, valid in the source, admissible at run time and qualified are five different properties. A partial import must be named **Pilot controls only**, never "Betaflight setup imported". Today's importer returns `accepted`, `ignored`, `refused` and `defaults_used` lists, not these five states.

## 3. Who owns what

| Domain | Rule |
| --- | --- |
| Input device | USB axis mapping and calibration. A firmware PWM range is not a USB calibration |
| Pilot response | Rates, caps, throttle curve and admitted input filter |
| Flight controller | OpenRC SI gains, filters, integrator and allocation; part of the configuration identity |
| Sensors and schedule | Sample clocks, noise, telemetry and delay, with checkpointed history |
| Physical build | Vehicle data. A settings import never replaces mass, motors or pack |
| Lifecycle and rules | Arming, recovery and race policy |
| Presentation | OSD, units, camera, VTX labels. Never changes physics |
| Provenance | Source document and hash, adapter version, support report |

## 4. Schema for stored profiles (open)

The current profile format is `openrc-rates v1`: family, pinned source, per-axis raw integers and a SHA-256 identity. A wider settings file should be separate from aircraft data and from the checkpoint, and should keep:

- firmware, version, commit, target and export kind; raw source hash; grammar version; command order;
- separate profile collections with their original indices, and the active selection of each;
- per value: canonical key, value and unit, source key, raw value and unit, line, origin (explicit, default, derived, unknown), support state and law;
- a canonical serialization that rejects nonfinite numbers.

**Values that must not be merged:** BF alignment in degrees and INAV in deci-degrees; BF landing time in seconds and INAV off delay in deciseconds with a special zero; 0-based BF and 1-based INAV profiles; capacity in mAh and mWh; mechanical RPM, electrical RPM and packet units (only an even pole count is physical); VTX power index and mW; curve family and full firmware signal path. Evidence: SET-17, 23–26, 28, 29, 31, 33.

## 5. Import is a bounded data transaction

### Parse and resolve

1. Read into an isolated candidate with fixed limits on bytes, lines and bytes per line. Overflow is refused before anything changes. **Built:** see `IMPORT_MAX_BYTES`, `IMPORT_MAX_LINES` and `IMPORT_MAX_LINE_BYTES`. They are product limits, not firmware properties.
2. Identify a supported grammar and version. Conflicting headers fail. **Built:** only a Betaflight 4.5.2 header is accepted.
3. Parse allowed statements only. Never execute, evaluate, send or flash the text. **Built.**
4. Treat `defaults`, `batch` and `save` as inert document markers. A reset marker returns the staged values to a verified baseline; when the baseline is unknown, it discards every earlier value and selection. It never resets the flight. **Built:** the 4.5.2 baseline is not pinned, so earlier rate data is dropped.
5. Resolve values in their own profile scope; the last assignment wins inside it. **Built,** with one difference from the proposal: an unknown command is **listed as ignored**, not treated as a blocker. A rate value outside any profile block, or a malformed one, fails the import. Repeated assignments are not reported as overrides.
6. Resolve the active profile from the final restoration selector, never from the last block. If it is missing or ambiguous, leave it unresolved and let the player choose. **Built.**
7. Fill omitted values only from an exact default manifest for that version and target. **Built as a refusal:** `PINNED_DEFAULTS` is empty, so a `diff` that omits a needed field fails.
8. Convert units and check domains, dependencies, sample-rate limits, mappings and modes. **Built for rates only.**
9. Show a complete preview: effects, original units, selection, changes, inactive items and blockers. **Open.** The report lists carry the data for it.

### Apply and reset (open)

- Every change to input, rates, controller, sensors, build or lifecycle goes through a held reset whose new state is **disarmed**. No live tuning in flight.
- Opening settings in flight freezes the accepted state. Moving ARM to OFF during that hold is evidence for later, not a disarm.
- If the session is still armed, offer a clearly named **Reset to pad and apply**, and show that it ends the race attempt. Ordinary Apply must never reset silently. Cancel restores the held session and uses no arm evidence.
- Prepare the whole candidate first. Failure leaves the old session, recorder, race and selection intact. Success publishes configuration and state together, keeps the old attempt's result, and needs a fresh arm.
- If the recorder or UI fails after the commit, keep the new state, pause, and mark the recording incomplete. Do not roll back.
- Purely visual settings can apply at once.

## 6. Signal order

Device calibration → one deadband owner → pilot frame → throttle policy, rates and caps → setpoint filter → controller → bounded allocation → drive cut → physics. A firmware-equivalent path must copy that firmware's real order; a throttle limit, TPA input or D filter in another place changes the result.

Every added filter, latch, integrator, window, counter or random state changes the controller layout version and must roll back and restore. No stateful control code runs in a render callback, a property setter or an RK stage.

## 7. Sampling and filters

The feedback stream is 240 Hz, so its limit is 120 Hz, and a filter below that can still have too much delay. Before any advanced filter is active it needs a sensor sample law, bandwidth and anti-alias path; independent impulse, step, broadband and moving-tone tests; measured phase and startup behavior; bounded cost; and exact restore. Until then it stays inactive with a named reason. Never change an imported cutoff to make it run.

## 8. Settings screen (open)

| Section | First version | Only with an admitted capability |
| --- | --- | --- |
| Receiver | Source, mapping, polarity, deadband, throttle type, live axes | Firmware receiver timing |
| Rates and throttle | Family, per-axis values and caps, curve plot, profile | Firmware throttle curves |
| Controller | Law and gains; requested, allocated and produced response | TPA, anti-gravity, relaxation |
| Filters and timing | Real sample clock and current filters | Dynamic and RPM notches, faster sampling |
| Motors and power | Motor map, spin, idle and output bounds, pack | Dynamic idle, voltage compensation |
| Modes | Acro, Angle, turtle, bindings, arm-block reason, recovery | Horizon, launch aid, RF-loss drill, navigation |
| OSD and view | Units, layout, horizon, camera | Packed firmware layouts, video breakup |
| Profiles and logs | Preview, apply, identities, replay capture | Blackbox export |

Start from the product's own tune, not firmware reset values. Show pending and applied values, allow cancel, and explain disabled controls in plain words. Design for 1920×1080 first, in English and Spanish. Keep camera tilt, sensor alignment and horizon compensation as three settings.

## 9. Packages

P17 (schema and import), P18 (pilot subset and screen), P19a/b (faster sampling, then filters), P20 (optional modifiers) and P21 (identity, recording and export) are tracked in [05](05_VALIDATION_AND_IMPLEMENTATION_BACKLOG.md#optional-packages).

## 10. Import and configuration cases

The rates importer is tested under CTRL-08/09. No test names the IDs below.

| ID | Case and required result |
| --- | --- |
| IMP-01 | Exact version and default manifest resolve; an unknown version or build stays unresolved |
| IMP-02 | BF profile 0 and INAV control profile 1 with final selectors: right collections, no leakage |
| IMP-03 | Full `diff all` against a partial snippet: a choice is requested when evidence is missing |
| IMP-04 | INAV 9.0 defaults read under 9.1: show the drift or report unknown |
| IMP-05 | Alignment 90 and a zero timeout keep each firmware's unit and meaning |
| IMP-06 | Values before `defaults` with an unknown baseline never survive, even if only another axis is set later |
| IMP-07 | Oversized, truncated, malformed or command-like text: bounded refusal, no execution, no partial change |
| IMP-08 | Rates-only scope reports excluded PID, navigation and VTX fields. Proposed: an unclassified statement blocks; the code ignores and lists it |
| IMP-09 | A filter above the band, or missing RPM telemetry: blocked or narrowed, never faked |
| IMP-10 | Missing, duplicate or inconsistent channels, motors or profile links: refused |
| CFG-01 | Preview, cancel, failed prepare, success, and observer failure after commit |
| CFG-02 | Settings opened while armed: ARM OFF, ordinary Apply, cancel, then Reset to pad and apply |
| CFG-03 | A checkpoint during filter, idle or launch state restores exactly |
| CFG-04 | A refused tick after a profile change consumes no input and records no row |
| CFG-05 | Only OSD units or VTX labels change: identical physics and race result |
| CFG-06 | 1/2 diagnostic logging keeps its phase; the full replay stays complete |
| CFG-07 | An imported crash-recovery or turtle setting adds no reverse drive and clears no latch. The built-in turtle mode is a separate OpenRC law |
| CFG-08 | Direct launch, Home, invalid preset and fresh export use the right data |

State the comparison level of every test: equation, extracted source, full firmware, OpenRC, replay, device timing or physical flight. They are not interchangeable.
