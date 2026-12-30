# D11g — The Stik's own rate derivatives in the oracle

2026-10-07 · **Status: implemented and verified. The oracle data decision is made (owner delegated it); the Stik oracle's Cmq, CLq and Cnr are derived from its verified local model, and the downwash lag acts in both regimes. All four D11b responses are accepted within ±15% through α 0–11°.** Main-line ROADMAP M1 follow-up D11g; closes the [decision brief](../oracle-data-decision.md).

## R02 provenance qualification for v4

The current R02 derivation gives ARP Cmq **−8.082**, CLq **2.357**, and Cnr **−0.136** at the 15 m/s level trim. The aircraft records retain their original v3 source strings; “current” in those strings describes when they were derived. Updating those strings would also change the aircraft configuration identity.

For this specific transition, the v3 solver was reconstructed from `630c8a5d7e3a89d22176b256bba47a38a56e3413` on the project, aircraft, wheel data and derivation script at `4f0ca86823a2398e668d63abbcb2d09a5a15974d`. In the two reconstructed projects only `aero.gd`, `aircraft_data.gd`, and `wing_polar.gd` differ: the separated-force option and stall-progression continuation. With the pinned Godot 4.8 beta2 on Windows and Linux, the original v3 stored-data check passed, and v3 and v4 returned exactly equal trim conditions, unrounded CG and ARP derivatives, four-significant-digit values, and the 0°, 2°, 4°, and 6° sensitivity rows on each host. The three provenance texts differed only in their law version.

The generator always recomputes the v4 result. Its historical admission is restricted to the beta2 engine source-commit hash, normalized aircraft input, complete LF-normalized solver/input inventory, rounded values, and three individually pinned v3 source strings. The source inventory includes every physics GDScript, wheel profiles, and project settings; the generator itself is checked before and after derivation and excluded from the extra aggregate only to avoid a self-hash cycle. Any change to the qualified inputs or solver requires a new review and reconstruction, even if the displayed values still agree. The updater accepts the same qualified historical records in `--check`; its explicit `--write` advances the three source strings to the newly generated current law and consequently changes the aircraft configuration identity. Do not refresh the qualification hashes without reproducing and reviewing the comparison.

For v0.2.3, the complete 140-file normalized inventory was compared against `c912ee8e774d8439e6c9a31b6d6ab325421cbcde`: 139 inputs were identical, and `app/project.godot` changed only `config/version` from `0.2.2` to `0.2.3`. The previous aggregate was `f676516ffbad54911a4fead1daf0d1cf5fc4351819761ed5566b6f59226cb57f`; the metadata-only renewal is `b0c8111473cc50a3ce28751a801f1981e1011325047ca45506985de4307d5946`. Before renewal, both Windows and Linux correctly refused the old provenance; their newly calculated trim, unrounded and rounded derivatives, sensitivity rows, and generated provenance exactly matched the earlier qualified reports. After renewal, both platforms passed; an isolated version-only change to `0.2.4` was refused by the generator and updater on both platforms. The v3/v4 numerical qualification above remains the basis for admission.

### 2026-11-11 release provenance renewal

For v0.2.5, isolated Windows and Linux projects reconstructed baseline
`4dd64ed5c84c8933bf9cb218c122b79dc1b22b62` and candidate
`f29a42c2f45c23ec96254b4146aeb0724720568e` using pinned Godot 4.8 beta2.
Of the 140 prior inventory files, 139 were unchanged and `app/project.godot`
changed only version `0.2.3` to `0.2.5`. Nine airship and multirotor physics
scripts were added; none of the prior physics inputs was removed or modified.
The new complete 149-file normalized aggregate is
`8091f2bc5c168f16558c09b59a6d7582a68387dd00683c4de259593d1d815443`.

On each host, the baseline generator and updater passed; the unmodified
candidate refused only the three historical-source checks. The aircraft input,
trim condition, unrounded CG and ARP derivatives, rounded values, four
sensitivity rows and generated provenance matched exactly between baseline and
candidate. After renewing the two exact-inventory guards, fresh generator and
updater checks passed on both hosts and in the Windows working tree. Separate
mutations of an added physics script and the project version were refused by
both guards on both hosts. All mutations were restored; the aircraft bytes and
historical source strings were not changed. The
[qualification receipt](2026-11-11-release-v025-qualification.json) records the
source, report and checked-log identities.

The initial concurrent Windows imports of copied caches reported engine errors
and were not used as passes. Subsequent sequential checked imports completed
without engine errors, as did both Linux imports and the derivation checks.

### 2026-11-11 H6 wrapper follow-up

The H6 source change at `10db558ffe24e05ec3df5604a8eb66fccb9eb406` routes
13 existing transcendental calls through the existing `math3d` wrappers; the
five-file diff contains only those substitutions and one required preload. Of
the 149 D11g inventory inputs at baseline
`fc3e5d16ad36b2469d0cc29c2703f14f8470d5e1`, 147 are unchanged and only
`physics/airship/airship_data.gd` and
`physics/multirotor/flight_controller.gd` changed. The new complete normalized
aggregate is `28069054e72cb6fa3181f5e5b4e8d3db9dfacf5f81193a9975e95e8d347e8fa5`.

On Windows and Linux, the reconstructed baseline passed both guards and the
candidate initially refused only the three historical-source checks. Trim,
unrounded and rounded derivatives, sensitivity rows and provenance matched
exactly. After renewal, fresh generator and updater checks passed on both hosts.
Separate physics-source and project-version mutations were refused by both
guards on each host and restored byte for byte. The Stik bytes and historical
source strings remain unchanged. The receipt's `h6_followup` records this
comparison and its checks; its earlier qualification fields are preserved.
Initial Windows imports of copied caches reported engine errors and were
rejected; clean checked reimports passed.

### 2026-11-12 v0.2.6 release renewal

On Linux x86_64 under WSL2 with pinned Godot 4.8 beta2, isolated projects
reconstructed v0.2.5 (`3d2f60443ffa1cdfa711de20855127327976505d`) and
`249febcce810f746a0b93b219479aa9d08a08d4d` plus version `0.2.6`.
The 149-file inventory retained 147 identical inputs; only the multirotor
controlled plant and project version changed. The complete normalized aggregate
is `5c83d4e5911493abce076bbf979adf7f588f21aa59fd488a80ea1faad87d5bb2`.

The baseline passed both guards. The candidate initially refused exactly the
three historical-source leaves; normalized aircraft input, trim, unrounded and
rounded derivatives, sensitivity rows and generated provenance matched exactly.
After renewal, fresh generator and updater checks passed. Disposable source and
version mutations were refused by both guards and restored byte for byte. The
aircraft bytes and historical provenance remain unchanged. The
[qualification receipt](2026-11-12-release-v026-qualification.json) retains the
reports and checked-log identities. This renewal did not rerun the Windows D11g
reconstruction locally; required release CI and native platform checks remain
separate evidence.

The subsequent v0.2.7 metadata renewal reconstructed the v0.2.6 tag
`0cdb3cfd2cb4fca6d71cf508555501c153e15f37`. Of the same 149 inventory paths,
148 were unchanged; only `config/version` advanced to `0.2.7`. The normalized
aggregate is `291e82dd6530ca66dfa1a70b3c98e49fa5236ab5e9f81d51cbe8a793844c276b`.
The Linux baseline passed, the initial candidate refused exactly the three
historical-source leaves, and every retained numerical/provenance field matched
exactly. Renewed checks passed; separate source/version mutations were refused
and restored. The [v0.2.7 receipt](2026-11-12-release-v027-qualification.json)
retains the exact comparison and command/check identities, with the same
Linux-only scope. The failed v0.2.6 publication candidate did not invalidate its
independent D11g comparison.

### 2026-11-14 v0.2.8 release renewal

On Linux x86_64 under WSL2 with pinned Godot 4.8 beta2, isolated projects
reconstructed the v0.2.7 tag `e766561c7cebc6b0d69b650449ace66f8b225cc2` and
`b80a4b214878e97313d2f93901b32174bb0713ea` with version `0.2.8`. Of the 149
qualified inventory paths, 148 were unchanged; only `config/version` changed.
The complete normalized aggregate is
`66bf3b51214237e1a1d0dca77014f8b7c1276c8f23248694420406e625ef4255`.

The baseline passed both guards, while the initial candidate refused exactly
the three historical-source leaves. Normalized aircraft input, trim, unrounded
and rounded derivatives, sensitivity rows and generated provenance matched
exactly. After renewal, fresh generator and updater checks passed; separate
physics-source and version mutations were refused by both guards and restored
byte for byte. A further restored check passed. The aircraft bytes and historical
provenance remain unchanged, and the working-tree inventory and guards matched
the checked candidate after line-ending normalization. The
[qualification receipt](2026-11-14-release-v028-qualification.json) records
report and checked-log identities. Both checked imports completed without engine
errors; the baseline reported eight OBJ material warnings and the candidate had
none. The candidate reused the baseline project's imported-resource cache; both
imports shared an XDG profile isolated from the user's profile. This renewal did
not rerun the Windows reconstruction; release CI and native checks remain
separate evidence.

### 2026-11-15 macOS inventory renewal

On macOS arm64 with pinned Godot 4.8 beta2, isolated projects compared baseline
`bdeb1a0a354207a18d2f0b6f11f17ca1fcf9953c` and candidate
`f5219d7d682a7f2470bbf2af88c2cf64c1fe7833`. Of 149 qualified inputs, 148
matched; `app/physics/multirotor/flight_controller.gd` contains a substantive
inherited controller source-readiness change. The new complete normalized
aggregate is `57453acc5a6c1a1cda23bac423467ef172cabdec0001e503e91e56e2a2da6653`.

The baseline generator passed, while the unrenewed candidate refused exactly
three historical-source checks. Aircraft input, trim, unrounded and rounded
derivatives, sensitivity rows and generated provenance matched exactly. After
the two inventory guards were renewed, the generator and updater passed. Both
rejected historical provenance after separate physics-comment and project-version
mutations; the updater used a fresh report for each. Both mutations were restored
and the checks passed again. Aircraft
bytes and historical source strings remained unchanged. The
[qualification receipt](2026-11-15-macos-inventory-renewal.json) binds the
reports, logs and retained evidence archive. This M1 result establishes sampled
model consistency only; it does not establish general equivalence or physical
validation.

This establishes model consistency only for these inputs and sampled conditions, not general equivalence of the laws or physical validation. The original 2026-10-07 values and checks below describe the earlier D11g decision, not the present R02 values.

## Decision

Option 2 of the brief now, option 3 later as held-out validation (DECISIONS.md, 2026-10-07):

| Coefficient | Before (UltraStick 25e) | Now | Why |
| --- | ---: | ---: | --- |
| Cmq | −13.5664 | **−7.476** (derived) | The local tail's static pitch damping. Cmα̇ (−3.59) is no longer lumped in: it comes from the downwash lag state, in both regimes |
| CLq | 6.1639 | **2.951** (derived) | Same tail; closed form 2·a_f·(S_t/S)·(l_t/c) = 3.13 |
| Cnr | −0.1833 | **−0.1319** (derived) | Fin invariant −2(l_v/b)·Cnβ_fin plus wing profile −CD0/3 = −0.1324 (D11f); the borrowed value contradicted the data's own fin-derived Cnβ |
| Clp | −0.4496 | kept (borrowed) | The local value is ×1.10 and 3-strip coarse (≈ 12% above converged); the borrowed value is closer to the converged estimate. A strip-refinement step decides |
| Static, control, polar | 25e / derived | kept | No verified Stik replacement yet: the local model has no dihedral or fuselage, and the borrowed polar cannot be split (D11f) |
| Clr, Cnp, CYp, CYr | 25e | kept | Not verified; see findings |

**Why not keep the borrowed values:** they are another airplane's, and two of them contradict the Stik's own data. **Why not wait for measurements:** until the field kit, flight would keep a 20–30% damping change across α 8–12°, where an approach flies. Measured identification (VAL-5/6) will be compared against these values as held-out evidence, never fitted into them.

## Model

- **Generator:** [`research/aero/d11g/derive_rate_derivatives.gd`](../../../../research/aero/d11g/derive_rate_derivatives.gd) measures the local strip model at the 15 m/s level trim (α 4.26°), about the CG, controls neutral, lag settled. The original console output was not committed; the reported values and regression evidence are retained below. The values are flat across α 0–6° (Cmq −7.47…−7.48, Cnr −0.134…−0.131, CLq 3.08…2.91). Closed-form tail and fin formulas from the same data agree within 1% for Cmq, 6% for CLq and 0.4% for Cnr.
- **Lag in the oracle:** `Aero._global_loads` takes the lagged wing CL. Its static coefficients already contain the settled downwash; a lagged CL turns the tail angle by k_ε·(CL_wing − lag) on the free tail slope, at the tail's arm. That adds lift and pitching moment exactly as the local tail does. Settled, it adds nothing (byte-identical); NaN (trim, static solves) is the old path.
- **Flight modes carry the lag:** `FlightModes.analyze` adds the lagged CL as a ninth state, ẋ = (CL_wing − x)·V/l (the session's lag in continuous form), and the longitudinal block becomes 5×5 with one more real root. Aircraft without the lag (Extra, P-51, Avanti) are unchanged.

**RC-scale finding:** the tail's delay is not quasi-steady here. At 15 m/s τ = l/V = 51 ms and the short period is 9 rad/s, so ωτ ≈ 0.46. A lumped Cmα̇ (what the borrowed Cmq did) mispredicts the pitch response: kicked by 0.6 m/s in w, the nonlinear flight's pitch rate is predicted within **0.97%** of its peak by the 9-state linear model, but misses by **27%** with no lag state and **30%** with Cmα̇ lumped into Cmq.

## Proof

- [`test_damping_regimes.gd`](../../../../app/tests/test_damping_regimes.gd), 20 checks: `KNOWN_DEFECTS` is empty. Worst ratios through α 0–11°: **Clp ×1.098, Cmq ×1.011, Cnr ×0.970, CLα ×1.000**, all within ±15%. The data equals the local model at the 15 m/s trim within 0.5% (Cmq −7.4763, CLq 2.9506, Cnr −0.1319), so a geometry change that is not rerun through the generator fails.
- [`test_downwash_lag.gd`](../../../../app/tests/test_downwash_lag.gd), 14 checks: the oracle's plunge-measured Cmα̇ (−3.437) equals the local one (−3.424) within 0.4%; a settled lag leaves the oracle loads byte-identical (2000 states). Effective pitch damping Cmq + Cmα̇: local −10.93, oracle −10.95.
- [`test_yaw_damping.gd`](../../../../app/tests/test_yaw_damping.gd), 4 checks: oracle Cnr within 0.1% of the Stik-consistent value.
- [`test_modes.gd`](../../../../app/tests/test_modes.gd), 42 checks: a 5×5 known-answer eigenvalue case; the lag root is real and at 0.7–1.0 × V/l (−12.0, −16.8, −27.8 1/s at 10, 15, 25 m/s); the time-domain check above. Bands re-recorded:

| Mode (15 m/s / 25 m/s) | Before | After | Cause |
| --- | --- | --- | --- |
| Short period | 1.495 Hz ζ 0.74 / 2.427 Hz ζ 0.75 | 1.429 Hz ζ 0.78 / 2.305 Hz ζ 0.81 | Cmq + lag state |
| Phugoid ζ | 0.26 / 0.74 | 0.21 / 0.64 | CLq, Cmq |
| Dutch roll ζ | 0.29 / 0.28 | 0.24 / 0.23 | Cnr |
| Spiral λ (1/s) | +0.034 / −0.0002 | **+0.086 / +0.032** | Cnr: doubling time 8 s / 21 s |

  At 10 m/s (local regime, data unused) only the lag state changes the modes: short period ζ 0.52 → 0.60. Cnr moves the spiral most, as D10 predicted. The spiral's sign depends on Clβ·Cnr − Cnβ·Clr, and Clβ and Clr are still borrowed, so a hands-off bank-drift test on the real Stik (VAL) decides it; the flight-identified US120 is spirally stable.

- **Slow-flight test pilot:** `test_envelope`'s flown stall moved from 9.60 to 9.99 m/s (5.0% above the 1-g CL_max speed 9.51) and its linear-oracle fixture no longer held below 0.9 V_s. Cause: the scripted altitude-hold PD (gains tuned 2026-10-05) over-controlled the lower static pitch damping, α overshot ~2° and the wing stalled dynamically. The fixture without an envelope also has no lag, so it carried Cmq without its Cmα̇. A gain sweep on the old and new physics showed that adding the pilot's own pitch-rate damping (kq = 0.5 stick per rad/s) makes the result independent of the step: both stall at 9.68 m/s, and the linear oracle holds to 8.21 / 8.19 m/s. `Maneuvers.SLOW_FLIGHT` now has kq; kp and kd are unchanged.
- **Golden flights (deliberate):** with D11g switched off on a scratch copy (borrowed Cmq/CLq/Cnr, oracle lag disabled) all four goldens replay to 1e-15. With it, roll_15, pull_throttle and rudder_doublet move by 1.99, 9.14 and 0.33 m; glide_15 stays within 3e-11 m. All four were re-recorded and replay exactly; inputs unchanged.
- **Mutation checks** on a scratch copy, each caught: oracle lag disabled (test_downwash_lag, test_modes ×7), lag moment arm sign flipped (test_downwash_lag), flight modes without the lag state (test_modes ×13), borrowed Cmq restored (test_damping_regimes ×2), CLq off by 8% (test_damping_regimes).
- **Other consumers:** `test_dynamics` checks the 9×9 Jacobian and its gyroscopic term with the lag held. The P-51, Extra and Avanti modes and handling tests are unchanged (no lag).
- **Sensitivity sweep regenerated** ([results.md](../../../../research/sensitivity/results.md)): 15 m/s baseline equals the new `test_modes` bands. US120 comparison: short period 1.07× → 1.02×, spiral τ −21 s → −9.8 s (the US120 is stable). 25e comparison: short-period ζ 0.75 → 0.80 (flight ID 0.83), frequency 0.87× → 0.83×. In the D10 ranking the spiral is less sensitive to fin area (137 → 40%) and Cnr (107 → 32%), because the pole moved away from neutral.
- **Ground figure-eight margin:** `test_ground_friction`'s idle figure-eight at 30% steer lifted the inside wheel for 299 ticks. Each change alone kept it down; together the Stik's lower yaw damping gives ~3% more yaw rate. Before D11g the inside wheel already kept only 0.45 mm of its ~20 mm static compression: idle accelerates the airplane through the left loop toward the tip-over limit. The fixture now uses the session's real aux layout (it had replaced it with a 4-entry legacy array, which drops the lag), steers 22% (4.4°) and requires ≥ 1 mm compression explicitly: 1.60 mm now, 2.17 mm with the old physics. Other ground fixtures that set a 4-entry aux (deliberately without E3b1 anchors) also run without the lag; at taxi speeds its effect is negligible, but a layout guard is a follow-up.
- **H7 checker:** its branch anchor follows the new `_global_loads(…, downwash_cl)` call; all four goldens replay under one-ulp perturbations.
- **Full suite:** `app/test.sh` with its own `XDG_DATA_HOME` exits 0 (103 sections) both in the shared tree (other tracks' work in progress included) and in a clean worktree with HEAD plus only this change.
- **Cost:** the oracle path now evaluates the wing CL once per loads call (Stik only). Stik physics 274–282 → 324–329 µs/tick, stalled flight 264–273 → 321–336 µs/tick (3 runs each, shared host): +50 µs, inside the 500 µs budget. Gate P's limiting P-51 has no lag and is unchanged. Optimisations if needed: reuse the local wing CL in the blend, or a column-mean form of the induced map in attached flow (must stay the exact input of the lag).

## Findings for later steps

- **Cross-rate derivatives disagree:** the local model gives Cnp −0.013 to −0.096 over α 0–6° (≈ −CL/8, classic wing theory), the borrowed value is **+0.118**, an opposite sign across the blend. Also CYr 0.247 vs 0.15 and Clr 0.04–0.12 vs 0.109. These need their own verification (proposed D11h) before any replacement.
- **CLadot** (borrowed 1.97) is unused by the code; the lag now supplies the tail's CLα̇.
- **First-order lag vs pure delay:** at ωτ 0.46 a pure transport delay has ~17% more quadrature (damping) and ~40% less in-phase effect than the first-order lag. A delay line would be the next refinement if VAL short-period data demand it.
- **Clp:** the converged-strip question (D11d) is now the only damping derivative still borrowed.

### 2026-11-18 source renewal after servo, Creator, crash and EdgeTX edits

The comparison ran on Linux x86_64 (WSL2, LF clone) with pinned Godot 4.8 beta2. Baseline was `e488ef765`; candidate was `fe296f1c3`.

- **Inventory:** it grew from 149 to 151 inputs. `slew_interval.gd` and `slew_trajectory.gd` were added.
- **Changes:** eight inputs changed, seven physics sources and `app/project.godot`.
- **Aggregate:** the new normalized value is `006037e924b555b79fd92243a415b3926823eeebf4b4424ff62a67f8de19807e`.

The baseline generator passed, and the unrenewed candidate refused exactly the three historical-source leaves. Aircraft input, trim, unrounded and rounded derivatives, sensitivity rows and generated provenance matched exactly.

After the two inventory guards were renewed, the generator and the updater passed. Both refused a physics-comment mutation and a project-version mutation; both were restored, and the checks passed again. Aircraft bytes and historical source strings are unchanged. The [receipt](2026-11-18-source-renewal.json) binds the six reports. This is a Linux software provenance renewal, not a Windows reconstruction or physical validation.

### 2026-11-19 v0.2.9 release renewal

On Windows 11 with pinned Godot 4.8 beta2, a disposable sparse worktree of baseline `894357de8` compared `config/version` `0.2.8` with `0.2.9`. Of the 151 aggregated inputs, 150 were unchanged; only `app/project.godot` changed. The new aggregate is `2062c5d835be9f84482632da33fdd712808da70877b742a919052fe4c02ad313`.

The baseline passed both guards, and the unrenewed candidate refused exactly the three historical-source leaves. Every other report field, including the normalized aircraft input, trim, unrounded and rounded derivatives, sensitivity rows and generated provenance, matched exactly. After renewal, both guards passed; a physics-comment mutation and a version mutation were each refused and restored, and the checks passed again. The [receipt](2026-11-19-release-v029-qualification.json) binds the six reports. This is a Windows software provenance renewal, not a Linux reconstruction or physical validation.

### 2026-11-19 v0.3.0 release renewal

On Windows 11 with pinned Godot 4.8 beta2, disposable sparse worktrees compared the v0.2.9 tag `b2f81d177` with `79aa82015` at version `0.3.0`. Of the 151 aggregated inputs, 149 were unchanged. `app/project.godot` changed only its version; `app/physics/resource_event_step.gd` carries the audit's event-root repair from `d736ee8a2`, which had already made CI refuse the old guard. The new aggregate is `5413312f534da9f0f3539ccc17bc2a55154dcf7c39750d115807393050a5f906`.

The baseline passed both guards, and the unrenewed candidate refused exactly the three historical-source leaves. Every other report field, including the normalized aircraft input, trim, unrounded and rounded derivatives, sensitivity rows and generated provenance, matched exactly. After renewal, both guards passed; a physics-comment mutation and a version mutation were each refused and restored, and the checks passed again. The [receipt](2026-11-20-release-v030-qualification.json) binds the six reports. This is a Windows software provenance renewal, not a Linux reconstruction or physical validation.

### 2026-11-21 v0.3.1 release renewal

On Linux under WSL2 with pinned Godot 4.8 beta2, isolated projects compared the v0.3.0 tag `85840cca7` with `a1663d6b7` at version `0.3.1`. Of the 151 baseline inputs, 145 were unchanged. Five physics scripts and `app/project.godot` changed, and the ground-vehicle scenery-wall script was added. The new 152-file aggregate is `4430342a0061e95b7c35002afb820a96831baa7b41f03f8598cd889698fa5148`.

The baseline passed both guards. The unrenewed candidate refused the three historical provenance leaves. The normalized aircraft input, trim, unrounded and rounded derivatives, sensitivity rows and generated provenance matched exactly. Both guards passed after renewal, refused independent physics-comment and version mutations, and passed again after restoration. The [receipt](2026-11-21-release-v031-qualification.json) binds the six reports.

### 2026-11-21 v0.3.2 release renewal

On Linux under WSL2 with pinned Godot 4.8 beta2, the v0.3.1 tag `caa45cee` and the v0.3.2 candidate `b720a502` yielded identical numerical and provenance results. Of the 152 inventory inputs, only `app/project.godot` changed, with the version going from `0.3.1` to `0.3.2`. The new aggregate is `58c12b9ffad2f269d902fca1970665dc11eadb397c9ab8f762fa4f4bc0606230`.

Both guards passed on the baseline and refused the unrenewed candidate. The renewed guards passed, refused independent physics-comment and version mutations, and passed again after restoration. The [receipt](2026-11-21-release-v032-qualification.json) binds the six reports.

### 2026-11-22 v0.3.3 release renewal

The Linux reconstruction used pinned Godot 4.8 beta2 in separate projects.
Of the 152 qualified files, only `app/project.godot` changed, from version
`0.3.2` to `0.3.3`. The normalized aggregate is
`3dc6f62398e28b809aa8cfe39398c74d3d408d7d84070cfbb3b7ca2d8be3685f`.

The baseline and renewed guards passed. Both guards refused the unrenewed
candidate and the separate physics-source and version mutations, then passed
again after restoration. The trim, unrounded and rounded derivatives,
sensitivity rows and generated provenance matched in all six reports.
The [receipt](2026-11-22-release-v033-qualification.json) binds those reports.

### 2026-11-23 v0.3.4 release renewal

GitHub Actions reconstructed `v0.3.3` and the v0.3.4 candidate on Linux with
the pinned Godot 4.8 beta2. Of 152 qualified inputs, only `app/project.godot`
changed. It gained the low-detail ground shader setting and advanced to version
`0.3.4`. The normalized aggregate is
`087df168cefe80a55126fb571281f586f8c7189baedaf22dcd3fdfd5c6114430`.

Both guards passed on the baseline and rejected the initial candidate's three
historical-source leaves. Both passed after renewal, rejected separate
physics-source and version mutations, and passed again after restoration.
The trim, unrounded and rounded derivatives, sensitivity rows and generated
provenance matched across all six reports. The [receipt](2026-11-23-release-v034-qualification.json) binds
the reports and the checked run.

### 2026-11-23 v0.3.5 release renewal

The hosted Linux check reconstructed the v0.3.4 tag and the v0.3.5 candidate with
pinned Godot 4.8 beta2. The only change to the 152 qualified inputs was the
project version. Both guards passed after renewal and rejected separate source
and version mutations. The derivatives, trim, sensitivity and provenance
matched across all six reports. The [receipt](2026-11-23-release-v035-qualification.json) records the
run and aggregate `ad4b79e1b0b3e868c2da770b09ba6e98284abe4c011a047092bf041ea54058b0`.

### 2026-11-28 v0.4.0 release renewal

A local Windows check with pinned Godot 4.8 beta2 reconstructed the `v0.3.5` tag
(`0b4a3998b`) and the v0.4.0 candidate. Three of the 152 qualified inputs
changed:
- `app/physics/glow/flight.gd` (the NK-6b and NK-6d native glow step hooks);
- `app/physics/multirotor/controlled_plant.gd` (FPV obstacle contact);
- `app/project.godot` (the PipelineCacheGate autoload and version `0.4.0`).

The baseline reproduced the pinned aggregate exactly and passed both guards. The
candidate was refused before renewal. After renewal it passed, rejected separate
physics-source and version mutations, and passed again once restored. The trim,
unrounded and rounded derivatives, sensitivity rows and generated provenance
matched across the baseline, candidate and renewed reports. The
[receipt](2026-11-28-release-v040-qualification.json) records the reports, logs
and aggregate `ad4fc92685eff46a3d22de3ba8fbdde26e56881db0d73c44e6a734cba4443bbe`.
This renewal ran on Windows only; the earlier hosted Linux check was not repeated.

### 2026-11-28 v4.0.0 release renewal

The pinned Godot 4.8 beta2 editor under WSL2 reproduced the qualified
baseline with both guards. Of the 152 qualified inputs, only
`app/project.godot` changed, from version `0.4.0` to `4.0.0`. The derivations
agreed exactly on trim, unrounded and rounded derivatives, sensitivity
rows and generated provenance. Both guards rejected the version change
before renewal, passed after renewal, and rejected separate source and
version mutations. The restored candidate passed both checks again.
See the [qualification receipt](2026-11-28-release-v400-qualification.json)
for the inventory, engine and checked-report hashes.

### 2026-11-28 v4.0.1 release renewal

The pinned Godot 4.8 beta2 editor under WSL2 reproduced the v4.0.0
aggregate. The project version was the sole change among 152 qualified
inputs. The baseline and candidate matched exactly on the numerical
results and provenance. Both renewed guards passed, rejected separate
source and version mutations, and passed again after restoration.
The [receipt](2026-11-28-release-v401-qualification.json) records the proof.

### 2026-11-30 v4.0.2 release renewal

The pinned Godot 4.8 beta2 editor on Windows x86_64 reproduced the v4.0.1
aggregate. The project version was the sole change among 152 qualified
inputs. All six derivations matched on the numerical results and
provenance. Both guards rejected the unrenewed version, passed after
renewal, rejected separate source and version mutations, and passed after
restoration. Both checked imports preserved the application source.
The [receipt](2026-11-30-release-v402-qualification.json) records the results.

### 2026-11-30 Extra 300 wheel-profile renewal

The 152-file source inventory changed only in `app/physics/wheel_profiles.gd`.
The new complete normalized aggregate is
`b19315be04a3fe162264ac47057289c4d7a9c234936031f07aa2adbb45396fb6`.
On pinned Godot 4.8 beta2 for Windows x86_64, the reconstructed baseline
passed both guards and the unrenewed candidate refused the three historical
provenance fields. All six derivation reports matched in trim, unrounded and
rounded derivatives, sensitivity rows and generated provenance. Both guards
passed after renewal, refused separate disposable physics-source and version
mutations, and passed again after restoration. The aircraft bytes and historical
source strings were unchanged. Both isolated checked imports preserved every
non-cache app file.

The earlier [Linux integration job](https://github.com/bultodepapas/OpenRCsimulator/actions/runs/46472007555/job/142039374682)
reported the same numerical results at its printed precision and refused the same
three historical-source fields. A post-renewal Linux check is separate and
pending. The [qualification receipt](2026-11-30-extra-300-wheel-profile-qualification.json)
records source, report and checked-run identities. This sampled model-consistency
evidence is not physical validation.

### 2026-12-04 v0.5.0 release renewal

The pinned Godot 4.8 beta2 editor on Windows x86_64 reconstructed the baseline
`d6b1cd395` (the Extra 300 wheel-profile renewal) and the v0.5.0 candidate as two
isolated projects, imported one after the other. Five of the 153 inventory
entries (the 152 qualified inputs plus the generator) differ and none was added or removed:
- `app/physics/aircraft_data.gd` (comment-only change to the substep counts);
- `app/physics/hull_contact.gd` and `app/physics/lake_surface.gd` (lake and bank
  clearance, dry-stencil early return);
- `app/physics/wheel_profiles.gd` (Twin Porter profile registration);
- `app/project.godot` (version `4.0.2` to `0.5.0`, the owner's numbering decision).

The baseline reproduced `b19315be04a3fe162264ac47057289c4d7a9c234936031f07aa2adbb45396fb6`
and passed both guards. The unrenewed candidate was refused by both guards for
exactly the three historical-source leaves (Cmq, CLq, Cnr). Normalized aircraft
input, trim, unrounded and rounded derivatives (ARP Cmq -8.082, CLq 2.357,
Cnr -0.136), the four sensitivity rows and the generated provenance matched the
baseline exactly; only the five source hashes above differ. The new aggregate is
`7593389f363dc27d74ef52b21a3349105f0c2c6bb6d2e1f35370b9fdcd21e7b9`. Both guards
passed after renewal, refused disposable physics-source and version mutations,
and passed again once restored, with the report again equal to the unrenewed
candidate's except for the generator's own hash. Both checked imports preserved
every non-cache app file and the aircraft bytes were unchanged. The new Twin Porter
wheel-profile JSON lies outside the inventory. This renewal ran on Windows only
(no receipt file; evidence stayed in scratch). It is sampled model-consistency
evidence, not physical validation.

On 2026-12-04 a headless post-renewal check on Linux x86_64 (Debian 13 guest, pinned
Godot 4.8 beta2 `cafc17a19`, candidate `8b4a981f5`) passed both guards, and its
report was byte-identical to the renewed Windows report, including trim, unrounded
and rounded derivatives and every source hash of the aggregate.

### 2026-12-11 v0.5.1 release renewal

On Linux x86_64 with pinned Godot 4.8 beta2, isolated projects reconstructed
baseline `d73405fcdc9af01133a7647ce28df273f502e642` and the v0.5.1 candidate.
Only `app/project.godot` changed among the 152 qualified inputs, advancing
`config/version` from `0.5.0` to `0.5.1`. The baseline passed both guards;
the unrenewed candidate refused exactly the three historical-source fields.
Normalized aircraft input, trim, unrounded and rounded derivatives, all four
sensitivity rows and generated provenance matched exactly. The renewed aggregate
is `0e3052428ec0c5c6d28ef161f502b7b6dde9a8aa6712fc6fa8cf3a414c5324a3`.

Both renewed guards passed, rejected separate disposable physics-source and
project-version mutations, and passed again after restoration. Imports ran
sequentially, reusing only the imported-resource cache; the candidate import
preserved tracked app source. Aircraft bytes and historical source strings
remain unchanged. The [receipt and retained reports](2026-12-11-release-v051/qualification.json)
record commands, identities and results. This is sampled model consistency on
Linux, not physical validation or native-package qualification.

### 2026-12-11 v0.5.2 release renewal

The qualified v0.5.1 report was reused after all 153 recorded input hashes
(including the generator) matched the current source and the strict updater
passed. The intervening BAT-15 test-teardown repair lies outside that inventory.
The same pinned engine and Linux x86_64 host were used for the isolated v0.5.2
candidate; only the project version changed among the 152 qualified inputs.
Trim, unrounded and rounded derivatives, sensitivity rows and provenance
matched the retained baseline exactly. The new aggregate is
`291df3239f5ffde7f6d5c0a6f820c1e4eeb9a61549f95d9a90bfb0840c60bb30`.

Both guards refused the unrenewed candidate, passed after renewal, rejected
separate disposable physics-source and version controls, and passed again after
restoration. The candidate import preserved tracked source; aircraft bytes and
historical provenance remain unchanged. The actual working-tree updater also
accepted the isolated candidate report. The [receipt](2026-12-11-release-v052/qualification.json)
retains the unchanged-input comparison, reused baseline identity, candidate
report and checked-runner evidence. This is sampled Linux model consistency,
not physical validation or native-package qualification.

### 2026-12-11 v0.5.3 metadata renewal

The repaired release candidate at `01554a058` plus version `0.5.3` reused the
qualified v0.5.2 report only after all 153 recorded source hashes and the strict
updater matched the current baseline on the same Linux x86_64 host and pinned
Godot 4.8 beta2. Of the 152 qualified inputs, only the project version changed.
The renewed aggregate is
`140db438a6d03c64260e8eb188e0fb1bc67b8749f60c050edd721ce4e38bdf8c`.

The isolated candidate initially refused all three historical-source leaves;
all other numerical and provenance fields matched exactly. Renewed generator
and updater checks passed. Separate physics-comment and version mutations were
refused and restored, then both checks passed again. Aircraft bytes and stored
historical provenance remain unchanged. The [qualification receipt](2026-12-11-release-v053/qualification.json)
retains source and checked-log identities; its [candidate report](2026-12-11-release-v053/candidate-report.json)
and linked baseline retain the numerical comparison. This establishes sampled
Linux model consistency, not physical or native-platform qualification.

### 2026-12-13 audit inventory renewal

The generator and strict updater admitted the historical Stik derivatives on the pinned Linux engine after all 153 baseline source entries were matched to the qualified v0.5.3 revision. The new 154-entry inventory includes changes to the lake, quad, ground vehicle, wind and project configuration. The aircraft bytes, trim, unrounded and rounded derivatives, four sensitivity rows and generated provenance match the baseline exactly. A separate physics-source edit and a project-version change each caused both guards to refuse historical provenance. Restoring the files reproduced the same report byte for byte. [Source inventory and checks](2026-12-13-audit-inventory.json)

### 2026-12-14 release v0.6.0

The strict updater verified all 154 entries of the [audit baseline](2026-12-13-audit-derivatives.json) against the reconstructed audit inputs. Only project settings changed before renewal, adding the Home preview export plugin and setting version 0.6.0. The pinned Linux engine reproduced the trim, full and rounded derivatives, sensitivity rows and generated provenance exactly. Both guards rejected a separate physics edit and version change. Restoration reproduced the [candidate report](2026-12-14-release-v060/candidate-report.json). The [qualification receipt](2026-12-14-release-v060/qualification.json) covers sampled model consistency on Linux only.

### 2026-12-14 release v0.6.1

The strict updater checked all 154 source entries against the [v0.6.0 report](2026-12-14-release-v060/candidate-report.json). Only the project version changed in the qualified inventory. On pinned Linux Godot the numerical and provenance fields matched exactly. Both guards rejected separate changes to a physics source and the project version. Restoring the inputs reproduced the [candidate report](2026-12-14-release-v061/candidate-report.json) byte for byte. See the [qualification receipt](2026-12-14-release-v061/qualification.json) for the checks and limits.

### 2026-12-14 release v0.6.2

The strict updater checked all 154 source entries against the [v0.6.1 report](2026-12-14-release-v061/candidate-report.json). Only the project version changed in the qualified inventory. On pinned Linux Godot the numerical and provenance fields matched exactly. Both guards rejected separate changes to a physics source and the project version. Restoring the inputs reproduced the [candidate report](2026-12-14-release-v062/candidate-report.json) byte for byte. See the [qualification receipt](2026-12-14-release-v062/qualification.json) for the checks and limits.

### 2026-12-14 release v0.6.3

The strict updater checked all 154 source entries against the [v0.6.2 report](2026-12-14-release-v062/candidate-report.json). Only the project version changed in the qualified inventory. On pinned Linux Godot the numerical and provenance fields matched exactly. Both guards rejected separate changes to a physics source and the project version. Restoring the inputs reproduced the [candidate report](2026-12-14-release-v063/candidate-report.json) byte for byte. See the [qualification receipt](2026-12-14-release-v063/qualification.json) for the checks and limits.

### 2026-12-16 glass-setting inventory renewal

The reconstructed v0.6.3 baseline matched all 154 retained source entries and
reproduced its report byte for byte. Only `app/project.godot` changed in the
candidate inventory, adding the glass shader-global setting. On pinned Linux
Godot, the unrenewed generator and updater rejected the three historical source
leaves; normalized aircraft input, trim, unrounded and rounded derivatives,
four sensitivity rows and generated provenance matched the baseline exactly.

The renewed aggregate is
`33325f9c1404e8a3f1482a4d6e3175affef2baeb828b81a05539e690638478b3`.
Both guards passed, rejected separate disposable physics-comment and project-version
changes, and passed again after restoration. The restored report was byte-identical
to the renewed report; the aircraft bytes and historical source strings are
unchanged. The [qualification receipt](2026-12-16-ci-baseline/qualification.json)
records the sparse reconstruction and checked results. The [candidate report](2026-12-16-ci-baseline/candidate-report.json)
records sampled Linux model consistency, not physical validation or package qualification.

### 2026-12-16 release v0.6.4

The reconstructed baseline matched all 154 entries and reproduced the
[glass-setting report](2026-12-16-ci-baseline/candidate-report.json) byte for
byte. Only the project version changed in the candidate inventory. On pinned
Linux Godot, trim, unrounded and rounded derivatives, four sensitivity rows,
normalized aircraft input and generated provenance matched the baseline. Both
unrenewed guards refused the historical source leaves.

The renewed aggregate is
`44ed4176cf70fb4406880e1250a1368852470ac6eaf538b1ccc3f3bf6194c733`.
Both guards passed, rejected separate disposable physics-comment and version
changes, and passed after restoration. The restored report matched the renewed
report byte for byte; the aircraft and historical source strings were unchanged.
The [qualification receipt](2026-12-16-release-v064/qualification.json) records
the checks and the [candidate report](2026-12-16-release-v064/candidate-report.json).
These establish sampled Linux model consistency, not physical or package validation.

### 2026-12-16 release v0.6.5

All 154 baseline source entries matched the retained v0.6.4 inventory, and a
fresh pinned Linux derivation reproduced its report byte for byte. Before guard
renewal, only the project version changed in the inventory; trim, unrounded and
rounded derivatives, the four sensitivity rows, normalized aircraft input and
generated provenance matched the baseline. Both unrenewed guards rejected the
historical source leaves.

The renewed aggregate is
`7a207349cd4bf224c5014f19bf56b70c241da661730137ce57507600f9bdbbef`.
Both guards passed, rejected separate disposable physics-comment and version
changes, and passed after restoration. The restored report matched the renewed
report byte for byte; the aircraft and historical source strings were unchanged.
The [qualification receipt](2026-12-16-release-v065/qualification.json) records
the checks and the [candidate report](2026-12-16-release-v065/candidate-report.json).
This establishes sampled Linux model consistency, not physical or package validation.

### 2026-12-16 release v0.6.6

All 154 baseline source entries matched the retained v0.6.5 inventory, and a
fresh pinned Linux derivation reproduced its report byte for byte. Before guard
renewal, only the project version changed in the inventory; trim, unrounded and
rounded derivatives, the four sensitivity rows, normalized aircraft input and
generated provenance matched the baseline. Both unrenewed guards rejected the
historical source leaves.

The renewed aggregate is
`8106c3f80dc7d9aa7161cc76528d57c788feecc9550ccafbd0ab8d81caf94426`.
Both guards passed, rejected separate disposable physics-comment and version
changes, and passed after restoration. The restored report matched the renewed
report byte for byte; the aircraft and historical source strings were unchanged.
The [qualification receipt](2026-12-16-release-v066/qualification.json) records
the checks and the [candidate report](2026-12-16-release-v066/candidate-report.json).
This establishes sampled Linux model consistency, not physical or package validation.

### 2026-12-17 Stik round 2 write (FWU-39/33)

The fleet rule's `CYr` (0.150 → 0.2466) moves the ARP transfer of `Cnr`, and the promotion's trim had already crossed `CLq`'s rounding boundary. On the rule-written aircraft (pinned Linux Godot 4.8-beta2), the generator gave ARP Cmq −8.08188, CLq 2.35802, Cnr −0.13757 (about the CG −0.13352); `apply_rate_derivatives.py --write` stored −8.082, **2.358**, **−0.1376** with the v4 source strings ([report](2026-12-17-stik-round2/candidate-report.json)). Both guards now pass on current-law provenance, so the historical admission and its `QUALIFIED_*` pins are no longer used by the Stik; they were not renewed (that needs the reconstruction above). [Landing record](../../fixed-wing-unification/FWU-stik-round2-landing.md).

### 2026-12-19 release v0.6.9

The retained [Stik round 2 report](2026-12-17-stik-round2/candidate-report.json)
matched all 157 solver source entries at `6aa87fffb7a0d511f53115b5805c7de1c557e4d7`,
and a fresh pinned Linux derivation reproduced it byte for byte. On the current
main candidate (`5da90825a`, version `0.6.9`), six solver input entries differ
from that baseline: `app/physics/aircraft_contract.gd`, `aircraft_data.gd`,
`ground_start.gd`, `slipstream.gd`, `wheel_profiles.gd` and `app/project.godot`
(version `0.6.6` to `0.6.9`). Normalized aircraft input, law and engine hash, trim
condition, unrounded about-CG and about-ARP derivatives, rounded values, four
sensitivity rows and generated provenance matched the baseline exactly. The
renewed 156-entry aggregate is
`62fef79316ccd0d4f2904d2c5db1114c56845c9b23eb454cd84c7b02cbfa4724`.

Both renewed guards and the updater passed on current-law provenance. Since
FWU-39/33 the Stik uses v4 current-law provenance, so the generator and updater
no longer consult the inventory pin for admission: disposable version
(`0.6.9` → `0.7.0`) and physics-comment mutations still passed both guards and
are observed instead by `source_guards.py`, while a mutated stored `CLq`
provenance leaf was refused by both. Restoring the inputs reproduced the renewed
report byte for byte; aircraft bytes and stored historical admission inputs are
unchanged and the current aircraft does not use them. The
[qualification receipt](2026-12-19-release-v069/qualification.json) records the
comparison, reports, commands and checked-run identities, alongside the
[candidate report](2026-12-19-release-v069/candidate-report.json) and
[unrenewed report](2026-12-19-release-v069/candidate-unrenewed.json). This
establishes sampled Linux model consistency only, not physical validation or
package qualification.

### 2026-12-19 release v0.6.10

The [v0.6.9 report](2026-12-19-release-v069/candidate-report.json) matched
all 157 source entries before the version change. The [new Linux report](2026-12-19-release-v0610/candidate-report.json)
differs only in the project version file and the generator pin. The 156-input
aggregate is `59f5cd3f373bf15fd055667e098ef04fa1eb9ee9e57e6a947099caabc56620e0`.
Trim, CG and ARP derivatives, sensitivity, rounded values, aircraft input and
provenance match exactly. Both renewed guards passed on Godot 4.8 beta2.
On disposable copies, the inventory check detected a comment in `aero.gd`
and a version change to 0.6.11. As in v0.6.9, current-law provenance remained
valid for both edits. Both tools rejected altered CLq provenance. Restoration
reproduced the report byte for byte.

### 2026-12-19 release v0.6.11

All 157 entries matched the [v0.6.10 report](2026-12-19-release-v0610/candidate-report.json)
before renewal. Only the project and generator hashes differ in the
[new report](2026-12-19-release-v0611/candidate-report.json). All numerical
and provenance fields matched. Both pins now use
`b2f5a205f33667a85fb23bc8a6d51ca4903c83ce8e446daa1569ff4a87584e70`.
The Linux beta2 generator and updater passed. The inventory detected a
physics comment and a version change to 0.6.12 on disposable copies.
Current-law checks accepted both edits and refused stale CLq provenance.
Restoration reproduced the new report exactly.

### 2026-12-19 release v0.6.12

All 157 entries matched the [preceding report](2026-12-19-release-v0611/candidate-report.json)
before renewal. The [new report](2026-12-19-release-v0612/candidate-report.json)
differs only in the project and generator hashes. The renewed aggregate is
`da32e38ff7f49666383613fde81eba6a8b3db5e4ee516cb8fe18345f851c7d44`.
Linux beta2 generator and updater checks passed. The inventory detected
a physics comment and a version change to 0.6.13 on disposable copies.
Both current-law checks accepted those changes and refused stale CLq
provenance. Restoration reproduced the report exactly.

### 2026-12-19 release v0.6.13

All 157 entries matched the [preceding report](2026-12-19-release-v0612/candidate-report.json)
before renewal. Only the project and generator hashes changed in the
[new report](2026-12-19-release-v0613/candidate-report.json). The aggregate is
`e7beeb5076fa63e9e1ac55c8ccd4b625f91aaa88f2590503b8f962b5c6678bd9`.
On Linux beta2 the generator and updater passed. The inventory detected
a physics comment and a version change to 0.6.14 on disposable copies.
Both current-law checks accepted those edits and rejected stale CLq
provenance. Restoration reproduced the report exactly.

### 2026-12-20 release v0.6.14

All 157 entries matched the [preceding report](2026-12-19-release-v0613/candidate-report.json)
before renewal. Only the project and generator hashes changed in the
[new report](2026-12-20-release-v0614/candidate-report.json). The aggregate is
`a95b43b22e1d2dac2ddc3fcc9447c9012ed47cf6ef2e3de7850663304b0f9b19`.
Linux beta2 generator and updater checks passed. On disposable copies,
the inventory detected a physics comment and a version change to 0.6.15.
Both current-law checks accepted those edits and rejected stale CLq
provenance. Restoration reproduced the report exactly.

### 2026-12-20 release v0.6.15

The Linux beta2 baseline reproduced the [v0.6.14 report](2026-12-20-release-v0614/candidate-report.json)
byte for byte. Of 157 inventory entries, only the project version and generator
guard changed in the [candidate](2026-12-20-release-v0615/candidate-report.json).
All numerical and provenance fields matched. The new aggregate is
`f46944ce7379bd79df0821efb8b00611d1eedfbb7562087bef7191668907c224`.
The inventory caught disposable source and version edits. Generator and
updater agreed on current values, refused altered CLq provenance and passed
after restoration with a byte-identical report.

### 2026-12-24 release v0.7.0

The [candidate](2026-12-24-release-v070/candidate-report.json) was compared with the
stored [v0.6.15 report](2026-12-20-release-v0615/candidate-report.json) on Linux beta2.
The v0.6.15 project was not rebuilt. Both inventories hold the same 157 paths.
Ten physics sources, the project version and the generator guard changed.
Every numerical, condition, sensitivity and provenance field matched exactly;
only the source hashes differ. The new aggregate is
`3c77c309f297bd6cec8163725cc6be4715f5a59a8371f414d66e8ff61daf48f4`.
On disposable copies, both current-law checks accepted a physics comment and
a version change to 0.7.1, and both refused altered CLq provenance. An unmodified
copy reproduced the report byte for byte.

### 2026-12-24 release v0.7.1

The [candidate](2026-12-24-release-v071/candidate-report.json) was compared with the
stored [v0.7.0 report](2026-12-24-release-v070/candidate-report.json) on Linux beta2.
Both inventories hold the same 157 paths. Three ground-vehicle sources, the
project version and the generator guard changed. Every numerical, condition,
sensitivity and provenance field matched exactly; only the source hashes differ.
The new aggregate is
`fc51d55b78ec4151dae738e7f6c011c085a21f40bce7a4530dc692773814dd30`.
On disposable copies, both current-law checks accepted a physics comment and a
version change to 0.7.2, and both refused altered CLq provenance.

### 2026-12-26 release v0.7.1 with Windows Setup

The [updated report](2026-12-26-release-v071/candidate-report.json) covers the
physics and lighting changes since the first v0.7.1 candidate. On Linux with
Godot 4.8 beta2 the reconstructed inputs at `8ae946642` reproduced all 157
inventory entries and every field of the December 24 report. At `dccf13787`
ten physics scripts and the project settings changed. After renewing both
guards, only the generator digest changed in addition. Trim, all unrounded
and rounded derivatives, sensitivity rows, aircraft identity and provenance
matched exactly. The qualified aggregate is
`3be7429aeeb6656a2752c05f0715f57a3350f4d5f64e67f5db4b4ca3b66eb2f3`.

In isolated copies the updater refused the unchanged report after each of a
physics comment and a version change to 0.7.2. Fresh reports passed both
current-law checks with identical numbers. Both checks rejected altered
source text for Cmq, CLq and Cnr. No aircraft data changed during renewal.

### 2026-12-26 release v0.7.2

Linux beta2 reproduced all 157 inputs and every field of the v0.7.1 report
at `18002b990`. Only the project version and then the generator guard changed
in the [v0.7.2 report](2026-12-26-release-v072/candidate-report.json).
The qualified aggregate is
`eec27208c94819d4bf045de49dd4dc86876c8d77355579606efb3e15b8af4353`.
All numerical and provenance fields matched. On separate disposable inputs,
a physics comment and a change to 0.7.3 each invalidated the previous report
and passed after recalculation. Both current-law checks rejected altered
derivative source text. Aircraft data and flight goldens stayed unchanged.

### 2026-12-28 release v0.8.0

On Linux, Godot 4.8 beta2 reproduced the v0.7.2 report at `33f8e4039`
byte for byte. Of 157 inputs in the [v0.8.0 report](2026-12-28-release-v080/candidate-report.json),
18 physics scripts changed by `083f7654b`. The version bump and generator
guard account for the other two changes. The tail velocity helper preserves
the grouping of the cross product and addition. The sailplane and rotorcraft
changes left the Stik's trim, unrounded and rounded derivatives, sensitivity
rows, aircraft identity and provenance identical. Both guards now pin
`2be25fc0261d077965538a0c790a8673cfe9be3654777ab29179307d28b271f4`.

In isolated projects, the updater refused the retained report after adding
a comment to `aero.gd` or changing the version to 0.8.1. Each fresh report
passed both current-law checks with unchanged results. Both checks rejected
altered Cmq, CLq and Cnr provenance. Aircraft data and goldens were unchanged
by this qualification.

### 2026-12-28 release v0.8.1

Linux Godot 4.8 beta2 reproduced the v0.8.0 report at `db7f24ba5` byte for
byte. Of 157 inputs in the [v0.8.1 report](2026-12-28-release-v081/candidate-report.json),
only the version and generator guard changed. All numerical and provenance
fields matched exactly. Both guards pin
`9ac03f2a02c02b7444ede74dbc2f7ae968e20cef220da08acd2ef801713c7660`.

A disposable physics comment and a version change to 0.8.2 each invalidated
the previous report. Fresh reports passed both current-law checks with
identical results. Both checks rejected altered Cmq, CLq and Cnr source text.

### 2026-12-30 release v0.9.0

Linux Godot 4.8 beta2 reproduced the v0.8.1 report at `aa8d15383` byte for
byte. The [v0.9.0 report](2026-12-30-release-v090/candidate-report.json)
covers 162 inputs at `d141be947` plus the version. Four boat scripts and the
twin floats are new. Six ground, lake, impact and wheel-profile scripts, the
version and the generator guard changed. The Stik's trim, unrounded and rounded
derivatives, sensitivity rows, aircraft identity and provenance matched exactly.
Both guards pin
`fbed793f508107aafec5fadbcc8ec9dba9eecc9d87aa0818cc879d07109bc3a1`.

In three disposable copies, a physics comment and a version change to 0.9.1
each invalidated the previous report and passed after recalculation with
identical results. Both checks rejected altered Cmq, CLq and Cnr source text.
Aircraft data and flight goldens stayed unchanged.

### 2026-12-30 boat wrapper follow-up

Commit `6bb67f5a6` routes 13 transcendental calls in the boat impact and Manta
drive scripts through the existing `math3d` wrappers. Those two scripts are the
only changes among the 162 inputs since `25a01ad08`. Linux Godot 4.8 beta2
reproduced the earlier v0.9.0 report byte for byte at that baseline. All
numerical, aircraft-identity and provenance fields then matched exactly. The
[v0.9.0 report](2026-12-30-release-v090/candidate-report.json) now holds the
new inventory, and both guards pin
`6d8be92b18c5a2ed84216741cbdca731fe41f9088f3ff2435111d409b5050312`.
The three disposable controls of the release renewal passed again.

### 2026-12-30 vehicle audit

The [vehicle audit repairs](../../vehicle-fleet-2026-12-30/README.md) rebuilt the
Stik with the corrected propeller blade, which moves its level trim. Thirteen
physics scripts also changed among the 162 inputs. The three stored rates stay
the same to four digits: Cmq −8.082, CLq 2.358 and Cnr −0.1376. The unrounded
values moved by about 0.002% or less. The
[report](2026-12-30-vehicle-audit/candidate-report.json) holds the inventory,
and both guards pin
`11b52b4c3258567f5987937f2f5ca6b3559063c82fb2e721ffc91a1ba72d566d`.

The stored text already names the current law, so the historical aircraft pin
admits nothing here and was left as it was. The updater refused the v0.9.0
report and an altered source text for each of the three rates.
